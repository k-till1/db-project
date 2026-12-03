-- ARWU ranking (predefined dataset) -> region, rankeduniversity, ranking,
-- rankingrawvalue. The file is deliberately damaged. Rules:
--  * year:      the file is 21 editions one after another, separated by a
--               repeated header line. The edition of a line is found from
--               its position, the year of an edition is its most frequent
--               year value. The year column itself is often damaged.
--  * region:    see step 2.
--  * numbers:   clean.arwu_score / clean.arwu_band, damaged values -> NULL.
--  * every original value that became NULL or was replaced goes to
--    rankingrawvalue, so nothing of the file is lost.

-- Step 1: edition of every line = number of header lines above it.
CREATE TEMP TABLE arwu ON COMMIT DROP AS
SELECT a.*,
       (SELECT count(*) FROM staging.file_notes n
        WHERE n.file_id = a.file_id AND n.row_no < a.row_no) AS edition,
       lower(clean.unquote(a.region_code)) AS rc,
       clean.region_key(a.region) AS rn
FROM staging.arwu a;

CREATE TEMP TABLE edition_year ON COMMIT DROP AS
SELECT edition, mode() WITHIN GROUP (ORDER BY clean.unquote(year))::SMALLINT AS year
FROM arwu WHERE clean.unquote(year) ~ '^[0-9]{4}$'
GROUP BY edition;

SELECT clean.assert_zero((SELECT count(*) FROM edition_year e1 JOIN edition_year e2
                          ON e2.edition = e1.edition + 1 WHERE e2.year <> e1.year + 1),
                         'ARWU edition years are not consecutive');
SELECT clean.assert_zero((SELECT count(*) - count(DISTINCT (code, edition)) FROM arwu),
                         'ARWU university appears twice in one edition');

-- Step 2: regions. Both region columns are damaged, but differently: a
-- damaged code is often another valid looking code ('vs' for 'us', 'ua'),
-- a damaged name is a typo ('Unied States') and never another country.
-- So the vote goes by name: each name takes the code it appears with most
-- often, and each code keeps the most frequent of the names that chose it.
CREATE TEMP TABLE pair ON COMMIT DROP AS
SELECT rc, rn, count(*) AS n FROM arwu WHERE rc ~ '^[a-z]{2}$' AND rn IS NOT NULL GROUP BY rc, rn;

CREATE TEMP TABLE name_code ON COMMIT DROP AS
SELECT DISTINCT ON (rn) rn, rc, sum(n) OVER (PARTITION BY rn) AS total
FROM pair ORDER BY rn, n DESC, rc;

CREATE TEMP TABLE real_region ON COMMIT DROP AS
SELECT DISTINCT ON (rc) rc, rn FROM name_code ORDER BY rc, total DESC, rn;

-- Region of each line: from the name if it is exactly a region name, else
-- from the code. The region of a university is the majority of its lines
-- (a university is in the same country in every edition).
CREATE TEMP TABLE uni_region ON COMMIT DROP AS
SELECT a.code, mode() WITHIN GROUP (ORDER BY coalesce(by_name.rc, by_code.rc)) AS region_code
FROM arwu a
LEFT JOIN real_region by_name ON by_name.rn = a.rn
LEFT JOIN real_region by_code ON by_code.rc = a.rc
WHERE coalesce(by_name.rc, by_code.rc) IS NOT NULL
GROUP BY a.code;

-- Only regions that a university is in. A line where code AND name are both
-- damaged can create a candidate like ('os', 'unsited states'), but no
-- university ends up there, so it is not a region. Display name = the most
-- frequent spelling in the file.
INSERT INTO region (region_code, region)
SELECT r.rc, mode() WITHIN GROUP (ORDER BY clean.unquote(a.region))
FROM real_region r JOIN arwu a ON a.rn = r.rn
WHERE r.rc IN (SELECT region_code FROM uni_region)
GROUP BY r.rc;

SELECT clean.assert_zero((SELECT count(DISTINCT code) FROM arwu
                          WHERE code NOT IN (SELECT code FROM uni_region)),
                         'ARWU university without any readable region');

-- Step 3: universities. Name and logo from the latest edition they appear in.
INSERT INTO rankeduniversity (code, unitid, name, logo, region_code)
SELECT DISTINCT ON (a.code) a.code, NULL::INT, a.name,
       (SELECT clean.to_text(a2.logo) FROM arwu a2 WHERE a2.code = a.code AND NOT clean.blank(a2.logo)
        ORDER BY a2.edition DESC LIMIT 1),
       u.region_code
FROM arwu a JOIN uni_region u USING (code)
ORDER BY a.code, a.edition DESC;

-- Link US universities to IPEDS: a university gets a unitid if one of its
-- names (all editions) equals exactly one IPEDS institution name after
-- clean.uni_key. No match or more than one match -> NULL (no guessing).
UPDATE rankeduniversity r SET unitid = m.unitid
FROM (SELECT a.code, min(i.unitid) AS unitid
      FROM (SELECT DISTINCT code, clean.uni_key(name) AS k FROM arwu) a
      JOIN institution i ON clean.uni_key(i.instnm) = a.k
      GROUP BY a.code
      HAVING count(DISTINCT i.unitid) = 1) m
WHERE r.code = m.code AND r.region_code = 'us';

-- Step 4: one ranking row per university and edition.
INSERT INTO ranking
SELECT a.code, e.year,
       clean.arwu_band(a.rank), clean.arwu_score(a.score), clean.arwu_band(a.region_ranking),
       clean.arwu_score(a.indicator_alumni), clean.arwu_score(a.indicator_award),
       clean.arwu_score(a.indicator_hici), clean.arwu_score(a.indicator_n_s),
       clean.arwu_score(a.indicator_pub), clean.arwu_score(a.indicator_pcp),
       a.name
FROM arwu a JOIN edition_year e USING (edition);

-- Step 5: keep every original value that was not taken over as it is.
INSERT INTO rankingrawvalue (code, year, column_name, raw_value)
SELECT a.code, e.year, v.column_name, v.raw_value
FROM arwu a
JOIN edition_year e USING (edition)
JOIN rankeduniversity u USING (code)
JOIN region r ON r.region_code = u.region_code
CROSS JOIN LATERAL (VALUES
    ('year', a.year, clean.unquote(a.year) IS DISTINCT FROM e.year::TEXT),
    ('rank', a.rank, clean.arwu_band(a.rank) IS NULL),
    ('score', a.score, clean.arwu_score(a.score) IS NULL),
    ('region_ranking', a.region_ranking, clean.arwu_band(a.region_ranking) IS NULL),
    ('indicator_alumni', a.indicator_alumni, clean.arwu_score(a.indicator_alumni) IS NULL),
    ('indicator_award', a.indicator_award, clean.arwu_score(a.indicator_award) IS NULL),
    ('indicator_hici', a.indicator_hici, clean.arwu_score(a.indicator_hici) IS NULL),
    ('indicator_n_s', a.indicator_n_s, clean.arwu_score(a.indicator_n_s) IS NULL),
    ('indicator_pub', a.indicator_pub, clean.arwu_score(a.indicator_pub) IS NULL),
    ('indicator_pcp', a.indicator_pcp, clean.arwu_score(a.indicator_pcp) IS NULL),
    ('region_code', a.region_code, a.rc IS DISTINCT FROM u.region_code),
    ('region', a.region, a.rn IS DISTINCT FROM clean.region_key(r.region)),
    ('logo', a.logo, clean.to_text(a.logo) IS DISTINCT FROM u.logo)
) AS v(column_name, raw_value, changed)
WHERE v.changed AND NOT clean.blank(v.raw_value);
