-- clean.arwu_cell reads both raw tables; it is rebuilt by sql/clean/arwu.sql.
DROP VIEW IF EXISTS clean.arwu_cell;
DROP TABLE IF EXISTS raw.arwu;
-- The file has no header in line 1, but the header line is repeated 20 times
-- inside the file (one per edition, except the first). Those lines go to
-- raw.file_notes, the data lines go here.
CREATE TABLE raw.arwu (file_id INT NOT NULL, row_no INT NOT NULL,
    name TEXT, code TEXT, logo TEXT, rank TEXT, region TEXT, region_code TEXT,
    region_ranking TEXT, score TEXT, indicator_alumni TEXT, indicator_award TEXT,
    indicator_hici TEXT, indicator_n_s TEXT, indicator_pub TEXT, indicator_pcp TEXT,
    year TEXT);

-- Reference for the teammate's ARWU cleaning: unscrambled editions from
-- data.zip (data/csv/<year>.csv). row_no runs over all files in year order,
-- the order the teammate's script concatenates them in. file_year comes
-- from the file name, line_no is the line inside that file.
DROP TABLE IF EXISTS raw.arwu_reference;
CREATE TABLE raw.arwu_reference (file_id INT NOT NULL, row_no INT NOT NULL,
    file_year TEXT NOT NULL, line_no TEXT NOT NULL,
    name TEXT, code TEXT, logo TEXT, rank TEXT, region TEXT, region_code TEXT,
    region_ranking TEXT, score TEXT, indicator_alumni TEXT, indicator_award TEXT,
    indicator_hici TEXT, indicator_n_s TEXT, indicator_pub TEXT, indicator_pcp TEXT);
