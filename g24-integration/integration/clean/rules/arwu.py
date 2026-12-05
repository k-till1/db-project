"""Clean rules for ARWU (clean tables: sql/clean/arwu.sql).

Same cleaning as the teammate's cleaning/arwu/clean_data.py: every cell of
the scrambled file is compared with the unscrambled reference (data.zip) and
repaired from it (dictionary look-up with a ground truth). Its three asserts
are ARW-02 to ARW-04, its printed counts ARW-01 and ARW-05 to ARW-09.
"""
from clean.rules.base import NO_ROW, Rule

# Counts below were measured with the teammate's output file
# academic_ranking_final_19_columns.csv as reference. To be confirmed with data.zip.
MIN_EQUAL = 11            # teammate's alignment threshold: at least 11 of 15 cells equal

# after_sql of ARW-05/06, the teammate's final assert: clean equals the reference,
# cell by cell (empty reference cell = NULL). Rows of clean.arwu that differ.
NOT_REFERENCE = """SELECT 1 FROM (SELECT row_number() OVER (ORDER BY row_no) AS n, * FROM clean.arwu) a
            JOIN (SELECT row_number() OVER (ORDER BY row_no) AS n, * FROM raw.arwu_reference) r USING (n)
            WHERE (a.name, a.code, a.logo, a.rank, a.region, a.region_code, a.region_ranking)
                  IS DISTINCT FROM (nullif(r.name, ''), nullif(r.code, ''), nullif(r.logo, ''), nullif(r.rank, ''),
                                    nullif(r.region, ''), nullif(r.region_code, ''), nullif(r.region_ranking, ''))
               OR (a.score, a.indicator_alumni, a.indicator_award, a.indicator_hici, a.indicator_n_s,
                   a.indicator_pub, a.indicator_pcp, a.year)
                  IS DISTINCT FROM (nullif(r.score, '')::NUMERIC, nullif(r.indicator_alumni, '')::NUMERIC,
                                    nullif(r.indicator_award, '')::NUMERIC, nullif(r.indicator_hici, '')::NUMERIC,
                                    nullif(r.indicator_n_s, '')::NUMERIC, nullif(r.indicator_pub, '')::NUMERIC,
                                    nullif(r.indicator_pcp, '')::NUMERIC, r.file_year::SMALLINT)"""

