-- OSM -> mapfeature, point, line, area, multilinestrings, other_relations.
-- Copies of clean.osm_feature (sql/clean/osm.sql): name and the MS1
-- attribute columns of the layer are read from the tags, all other tags stay
-- in other_tags. Only run when the optional OSM clean step has built
-- clean.osm_feature (run_all.py checks this), else the six tables stay empty.

INSERT INTO mapfeature (osm_type, osm_id, geoid, name, other_tags, latitude, longitude)
SELECT osm_type, osm_id, geoid, tags ->> 'name',
       tags - 'name' - CASE layer
           WHEN 'points' THEN ARRAY['barrier', 'highway', 'ref', 'address', 'is_in', 'place', 'man_made']
           WHEN 'lines' THEN ARRAY['highway', 'waterway', 'aerialway', 'barrier', 'man_made']
           WHEN 'multipolygons' THEN ARRAY['type', 'aeroway', 'amenity', 'admin_level', 'barrier', 'boundary',
               'building', 'craft', 'geological', 'historic', 'land_area', 'landuse', 'leisure', 'man_made',
               'military', 'natural', 'office', 'place', 'shop', 'sport', 'tourism']
           ELSE ARRAY['type'] END,
       latitude, longitude
FROM clean.osm_feature;

INSERT INTO point
SELECT osm_type, osm_id, tags ->> 'barrier', tags ->> 'highway', tags ->> 'ref', tags ->> 'address',
       tags ->> 'is_in', tags ->> 'place', tags ->> 'man_made'
FROM clean.osm_feature WHERE layer = 'points';

INSERT INTO line
SELECT osm_type, osm_id, tags ->> 'highway', tags ->> 'waterway', tags ->> 'aerialway', tags ->> 'barrier',
       tags ->> 'man_made', z_order
FROM clean.osm_feature WHERE layer = 'lines';

-- MS1 Area: osm_way_id is set for areas made from a closed way.
INSERT INTO area
SELECT osm_type, osm_id, CASE WHEN osm_type = 'way' THEN osm_id END,
       tags ->> 'type', tags ->> 'aeroway', tags ->> 'amenity', tags ->> 'admin_level', tags ->> 'barrier',
       tags ->> 'boundary', tags ->> 'building', tags ->> 'craft', tags ->> 'geological', tags ->> 'historic',
       tags ->> 'land_area', tags ->> 'landuse', tags ->> 'leisure', tags ->> 'man_made', tags ->> 'military',
       tags ->> 'natural', tags ->> 'office', tags ->> 'place', tags ->> 'shop', tags ->> 'sport', tags ->> 'tourism'
FROM clean.osm_feature WHERE layer = 'multipolygons';

INSERT INTO multilinestrings
SELECT osm_type, osm_id, tags ->> 'type' FROM clean.osm_feature WHERE layer = 'multilinestrings';

INSERT INTO other_relations
SELECT osm_type, osm_id, tags ->> 'type' FROM clean.osm_feature WHERE layer = 'other_relations';
