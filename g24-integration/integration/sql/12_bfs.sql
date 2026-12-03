-- BFS business applications, wide as delivered.
-- A cell with a single space means the county code did not exist that year -> NULL.

SELECT clean.assert_zero((SELECT count(*) FROM staging.bfs
                          WHERE county_code <> state_fips || county_fips),
                         'BFS County Code differs from state_fips || county_fips');

INSERT INTO businessapplications
SELECT county_code,
       clean.to_int(ba2005, 'bfs.ba2005'), clean.to_int(ba2006, 'bfs.ba2006'),
       clean.to_int(ba2007, 'bfs.ba2007'), clean.to_int(ba2008, 'bfs.ba2008'),
       clean.to_int(ba2009, 'bfs.ba2009'), clean.to_int(ba2010, 'bfs.ba2010'),
       clean.to_int(ba2011, 'bfs.ba2011'), clean.to_int(ba2012, 'bfs.ba2012'),
       clean.to_int(ba2013, 'bfs.ba2013'), clean.to_int(ba2014, 'bfs.ba2014'),
       clean.to_int(ba2015, 'bfs.ba2015'), clean.to_int(ba2016, 'bfs.ba2016'),
       clean.to_int(ba2017, 'bfs.ba2017'), clean.to_int(ba2018, 'bfs.ba2018'),
       clean.to_int(ba2019, 'bfs.ba2019'), clean.to_int(ba2020, 'bfs.ba2020'),
       clean.to_int(ba2021, 'bfs.ba2021'), clean.to_int(ba2022, 'bfs.ba2022'),
       clean.to_int(ba2023, 'bfs.ba2023'), clean.to_int(ba2024, 'bfs.ba2024'),
       clean.to_int(ba2025, 'bfs.ba2025')
FROM staging.bfs;
