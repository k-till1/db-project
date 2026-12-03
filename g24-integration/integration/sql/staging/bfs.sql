DROP TABLE IF EXISTS staging.bfs;
CREATE TABLE staging.bfs (file_id INT NOT NULL, row_no INT NOT NULL,
    state TEXT, county TEXT, county_code TEXT, state_fips TEXT, county_fips TEXT,
    ba2005 TEXT, ba2006 TEXT, ba2007 TEXT, ba2008 TEXT, ba2009 TEXT, ba2010 TEXT,
    ba2011 TEXT, ba2012 TEXT, ba2013 TEXT, ba2014 TEXT, ba2015 TEXT, ba2016 TEXT,
    ba2017 TEXT, ba2018 TEXT, ba2019 TEXT, ba2020 TEXT, ba2021 TEXT, ba2022 TEXT,
    ba2023 TEXT, ba2024 TEXT, ba2025 TEXT);
