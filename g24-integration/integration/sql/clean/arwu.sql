-- Clean ARWU: raw.arwu (scrambled), raw.arwu_reference -> clean.arwu_cell,
-- clean.arwu_change, clean.arwu.
-- Same steps as the teammate's cleaning/arwu/clean_data.py:
--   1. repeated header lines removed                    (extract, rule ARW-01)
--   2. scrambled line i is aligned with reference line i (editions 2004..2024
--      in year order). Checks: same number of rows (ARW-02), same university
--      code on every line (ARW-03), at least 11 of 15 cells equal (ARW-04).
--   3. every cell that differs from the reference takes the reference value,
--      logged as 'missing' (was empty) or 'different' (ARW-05, ARW-06)
--   4. rank and region_ranking split into min and max (ARW-07)
--   5. empty cells -> NULL (ARW-09)
-- raw.* is not changed. The original value of every repaired cell stays in
-- raw.arwu and in clean.arwu_change.

-- Step 2: one row per cell, scrambled value next to the reference value.
DROP VIEW IF EXISTS clean.arwu_cell;
DROP TABLE IF EXISTS clean.arwu_change, clean.arwu;

CREATE VIEW clean.arwu_cell AS
WITH d AS (SELECT row_number() OVER (ORDER BY row_no) AS n, * FROM raw.arwu),
     r AS (SELECT row_number() OVER (ORDER BY row_no) AS n, * FROM raw.arwu_reference)
SELECT n, d.file_id, d.row_no, r.code AS ref_code, r.file_year::SMALLINT AS ref_year,
       v.attribute, v.raw_value, v.ref_value
FROM d JOIN r USING (n)
CROSS JOIN LATERAL (VALUES
    ('name', d.name, r.name), ('code', d.code, r.code), ('logo', d.logo, r.logo),
    ('rank', d.rank, r.rank), ('region', d.region, r.region),
    ('region_code', d.region_code, r.region_code), ('region_ranking', d.region_ranking, r.region_ranking),
    ('score', d.score, r.score), ('indicator_alumni', d.indicator_alumni, r.indicator_alumni),
    ('indicator_award', d.indicator_award, r.indicator_award), ('indicator_hici', d.indicator_hici, r.indicator_hici),
    ('indicator_n_s', d.indicator_n_s, r.indicator_n_s), ('indicator_pub', d.indicator_pub, r.indicator_pub),
    ('indicator_pcp', d.indicator_pcp, r.indicator_pcp), ('year', d.year, r.file_year)
) v(attribute, raw_value, ref_value);

-- Step 3: change log (the teammate's cleaning_log.csv).
CREATE TABLE clean.arwu_change AS
SELECT file_id, row_no, n AS line, ref_code AS code, ref_year AS year, attribute,
       raw_value AS old_value, ref_value AS new_value,
       CASE WHEN raw_value = '' THEN 'missing' ELSE 'different' END AS type
FROM clean.arwu_cell
WHERE raw_value IS DISTINCT FROM ref_value;

-- Steps 3 to 5: the reference values, rank bands split, empty -> NULL.
-- Numbers are typed with the strict casts (an unexpected value stops the load).
CREATE TABLE clean.arwu AS
SELECT d.file_id, d.row_no,
       lib.empty_to_null(r.name) AS name, lib.empty_to_null(r.code) AS code,
       lib.empty_to_null(r.logo) AS logo, lib.empty_to_null(r.rank) AS rank,
       lib.empty_to_null(r.region) AS region, lib.empty_to_null(r.region_code) AS region_code,
       lib.empty_to_null(r.region_ranking) AS region_ranking,
       lib.to_num(r.score, 'arwu.score') AS score,
       lib.to_num(r.indicator_alumni, 'arwu.indicator_alumni') AS indicator_alumni,
       lib.to_num(r.indicator_award, 'arwu.indicator_award') AS indicator_award,
       lib.to_num(r.indicator_hici, 'arwu.indicator_hici') AS indicator_hici,
       lib.to_num(r.indicator_n_s, 'arwu.indicator_n_s') AS indicator_n_s,
       lib.to_num(r.indicator_pub, 'arwu.indicator_pub') AS indicator_pub,
       lib.to_num(r.indicator_pcp, 'arwu.indicator_pcp') AS indicator_pcp,
       r.file_year::SMALLINT AS year,
       -- '401-500' -> 401, 500. '12' -> 12, 12 (no '-': max = min).
       lib.to_int(split_part(r.rank, '-', 1), 'arwu.rank')::INT AS rank_min,
       lib.to_int(CASE WHEN strpos(r.rank, '-') > 0 THEN substr(r.rank, strpos(r.rank, '-') + 1)
                       ELSE r.rank END, 'arwu.rank')::INT AS rank_max,
       lib.to_int(split_part(r.region_ranking, '-', 1), 'arwu.region_ranking')::INT AS region_rank_min,
       lib.to_int(CASE WHEN strpos(r.region_ranking, '-') > 0
                       THEN substr(r.region_ranking, strpos(r.region_ranking, '-') + 1)
                       ELSE r.region_ranking END, 'arwu.region_ranking')::INT AS region_rank_max
FROM (SELECT row_number() OVER (ORDER BY row_no) AS n, * FROM raw.arwu) d
JOIN (SELECT row_number() OVER (ORDER BY row_no) AS n, * FROM raw.arwu_reference) r USING (n);
CREATE INDEX ON clean.arwu (code, year);
