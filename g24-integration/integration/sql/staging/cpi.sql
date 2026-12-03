DROP TABLE IF EXISTS staging.cpi_header, staging.cpi;
-- Metadata rows above the table ("Series Id:  CUUR0000SA0").
-- Three rows have no label (survey, data type, seasonality): label is NULL.
CREATE TABLE staging.cpi_header (file_id INT NOT NULL, row_no INT NOT NULL,
    label TEXT, value TEXT);
CREATE TABLE staging.cpi (file_id INT NOT NULL, row_no INT NOT NULL,
    year TEXT, jan TEXT, feb TEXT, mar TEXT, apr TEXT, may TEXT, jun TEXT,
    jul TEXT, aug TEXT, sep TEXT, oct TEXT, nov TEXT, dec TEXT,
    annual TEXT, half1 TEXT, half2 TEXT);
