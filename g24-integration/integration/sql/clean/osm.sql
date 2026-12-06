-- Clean OSM: raw.osm_node, raw.osm_way, raw.osm_relation (osm2pgsql) ->
-- clean.osm_dict_name, clean.osm_fix, view clean.osm_value, clean.osm_county, clean.osm_feature.
--
-- 1. Repairs, as in the teammate's clean_osm.py, for every tag value and
--    every relation member role (keys, ids, geometry unchanged):
--      a. control characters removed                          (rule OSM-01)
--      b. broken letters, Windows-1252 then CP437              (rule OSM-02)
--      c. lost letters (U+FFFD) from the name dictionary       (rules OSM-03, OSM-04)
--    clean.osm_fix holds the repaired tags/members of the objects that
--    changed (a small part); all others are used as they are.
-- 2. MS1 layer of every object, decided like GDAL's OSM driver:
--      node                                    -> points
--      closed way that is an area (below)      -> multipolygons (Area)
--      other way                               -> lines
--      relation type multipolygon, boundary    -> multipolygons (Area)
--      relation type route, multilinestring    -> multilinestrings
--      other relation                          -> other_relations
-- 3. Position (MS1): a node's own position, else the centroid of the
--    geometry. County (situated_in): the TIGER county containing it.
-- No object is dropped (OSM-05); objects without geometry are kept (OSM-10).

SET max_parallel_workers_per_gather = 8;

DROP VIEW IF EXISTS clean.osm_value;
DROP TABLE IF EXISTS clean.osm_dict_name, clean.osm_fix, clean.osm_county, clean.osm_feature,
    -- tables of the earlier ogr2ogr design
    clean.osm_points, clean.osm_lines, clean.osm_multilinestrings, clean.osm_multipolygons,
    clean.osm_other_relations;

-- ------------------------------------------------------------ 1. repairs
-- Dictionary (his collect_known_names): raw values of the tags name and
-- addr:street of all objects, only those with a non-ASCII letter and
-- without U+FFFD.
CREATE TABLE clean.osm_dict_name AS
SELECT DISTINCT name, length(name) AS len FROM (
    SELECT tags ->> 'name' FROM raw.osm_node UNION ALL SELECT tags ->> 'addr:street' FROM raw.osm_node
    UNION ALL SELECT tags ->> 'name' FROM raw.osm_way UNION ALL SELECT tags ->> 'addr:street' FROM raw.osm_way
    UNION ALL SELECT tags ->> 'name' FROM raw.osm_relation UNION ALL SELECT tags ->> 'addr:street' FROM raw.osm_relation
) n(name)
WHERE name !~ '^[\x01-\x7f]*$' AND strpos(name, U&'\FFFD') = 0;  -- not plain ASCII
CREATE INDEX ON clean.osm_dict_name (len);
ANALYZE clean.osm_dict_name;

-- Only text with a non-ASCII letter or a control character can change. In
-- the JSON text control characters appear as \u0001 ... \u001f (DEL as is).
CREATE TABLE clean.osm_fix AS
WITH candidate AS (
    SELECT 'node' AS osm_type, osm_id, tags, NULL::JSONB AS members FROM raw.osm_node
    WHERE tags::TEXT ~ '[^\x01-\x7e]|\\u00(0[1-8bcef]|1[0-9a-f])'  -- non-ASCII or escaped control character
    UNION ALL
    SELECT 'way', osm_id, tags, NULL FROM raw.osm_way
    WHERE tags::TEXT ~ '[^\x01-\x7e]|\\u00(0[1-8bcef]|1[0-9a-f])'  -- non-ASCII or escaped control character
    UNION ALL
    SELECT 'relation', osm_id, tags, members FROM raw.osm_relation
    WHERE tags::TEXT ~ '[^\x01-\x7e]|\\u00(0[1-8bcef]|1[0-9a-f])'  -- non-ASCII or escaped control character
       OR members::TEXT ~ '[^\x01-\x7e]|\\u00(0[1-8bcef]|1[0-9a-f])'  -- same for member roles
)
SELECT osm_type, osm_id, tags AS raw_tags, members AS raw_members,
       lib.osm_clean_tags(tags) AS tags, lib.osm_clean_members(members) AS members
FROM candidate;
DELETE FROM clean.osm_fix WHERE tags = raw_tags AND members IS NOT DISTINCT FROM raw_members;
ALTER TABLE clean.osm_fix ADD PRIMARY KEY (osm_type, osm_id);

-- One row per changed value: raw and clean value side by side (rules).
CREATE VIEW clean.osm_value AS
SELECT (SELECT max(file_id) FROM raw.load_log WHERE source = 'osm') AS file_id, NULL::INT AS row_no,
       f.osm_type, f.osm_id, 'tag ' || r.key AS attribute, r.value AS raw_value, f.tags ->> r.key AS clean_value
FROM clean.osm_fix f CROSS JOIN LATERAL jsonb_each_text(f.raw_tags) r
WHERE r.value IS DISTINCT FROM f.tags ->> r.key
UNION ALL
SELECT (SELECT max(file_id) FROM raw.load_log WHERE source = 'osm'), NULL::INT,
       f.osm_type, f.osm_id, 'member ' || m.n || ' role', m.member ->> 'role', f.members -> (m.n::INT - 1) ->> 'role'
