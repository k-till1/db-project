-- Clean CPI-U: raw.cpi_header, raw.cpi -> clean.cpi_series, clean.cpi_value.

-- The three unlabelled metadata rows are, top to bottom: survey, data type,
-- seasonality (BLS layout). Unknown labels are stopped by rule CPI-10.
DROP TABLE IF EXISTS clean.cpi_series;
CREATE TABLE clean.cpi_series AS
SELECT max(value) FILTER (WHERE label = 'Series Id')    AS series_id,
       max(value) FILTER (WHERE label = 'Series Title') AS series_title,
       max(value) FILTER (WHERE label = 'Area')         AS area,
       max(value) FILTER (WHERE label = 'Item')         AS item,
       max(value) FILTER (WHERE label = 'Base Period')  AS base_period,
       max(value) FILTER (WHERE label = 'Years')        AS years,
       max(value) FILTER (WHERE label IS NULL AND n = 1) AS survey,
       max(value) FILTER (WHERE label IS NULL AND n = 2) AS data_type,
       max(value) FILTER (WHERE label IS NULL AND n = 3) AS seasonality
FROM (SELECT *, row_number() OVER (PARTITION BY label IS NULL ORDER BY row_no) AS n
      FROM raw.cpi_header) h;

-- Empty months (Oct 2025 not published, months after the export) -> NULL, never 0.
DROP TABLE IF EXISTS clean.cpi_value;
CREATE TABLE clean.cpi_value AS
SELECT c.file_id, c.row_no, (SELECT series_id FROM clean.cpi_series) AS series_id,
       lib.to_int(year, 'cpi.year') AS year,
       lib.to_num(jan, 'cpi.jan') AS jan, lib.to_num(feb, 'cpi.feb') AS feb,
       lib.to_num(mar, 'cpi.mar') AS mar, lib.to_num(apr, 'cpi.apr') AS apr,
       lib.to_num(may, 'cpi.may') AS may, lib.to_num(jun, 'cpi.jun') AS jun,
       lib.to_num(jul, 'cpi.jul') AS jul, lib.to_num(aug, 'cpi.aug') AS aug,
       lib.to_num(sep, 'cpi.sep') AS sep, lib.to_num(oct, 'cpi.oct') AS oct,
       lib.to_num(nov, 'cpi.nov') AS nov, lib.to_num(dec, 'cpi.dec') AS dec,
       lib.to_num(annual, 'cpi.annual') AS annual,
       lib.to_num(half1, 'cpi.half1') AS half1, lib.to_num(half2, 'cpi.half2') AS half2
FROM raw.cpi c;
