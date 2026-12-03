DROP TABLE IF EXISTS staging.hud;
-- city and state exist only in 2021 Q1-Q4 and from 2022 Q2 on.
-- The quarter is taken from the file name (staging.load_log).
CREATE TABLE staging.hud (file_id INT NOT NULL, row_no INT NOT NULL,
    zip TEXT, geoid TEXT, city TEXT, state TEXT,
    res_ratio TEXT, bus_ratio TEXT, oth_ratio TEXT, tot_ratio TEXT);
