"""Clean rules for TIGER/Line 2026 counties (clean table: sql/clean/tiger.sql).

Same cleaning as the teammate's clean_tiger.py: empty cells -> NULL, broken
letters repaired, no row dropped, NULL cells per column reported.
"""
from clean.rules.base import NO_ROW, Rule

TEXT_COLUMNS = ["statefp", "countyfp", "countyns", "geoid", "geoidfq", "name", "namelsad", "lsad", "classfp",
                "mtfcc", "csafp", "cbsafp", "metdivfp", "funcstat", "intptlat", "intptlon"]


def cells(table):
    """Attribute cells (text, and the areas as text) of a TIGER table in long form (file_id, row_no, geoid, col, val)."""
    file_id = ("t.file_id" if table.startswith("clean") else
               "(SELECT file_id FROM raw.load_log WHERE source = 'tiger' AND file_name LIKE '%.dbf')")  # LIKE: the .dbf file
    pairs = ", ".join([f"('{c}', {c})" for c in TEXT_COLUMNS] + ["('aland', aland::TEXT)", "('awater', awater::TEXT)"])
    return (f"(SELECT {file_id} AS file_id, t.row_no, t.geoid, v.col, v.val FROM {table} t "
            f"CROSS JOIN LATERAL (VALUES {pairs}) v(col, val)) c")


RULES = [
    # ------------------------------------------------------------ stage raw
    Rule("TIG-01", "tiger", "raw", "all text columns", "completeness", "column completeness", "standardize",
         "Empty or whitespace-only cell becomes NULL. ogr2ogr already delivers empty .dbf cells as NULL.",
         "SELECT file_id, row_no, geoid || ' ' || col AS item, val AS value FROM " + cells("raw.tiger_county") +
         " WHERE val ~ '^\\s*$'", 0, "clean/tiger.sql lib.empty_to_null",  # empty or whitespace only
         "SELECT 1 FROM " + cells("clean.tiger_county") + " WHERE val ~ '^\\s*$'"),  # empty or whitespace only
    Rule("TIG-02", "tiger", "raw", "all text columns", "accuracy", "syntactic accuracy", "standardize",
         "Broken letters: UTF-8 read as CP437 ('Do├▒a Ana') or Windows-1252 ('DoÃ±a Ana'), repaired to 'Doña Ana'. "
         "None here, the .cpg file declares UTF-8 and ogr2ogr reads it so.",
         "SELECT file_id, row_no, geoid || ' ' || col AS item, val || ' -> ' || lib.fix_encoding(val) AS value FROM "
         + cells("raw.tiger_county") + " WHERE lib.fix_encoding(val) <> val", 0, "clean/tiger.sql lib.fix_encoding",
         "SELECT 1 FROM " + cells("clean.tiger_county") + " WHERE lib.fix_encoding(val) <> val"),
    # ---------------------------------------------------------- stage clean
    Rule("TIG-03", "tiger", "clean", "whole row", "completeness", "population completeness", "flag",
         "No row is lost: raw and clean have the same number of rows",
         "SELECT " + NO_ROW + ", 'rows raw vs clean' AS item, r || ' vs ' || c AS value "
         "FROM (SELECT (SELECT count(*) FROM raw.tiger_county) AS r, "
         "(SELECT count(*) FROM clean.tiger_county) AS c) n WHERE r <> c", 0),
    Rule("TIG-04", "tiger", "clean", "all attribute columns", "completeness", "column completeness", "none",
         "NULL cells per column after cleaning (one finding per column): metdivfp 3,096, csafp 1,894, "
         "cbsafp 1,320. Counties outside a metro division, CSA or CBSA.",
         "SELECT " + NO_ROW + ", col AS item, count(*)::TEXT AS value FROM " + cells("clean.tiger_county") +
         " WHERE val IS NULL GROUP BY col", 3),
]
