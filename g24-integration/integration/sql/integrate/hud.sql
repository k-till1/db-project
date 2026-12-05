-- Integrate HUD: clean.hud -> zipcode, zipcountyshare.
-- One state per ZIP is guaranteed by rule HUD-08, one row per key by HUD-05.

INSERT INTO zipcode (zip, state)
SELECT zip, max(state) FROM clean.hud GROUP BY zip;

INSERT INTO zipcountyshare (zip, geoid, quarter, city, res_ratio, bus_ratio, oth_ratio, tot_ratio)
SELECT zip, geoid, quarter, city, res_ratio, bus_ratio, oth_ratio, tot_ratio
FROM clean.hud WHERE NOT is_duplicate;
