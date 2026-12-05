DROP TABLE IF EXISTS raw.cpi_header, raw.cpi;
-- Metadata rows above the table ("Series Id:  CUUR0000SA0").
-- Three rows have no label (survey, data type, seasonality): label is NULL.
CREATE TABLE raw.cpi_header (file_id INT NOT NULL, row_no INT NOT NULL,
    label TEXT, value TEXT);
CREATE TABLE raw.cpi (file_id INT NOT NULL, row_no INT NOT NULL,
    year TEXT, jan TEXT, feb TEXT, mar TEXT, apr TEXT, may TEXT, jun TEXT,
    jul TEXT, aug TEXT, sep TEXT, oct TEXT, nov TEXT, dec TEXT,
    annual TEXT, half1 TEXT, half2 TEXT);
