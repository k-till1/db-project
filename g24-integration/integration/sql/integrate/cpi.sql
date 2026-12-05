-- Integrate CPI-U: clean.cpi_series, clean.cpi_value -> cpiseries, cpivalue.

INSERT INTO cpiseries (series_id, series_title, area, item, base_period, years, survey, data_type, seasonality)
SELECT series_id, series_title, area, item, base_period, years, survey, data_type, seasonality
FROM clean.cpi_series;

INSERT INTO cpivalue (series_id, year, jan, feb, mar, apr, may, jun, jul, aug, sep, oct, nov, dec,
                      annual, half1, half2)
SELECT series_id, year, jan, feb, mar, apr, may, jun, jul, aug, sep, oct, nov, dec, annual, half1, half2
FROM clean.cpi_value;
