-- HUD ZIP-COUNTY crosswalk -> zipcode, zipcountyshare.

-- Quarter from the file name: ZIP-COUNTY_MMYYYY.xlsx, MM = last month of the
-- quarter (03, 06, 09, 12) -> first day of the quarter.
CREATE TEMP TABLE hud ON COMMIT DROP AS
SELECT make_date(substring(l.file_name FROM '_[0-9]{2}([0-9]{4})\.xlsx$')::INT,
                 substring(l.file_name FROM '_([0-9]{2})[0-9]{4}\.xlsx$')::INT - 2, 1) AS quarter,
       h.zip,
       clean.to_geoid(h.geoid, 'hud.geoid') AS geoid,
       clean.to_text(h.city) AS city,
       clean.to_text(h.state) AS state,
       clean.to_num(h.res_ratio, 'hud.res_ratio') AS res_ratio,
       clean.to_num(h.bus_ratio, 'hud.bus_ratio') AS bus_ratio,
       clean.to_num(h.oth_ratio, 'hud.oth_ratio') AS oth_ratio,
       clean.to_num(h.tot_ratio, 'hud.tot_ratio') AS tot_ratio
FROM staging.hud h JOIN staging.load_log l USING (file_id);

-- The state of a ZIP never changes in the files (checked here, because only
-- one state per ZIP can be stored).
SELECT clean.assert_zero((SELECT count(*) FROM (SELECT zip FROM hud GROUP BY zip
                                                HAVING count(DISTINCT state) > 1) x),
                         'ZIP code with more than one state');

INSERT INTO zipcode (zip, state)
SELECT zip, max(state) FROM hud GROUP BY zip;

-- DISTINCT removes exact duplicate rows (49,140 in 2014 Q2, identical in every
-- column, so no information is lost). Two rows with the same key but other
-- values would still violate the primary key and stop the load.
INSERT INTO zipcountyshare (zip, geoid, quarter, city, res_ratio, bus_ratio, oth_ratio, tot_ratio)
SELECT DISTINCT zip, geoid, quarter, city, res_ratio, bus_ratio, oth_ratio, tot_ratio
FROM hud;
