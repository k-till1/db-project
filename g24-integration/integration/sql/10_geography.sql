-- Geography: state, panelunit, county.
-- County must contain every county code used by any source, otherwise the
-- foreign keys added at the end would fail (or data would have to be dropped).

-- All codes used anywhere, with the source that uses it.
CREATE TEMP TABLE all_codes ON COMMIT DROP AS
SELECT DISTINCT geoid FROM (
    SELECT geoid FROM staging.tiger_county
    UNION ALL SELECT county_code FROM staging.bfs
    UNION ALL SELECT st || cty FROM staging.bds_cty
    UNION ALL SELECT st || cty FROM staging.bds_cty_fac
    UNION ALL SELECT clean.to_geoid(geoid, 'hud.geoid') FROM staging.hud
    UNION ALL SELECT state || county FROM staging.acs
    UNION ALL SELECT clean.to_geoid(countycd, 'ipeds.countycd') FROM staging.ipeds_hd
              WHERE countycd <> '-2'                     -- -2 = not applicable
) c;

-- ------------------------------------------------------------------ state
-- Abbreviations from BFS (US states) and IPEDS (also the territories).
-- UNIQUE on state_abbr makes the load fail if two sources disagree.
INSERT INTO state (state_fips, state_abbr)
SELECT s.state_fips, a.state_abbr
FROM (SELECT DISTINCT left(geoid, 2) AS state_fips FROM all_codes WHERE geoid <> '99999') s
LEFT JOIN (SELECT DISTINCT state_fips, state AS state_abbr FROM staging.bfs
           UNION
           SELECT DISTINCT lpad(fips, 2, '0'), stabbr FROM staging.ipeds_hd) a
       USING (state_fips);

-- -------------------------------------------------------------- panelunit
-- Codes that changed between 2005 and 2026 are grouped into one unit, so a
-- county can be followed over the years. Source: Census "substantial changes
-- to counties". All other codes are their own unit.
CREATE TEMP TABLE unit_map (geoid CHAR(5) PRIMARY KEY, unit_id VARCHAR(5), unit_name TEXT)
ON COMMIT DROP;
INSERT INTO unit_map VALUES
    ('51515', '51019', NULL),   -- Bedford city merged into Bedford County, VA (2013)
    ('46113', '46102', NULL),   -- Shannon County renamed Oglala Lakota County, SD (2015)
    ('02270', '02158', NULL),   -- Wade Hampton renamed Kusilvak Census Area, AK (2015)
    ('02261', '02261', 'Valdez-Cordova Census Area (until 2019)'),
    ('02063', '02261', NULL),   -- Chugach Census Area, split from Valdez-Cordova (2019)
    ('02066', '02261', NULL),   -- Copper River Census Area, split from Valdez-Cordova (2019)
    ('99999', '99999', 'Unknown county (HUD placeholder)'),
    -- Codes retired before 2010 that only HUD still uses in 2010-2011. No
    -- file of ours names them, so the official names are written here.
    ('02201', '02201', 'Prince of Wales-Outer Ketchikan Census Area (retired)'),
    ('02232', '02232', 'Skagway-Hoonah-Angoon Census Area (retired)'),
    ('02280', '02280', 'Wrangell-Petersburg Census Area (retired)'),
    ('51560', '51560', 'Clifton Forge city (retired)');
-- Connecticut: 8 counties until 2021, 9 planning regions after. They do not
-- nest, so the whole state is one unit. 09999 (BDS statewide) stays separate.
INSERT INTO unit_map
SELECT geoid, '09000', 'Connecticut' FROM all_codes
WHERE geoid LIKE '09%' AND geoid <> '09999';

INSERT INTO panelunit (unit_id, unit_name)
SELECT unit_id, max(unit_name) FROM (
    SELECT coalesce(m.unit_id, c.geoid) AS unit_id,
           coalesce(m.unit_name, t.namelsad, b.county, a.name,
                    CASE WHEN c.geoid ~ '000$' THEN 'State level, no county'
                         WHEN c.geoid ~ '999$' THEN 'Statewide, not allocated to a county' END)
               AS unit_name
    FROM all_codes c
    LEFT JOIN unit_map m USING (geoid)
    -- the name is taken from the code the unit is named after
    LEFT JOIN staging.tiger_county t ON t.geoid = coalesce(m.unit_id, c.geoid)
    LEFT JOIN staging.bfs b ON b.county_code = coalesce(m.unit_id, c.geoid)
    LEFT JOIN (SELECT DISTINCT ON (state || county) state || county AS geoid, name
               FROM staging.acs ORDER BY state || county, file_id DESC) a
           ON a.geoid = coalesce(m.unit_id, c.geoid)
) u
GROUP BY unit_id;

-- ----------------------------------------------------------------- county
INSERT INTO county (geoid, state_fips, unit_id, name, bfs_name, land_area, water_area,
                    shape, short_name, countyns, geoidfq, lsad, classfp, mtfcc, metdivfp,
                    cbsafp, csafp, funcstat, intptlat, intptlon)
SELECT c.geoid,
       CASE WHEN c.geoid <> '99999' THEN left(c.geoid, 2) END,
       coalesce(m.unit_id, c.geoid),
       t.namelsad, clean.to_text(b.county),
       t.aland, t.awater, t.shape, t.name, t.countyns, t.geoidfq, t.lsad, t.classfp,
       t.mtfcc, clean.to_text(t.metdivfp), clean.to_text(t.cbsafp), clean.to_text(t.csafp),
       t.funcstat,
       clean.to_num(t.intptlat, 'tiger.intptlat'), clean.to_num(t.intptlon, 'tiger.intptlon')
FROM all_codes c
LEFT JOIN unit_map m USING (geoid)
LEFT JOIN staging.tiger_county t USING (geoid)
LEFT JOIN staging.bfs b ON b.county_code = c.geoid;
