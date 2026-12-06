"""Clean rules for BDS (clean tables: sql/clean/bds.sql)."""
from clean.rules.base import NO_ROW, Rule

# The 24 measure columns of both BDS files, as (name, value) pairs for the cell checks.
MEASURES = ["firms", "estabs", "emp", "denom", "estabs_entry", "estabs_entry_rate", "estabs_exit",
            "estabs_exit_rate", "job_creation", "job_creation_births", "job_creation_continuers",
            "job_creation_rate_births", "job_creation_rate", "job_destruction", "job_destruction_deaths",
            "job_destruction_continuers", "job_destruction_rate_deaths", "job_destruction_rate",
            "net_job_creation", "net_job_creation_rate", "reallocation_rate", "firmdeath_firms",
            "firmdeath_estabs", "firmdeath_emp"]
CELLS = "CROSS JOIN LATERAL (VALUES " + ", ".join(f"('{m}', {m})" for m in MEASURES) + ") e(key, value)"

RULES = [
    Rule("BDS-01", "bds", "raw", "24 measures", "3-88, 3-96", "accuracy", "syntactic accuracy", "flag",
         "Every measure cell is a number or a flag D, N, X (codebook S does not occur)",
         f"""SELECT file_id, row_no, st || cty || ' ' || year || ' ALL ' || e.key AS item, e.value
            FROM raw.bds_cty b {CELLS}
            WHERE e.value IS NULL OR (e.value !~ '^-?[0-9]+(\\.[0-9]+)?$' AND e.value NOT IN ('D', 'N', 'X'))
            UNION ALL
            SELECT file_id, row_no, st || cty || ' ' || year || ' ' || fagecoarse || ' ' || e.key, e.value
            FROM raw.bds_cty_fac b {CELLS}
            WHERE e.value IS NULL OR (e.value !~ '^-?[0-9]+(\\.[0-9]+)?$' AND e.value NOT IN ('D', 'N', 'X'))""", 0),
    Rule("BDS-02", "bds", "clean", "24 measures", "3-89", "completeness", "column completeness", "standardize",
         "Cell holds a flag D/N/X instead of a number. Measure becomes NULL, letter kept in clean.bds_flag.",
         "SELECT file_id, row_no, geoid || ' ' || year || ' ' || fagecoarse || ' ' || measure AS item, flag AS value "
         "FROM clean.bds_flag", 4232283, "clean/bds.sql lib.unflag", None, False),
    Rule("BDS-03", "bds", "raw", "fagecoarse", "3-72", "accuracy", "syntactic accuracy", "flag",
         "Firm age class is one of the 5 codebook values",
         "SELECT file_id, row_no, st || cty || ' ' || year AS item, fagecoarse AS value FROM raw.bds_cty_fac "
         "WHERE fagecoarse NOT IN ('a) 0', 'b) 1 to 5', 'c) 6 to 10', 'd) 11+', 'e) Left Censored')", 0),
    Rule("BDS-04", "bds", "clean", "geoid", "3-72, 3-96", "accuracy", "syntactic accuracy", "flag",
         "County code in TIGER 2026. Misses: the 50 statewide codes SS999.",
         """SELECT """ + NO_ROW + """, 'county code' AS item, geoid AS value
            FROM (SELECT DISTINCT geoid FROM clean.bds WHERE fagecoarse = 'ALL') c
            WHERE geoid NOT IN (SELECT geoid FROM clean.dict_county)""", 50),
    Rule("BDS-05", "bds", "clean", "geoid, year", "3-89", "completeness", "population completeness", "flag",
         "Every code has all 46 years 1978-2023 for ALL and the 5 age classes",
         """SELECT """ + NO_ROW + """, c.geoid || ' ' || y AS item, a.fagecoarse AS value
            FROM (SELECT DISTINCT geoid FROM clean.bds) c CROSS JOIN generate_series(1978, 2023) y
            CROSS JOIN (VALUES ('ALL'), ('a) 0'), ('b) 1 to 5'), ('c) 6 to 10'), ('d) 11+'), ('e) Left Censored')) a(fagecoarse)
            WHERE NOT EXISTS (SELECT 1 FROM clean.bds b WHERE b.geoid = c.geoid AND b.year = y
                              AND b.fagecoarse = a.fagecoarse)""", 0),
    Rule("BDS-06", "bds", "clean", "net_job_creation", "3-91, ch. 4", "consistency", "consistency", "flag",
         "net_job_creation = job_creation - job_destruction (tolerance 1: counts are rounded independently, largest difference found is 1)",
         """SELECT file_id, row_no, geoid || ' ' || year || ' ' || fagecoarse AS item,
                   net_job_creation || ' vs ' || (job_creation - job_destruction) AS value
            FROM clean.bds WHERE abs(net_job_creation - (job_creation - job_destruction)) > 1""", 0),
    Rule("BDS-07", "bds", "clean", "job_creation", "3-91, ch. 4", "consistency", "consistency", "flag",
         "job_creation = births + continuers (tolerance 1: counts are rounded independently, largest difference found is 1)",
         """SELECT file_id, row_no, geoid || ' ' || year || ' ' || fagecoarse AS item,
                   job_creation || ' vs ' || (job_creation_births + job_creation_continuers) AS value
            FROM clean.bds WHERE abs(job_creation - (job_creation_births + job_creation_continuers)) > 1""", 0),
    Rule("BDS-08", "bds", "clean", "job_destruction", "3-91, ch. 4", "consistency", "consistency", "flag",
         "job_destruction = deaths + continuers (tolerance 1: counts are rounded independently, largest difference found is 1)",
         """SELECT file_id, row_no, geoid || ' ' || year || ' ' || fagecoarse AS item,
                   job_destruction || ' vs ' || (job_destruction_deaths + job_destruction_continuers) AS value
            FROM clean.bds WHERE abs(job_destruction - (job_destruction_deaths + job_destruction_continuers)) > 1""", 0),
    Rule("BDS-09", "bds", "clean", "5 job rates", "3-91, ch. 4", "consistency", "consistency", "flag",
         "rate = 100 * count / denom, within the interval reachable with count and denom rounded (+-0.5)",
         """SELECT file_id, row_no, geoid || ' ' || year || ' ' || fagecoarse || ' ' || r.m AS item, r.rate::TEXT AS value
            FROM clean.bds CROSS JOIN LATERAL (VALUES
                 ('job_creation_rate', job_creation_rate, job_creation),
                 ('job_creation_rate_births', job_creation_rate_births, job_creation_births),
                 ('job_destruction_rate', job_destruction_rate, job_destruction),
                 ('job_destruction_rate_deaths', job_destruction_rate_deaths, job_destruction_deaths),
                 ('net_job_creation_rate', net_job_creation_rate, net_job_creation)) r(m, rate, cnt)
            WHERE r.rate IS NOT NULL AND r.cnt IS NOT NULL AND denom > 0
              AND NOT r.rate BETWEEN
                  least(100.0 * (r.cnt - 0.5) / (denom + 0.5), 100.0 * (r.cnt - 0.5) / greatest(denom - 0.5, 0.5)) - 0.001
              AND greatest(100.0 * (r.cnt + 0.5) / (denom + 0.5), 100.0 * (r.cnt + 0.5) / greatest(denom - 0.5, 0.5)) + 0.001""", 0),
    Rule("BDS-10", "bds", "clean", "firms, estabs", "3-91, ch. 4", "consistency", "consistency", "flag",
         "firms <= estabs (a firm has at least one establishment)",
         "SELECT file_id, row_no, geoid || ' ' || year || ' ' || fagecoarse AS item, firms || ' > ' || estabs AS value "
         "FROM clean.bds WHERE firms > estabs", 0),
    Rule("BDS-11", "bds", "clean", "firms, estabs, emp", "3-91, ch. 4", "consistency", "consistency", "flag",
         "The 5 age classes add up to ALL, where no class is suppressed",
         """WITH s AS (SELECT geoid, year, sum(firms) AS firms, sum(estabs) AS estabs, sum(emp) AS emp,
                             count(firms) AS nf, count(estabs) AS ne, count(emp) AS nm
                      FROM clean.bds WHERE fagecoarse <> 'ALL' GROUP BY geoid, year)
            SELECT a.file_id, a.row_no, a.geoid || ' ' || a.year || ' ' || x.m AS item, x.v AS value
            FROM s JOIN clean.bds a ON a.geoid = s.geoid AND a.year = s.year AND a.fagecoarse = 'ALL'
            CROSS JOIN LATERAL (VALUES
                 ('firms', s.nf = 5 AND s.firms <> a.firms, s.firms || ' vs ' || a.firms),
                 ('estabs', s.ne = 5 AND s.estabs <> a.estabs, s.estabs || ' vs ' || a.estabs),
                 ('emp', s.nm = 5 AND s.emp <> a.emp, s.emp || ' vs ' || a.emp)) x(m, bad, v)
            WHERE x.bad""", 0),
]