FROM clean.osm_fix f CROSS JOIN LATERAL jsonb_array_elements(f.raw_members) WITH ORDINALITY m(member, n)
WHERE m.member ->> 'role' IS DISTINCT FROM f.members -> (m.n::INT - 1) ->> 'role';

-- --------------------------------------------- 2. and 3. layer, position, county
-- Counties cut into small pieces (at most 256 vertices) for fast
-- point-in-polygon tests, in the coordinate system of the OSM file.
CREATE TABLE clean.osm_county AS
SELECT geoid, ST_Subdivide(ST_Transform(shape, 4326), 256) AS shape FROM clean.tiger_county;
CREATE INDEX ON clean.osm_county USING gist (shape);
ANALYZE clean.osm_county;

CREATE TABLE clean.osm_feature AS
WITH obj AS (
    SELECT 'node' AS osm_type, n.osm_id, coalesce(f.tags, n.tags) AS tags, n.geom AS pos,
           'points' AS layer
    FROM raw.osm_node n LEFT JOIN clean.osm_fix f ON f.osm_type = 'node' AND f.osm_id = n.osm_id
    UNION ALL
    SELECT 'way', w.osm_id, coalesce(f.tags, w.tags),
           CASE WHEN a.is_area THEN ST_Centroid(ST_MakePolygon(w.geom)) ELSE ST_Centroid(w.geom) END,
           CASE WHEN a.is_area THEN 'multipolygons' ELSE 'lines' END
    FROM raw.osm_way w LEFT JOIN clean.osm_fix f ON f.osm_type = 'way' AND f.osm_id = w.osm_id
    -- GDAL (osmconf.ini closed_ways_are_polygons): a closed way is an area if
    -- area=yes, or (area is not 'no' and) it has one of these keys, or it is a platform.
    CROSS JOIN LATERAL (SELECT ST_IsClosed(w.geom) AND ST_NPoints(w.geom) >= 4
        AND (w.tags ->> 'area' = 'yes'
             OR (w.tags ->> 'area' IS DISTINCT FROM 'no'
                 AND (w.tags ?| ARRAY['aeroway', 'amenity', 'boundary', 'building', 'craft', 'geological',
                                      'historic', 'landuse', 'leisure', 'military', 'natural', 'office',
                                      'place', 'shop', 'sport', 'tourism']
                      OR w.tags ->> 'highway' = 'platform' OR w.tags ->> 'public_transport' = 'platform')))
        AS is_area) a
    UNION ALL
    SELECT 'relation', r.osm_id, coalesce(f.tags, r.tags), ST_Centroid(r.geom),
           CASE WHEN r.tags ->> 'type' IN ('multipolygon', 'boundary') THEN 'multipolygons'
                WHEN r.tags ->> 'type' IN ('route', 'multilinestring') THEN 'multilinestrings'
                ELSE 'other_relations' END
    FROM raw.osm_relation r LEFT JOIN clean.osm_fix f ON f.osm_type = 'relation' AND f.osm_id = r.osm_id
)
SELECT o.osm_type, o.osm_id, o.layer, o.tags,
       round(ST_Y(o.pos)::NUMERIC, 7) AS latitude, round(ST_X(o.pos)::NUMERIC, 7) AS longitude,
       c.geoid, coalesce(c.n_counties, 0) AS n_counties,
       -- GDAL's z_order of lines (osmconf.ini z_order_sql), for line drawing order
       CASE WHEN o.layer = 'lines' THEN
           CASE o.tags ->> 'highway' WHEN 'minor' THEN 3 WHEN 'road' THEN 3 WHEN 'unclassified' THEN 3
                WHEN 'residential' THEN 3 WHEN 'tertiary_link' THEN 4 WHEN 'tertiary' THEN 4
                WHEN 'secondary_link' THEN 6 WHEN 'secondary' THEN 6 WHEN 'primary_link' THEN 7
                WHEN 'primary' THEN 7 WHEN 'trunk_link' THEN 8 WHEN 'trunk' THEN 8
                WHEN 'motorway_link' THEN 9 WHEN 'motorway' THEN 9 ELSE 0 END
         + CASE WHEN o.tags ->> 'bridge' IN ('yes', 'true', '1') THEN 10 ELSE 0 END
         + CASE WHEN o.tags ->> 'tunnel' IN ('yes', 'true', '1') THEN -10 ELSE 0 END
         + CASE WHEN o.tags ? 'railway' THEN 5 ELSE 0 END
         + CASE WHEN o.tags ->> 'layer' ~ '^-?[0-9]{1,3}$' THEN 10 * (o.tags ->> 'layer')::INT ELSE 0 END  -- integer -999..999
       END AS z_order
FROM obj o
-- On a county border two counties contain the position: the lower geoid is
-- taken, the number is kept for rule OSM-09.
LEFT JOIN LATERAL (SELECT min(k.geoid) AS geoid, count(DISTINCT k.geoid) AS n_counties
                   FROM clean.osm_county k WHERE ST_Intersects(k.shape, o.pos)) c
       ON o.pos IS NOT NULL AND NOT ST_IsEmpty(o.pos);
ALTER TABLE clean.osm_feature ADD PRIMARY KEY (osm_type, osm_id);

RESET max_parallel_workers_per_gather;
