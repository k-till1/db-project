-- Clean HUD: raw.hud -> clean.hud, plus the ZIP dictionaries for Form D.
-- quarter: from the file name ZIP-COUNTY_MMYYYY (MM = last month) -> first day of the quarter.
-- geoid:   lib.to_geoid, 2 digit state codes -> SS000 (HUD-02).
-- is_duplicate: later copies of a row identical in every column (HUD-04).
--               Integrate keeps only the first copy, nothing is lost.

DROP TABLE IF EXISTS clean.hud CASCADE;
CREATE TABLE clean.hud AS
SELECT h.file_id, h.row_no,
       make_date(substring(l.file_name FROM '_[0-9]{2}([0-9]{4})\.xlsx$')::INT,  -- year from 'ZIP-COUNTY_032010.xlsx'
                 substring(l.file_name FROM '_([0-9]{2})[0-9]{4}\.xlsx$')::INT - 2, 1) AS quarter,  -- month from the file name
       h.zip,
       lib.to_geoid(h.geoid, 'hud.geoid') AS geoid,
       lib.to_text(h.city) AS city,
       lib.to_text(h.state) AS state,
       lib.to_num(h.res_ratio, 'hud.res_ratio') AS res_ratio,
       lib.to_num(h.bus_ratio, 'hud.bus_ratio') AS bus_ratio,
       lib.to_num(h.oth_ratio, 'hud.oth_ratio') AS oth_ratio,
       lib.to_num(h.tot_ratio, 'hud.tot_ratio') AS tot_ratio,
       row_number() OVER (PARTITION BY h.file_id, h.zip, h.geoid, h.city, h.state, h.res_ratio,
                                       h.bus_ratio, h.oth_ratio, h.tot_ratio
                          ORDER BY h.row_no) > 1 AS is_duplicate
FROM raw.hud h JOIN raw.load_log l USING (file_id);
CREATE INDEX ON clean.hud (zip);
ANALYZE clean.hud;

-- Dictionaries (look-up) for Form D: every ZIP with its state, and its cities.
CREATE VIEW clean.dict_zip AS
SELECT zip, max(state) AS state FROM clean.hud GROUP BY zip;

CREATE VIEW clean.dict_zip_city AS
SELECT DISTINCT zip, city FROM clean.hud WHERE city IS NOT NULL;
