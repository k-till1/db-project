-- osm2pgsql flex style (extract/osm.py): every OSM object with at least one
-- tag, with ALL its tags, nothing filtered. Untagged nodes and ways are only
-- building blocks of other geometries (way vertices, multipolygon rings);
-- their positions are inside those geometries.
--   raw.osm_node      tagged nodes, point
--   raw.osm_way       tagged ways, linestring (closed ways stay linestrings;
--                     which ones are areas is decided in sql/clean/osm.sql)
--   raw.osm_relation  tagged relations, members with type, ref and role,
--                     geometry by relation type (NULL if it cannot be built,
--                     e.g. a member outside the extract; the row is kept)
-- Coordinates in WGS 84 (EPSG:4326) as in the file.

local nodes = osm2pgsql.define_table({
    name = 'osm_node', schema = 'raw',
    ids = { type = 'node', id_column = 'osm_id' },
    columns = {
        { column = 'tags', type = 'jsonb', not_null = true },
        { column = 'geom', type = 'point', projection = 4326 },
    }
})

local ways = osm2pgsql.define_table({
    name = 'osm_way', schema = 'raw',
    ids = { type = 'way', id_column = 'osm_id' },
    columns = {
        { column = 'tags', type = 'jsonb', not_null = true },
        { column = 'geom', type = 'linestring', projection = 4326 },
    }
})

local relations = osm2pgsql.define_table({
    name = 'osm_relation', schema = 'raw',
    ids = { type = 'relation', id_column = 'osm_id' },
    columns = {
        { column = 'tags', type = 'jsonb', not_null = true },
        { column = 'members', type = 'jsonb', not_null = true },
        { column = 'geom', type = 'geometry', projection = 4326 },
    }
})

function osm2pgsql.process_node(object)
    if next(object.tags) == nil then return end
    nodes:insert({ tags = object.tags, geom = object:as_point() })
end

function osm2pgsql.process_way(object)
    if next(object.tags) == nil then return end
    ways:insert({ tags = object.tags, geom = object:as_linestring() })
end

-- Geometry as GDAL builds it for the MS1 layers: multipolygon and boundary
-- relations are areas, route and multilinestring relations multilinestrings,
-- all others a collection of their members.
function osm2pgsql.process_relation(object)
    if next(object.tags) == nil then return end
    local t = object.tags.type
    local geom
    if t == 'multipolygon' or t == 'boundary' then
        geom = object:as_multipolygon()
    elseif t == 'route' or t == 'multilinestring' then
        geom = object:as_multilinestring()
    else
        geom = object:as_geometrycollection()
    end
    relations:insert({ tags = object.tags, members = object.members, geom = geom })
end
