-- Clean TIGER/Line 2026 counties: raw.tiger_county -> clean.tiger_county.
-- Same steps as the teammate's clean_tiger.py, for every text column:
--   1. empty or whitespace-only cell -> NULL       (rule TIG-01)
--   2. broken letters repaired (CP437, CP1252)     (rule TIG-02)
-- No row is dropped (TIG-03). Shape and areas stay as delivered.
-- raw.tiger_county has no file_id (ogr2ogr creates it), the attributes come
-- from the .dbf file, so its file_id is used.

DROP VIEW IF EXISTS clean.dict_county;
DROP TABLE IF EXISTS clean.tiger_county CASCADE;
CREATE TABLE clean.tiger_county AS
SELECT (SELECT file_id FROM raw.load_log WHERE source = 'tiger' AND file_name LIKE '%.dbf') AS file_id,
       row_no, shape,
       lib.fix_encoding(lib.empty_to_null(statefp))  AS statefp,
       lib.fix_encoding(lib.empty_to_null(countyfp)) AS countyfp,
       lib.fix_encoding(lib.empty_to_null(countyns)) AS countyns,
       lib.fix_encoding(lib.empty_to_null(geoid))    AS geoid,
       lib.fix_encoding(lib.empty_to_null(geoidfq))  AS geoidfq,
       lib.fix_encoding(lib.empty_to_null(name))     AS name,
       lib.fix_encoding(lib.empty_to_null(namelsad)) AS namelsad,
       lib.fix_encoding(lib.empty_to_null(lsad))     AS lsad,
       lib.fix_encoding(lib.empty_to_null(classfp))  AS classfp,
       lib.fix_encoding(lib.empty_to_null(mtfcc))    AS mtfcc,
       lib.fix_encoding(lib.empty_to_null(csafp))    AS csafp,
       lib.fix_encoding(lib.empty_to_null(cbsafp))   AS cbsafp,
       lib.fix_encoding(lib.empty_to_null(metdivfp)) AS metdivfp,
       lib.fix_encoding(lib.empty_to_null(funcstat)) AS funcstat,
       aland, awater,
       lib.fix_encoding(lib.empty_to_null(intptlat)) AS intptlat,
       lib.fix_encoding(lib.empty_to_null(intptlon)) AS intptlon
FROM raw.tiger_county;
CREATE INDEX ON clean.tiger_county (geoid);
CREATE INDEX ON clean.tiger_county USING gist (shape);   -- point in county (IPEDS, OSM)

-- County dictionary for the other sources (BFS, BDS, HUD). TIGER runs first.
CREATE VIEW clean.dict_county AS
SELECT geoid, name, namelsad FROM clean.tiger_county;
