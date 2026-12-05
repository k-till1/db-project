-- osm2pgsql creates the tables itself (extract/osm.py), here they are only removed.
DROP TABLE IF EXISTS raw.osm_node, raw.osm_way, raw.osm_relation,
    -- tables of the earlier ogr2ogr import
    raw.osm_points, raw.osm_lines, raw.osm_multilinestrings, raw.osm_multipolygons, raw.osm_other_relations;
