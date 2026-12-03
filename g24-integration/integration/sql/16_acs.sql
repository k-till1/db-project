-- ACS 5-year estimates -> demographics, demographicsflag.
-- release_year from the file name acs5_YYYY.json. Income is in dollars of
-- the release year, so each row points to the CPI value of that year
-- (series_id, release_year) for inflation adjustment in views.

CREATE TEMP TABLE acs ON COMMIT DROP AS
SELECT a.state || a.county AS geoid,
       substring(l.file_name FROM 'acs5_([0-9]{4})\.json')::SMALLINT AS release_year,
       a.*
FROM staging.acs a JOIN staging.load_log l USING (file_id);

INSERT INTO demographics
SELECT geoid, release_year, (SELECT series_id FROM cpiseries), name,
       clean.to_int(clean.acs_unflag(b01003_001e), 'acs.b01003_001e'),
       clean.to_int(clean.acs_unflag(b01003_001m), 'acs.b01003_001m'),
       clean.to_int(clean.acs_unflag(b19013_001e), 'acs.b19013_001e'),
       clean.to_int(clean.acs_unflag(b19013_001m), 'acs.b19013_001m'),
       clean.to_int(clean.acs_unflag(b17001_001e), 'acs.b17001_001e'),
       clean.to_int(clean.acs_unflag(b17001_001m), 'acs.b17001_001m'),
       clean.to_int(clean.acs_unflag(b17001_002e), 'acs.b17001_002e'),
       clean.to_int(clean.acs_unflag(b17001_002m), 'acs.b17001_002m'),
       clean.to_int(clean.acs_unflag(b14001_008e), 'acs.b14001_008e'),
       clean.to_int(clean.acs_unflag(b14001_008m), 'acs.b14001_008m'),
       clean.to_int(clean.acs_unflag(b14001_009e), 'acs.b14001_009e'),
       clean.to_int(clean.acs_unflag(b14001_009m), 'acs.b14001_009m')
FROM acs;

INSERT INTO demographicsflag
SELECT a.geoid, a.release_year, m.measure, m.value::BIGINT
FROM acs a
CROSS JOIN LATERAL (VALUES
    ('population_e', b01003_001e), ('population_m', b01003_001m),
    ('median_hh_income_e', b19013_001e), ('median_hh_income_m', b19013_001m),
    ('poverty_universe_e', b17001_001e), ('poverty_universe_m', b17001_001m),
    ('below_poverty_e', b17001_002e), ('below_poverty_m', b17001_002m),
    ('enrolled_undergrad_e', b14001_008e), ('enrolled_undergrad_m', b14001_008m),
    ('enrolled_graduate_e', b14001_009e), ('enrolled_graduate_m', b14001_009m)) AS m(measure, value)
WHERE m.value ~ '^-[0-9]{9}$';
