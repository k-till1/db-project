-- Clean IPEDS HD2025: raw.ipeds_hd -> clean.ipeds, clean.dict_state.
-- Typed with the strict casts (an unexpected value stops the load):
--   * empty cells -> NULL, text trimmed (lib.to_text)          (rule IPD-12)
--   * countycd: leading zero restored ('1089' -> '01089')       (rule IPD-02)
--   * -2 (not applicable) -> NULL in the key and date columns
--     newid, countycd, closedat, because -2 is neither a key nor a date (IPD-03)
-- All other IPEDS codes (-1 not reported, -2 not applicable) stay as delivered.
-- instnm is kept exactly as delivered (IPD-11).

DROP VIEW IF EXISTS clean.dict_state;
DROP TABLE IF EXISTS clean.ipeds;
CREATE TABLE clean.ipeds AS
SELECT file_id, row_no,
       lib.to_int(unitid, 'ipeds.unitid') AS unitid,
       CASE WHEN newid = '-2' THEN NULL ELSE lib.to_int(newid, 'ipeds.newid') END AS newid,
       CASE WHEN countycd = '-2' THEN NULL ELSE lib.to_geoid(countycd, 'ipeds.countycd') END AS countycd,
       instnm AS instnm,
       lib.to_text(ialias) AS ialias,
       lib.to_text(addr) AS addr,
       lib.to_text(city) AS city,
       lib.to_text(stabbr) AS stabbr,
       lib.to_text(zip) AS zip,
       lib.to_int(fips, 'ipeds.fips') AS fips,
       lib.to_int(obereg, 'ipeds.obereg') AS obereg,
       lib.to_text(chfnm) AS chfnm,
       lib.to_text(chftitle) AS chftitle,
       lib.to_text(gentele) AS gentele,
       lib.to_text(ein) AS ein,
       lib.to_text(ueis) AS ueis,
       lib.to_text(opeid) AS opeid,
       lib.to_int(opeflag, 'ipeds.opeflag') AS opeflag,
       lib.to_text(webaddr) AS webaddr,
       lib.to_text(adminurl) AS adminurl,
       lib.to_text(faidurl) AS faidurl,
       lib.to_text(applurl) AS applurl,
       lib.to_text(npricurl) AS npricurl,
       lib.to_text(veturl) AS veturl,
       lib.to_text(athurl) AS athurl,
       lib.to_text(disaurl) AS disaurl,
       lib.to_int(sector, 'ipeds.sector') AS sector,
       lib.to_int(iclevel, 'ipeds.iclevel') AS iclevel,
       lib.to_int(control, 'ipeds.control') AS control,
       lib.to_int(hloffer, 'ipeds.hloffer') AS hloffer,
       lib.to_int(ugoffer, 'ipeds.ugoffer') AS ugoffer,
       lib.to_int(groffer, 'ipeds.groffer') AS groffer,
       lib.to_int(hdegofr1, 'ipeds.hdegofr1') AS hdegofr1,
       lib.to_int(deggrant, 'ipeds.deggrant') AS deggrant,
       lib.to_int(hbcu, 'ipeds.hbcu') AS hbcu,
       lib.to_int(hospital, 'ipeds.hospital') AS hospital,
       lib.to_int(medical, 'ipeds.medical') AS medical,
       lib.to_int(tribal, 'ipeds.tribal') AS tribal,
       lib.to_int(locale, 'ipeds.locale') AS locale,
       lib.to_int(openpubl, 'ipeds.openpubl') AS openpubl,
       lib.to_text(act) AS act,
       lib.to_int(deathyr, 'ipeds.deathyr') AS deathyr,
       CASE WHEN closedat = '-2' THEN NULL ELSE lib.to_date(closedat, 'MM/DD/YYYY', 'ipeds.closedat') END AS closedat,
       lib.to_int(cyactive, 'ipeds.cyactive') AS cyactive,
       lib.to_int(postsec, 'ipeds.postsec') AS postsec,
       lib.to_int(pseflag, 'ipeds.pseflag') AS pseflag,
       lib.to_int(pset4flg, 'ipeds.pset4flg') AS pset4flg,
       lib.to_int(rptmth, 'ipeds.rptmth') AS rptmth,
       lib.to_int(instcat, 'ipeds.instcat') AS instcat,
       lib.to_int(c00carnegie, 'ipeds.c00carnegie') AS c00carnegie,
       lib.to_int(c21basic, 'ipeds.c21basic') AS c21basic,
       lib.to_int(carnegieic, 'ipeds.carnegieic') AS carnegieic,
       lib.to_int(carnegiesaec, 'ipeds.carnegiesaec') AS carnegiesaec,
       lib.to_int(carnegiersch, 'ipeds.carnegiersch') AS carnegiersch,
       lib.to_int(carnegiesize, 'ipeds.carnegiesize') AS carnegiesize,
       lib.to_int(carnegiealf, 'ipeds.carnegiealf') AS carnegiealf,
       lib.to_int(carnegieapm, 'ipeds.carnegieapm') AS carnegieapm,
       lib.to_int(carnegiegpm, 'ipeds.carnegiegpm') AS carnegiegpm,
       lib.to_int(landgrnt, 'ipeds.landgrnt') AS landgrnt,
       lib.to_int(instsize, 'ipeds.instsize') AS instsize,
       lib.to_int(f1systyp, 'ipeds.f1systyp') AS f1systyp,
       lib.to_text(f1sysnam) AS f1sysnam,
       lib.to_int(f1syscod, 'ipeds.f1syscod') AS f1syscod,
       lib.to_int(cbsa, 'ipeds.cbsa') AS cbsa,
       lib.to_int(cbsatype, 'ipeds.cbsatype') AS cbsatype,
       lib.to_int(csa, 'ipeds.csa') AS csa,
       lib.to_text(countynm) AS countynm,
       lib.to_int(cngdstcd, 'ipeds.cngdstcd') AS cngdstcd,
       lib.to_num(longitud, 'ipeds.longitud') AS longitud,
       lib.to_num(latitude, 'ipeds.latitude') AS latitude
FROM raw.ipeds_hd;
ALTER TABLE clean.ipeds ADD PRIMARY KEY (unitid);

-- State dictionary for the other sources (BFS, HUD): IPEDS has the FIPS code
-- and the abbreviation of every state and territory. IPEDS runs before them.
CREATE VIEW clean.dict_state AS
SELECT DISTINCT lpad(fips::TEXT, 2, '0') AS state_fips, stabbr::TEXT AS state_abbr
FROM clean.ipeds;
