"""Clean rules for OSM (clean tables: sql/clean/osm.sql).

Same cleaning as the teammate's clean_osm.py: control characters removed,
broken letters repaired (Windows-1252, then CP437), lost letters (U+FFFD)
repaired from the name dictionary if exactly one name fits; for every tag
value and every relation member role. No object dropped, every change
reported (before -> after).

Expected counts: only invariants that hold for every OSM release (0 lost
objects, unique keys). All other counts depend on the file and are measured
(expected None, status 'new' in clean.rule_run), so the rules work for any
release.
"""
from clean.rules.base import NO_ROW, Rule

CONTROL = "'[\\x01-\\x08\\x0b\\x0c\\x0e-\\x1f\\x7f]'"
STEP_1_2 = "lib.fix_encoding(lib.remove_control_chars(raw_value), '{cp1252,cp437}')"
ITEM = "osm_type || ' ' || osm_id || ' ' || attribute"
CHANGE = f"SELECT file_id, row_no, {ITEM} AS item, raw_value || ' -> ' || clean_value AS value FROM clean.osm_value"
FEATURE = "SELECT NULL::INT AS file_id, NULL::INT AS row_no, osm_type || ' ' || osm_id AS item"

RULES = [
    Rule("OSM-01", "osm", "clean", "tag values, member roles", "3-88, 3-96", "accuracy", "syntactic accuracy",
         "standardize", "Control characters are removed (tab, line feed, carriage return stay)",
         f"{CHANGE} WHERE raw_value ~ {CONTROL}", None, "clean/osm.sql lib.remove_control_chars",
         "SELECT 1 FROM clean.osm_fix WHERE (tags::TEXT || coalesce(members::TEXT, '')) "
         "~ '\\\\u00(0[1-8bcef]|1[0-9a-f])|\\x7f'"),
    Rule("OSM-02", "osm", "clean", "tag values, member roles", "3-88, 3-96", "accuracy", "syntactic accuracy",
         "standardize", "Broken letters: UTF-8 read as Windows-1252 ('DoÃ±a') or CP437 ('Do├▒a'), repaired to 'Doña'",
         f"{CHANGE} WHERE {STEP_1_2} <> lib.remove_control_chars(raw_value)", None, "clean/osm.sql lib.fix_encoding"),
    Rule("OSM-03", "osm", "clean", "tag values, member roles", "3-72", "accuracy", "syntactic accuracy",
         "standardize", "Lost letter (U+FFFD, 'Calle Ruise�or'): replaced by the only dictionary name that fits "
         "('Calle Ruiseñor'). Dictionary: name and addr:street values of the file.",
         f"{CHANGE} WHERE clean_value <> {STEP_1_2}", None, "clean/osm.sql lib.osm_lost_letter"),
    Rule("OSM-04", "osm", "clean", "tag values", "3-72", "accuracy", "syntactic accuracy", "flag",
         "Lost letter not repaired: no or several dictionary names fit. Kept as it is (no guessing).",
         "SELECT NULL::INT AS file_id, NULL::INT AS row_no, f.osm_type || ' ' || f.osm_id || ' ' || t.key AS item, "
         "t.value AS value FROM clean.osm_feature f "
         "CROSS JOIN LATERAL jsonb_each_text(f.tags) t "
         "WHERE strpos(f.tags::TEXT, U&'\\FFFD') > 0 AND strpos(t.value, U&'\\FFFD') > 0", None),
    Rule("OSM-05", "osm", "clean", "whole object", "3-89", "completeness", "population completeness", "flag",
         "No object is lost: every tagged node, way and relation of raw is one feature",
         f"""SELECT {NO_ROW}, t AS item, r || ' vs ' || c AS value FROM (
                SELECT 'node' AS t, (SELECT count(*) FROM raw.osm_node) AS r,
                       (SELECT count(*) FROM clean.osm_feature WHERE osm_type = 'node') AS c
                UNION ALL SELECT 'way', (SELECT count(*) FROM raw.osm_way),
                       (SELECT count(*) FROM clean.osm_feature WHERE osm_type = 'way')
                UNION ALL SELECT 'relation', (SELECT count(*) FROM raw.osm_relation),
                       (SELECT count(*) FROM clean.osm_feature WHERE osm_type = 'relation')) n
            WHERE r <> c""", 0),
    Rule("OSM-06", "osm", "clean", "name, addr:street", "3-72", "accuracy", "syntactic accuracy", "none",
         "Size of the name dictionary for OSM-03 (distinct values with a non-ASCII letter, without U+FFFD)",
         f"SELECT {NO_ROW}, NULL AS item, name AS value FROM clean.osm_dict_name", None, None, None, False),
    Rule("OSM-07", "osm", "clean", "layer", "3-89", "completeness", "population completeness", "none",
         "Features per MS1 layer (points, lines, multipolygons, multilinestrings, other_relations)",
         f"SELECT {NO_ROW}, layer AS item, count(*)::TEXT AS value FROM clean.osm_feature GROUP BY layer", None),
    Rule("OSM-08", "osm", "clean", "geoid", "3-89", "completeness", "column completeness", "none",
         "Features without county: position outside every TIGER county (sea, Canada, Mexico)",
         f"{FEATURE}, latitude || ', ' || longitude AS value FROM clean.osm_feature "
         "WHERE geoid IS NULL AND latitude IS NOT NULL", None, None, None, False),
    Rule("OSM-09", "osm", "clean", "geoid", "3-91", "consistency", "consistency", "flag",
         "Position on a county border (several counties contain it). The lower geoid is taken.",
         f"{FEATURE}, n_counties::TEXT AS value FROM clean.osm_feature WHERE n_counties > 1", None),
    Rule("OSM-10", "osm", "clean", "geometry", "3-89", "completeness", "column completeness", "flag",
         "No geometry: way or relation whose members are missing in the extract (e.g. cut at the border) "
         "or whose rings do not close. The object and its tags are kept, without position.",
         f"{FEATURE}, layer AS value FROM clean.osm_feature WHERE latitude IS NULL", None),
]
