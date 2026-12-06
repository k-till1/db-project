-- Views for the analysis. Filtering to the window 2010-2023 and inflation
-- adjustment happen only here, never at load time (nothing is dropped).

-- County of each Form D issuer. HUD crosswalk of the filing's quarter; if
-- that quarter is missing (2026 Q3, no HUD file yet) the latest earlier
-- quarter. A ZIP can lie in several counties: take the county with the
-- largest share of business addresses, or of all addresses if the ZIP has
-- no business addresses (sum of bus_ratio = 0).
CREATE VIEW v_issuer_county AS
WITH hud_quarter AS MATERIALIZED (      -- the 66 quarters, computed once
    SELECT DISTINCT quarter FROM zipcountyshare
), quarter_map AS MATERIALIZED (        -- filing quarter -> HUD quarter used (about 75 rows),
                                        -- computed once (not again in every join condition)
    SELECT fq.quarter AS filing_quarter,
           (SELECT max(h.quarter) FROM hud_quarter h WHERE h.quarter <= fq.quarter) AS hud_quarter
    FROM (SELECT DISTINCT date_trunc('quarter', filing_date)::DATE AS quarter FROM filing) fq
), issuer_quarter AS (
    SELECT i.accession_number, i.issuer_seq_key, i.cik, i.zip, f.filing_date, m.hud_quarter
    FROM issuer i
    JOIN filing f USING (accession_number)
    JOIN quarter_map m ON m.filing_quarter = date_trunc('quarter', f.filing_date)::DATE
    WHERE i.zip IS NOT NULL
), zip_bus AS (
    SELECT zip, quarter, sum(bus_ratio) AS bus_sum FROM zipcountyshare GROUP BY zip, quarter
)
SELECT DISTINCT ON (q.accession_number, q.issuer_seq_key)
       q.accession_number, q.issuer_seq_key, q.cik, q.zip, q.filing_date, q.hud_quarter,
       z.geoid, c.unit_id
FROM issuer_quarter q
JOIN zipcountyshare z ON z.zip = q.zip AND z.quarter = q.hud_quarter
JOIN zip_bus b ON b.zip = q.zip AND b.quarter = q.hud_quarter
JOIN county c ON c.geoid = z.geoid
ORDER BY q.accession_number, q.issuer_seq_key,
         CASE WHEN b.bus_sum > 0 THEN z.bus_ratio ELSE z.tot_ratio END DESC, z.geoid;

-- Factor to express dollars of a year in dollars of 2023 (CPI-U annual average).
CREATE VIEW v_cpi_factor_2023 AS
SELECT v.series_id, v.year, v.annual,
       (SELECT b.annual FROM cpivalue b WHERE b.series_id = v.series_id AND b.year = 2023) / v.annual
           AS factor_to_2023
FROM cpivalue v
WHERE v.annual IS NOT NULL;
