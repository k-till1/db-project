"""Clean rules for CPI-U (clean tables: sql/clean/cpi.sql)."""
from clean.rules.base import NO_ROW, Rule

MONTHS = "jan, feb, mar, apr, may, jun, jul, aug, sep, oct, nov, dec"

RULES = [
    # ------------------------------------------------------------ stage raw
    Rule("CPI-01", "cpi", "raw", "months, annual, halves", "3-88, 3-96", "accuracy", "syntactic accuracy", "flag",
         "Every non-empty value is a number > 0",
         """SELECT c.file_id, c.row_no, c.year || ' ' || v.col AS item, v.val AS value
            FROM raw.cpi c CROSS JOIN LATERAL (VALUES ('jan', jan), ('feb', feb), ('mar', mar), ('apr', apr),
                ('may', may), ('jun', jun), ('jul', jul), ('aug', aug), ('sep', sep), ('oct', oct), ('nov', nov),
                ('dec', dec), ('annual', annual), ('half1', half1), ('half2', half2)) v(col, val)
            WHERE btrim(coalesce(v.val, '')) <> '' AND (v.val !~ '^[0-9]+(\\.[0-9]+)?$' OR v.val::NUMERIC <= 0)""", 0),
    Rule("CPI-10", "cpi", "raw", "metadata labels", "3-72", "accuracy", "syntactic accuracy", "flag",
         "Only the known BLS metadata labels occur",
         "SELECT file_id, row_no, label AS item, value FROM raw.cpi_header WHERE label NOT IN "
         "('Series Id', 'Series Title', 'Area', 'Item', 'Base Period', 'Years')", 0),
    Rule("CPI-09", "cpi", "raw", "footnotes", "3-90", "completeness", "currency", "none",
         "Footnotes. None, so preliminary values cannot be identified.",
         "SELECT n.file_id, n.row_no, 'note' AS item, n.text AS value FROM raw.file_notes n "
         "JOIN raw.load_log l USING (file_id) WHERE l.source = 'cpi'", 0),
    # ---------------------------------------------------------- stage clean
    Rule("CPI-02", "cpi", "clean", "annual", "3-91, 3-100", "consistency", "consistency", "flag",
         "Derived value: annual = mean of the published months, rounded to 3 decimals (difference at most 0.0005)",
         f"""SELECT file_id, row_no, year::TEXT AS item, annual || ' vs ' || round(m, 3) AS value
            FROM (SELECT c.*, (SELECT avg(x) FROM unnest(ARRAY[{MONTHS}]) x) AS m FROM clean.cpi_value c) c
            WHERE abs(annual - m) > 0.0005""", 0),
    Rule("CPI-03", "cpi", "clean", "half1, half2", "3-91, 3-100", "consistency", "consistency", "flag",
         "Derived values: half1, half2 = mean of Jan-Jun, Jul-Dec, rounded to 3 decimals (difference at most 0.0005)",
         """SELECT file_id, row_no, year || ' ' || h AS item, val || ' vs ' || round(m, 3) AS value
            FROM clean.cpi_value c CROSS JOIN LATERAL (VALUES
                 ('half1', half1, (SELECT avg(x) FROM unnest(ARRAY[jan, feb, mar, apr, may, jun]) x)),
                 ('half2', half2, (SELECT avg(x) FROM unnest(ARRAY[jul, aug, sep, oct, nov, dec]) x))) v(h, val, m)
            WHERE abs(val - m) > 0.0005""", 0),
    Rule("CPI-04", "cpi", "clean", "annual 2024", "3-88", "accuracy", "semantic accuracy", "flag",
         "Check value from the BLS website: 2024 annual = 313.689",
         "SELECT file_id, row_no, year::TEXT AS item, annual::TEXT AS value FROM clean.cpi_value "
         "WHERE year = 2024 AND annual IS DISTINCT FROM 313.689", 0),
    Rule("CPI-05", "cpi", "clean", "months", "3-89", "completeness", "column completeness", "flag",
         "Months without value: Oct 2025 (not published), Oct-Dec 2026. NULL, never 0.",
         f"""SELECT c.file_id, c.row_no, c.year || ' ' || v.col AS item, NULL AS value
            FROM clean.cpi_value c CROSS JOIN LATERAL (VALUES ('jan', jan), ('feb', feb), ('mar', mar),
                ('apr', apr), ('may', may), ('jun', jun), ('jul', jul), ('aug', aug), ('sep', sep),
                ('oct', oct), ('nov', nov), ('dec', dec)) v(col, val)
            WHERE v.val IS NULL""", 4),
    Rule("CPI-06", "cpi", "clean", "year", "3-89", "completeness", "population completeness", "flag",
         "Years 2009-2023 have all 12 months and the annual value",
         f"SELECT {NO_ROW}, 'year' AS item, y::TEXT AS value FROM generate_series(2009, 2023) y "
         f"WHERE NOT EXISTS (SELECT 1 FROM clean.cpi_value c WHERE c.year = y "
         f"AND num_nulls({MONTHS}, annual) = 0)", 0),
    Rule("CPI-07", "cpi", "clean", "annual 2025", "3-90, 3-91", "completeness", "currency", "flag",
         "Annual value from fewer than 12 months (2025)",
         f"SELECT file_id, row_no, year::TEXT AS item, annual::TEXT AS value FROM clean.cpi_value "
         f"WHERE annual IS NOT NULL AND num_nulls({MONTHS}) > 0", 1),
    Rule("CPI-08", "cpi", "clean", "series_id", "3-72", "accuracy", "semantic accuracy", "flag",
         "Series is CUUR0000SA0 (MS1)",
         "SELECT " + NO_ROW + ", 'series' AS item, series_id AS value FROM clean.cpi_series "
         "WHERE series_id IS DISTINCT FROM 'CUUR0000SA0'", 0),
]
