-- ARWU ranking -> region, rankeduniversity, ranking, rankingrawvalue.
-- Reads clean.arwu: the scrambled file repaired cell by cell from the
-- reference (teammate's cleaning, sql/clean/arwu.sql). Copies only.

-- Regions. clean.arwu has one name per region code (a duplicate would
-- violate the primary key and stop the load).
INSERT INTO region (region_code, region)
SELECT DISTINCT region_code, region FROM clean.arwu;

-- Universities. Name and logo from the latest edition they appear in. The
-- region is the same in every edition (a second one would violate the key).
INSERT INTO rankeduniversity (code, unitid, name, logo, region_code)
SELECT DISTINCT ON (code) code, NULL::INT, name,
       (SELECT a2.logo FROM clean.arwu a2 WHERE a2.code = a.code AND a2.logo IS NOT NULL
        ORDER BY a2.year DESC LIMIT 1),
       region_code
FROM clean.arwu a
ORDER BY code, year DESC;

SELECT lib.assert_zero((SELECT count(*) FROM (SELECT code FROM clean.arwu GROUP BY code
                                               HAVING count(DISTINCT region_code) > 1) x),
                       'ARWU university in more than one region');

-- Link US universities to IPEDS: a university gets a unitid if one of its
-- names (all editions) equals exactly one IPEDS institution name after
-- lib.uni_key. No match or more than one match -> NULL (no guessing).
UPDATE rankeduniversity r SET unitid = m.unitid
FROM (SELECT a.code, min(i.unitid) AS unitid
      FROM (SELECT DISTINCT code, lib.uni_key(name) AS k FROM clean.arwu) a
      JOIN institution i ON lib.uni_key(i.instnm) = a.k
      GROUP BY a.code
      HAVING count(DISTINCT i.unitid) = 1) m
WHERE r.code = m.code AND r.region_code = 'us';

-- One ranking row per university and edition.
INSERT INTO ranking (code, year, rank, score, region_ranking, indicator_alumni, indicator_award,
                     indicator_hici, indicator_ns, indicator_pub, indicator_pcp, name,
                     rank_min, rank_max, region_rank_min, region_rank_max)
SELECT code, year, rank, score, region_ranking, indicator_alumni, indicator_award,
       indicator_hici, indicator_n_s, indicator_pub, indicator_pcp, name,
       rank_min, rank_max, region_rank_min, region_rank_max
FROM clean.arwu;

-- Original value of every repaired cell (lineage: nothing of the file is lost).
-- Empty originals ('missing') hold no value.
INSERT INTO rankingrawvalue (code, year, column_name, raw_value)
SELECT code, year, attribute, old_value
FROM clean.arwu_change
WHERE old_value <> '';
