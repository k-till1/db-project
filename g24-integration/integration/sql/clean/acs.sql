-- Clean ACS 5-year: raw.acs -> clean.acs, clean.acs_flag.
-- Same steps as the teammate's clean_acs.py, applied to our 12 estimate (_e)
-- and margin (_m) columns (his script names table B01001, ours are B01003,
-- B19013, B17001, B14001):
--   1. empty or whitespace-only cell -> NULL            (rule ACS-01)
--   2. Census special value (6 codes) -> NULL           (rule ACS-02)
--   3. numbers cast to integer (strict: anything else stops the load)
-- No row is dropped (ACS-04). release_year comes from the file name,
-- geoid = state || county.

DROP TABLE IF EXISTS clean.acs, clean.acs_flag;

CREATE TABLE clean.acs AS
SELECT a.file_id, a.row_no,
       substring(l.file_name FROM 'acs5_([0-9]{4})\.json')::SMALLINT AS release_year,
       lib.empty_to_null(a.state) || lib.empty_to_null(a.county) AS geoid,
       lib.empty_to_null(a.name) AS name,
       lib.empty_to_null(a.state) AS state, lib.empty_to_null(a.county) AS county,
       lib.to_int(lib.acs_unflag(b01003_001e), 'acs.b01003_001e') AS population_e,
       lib.to_int(lib.acs_unflag(b01003_001m), 'acs.b01003_001m') AS population_m,
       lib.to_int(lib.acs_unflag(b19013_001e), 'acs.b19013_001e') AS median_hh_income_e,
       lib.to_int(lib.acs_unflag(b19013_001m), 'acs.b19013_001m') AS median_hh_income_m,
       lib.to_int(lib.acs_unflag(b17001_001e), 'acs.b17001_001e') AS poverty_universe_e,
       lib.to_int(lib.acs_unflag(b17001_001m), 'acs.b17001_001m') AS poverty_universe_m,
       lib.to_int(lib.acs_unflag(b17001_002e), 'acs.b17001_002e') AS below_poverty_e,
       lib.to_int(lib.acs_unflag(b17001_002m), 'acs.b17001_002m') AS below_poverty_m,
       lib.to_int(lib.acs_unflag(b14001_008e), 'acs.b14001_008e') AS enrolled_undergrad_e,
       lib.to_int(lib.acs_unflag(b14001_008m), 'acs.b14001_008m') AS enrolled_undergrad_m,
       lib.to_int(lib.acs_unflag(b14001_009e), 'acs.b14001_009e') AS enrolled_graduate_e,
       lib.to_int(lib.acs_unflag(b14001_009m), 'acs.b14001_009m') AS enrolled_graduate_m
FROM raw.acs a JOIN raw.load_log l USING (file_id);

-- The special code of every value that became NULL in step 2 (nothing lost).
CREATE TABLE clean.acs_flag AS
SELECT a.file_id, a.row_no, c.geoid, c.release_year, m.measure, m.value::BIGINT AS code
FROM raw.acs a JOIN clean.acs c USING (file_id, row_no)
CROSS JOIN LATERAL (VALUES
    ('population_e', b01003_001e), ('population_m', b01003_001m),
    ('median_hh_income_e', b19013_001e), ('median_hh_income_m', b19013_001m),
    ('poverty_universe_e', b17001_001e), ('poverty_universe_m', b17001_001m),
    ('below_poverty_e', b17001_002e), ('below_poverty_m', b17001_002m),
    ('enrolled_undergrad_e', b14001_008e), ('enrolled_undergrad_m', b14001_008m),
    ('enrolled_graduate_e', b14001_009e), ('enrolled_graduate_m', b14001_009m)) AS m(measure, value)
WHERE lib.acs_special(m.value);
