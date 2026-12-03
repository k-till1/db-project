-- CPI-U: metadata rows -> cpiseries, yearly rows -> cpivalue.

-- The three unlabelled metadata rows are, from top to bottom:
-- survey name, data type, seasonality (BLS export layout).
INSERT INTO cpiseries (series_id, series_title, area, item, base_period, years,
                       survey, data_type, seasonality)
SELECT max(value) FILTER (WHERE label = 'Series Id'),
       max(value) FILTER (WHERE label = 'Series Title'),
       max(value) FILTER (WHERE label = 'Area'),
       max(value) FILTER (WHERE label = 'Item'),
       max(value) FILTER (WHERE label = 'Base Period'),
       max(value) FILTER (WHERE label = 'Years'),
       max(value) FILTER (WHERE label IS NULL AND n = 1),
       max(value) FILTER (WHERE label IS NULL AND n = 2),
       max(value) FILTER (WHERE label IS NULL AND n = 3)
FROM (SELECT *, row_number() OVER (PARTITION BY label IS NULL ORDER BY row_no) AS n
      FROM staging.cpi_header) h;

SELECT clean.assert_zero((SELECT count(*) FROM staging.cpi_header
                          WHERE label NOT IN ('Series Id', 'Series Title', 'Area', 'Item',
                                              'Base Period', 'Years')),
                         'unknown CPI metadata label');

-- Empty months (October 2025, not published; months after the export) -> NULL, never 0.
INSERT INTO cpivalue
SELECT (SELECT series_id FROM cpiseries),
       clean.to_int(year, 'cpi.year'),
       clean.to_num(jan, 'cpi.jan'), clean.to_num(feb, 'cpi.feb'), clean.to_num(mar, 'cpi.mar'),
       clean.to_num(apr, 'cpi.apr'), clean.to_num(may, 'cpi.may'), clean.to_num(jun, 'cpi.jun'),
       clean.to_num(jul, 'cpi.jul'), clean.to_num(aug, 'cpi.aug'), clean.to_num(sep, 'cpi.sep'),
       clean.to_num(oct, 'cpi.oct'), clean.to_num(nov, 'cpi.nov'), clean.to_num(dec, 'cpi.dec'),
       clean.to_num(annual, 'cpi.annual'), clean.to_num(half1, 'cpi.half1'),
       clean.to_num(half2, 'cpi.half2')
FROM staging.cpi;
