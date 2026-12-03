DROP TABLE IF EXISTS staging.acs;
-- Census API response, one file per 5-year release. _E = estimate, _M = margin of error.
CREATE TABLE staging.acs (file_id INT NOT NULL, row_no INT NOT NULL,
    name TEXT,
    b01003_001e TEXT, b01003_001m TEXT,   -- total population
    b19013_001e TEXT, b19013_001m TEXT,   -- median household income
    b17001_001e TEXT, b17001_001m TEXT,   -- poverty status universe
    b17001_002e TEXT, b17001_002m TEXT,   -- below poverty level
    b14001_008e TEXT, b14001_008m TEXT,   -- enrolled in college, undergraduate
    b14001_009e TEXT, b14001_009m TEXT,   -- enrolled in graduate or professional school
    state TEXT, county TEXT);
