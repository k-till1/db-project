DROP TABLE IF EXISTS staging.arwu;
-- The file has no header in line 1, but the header line is repeated 20 times
-- inside the file (one per edition, except the first). Those lines go to
-- staging.file_notes, the data lines go here.
CREATE TABLE staging.arwu (file_id INT NOT NULL, row_no INT NOT NULL,
    name TEXT, code TEXT, logo TEXT, rank TEXT, region TEXT, region_code TEXT,
    region_ranking TEXT, score TEXT, indicator_alumni TEXT, indicator_award TEXT,
    indicator_hici TEXT, indicator_n_s TEXT, indicator_pub TEXT, indicator_pcp TEXT,
    year TEXT);
