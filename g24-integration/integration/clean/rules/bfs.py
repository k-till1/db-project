"""Clean rules for BFS (clean tables: sql/clean/bfs.sql)."""
from clean.rules.base import NO_ROW, Rule

# Raw BFS in long form, only for the raw cell checks.
RAW_CELLS = """(SELECT b.file_id, b.row_no, b.county_code, v.year, v.cell FROM raw.bfs b
    CROSS JOIN LATERAL (VALUES (2005, ba2005), (2006, ba2006), (2007, ba2007), (2008, ba2008),
        (2009, ba2009), (2010, ba2010), (2011, ba2011), (2012, ba2012), (2013, ba2013), (2014, ba2014),
        (2015, ba2015), (2016, ba2016), (2017, ba2017), (2018, ba2018), (2019, ba2019), (2020, ba2020),
        (2021, ba2021), (2022, ba2022), (2023, ba2023), (2024, ba2024), (2025, ba2025)) v(year, cell)) c"""

MEDIAN = """(SELECT geoid, percentile_cont(0.5) WITHIN GROUP (ORDER BY apps) AS med
             FROM clean.bfs_long WHERE apps IS NOT NULL GROUP BY geoid)"""

RULES = [
    # ------------------------------------------------------------ stage raw
    Rule("BFS-01", "bfs", "raw", "county_code", "3-88, 3-96", "accuracy", "syntactic accuracy", "flag",
         "County Code is 5 digits",
         "SELECT file_id, row_no, county AS item, county_code AS value FROM raw.bfs "
         "WHERE county_code IS NULL OR county_code !~ '^[0-9]{5}$'", 0),
    Rule("BFS-02", "bfs", "raw", "county_code, state_fips, county_fips", "3-91", "consistency", "consistency", "flag",
         "County Code = State FIPS || County FIPS",
         "SELECT file_id, row_no, county AS item, county_code || ' vs ' || state_fips || county_fips AS value "
         "FROM raw.bfs WHERE county_code IS DISTINCT FROM state_fips || county_fips", 0),
    Rule("BFS-03", "bfs", "raw", "ba2005..ba2025", "3-88, 3-96", "accuracy", "syntactic accuracy", "flag",
         "Every cell is a non-negative integer or a single space",
         "SELECT file_id, row_no, county_code || ' ' || year AS item, cell AS value FROM " + RAW_CELLS +
         " WHERE cell IS NULL OR (cell !~ '^[0-9]+$' AND cell <> ' ')", 0),
    Rule("BFS-04", "bfs", "raw", "ba2005..ba2025", "3-89", "completeness", "column completeness", "standardize",
         "Single space = county did not exist that year. Becomes NULL, never 0.",
         "SELECT file_id, row_no, county_code || ' ' || year AS item, cell AS value FROM " + RAW_CELLS +
         " WHERE cell = ' '", 275, "clean/bfs.sql lib.to_int"),
    # ---------------------------------------------------------- stage clean
    Rule("BFS-05", "bfs", "clean", "state", "3-72, 3-96", "consistency", "consistency", "flag",
         "State abbreviation matches the state FIPS (IPEDS dictionary)",
         """SELECT b.file_id, b.row_no, b.geoid AS item, b.state || ' vs ' || coalesce(d.state_abbr, '?') AS value
            FROM clean.bfs b LEFT JOIN clean.dict_state d ON d.state_fips = left(b.geoid, 2)
            WHERE d.state_abbr IS DISTINCT FROM b.state""", 0),
    Rule("BFS-06", "bfs", "clean", "geoid", "3-72, 3-96", "accuracy", "syntactic accuracy", "flag",
         "County code in TIGER 2026. Misses: the 12 retired codes.",
         "SELECT file_id, row_no, county AS item, geoid AS value FROM clean.bfs "
         "WHERE geoid NOT IN (SELECT geoid FROM clean.dict_county)", 12),
    Rule("BFS-07", "bfs", "clean", "county", "3-71, 3-72, 3-77", "non-standardized values", "syntactic accuracy", "flag",
         "County name vs TIGER name after std_name. Both kept.",
         """SELECT b.file_id, b.row_no, b.geoid || ' TIGER: ' || t.namelsad AS item,
                   b.county || ' (Levenshtein ' || lib.levenshtein(lib.std_name(b.county), lib.std_name(t.namelsad)) || ')' AS value
            FROM clean.bfs b JOIN clean.dict_county t USING (geoid)
            WHERE lib.std_name(b.county) <> lib.std_name(t.namelsad)""", 1),
    Rule("BFS-08", "bfs", "clean", "ba2005..ba2025", "3-97, 3-98", "accuracy", "semantic accuracy", "flag",
         "Outlier: above 3x or below 1/3 of the county median (e.g. Sheridan WY 56033)",
         """SELECT l.file_id, l.row_no, l.geoid || ' ' || l.county || ' ' || l.year AS item,
                   l.apps || ' (median ' || m.med || ')' AS value
            FROM clean.bfs_long l JOIN """ + MEDIAN + """ m USING (geoid)
            WHERE l.apps > 3 * m.med OR l.apps < m.med / 3""", 803),
    Rule("BFS-09", "bfs", "clean", "ba2005..ba2025", "3-95, 3-98", "accuracy", "semantic accuracy", "none",
         "Cells with value 0 (peaks and gaps)",
         "SELECT file_id, row_no, geoid || ' ' || year AS item, '0' AS value FROM clean.bfs_long "
         "WHERE apps = 0", 189, None, None, False),
]
