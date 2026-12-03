"""Quality checks after the pipeline (run_all.py).

1. Reconciliation: every staging row must arrive in the integrated tables
   (or be explained, e.g. exact duplicates). This shows that no data was dropped.
2. Rule checks: facts about the data that must hold (expected value given).
3. Profiling: numbers worth knowing, no expected value.

A line marked '!!' failed and must be explained or fixed.
Usage (fish):  python quality_checks.py --dsn "dbname=g24"
"""
import argparse

import psycopg

# (description, SQL returning one number, expected value or None)
CHECKS = [
    # ---------------------------------------------------------- reconciliation
    ("BFS: staging rows = businessapplications rows",
     "SELECT (SELECT count(*) FROM staging.bfs) - (SELECT count(*) FROM businessapplications)", 0),
    ("BFS: non-blank cells = non-NULL values",
     """SELECT (SELECT count(*) FROM staging.bfs, LATERAL (VALUES (ba2005),(ba2006),(ba2007),(ba2008),
          (ba2009),(ba2010),(ba2011),(ba2012),(ba2013),(ba2014),(ba2015),(ba2016),(ba2017),(ba2018),
          (ba2019),(ba2020),(ba2021),(ba2022),(ba2023),(ba2024),(ba2025)) v(x) WHERE btrim(x) <> '')
        - (SELECT sum(num_nonnulls(ba2005,ba2006,ba2007,ba2008,ba2009,ba2010,ba2011,ba2012,ba2013,
          ba2014,ba2015,ba2016,ba2017,ba2018,ba2019,ba2020,ba2021,ba2022,ba2023,ba2024,ba2025))
           FROM businessapplications)""", 0),
    ("BDS: staging rows (both files) = businessdynamics rows",
     """SELECT (SELECT count(*) FROM staging.bds_cty) + (SELECT count(*) FROM staging.bds_cty_fac)
             - (SELECT count(*) FROM businessdynamics)""", 0),
    ("BDS: every one of the 24 measure cells is a value or a flag",
     """SELECT 24 * (SELECT count(*) FROM businessdynamics)
             - (SELECT sum(num_nonnulls(firms, estabs, emp, denom, estabs_entry, estabs_entry_rate,
                 estabs_exit, estabs_exit_rate, job_creation, job_creation_births,
                 job_creation_continuers, job_creation_rate_births, job_creation_rate,
                 job_destruction, job_destruction_deaths, job_destruction_continuers,
                 job_destruction_rate_deaths, job_destruction_rate, net_job_creation,
                 net_job_creation_rate, reallocation_rate, firmdeath_firms, firmdeath_estabs,
                 firmdeath_emp)) FROM businessdynamics)
             - (SELECT count(*) FROM businessdynamicsflag)""", 0),
    ("HUD: staging rows - exact duplicates = zipcountyshare rows",
     """SELECT (SELECT count(*) FROM (SELECT DISTINCT file_id, zip, geoid, city, state, res_ratio,
                bus_ratio, oth_ratio, tot_ratio FROM staging.hud) d)
             - (SELECT count(*) FROM zipcountyshare)""", 0),
    ("HUD: exact duplicate rows removed (all in 2014 Q2)",
     """SELECT count(*) - (SELECT count(*) FROM (SELECT DISTINCT file_id, zip, geoid, city, state,
                res_ratio, bus_ratio, oth_ratio, tot_ratio FROM staging.hud) d) FROM staging.hud""", 49140),
    ("CPI: staging rows = cpivalue rows",
     "SELECT (SELECT count(*) FROM staging.cpi) - (SELECT count(*) FROM cpivalue)", 0),
    ("Form D: submissions = filings",
     "SELECT (SELECT count(*) FROM staging.formd_submission) - (SELECT count(*) FROM filing)", 0),
    ("Form D: issuer rows",
     "SELECT (SELECT count(*) FROM staging.formd_issuers) - (SELECT count(*) FROM issuer)", 0),
    ("Form D: related person rows",
     "SELECT (SELECT count(*) FROM staging.formd_relatedpersons) - (SELECT count(*) FROM relatedperson)", 0),
    ("Form D: recipient rows",
     "SELECT (SELECT count(*) FROM staging.formd_recipients) - (SELECT count(*) FROM salesrecipient)", 0),
    ("Form D: signature rows",
     "SELECT (SELECT count(*) FROM staging.formd_signatures) - (SELECT count(*) FROM signature)", 0),
    ("Form D: 'Indefinite' amounts kept as flag",
     """SELECT (SELECT count(*) FROM staging.formd_offering WHERE lower(totalofferingamount) = 'indefinite')
             - (SELECT count(*) FROM filing WHERE total_offering_amount_indefinite)""", 0),
    ("ACS: staging rows = demographics rows",
     "SELECT (SELECT count(*) FROM staging.acs) - (SELECT count(*) FROM demographics)", 0),
    ("IPEDS: staging rows = institution rows",
     "SELECT (SELECT count(*) FROM staging.ipeds_hd) - (SELECT count(*) FROM institution)", 0),
    ("ARWU: staging rows = ranking rows",
     "SELECT (SELECT count(*) FROM staging.arwu) - (SELECT count(*) FROM ranking)", 0),
    ("TIGER: every TIGER county has its shape in county",
     "SELECT (SELECT count(*) FROM staging.tiger_county) - (SELECT count(*) FROM county WHERE shape IS NOT NULL)", 0),
    # ------------------------------------------------------------- rule checks
    ("BFS codes form 3,135 panel units (MS1)",
     "SELECT count(DISTINCT unit_id) FROM county WHERE geoid IN (SELECT geoid FROM businessapplications)", 3135),
    ("CPI: mean of the 12 months of 2024 = annual average 313.689",
     """SELECT round((jan+feb+mar+apr+may+jun+jul+aug+sep+oct+nov+dec)/12, 3) FROM cpivalue
        WHERE year = 2024""", 313.689),
    ("CPI: October 2025 is NULL (not published), not 0",
     "SELECT count(*) FROM cpivalue WHERE year = 2025 AND oct IS NOT NULL", 0),
    ("BDS: startups (age 0, firms) 2010-2023 suppressed (D)",
     """SELECT count(*) FROM businessdynamicsflag WHERE fagecoarse = 'a) 0' AND measure = 'firms'
        AND flag = 'D' AND year BETWEEN 2010 AND 2023 AND geoid !~ '999$'""", None),
    ("HUD: ZIP-quarters whose tot_ratio sum differs from 1 by more than 0.01",
     """SELECT count(*) FROM (SELECT zip, quarter FROM zipcountyshare GROUP BY zip, quarter
        HAVING abs(sum(tot_ratio) - 1) > 0.01) x""", None),
    # --------------------------------------------------------------- profiling
    ("Form D: issuers without usable ZIP: foreign (not a US state/territory)",
     """SELECT count(*) FROM issuer WHERE zip IS NULL
        AND coalesce(stateorcountry, '') NOT IN (SELECT state_abbr FROM state)""", None),
    ("Form D: issuers without usable ZIP: US, malformed ZIP",
     """SELECT count(*) FROM issuer WHERE zip IS NULL AND stateorcountry IN (SELECT state_abbr FROM state)
        AND coalesce(zipcode, '') !~ '^[0-9]{5}(-?[0-9]{4})?$'""", None),
    ("Form D: issuers without usable ZIP: US, well formed but not in HUD",
     """SELECT count(*) FROM issuer WHERE zip IS NULL AND stateorcountry IN (SELECT state_abbr FROM state)
        AND zipcode ~ '^[0-9]{5}(-?[0-9]{4})?$'""", None),
    ("Form D: issuers with ZIP but no county (filed before 2010 Q1, no HUD file)",
     """SELECT count(*) FROM issuer i JOIN filing f USING (accession_number)
        WHERE i.zip IS NOT NULL AND f.filing_date < '2010-01-01'""", None),
    ("Form D: issuers with a county (v_issuer_county)", "SELECT count(*) FROM v_issuer_county", None),
    ("Form D: sale dates before 1900 (kept as delivered)",
     "SELECT count(*) FROM filing WHERE sale_date < '1900-01-01'", None),
    ("ARWU: damaged cells kept in rankingrawvalue", "SELECT count(*) FROM rankingrawvalue", None),
    ("ARWU: US universities without IPEDS unitid",
     "SELECT count(*) FROM rankeduniversity WHERE region_code = 'us' AND unitid IS NULL", None),
    ("ACS: annotation codes kept in demographicsflag", "SELECT count(*) FROM demographicsflag", None),
    ("County codes not in TIGER 2026 (retired, statewide, placeholders)",
     "SELECT count(*) FROM county WHERE shape IS NULL", None),
]


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--dsn", required=True)
    args = p.parse_args()
    failed = 0
    with psycopg.connect(args.dsn) as conn:
        for text, sql, expected in CHECKS:
            value = conn.execute(sql).fetchone()[0]
            ok = expected is None or float(value) == float(expected)   # Decimal vs float
            failed += not ok
            mark = "  " if ok else "!!"
            exp = "" if expected is None else f"(expected {expected})"
            print(f"{mark} {value!s:>10} {exp:<18} {text}")
    print(f"\n{failed} check(s) failed")


if __name__ == "__main__":
    main()