RULES = [
    # ------------------------------------------------------------ stage raw
    Rule("ARW-01", "arwu", "raw", "whole row", "3-61, 3-93", "consistency", "conciseness", "none",
         "Repeated header lines inside the file (one before each edition except the first). "
         "Not data: kept in raw.file_notes, not in raw.arwu.",
         "SELECT n.file_id, n.row_no, 'header line' AS item, n.text AS value FROM raw.file_notes n "
         "JOIN raw.load_log l USING (file_id) "
         "WHERE l.source = 'arwu' AND l.file_name LIKE 'group24-academic_ranking%'", 20),
    Rule("ARW-02", "arwu", "raw", "whole row", "3-89", "completeness", "population completeness", "flag",
         "Scrambled file and reference have the same number of rows (alignment check 1)",
         "SELECT " + NO_ROW + ", 'rows scrambled vs reference' AS item, d || ' vs ' || r AS value "
         "FROM (SELECT (SELECT count(*) FROM raw.arwu) AS d, (SELECT count(*) FROM raw.arwu_reference) AS r) c "
         "WHERE d <> r", 0),
    # ---------------------------------------------------------- stage clean
    Rule("ARW-03", "arwu", "clean", "code", "3-72", "accuracy", "semantic accuracy", "flag",
         "Line i of the scrambled file and line i of the reference have the same university code "
         "(alignment check 2)",
         "SELECT file_id, row_no, 'line ' || n AS item, raw_value || ' vs ' || ref_value AS value "
         "FROM clean.arwu_cell WHERE attribute = 'code' AND raw_value IS DISTINCT FROM ref_value", 0),
    Rule("ARW-04", "arwu", "clean", "whole row", "3-72", "accuracy", "semantic accuracy", "flag",
         f"Line i matches the reference in at least {MIN_EQUAL} of 15 cells (alignment check 3, "
         "against a shifted alignment)",
         "SELECT min(file_id) AS file_id, min(row_no) AS row_no, 'line ' || n AS item, count(*) FILTER (WHERE raw_value = ref_value)::TEXT "
         f"AS value FROM clean.arwu_cell GROUP BY n HAVING count(*) FILTER (WHERE raw_value = ref_value) < {MIN_EQUAL}",
         0),
    Rule("ARW-05", "arwu", "clean", "all columns", "3-72, 3-89", "completeness", "column completeness", "standardize",
         "Empty cell filled with the reference value (log type 'missing')",
         "SELECT file_id, row_no, code || ' ' || year || ' ' || attribute AS item, "
         "old_value || ' -> ' || new_value AS value FROM clean.arwu_change WHERE type = 'missing'",
         200, "clean/arwu.sql reference value",
         NOT_REFERENCE),
    Rule("ARW-06", "arwu", "clean", "all columns", "3-72, 3-88", "accuracy", "syntactic accuracy", "standardize",
         "Damaged cell replaced by the reference value (log type 'different')",
         "SELECT file_id, row_no, code || ' ' || year || ' ' || attribute AS item, "
         "old_value || ' -> ' || new_value AS value FROM clean.arwu_change WHERE type = 'different'",
         3347, "clean/arwu.sql reference value",
         NOT_REFERENCE),
    Rule("ARW-07", "arwu", "clean", "rank, region_ranking", "3-68", "non-standardized values", "interpretability",
         "standardize",
         "Attribute splitting: rank and region_ranking (a number or a band '401-500') become "
         "rank_min/rank_max and region_rank_min/region_rank_max. A number gives min = max. One finding per band.",
         """SELECT a.file_id, a.row_no, a.code || ' ' || a.year || ' ' || v.attribute AS item, v.val AS value
            FROM clean.arwu a CROSS JOIN LATERAL (VALUES ('rank', a.rank), ('region_ranking', a.region_ranking)) v(attribute, val)
            WHERE v.val LIKE '%-%'""", 22940, "clean/arwu.sql split_part",
         """SELECT 1 FROM clean.arwu
            WHERE rank_min > rank_max OR region_rank_min > region_rank_max
               OR rank IS DISTINCT FROM CASE WHEN rank_min = rank_max THEN rank_min::TEXT ELSE rank_min || '-' || rank_max END
               OR region_ranking IS DISTINCT FROM CASE WHEN region_rank_min = region_rank_max THEN region_rank_min::TEXT
                                                      ELSE region_rank_min || '-' || region_rank_max END"""),
    Rule("ARW-08", "arwu", "clean", "code, year", "3-61, 3-62", "consistency", "conciseness", "flag",
         "One row per university and edition (primary key of ranking)",
         "SELECT " + NO_ROW + ", code || ' ' || year AS item, count(*)::TEXT AS value "
         "FROM clean.arwu GROUP BY code, year HAVING count(*) > 1", 0),
    Rule("ARW-09", "arwu", "clean", "all columns", "3-89", "completeness", "column completeness", "none",
         "NULL cells per column after cleaning (one finding per column): score 12,213 (published for the "
         "top 100 only), indicator_n_s 115, logo 2, the other indicators 1 each",
         """SELECT """ + NO_ROW + """, attribute AS item, count(*)::TEXT AS value
            FROM clean.arwu a CROSS JOIN LATERAL (VALUES
                ('name', name IS NULL), ('code', code IS NULL), ('logo', logo IS NULL), ('rank', rank IS NULL),
                ('region', region IS NULL), ('region_code', region_code IS NULL),
                ('region_ranking', region_ranking IS NULL), ('score', score IS NULL),
                ('indicator_alumni', indicator_alumni IS NULL), ('indicator_award', indicator_award IS NULL),
                ('indicator_hici', indicator_hici IS NULL), ('indicator_n_s', indicator_n_s IS NULL),
                ('indicator_pub', indicator_pub IS NULL), ('indicator_pcp', indicator_pcp IS NULL),
                ('year', year IS NULL), ('rank_min', rank_min IS NULL), ('rank_max', rank_max IS NULL),
                ('region_rank_min', region_rank_min IS NULL), ('region_rank_max', region_rank_max IS NULL)
            ) v(attribute, is_null)
            WHERE is_null GROUP BY attribute""", 8),
]
