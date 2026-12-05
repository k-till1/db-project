-- Clean BFS: raw.bfs -> clean.bfs (wide, typed), clean.bfs_long (view for rules).
-- A single space means the county code did not exist that year -> NULL (BFS-04).

DROP TABLE IF EXISTS clean.bfs CASCADE;
CREATE TABLE clean.bfs AS
SELECT file_id, row_no, county_code AS geoid, btrim(state) AS state, lib.to_text(county) AS county,
       lib.to_int(ba2005, 'bfs.ba2005') AS ba2005, lib.to_int(ba2006, 'bfs.ba2006') AS ba2006,
       lib.to_int(ba2007, 'bfs.ba2007') AS ba2007, lib.to_int(ba2008, 'bfs.ba2008') AS ba2008,
       lib.to_int(ba2009, 'bfs.ba2009') AS ba2009, lib.to_int(ba2010, 'bfs.ba2010') AS ba2010,
       lib.to_int(ba2011, 'bfs.ba2011') AS ba2011, lib.to_int(ba2012, 'bfs.ba2012') AS ba2012,
       lib.to_int(ba2013, 'bfs.ba2013') AS ba2013, lib.to_int(ba2014, 'bfs.ba2014') AS ba2014,
       lib.to_int(ba2015, 'bfs.ba2015') AS ba2015, lib.to_int(ba2016, 'bfs.ba2016') AS ba2016,
       lib.to_int(ba2017, 'bfs.ba2017') AS ba2017, lib.to_int(ba2018, 'bfs.ba2018') AS ba2018,
       lib.to_int(ba2019, 'bfs.ba2019') AS ba2019, lib.to_int(ba2020, 'bfs.ba2020') AS ba2020,
       lib.to_int(ba2021, 'bfs.ba2021') AS ba2021, lib.to_int(ba2022, 'bfs.ba2022') AS ba2022,
       lib.to_int(ba2023, 'bfs.ba2023') AS ba2023, lib.to_int(ba2024, 'bfs.ba2024') AS ba2024,
       lib.to_int(ba2025, 'bfs.ba2025') AS ba2025
FROM raw.bfs;

-- One row per county and year, for the rules (outliers, zeros).
CREATE VIEW clean.bfs_long AS
SELECT b.file_id, b.row_no, b.geoid, b.state, b.county, v.year, v.apps
FROM clean.bfs b
CROSS JOIN LATERAL (VALUES
    (2005, ba2005), (2006, ba2006), (2007, ba2007), (2008, ba2008), (2009, ba2009),
    (2010, ba2010), (2011, ba2011), (2012, ba2012), (2013, ba2013), (2014, ba2014),
    (2015, ba2015), (2016, ba2016), (2017, ba2017), (2018, ba2018), (2019, ba2019),
    (2020, ba2020), (2021, ba2021), (2022, ba2022), (2023, ba2023), (2024, ba2024),
    (2025, ba2025)) AS v(year, apps);
