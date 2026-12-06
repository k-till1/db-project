"""Clean rules for ACS 5-year (clean tables: sql/clean/acs.sql).

applied to 12 estimate and
margin columns: empty -> NULL,
Census special values -> NULL, integers,
no row dropped,
special codes and NULL cells reported,
lost letters in the county name repaired from the other years,
(year, county) unique.
"""
from clean.rules.base import NO_ROW, Rule

NUMBER_COLUMNS = ["b01003_001e", "b01003_001m", "b19013_001e", "b19013_001m", "b17001_001e", "b17001_001m",
                  "b17001_002e", "b17001_002m", "b14001_008e", "b14001_008m", "b14001_009e", "b14001_009m"]
CLEAN_COLUMNS = ["name", "state", "county", "population_e", "population_m", "median_hh_income_e",
                 "median_hh_income_m", "poverty_universe_e", "poverty_universe_m", "below_poverty_e",
                 "below_poverty_m", "enrolled_undergrad_e", "enrolled_undergrad_m", "enrolled_graduate_e",
                 "enrolled_graduate_m"]


def raw_cells(columns):
    pairs = ", ".join(f"('{c}', {c})" for c in columns)
    return (f"(SELECT a.file_id, a.row_no, a.state || a.county AS geoid, v.col, v.val FROM raw.acs a "
            f"CROSS JOIN LATERAL (VALUES {pairs}) v(col, val)) c")


RULES = [
    # ------------------------------------------------------------ stage raw
    Rule("ACS-01", "acs", "raw", "all columns", "completeness", "column completeness", "standardize",
         "Empty cell (JSON null, empty or whitespace-only text) becomes NULL",
         "SELECT file_id, row_no, geoid || ' ' || col AS item, val AS value FROM "
         + raw_cells(["name", "state", "county", *NUMBER_COLUMNS]) + " WHERE val IS NULL OR val ~ '^\\s*$'",  # '^\s*$': empty or whitespace only
         8, "clean/acs.sql lib.empty_to_null, lib.to_int",
         "SELECT 1 FROM clean.acs WHERE name ~ '^\\s*$' OR state ~ '^\\s*$' OR county ~ '^\\s*$'"),  # '^\s*$': empty or whitespace only
    Rule("ACS-02", "acs", "raw", "estimates, margins", "completeness", "column completeness",
         "standardize",
         "Census special value instead of a number (6 codes, e.g. -555555555 = controlled estimate, no margin "
         "of error). Becomes NULL, the code is kept in clean.acs_flag (demographicsflag).",
         "SELECT file_id, row_no, geoid || ' ' || col AS item, val AS value FROM " + raw_cells(NUMBER_COLUMNS)
         + " WHERE lib.acs_special(val)", 43426, "clean/acs.sql lib.acs_unflag",
         "SELECT 1 FROM clean.acs WHERE least(population_e, population_m, median_hh_income_e, median_hh_income_m, "
         "poverty_universe_e, poverty_universe_m, below_poverty_e, below_poverty_m, enrolled_undergrad_e, "
         "enrolled_undergrad_m, enrolled_graduate_e, enrolled_graduate_m) < 0"),
    Rule("ACS-03", "acs", "raw", "estimates, margins", "accuracy", "syntactic accuracy", "flag",
         "Every other non-empty value is a non-negative integer (a code outside the list would become a number)",
         "SELECT file_id, row_no, geoid || ' ' || col AS item, val AS value FROM " + raw_cells(NUMBER_COLUMNS)
         + " WHERE val !~ '^\\s*$' AND NOT lib.acs_special(val) AND val !~ '^[0-9]+$'", 0),  # '^\s*$' blank, '^[0-9]+$' digits only
    # ---------------------------------------------------------- stage clean
    Rule("ACS-04", "acs", "clean", "whole row", "completeness", "population completeness", "flag",
         "No row is lost: raw and clean have the same number of rows",
         "SELECT " + NO_ROW + ", 'rows raw vs clean' AS item, r || ' vs ' || c AS value "
         "FROM (SELECT (SELECT count(*) FROM raw.acs) AS r, (SELECT count(*) FROM clean.acs) AS c) n WHERE r <> c", 0),
    Rule("ACS-05", "acs", "clean", "all columns", "completeness", "column completeness", "none",
         "NULL cells per column after cleaning (one finding per column): population_m 43,416, "
         "median_hh_income_e/_m 7 each, poverty and below_poverty _e/_m 1 each",
         "SELECT " + NO_ROW + ", col AS item, count(*)::TEXT AS value FROM clean.acs CROSS JOIN LATERAL (VALUES "
         + ", ".join(f"('{c}', {c} IS NULL)" for c in CLEAN_COLUMNS) + ") v(col, is_null) WHERE is_null GROUP BY col",
         7),
    Rule("ACS-06", "acs", "clean", "name", "accuracy", "syntactic accuracy", "standardize",
         "Lost letter in the county name ('?' or U+FFFD, e.g. 'Do?a Ana County'). Repaired with the spelling of "
         "the same geoid in the other years if exactly one fits (2009 and 2010: 'Doña Ana County').",
         "SELECT c.file_id, c.row_no, c.geoid || ' ' || c.release_year AS item, a.name || ' -> ' || c.name AS value "
         "FROM clean.acs c JOIN raw.acs a USING (file_id, row_no) WHERE c.name IS DISTINCT FROM lib.empty_to_null(a.name)",
         2, "clean/acs.sql step 4",
         "SELECT 1 FROM clean.acs WHERE name ~ ('[?' || U&'\\FFFD' || ']')"),  # name contains '?' or U+FFFD
    Rule("ACS-07", "acs", "clean", "release_year, geoid", "consistency", "key constraint", "flag",
         "One row per county and release (primary key of demographics)",
         "SELECT " + NO_ROW + ", geoid || ' ' || release_year AS item, count(*)::TEXT AS value "
         "FROM clean.acs GROUP BY geoid, release_year HAVING count(*) > 1", 0),
]
