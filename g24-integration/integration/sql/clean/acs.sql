-- Clean ACS 5-year: raw.acs -> clean.acs, clean.acs_flag.
--   1. empty or whitespace-only cell -> NULL            (rule ACS-01)
--   2. Census special value (6 codes) -> NULL           (rule ACS-02)
--   3. numbers cast to integer (strict: anything else stops the load)
--   4. lost letter in the county name ('Do?a Ana') repaired with the spelling
--      of the same county in the other years, only if exactly one fits (ACS-06)
-- No row is dropped (ACS-04). release_year comes from the file name,
-- geoid = state || county.

DROP TABLE IF EXISTS clean.acs, clean.acs_flag;

CREATE TABLE clean.acs AS
SELECT a.file_id, a.row_no,
       substring(l.file_name FROM 'acs5_([0-9]{4})\.json')::SMALLINT AS release_year,  -- year from 'acs5_2019.json'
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

-- each lost
-- letter must match exactly one non-ASCII letter, and exactly one dictionary
-- name can fit, otherwise the name stays as delivered. raw.acs keeps the original.
UPDATE clean.acs c SET name = r.good
FROM (SELECT b.file_id, b.row_no, min(g.name) AS good
      FROM clean.acs b
      JOIN (SELECT DISTINCT geoid, name FROM clean.acs
            WHERE name !~ ('[?' || U&'\FFFD' || ']')) g  -- names without '?' or U+FFFD
        ON g.geoid = b.geoid
       AND g.name ~ ('^' || replace(replace(regexp_replace(b.name, '([^[:alnum:]_\s?' || U&'\FFFD' || '])', '\\\1', 'g'),  -- escape regex characters, keep '?' and U+FFFD
                                            '?', '[^\x01-\x7f]'), U&'\FFFD', '[^\x01-\x7f]') || '$')  -- each '?'/U+FFFD = one non-ASCII letter
      WHERE b.name ~ ('[?' || U&'\FFFD' || ']')  -- name contains '?' or U+FFFD
      GROUP BY b.file_id, b.row_no
      HAVING count(DISTINCT g.name) = 1) r
WHERE c.file_id = r.file_id AND c.row_no = r.row_no;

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
