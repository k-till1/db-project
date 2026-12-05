-- Integrate BFS: clean.bfs -> businessapplications (wide, as in MS1).

INSERT INTO businessapplications (geoid, ba2005, ba2006, ba2007, ba2008, ba2009, ba2010, ba2011, ba2012, ba2013, ba2014, ba2015,
                                  ba2016, ba2017, ba2018, ba2019, ba2020, ba2021, ba2022, ba2023, ba2024, ba2025)
SELECT geoid, ba2005, ba2006, ba2007, ba2008, ba2009, ba2010, ba2011, ba2012, ba2013, ba2014, ba2015,
       ba2016, ba2017, ba2018, ba2019, ba2020, ba2021, ba2022, ba2023, ba2024, ba2025
FROM clean.bfs;
