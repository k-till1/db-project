-- ACS 5-year estimates -> demographics, demographicsflag. Copies of
-- clean.acs and clean.acs_flag (sql/clean/acs.sql). Income is in dollars of
-- the release year, so each row points to the CPI value of that year
-- (series_id, release_year) for inflation adjustment in views.

INSERT INTO demographics
SELECT geoid, release_year, (SELECT series_id FROM cpiseries), name,
       population_e, population_m, median_hh_income_e, median_hh_income_m,
       poverty_universe_e, poverty_universe_m, below_poverty_e, below_poverty_m,
       enrolled_undergrad_e, enrolled_undergrad_m, enrolled_graduate_e, enrolled_graduate_m
FROM clean.acs;

INSERT INTO demographicsflag
SELECT geoid, release_year, measure, code FROM clean.acs_flag;
