"""Clean rules for HUD ZIP-COUNTY (clean table: sql/clean/hud.sql)."""
from clean.rules.base import NO_ROW, Rule

RULES = [
    # ------------------------------------------------------------ stage raw
    Rule("HUD-01", "hud", "raw", "zip", "accuracy", "syntactic accuracy", "flag",
         "ZIP is 5 digits",
         "SELECT file_id, row_no, zip AS item, zip AS value FROM raw.hud "
         "WHERE zip IS NULL OR zip !~ '^[0-9]{5}$'", 0),  # not 5 digits
    Rule("HUD-02", "hud", "raw", "geoid", "accuracy", "syntactic accuracy", "standardize",
         "County code is 5 digits. 2 digit state codes (territories, from 2024 Q2) become SS000 (decision 1).",
         "SELECT file_id, row_no, 'zip ' || zip AS item, geoid AS value FROM raw.hud "
         "WHERE geoid !~ '^[0-9]{5}$'", 49, "clean/hud.sql lib.to_geoid",  # not 5 digits
         "SELECT file_id, row_no, zip, geoid FROM clean.hud WHERE geoid !~ '^[0-9]{5}$'"),  # not 5 digits
    Rule("HUD-03", "hud", "raw", "ratios", "accuracy", "syntactic accuracy", "flag",
         "All four ratios are numbers in [0, 1]",
         """SELECT file_id, row_no, 'zip ' || zip AS item, concat_ws(' ', res_ratio, bus_ratio, oth_ratio, tot_ratio) AS value
            FROM raw.hud
            WHERE NOT (res_ratio ~ '^[0-9.eE+-]+$' AND bus_ratio ~ '^[0-9.eE+-]+$'
                   AND oth_ratio ~ '^[0-9.eE+-]+$' AND tot_ratio ~ '^[0-9.eE+-]+$')
               OR NOT (res_ratio::NUMERIC BETWEEN 0 AND 1 AND bus_ratio::NUMERIC BETWEEN 0 AND 1
                   AND oth_ratio::NUMERIC BETWEEN 0 AND 1 AND tot_ratio::NUMERIC BETWEEN 0 AND 1)""", 0),  # '^[0-9.eE+-]+$' above: only number characters
    Rule("HUD-10", "hud", "raw", "city", "non-standardized values", "interpretability", "flag",
         "City is upper case, trimmed, single spaced (HUD delivers it so)",
         "SELECT file_id, row_no, 'zip ' || zip AS item, city AS value FROM raw.hud "
         "WHERE btrim(city) <> '' AND city <> upper(btrim(regexp_replace(city, ' +', ' ', 'g')))", 0),  # runs of spaces -> one space
    # ---------------------------------------------------------- stage clean
    Rule("HUD-04", "hud", "clean", "whole row", "consistency", "conciseness", "reconcile",
         "Exact duplicate rows in one file (2014 Q2). Integrate keeps the first copy.",
         "SELECT file_id, row_no, 'zip ' || zip || ' county ' || geoid AS item, quarter::TEXT AS value "
         "FROM clean.hud WHERE is_duplicate", 49140, "clean/hud.sql is_duplicate"),
    Rule("HUD-05", "hud", "clean", "zip, geoid, quarter", "consistency", "consistency", "flag",
         "One row per (zip, county, quarter) after removing exact duplicates (primary key)",
         "SELECT " + NO_ROW + ", zip || ' ' || geoid || ' ' || quarter AS item, count(*)::TEXT AS value "
         "FROM clean.hud WHERE NOT is_duplicate GROUP BY zip, geoid, quarter HAVING count(*) > 1", 0),
    Rule("HUD-06", "hud", "clean", "tot_ratio", "consistency", "consistency", "flag",
         "tot_ratio per ZIP and quarter sums to 1 (tolerance 0.00001, ratios are floating point, largest observed deviation 0.0000013)",
         "SELECT " + NO_ROW + ", zip || ' ' || quarter AS item, sum(tot_ratio)::TEXT AS value "
         "FROM clean.hud WHERE NOT is_duplicate GROUP BY zip, quarter HAVING abs(sum(tot_ratio) - 1) > 0.00001", 0),
    Rule("HUD-07", "hud", "clean", "bus_ratio", "completeness", "column completeness", "none",
         "ZIP quarters without business addresses. v_issuer_county falls back to tot_ratio.",
         "SELECT " + NO_ROW + ", zip || ' ' || quarter AS item, NULL AS value "
         "FROM clean.hud WHERE NOT is_duplicate GROUP BY zip, quarter HAVING sum(bus_ratio) = 0",
         264774, None, None, False),
    Rule("HUD-08", "hud", "clean", "zip, state", "consistency", "consistency", "flag",
         "Functional dependency zip to state (ZipCode holds one state per ZIP)",
         "SELECT " + NO_ROW + ", zip AS item, string_agg(DISTINCT state, ',') AS value "
         "FROM clean.hud WHERE state IS NOT NULL GROUP BY zip HAVING count(DISTINCT state) > 1", 0),
    Rule("HUD-09", "hud", "clean", "zip, quarter, city", "consistency", "consistency", "flag",
         "One city per ZIP and quarter",
         "SELECT " + NO_ROW + ", zip || ' ' || quarter AS item, string_agg(DISTINCT city, ',') AS value "
         "FROM clean.hud WHERE city IS NOT NULL GROUP BY zip, quarter HAVING count(DISTINCT city) > 1", 0),
    Rule("HUD-11", "hud", "clean", "state, geoid", "consistency", "semantic accuracy", "flag",
         "ZIP state equals the state of the county (IPEDS dictionary). ZIPs crossing state lines.",
         """SELECT h.file_id, h.row_no, h.zip || ' ' || h.geoid || ' ' || h.quarter AS item,
                   h.state || ' vs ' || d.state_abbr AS value
            FROM clean.hud h JOIN clean.dict_state d ON d.state_fips = left(h.geoid, 2)
            WHERE h.state <> d.state_abbr AND h.geoid !~ '000$'""", 459),  # not a state-level code (ends 000)
    Rule("HUD-12", "hud", "clean", "geoid", "accuracy", "syntactic accuracy", "flag",
         "County code in TIGER 2026. Misses: retired codes and the placeholder 99999.",
         "SELECT file_id, row_no, zip || ' ' || quarter AS item, geoid AS value FROM clean.hud "
         "WHERE geoid !~ '000$' AND geoid NOT IN (SELECT geoid FROM clean.dict_county)", 26133),  # not a state-level code (ends 000)
    Rule("HUD-13", "hud", "clean", "city, state", "completeness", "column completeness", "none",
         "Rows without city/state (columns exist only 2021 Q1-Q4 and from 2022 Q2)",
         "SELECT " + NO_ROW + ", NULL AS item, NULL AS value FROM clean.hud WHERE city IS NULL",
         2362810, None, None, False),
    Rule("HUD-14", "hud", "clean", "quarter", "completeness", "population completeness", "flag",
         "A file for every quarter 2010 Q1 to 2026 Q2",
         "SELECT " + NO_ROW + ", 'missing quarter' AS item, q::DATE::TEXT AS value "
         "FROM generate_series('2010-01-01'::DATE, '2026-04-01', '3 months') q "
         "WHERE q::DATE NOT IN (SELECT DISTINCT quarter FROM clean.hud)", 0),
]
