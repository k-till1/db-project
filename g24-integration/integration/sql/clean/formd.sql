-- Clean SEC Form D: raw.formd_* -> clean.formd_filing, formd_issuer, formd_relatedperson,
-- formd_recipient, formd_signature,
-- plus clean.formd_city_check for the city rules.
-- Format repairs (standardization): two date formats (FD-01), YES/NO and true/false
-- (FD-03), 'Indefinite' -> NULL + flag (FD-05), trim (FD-06), ZIP+4 -> ZIP5 (FD-07).
-- SUBMISSION and OFFERING are 1:1 (rule FD-32), so the join loses no row.

DROP TABLE IF EXISTS clean.formd_filing;
CREATE TABLE clean.formd_filing AS
SELECT s.file_id, s.row_no, o.file_id AS offering_file_id, o.row_no AS offering_row_no,
       s.accessionnumber AS accession_number,
       lib.to_text(s.file_num) AS file_num,
       CASE WHEN s.filing_date LIKE '% %'  -- contains a space = date with time
            THEN lib.to_date(split_part(s.filing_date, ' ', 1), 'YYYY-MM-DD', 'formd.filing_date')
            ELSE lib.to_date(s.filing_date, 'DD-MON-YYYY', 'formd.filing_date') END AS filing_date,
       s.submissiontype AS submission_type,
       lib.to_text(o.industrygrouptype) AS industry_group,
       CASE WHEN lower(btrim(o.totalofferingamount)) = 'indefinite' THEN NULL
            ELSE lib.to_num(o.totalofferingamount, 'formd.totalofferingamount') END AS total_offering_amount,
       lib.to_num(o.totalamountsold, 'formd.totalamountsold') AS total_amount_sold,
       lib.to_text(o.previousaccessionnumber) AS previous_accession_number,
       lib.to_text(o.federalexemptions_items_list) AS federalexemptions_items_list,
       lib.to_text(s.sic_code) AS sic_code,
       lib.to_text(s.schemaversion) AS schemaversion,
       lib.to_text(s.testorlive) AS testorlive,
       lib.to_bool(s.over100personsflag, 'formd.over100personsflag') AS over100personsflag,
       lib.to_bool(s.over100issuerflag, 'formd.over100issuerflag') AS over100issuerflag,
       lib.to_text(o.investmentfundtype) AS investmentfundtype,
       lib.to_bool(o.is40act, 'formd.is40act') AS is40act,
       lib.to_text(o.revenuerange) AS revenuerange,
       lib.to_text(o.aggregatenetassetvaluerange) AS aggregatenetassetvaluerange,
       lib.to_bool(o.isamendment, 'formd.isamendment') AS isamendment,
       lib.to_date(o.sale_date, 'YYYY-MM-DD', 'formd.sale_date') AS sale_date,
       lib.to_bool(o.yettooccur, 'formd.yettooccur') AS yettooccur,
       lib.to_bool(o.morethanoneyear, 'formd.morethanoneyear') AS morethanoneyear,
       lib.to_bool(o.isequitytype, 'formd.isequitytype') AS isequitytype,
       lib.to_bool(o.isdebttype, 'formd.isdebttype') AS isdebttype,
       lib.to_bool(o.isoptiontoacquiretype, 'formd.isoptiontoacquiretype') AS isoptiontoacquiretype,
       lib.to_bool(o.issecuritytobeacquiredtype, 'formd.issecuritytobeacquiredtype') AS issecuritytobeacquiredtype,
       lib.to_bool(o.ispooledinvestmentfundtype, 'formd.ispooledinvestmentfundtype') AS ispooledinvestmentfundtype,
       lib.to_bool(o.istenantincommontype, 'formd.istenantincommontype') AS istenantincommontype,
       lib.to_bool(o.ismineralpropertytype, 'formd.ismineralpropertytype') AS ismineralpropertytype,
       lib.to_bool(o.isothertype, 'formd.isothertype') AS isothertype,
       lib.to_text(o.descriptionofothertype) AS descriptionofothertype,
       lib.to_bool(o.isbusinesscombinationtrans, 'formd.isbusinesscombinationtrans') AS isbusinesscombinationtrans,
       lib.to_text(o.buscombclarificationofresp) AS buscombclarificationofresp,
       lib.to_num(o.minimuminvestmentaccepted, 'formd.minimuminvestmentaccepted') AS minimuminvestmentaccepted,
       lib.to_bool(o.over100recipientflag, 'formd.over100recipientflag') AS over100recipientflag,
       CASE WHEN lower(btrim(o.totalremaining)) = 'indefinite' THEN NULL
            ELSE lib.to_num(o.totalremaining, 'formd.totalremaining') END AS totalremaining,
       lib.to_text(o.salesamtclarificationofresp) AS salesamtclarificationofresp,
       lib.to_bool(o.hasnonaccreditedinvestors, 'formd.hasnonaccreditedinvestors') AS hasnonaccreditedinvestors,
       lib.to_int(o.numbernonaccreditedinvestors, 'formd.numbernonaccreditedinvestors') AS numbernonaccreditedinvestors,
       lib.to_int(o.totalnumberalreadyinvested, 'formd.totalnumberalreadyinvested') AS totalnumberalreadyinvested,
       lib.to_num(o.salescomm_dollaramount, 'formd.salescomm_dollaramount') AS salescomm_dollaramount,
       lib.to_bool(o.salescomm_isestimate, 'formd.salescomm_isestimate') AS salescomm_isestimate,
       lib.to_num(o.findersfee_dollaramount, 'formd.findersfee_dollaramount') AS findersfee_dollaramount,
       lib.to_bool(o.findersfee_isestimate, 'formd.findersfee_isestimate') AS findersfee_isestimate,
       lib.to_text(o.finderfeeclarificationofresp) AS finderfeeclarificationofresp,
       lib.to_num(o.grossproceedsused_dollaramount, 'formd.grossproceedsused_dollaramount') AS grossproceedsused_dollaramount,
       lib.to_bool(o.grossproceedsused_isestimate, 'formd.grossproceedsused_isestimate') AS grossproceedsused_isestimate,
       lib.to_text(o.grossproceedsused_clarofresp) AS grossproceedsused_clarofresp,
       lib.to_bool(o.authorizedrepresentative, 'formd.authorizedrepresentative') AS authorizedrepresentative,
       CASE WHEN s.filing_date LIKE '% %'  -- contains a space = date with time
            THEN lib.to_time(split_part(s.filing_date, ' ', 2), 'formd.filing_date') END AS filing_time,
       coalesce(lower(btrim(o.totalofferingamount)) = 'indefinite', FALSE) AS total_offering_amount_indefinite,
       coalesce(lower(btrim(o.totalremaining)) = 'indefinite', FALSE) AS totalremaining_indefinite
FROM raw.formd_submission s
JOIN raw.formd_offering o USING (accessionnumber);
CREATE INDEX ON clean.formd_filing (accession_number);

-- zip5: first 5 digits of 12345, 12345-6789, 123456789, 12345 6789 (decision 4), US issuers only.
-- zip:  zip5 if HUD knows it (dictionary look-up, FD-09), else NULL. Raw value stays in zipcode.
-- us, city_std, street_std: only for the rules, not integrated.
DROP TABLE IF EXISTS clean.formd_issuer CASCADE;
CREATE TABLE clean.formd_issuer AS
WITH i AS (
    SELECT r.*, btrim(r.stateorcountry) IN (SELECT state_abbr FROM clean.dict_state) AS us
    FROM raw.formd_issuers r)
SELECT i.file_id, i.row_no,
       i.accessionnumber AS accession_number,
       lib.to_int(i.issuer_seq_key, 'formd.issuer_seq_key') AS issuer_seq_key,
       lib.to_int(i.cik, 'formd.cik') AS cik,
       z.zip5,
       CASE WHEN z.zip5 IN (SELECT zip FROM clean.dict_zip) THEN z.zip5 END AS zip,
       lib.to_text(i.zipcode) AS zipcode,
       lib.to_bool(i.is_primaryissuer_flag, 'formd.is_primaryissuer_flag') AS is_primaryissuer_flag,
       lib.to_text(i.entityname) AS entityname,
       lib.to_text(i.entitytype) AS entitytype,
       lib.to_text(i.entitytypeotherdesc) AS entitytypeotherdesc,
       lib.to_text(i.issuer_previousname_1) AS issuer_previousname_1,
       lib.to_text(i.issuer_previousname_2) AS issuer_previousname_2,
       lib.to_text(i.issuer_previousname_3) AS issuer_previousname_3,
       lib.to_text(i.edgar_previousname_1) AS edgar_previousname_1,
       lib.to_text(i.edgar_previousname_2) AS edgar_previousname_2,
       lib.to_text(i.edgar_previousname_3) AS edgar_previousname_3,
       lib.to_text(i.street1) AS street1,
       lib.to_text(i.street2) AS street2,
       lib.to_text(i.city) AS city,
       lib.to_text(i.stateorcountry) AS stateorcountry,
       lib.to_text(i.stateorcountrydescription) AS stateorcountrydescription,
       lib.to_text(i.issuerphonenumber) AS issuerphonenumber,
       lib.to_text(i.jurisdictionofinc) AS jurisdictionofinc,
       lib.to_text(i.yearofinc_timespan_choice) AS yearofinc_timespan_choice,
       lib.to_text(i.yearofinc_value_entered) AS yearofinc_value_entered,
       i.us,
       lib.std_city(i.city) AS city_std,
       lib.std_name(i.street1) AS street_std
FROM i
CROSS JOIN LATERAL (SELECT CASE WHEN i.us AND btrim(i.zipcode) ~ '^[0-9]{5}([- ]?[0-9]{4})?$'  -- 5-digit ZIP, optional ZIP+4
                                THEN left(btrim(i.zipcode), 5) END AS zip5) z;
CREATE INDEX ON clean.formd_issuer (zip5);
CREATE INDEX ON clean.formd_issuer (accession_number);

DROP TABLE IF EXISTS clean.formd_relatedperson;
CREATE TABLE clean.formd_relatedperson AS
SELECT file_id, row_no, accessionnumber AS accession_number,
       lib.to_int(relatedperson_seq_key, 'formd.relatedperson_seq_key') AS person_seq_key,
       lib.to_text(firstname) AS first_name, lib.to_text(middlename) AS middlename,
       lib.to_text(lastname) AS last_name,
       lib.to_text(relationship_1) AS relationship_1, lib.to_text(relationship_2) AS relationship_2,
       lib.to_text(relationship_3) AS relationship_3,
       lib.to_text(relationshipclarification) AS relationshipclarification,
       lib.to_text(street1) AS street1, lib.to_text(street2) AS street2, lib.to_text(city) AS city,
       lib.to_text(stateorcountry) AS stateorcountry,
       lib.to_text(stateorcountrydescription) AS stateorcountrydescription,
       lib.to_text(zipcode) AS zipcode
FROM raw.formd_relatedpersons;

DROP TABLE IF EXISTS clean.formd_recipient;
CREATE TABLE clean.formd_recipient AS
SELECT file_id, row_no, accessionnumber AS accession_number,
       lib.to_int(recipient_seq_key, 'formd.recipient_seq_key') AS recipient_seq_key,
       lib.to_text(recipientname) AS recipientname, lib.to_text(recipientcrdnumber) AS recipientcrdnumber,
       lib.to_text(associatedbdname) AS associatedbdname,
       lib.to_text(associatedbdcrdnumber) AS associatedbdcrdnumber,
       lib.to_text(street1) AS street1, lib.to_text(street2) AS street2, lib.to_text(city) AS city,
       lib.to_text(stateorcountry) AS stateorcountry,
       lib.to_text(stateorcountrydescription) AS stateorcountrydescription,
       lib.to_text(zipcode) AS zipcode,
       lib.to_bool(foreignsolicitation, 'formd.foreignsolicitation') AS foreignsolicitation,
       lib.to_text(states_or_value_list) AS states_or_value_list,
       lib.to_text(descriptions_list) AS descriptions_list
FROM raw.formd_recipients;

DROP TABLE IF EXISTS clean.formd_signature;
CREATE TABLE clean.formd_signature AS
SELECT file_id, row_no, accessionnumber AS accession_number,
       lib.to_int(signature_seq_key, 'formd.signature_seq_key') AS signature_seq_key,
       lib.to_text(nameofsigner) AS signer_name, lib.to_text(issuername) AS issuername,
       lib.to_text(signaturename) AS signaturename, lib.to_text(signaturetitle) AS signaturetitle,
       lib.to_date(signaturedate, 'YYYY-MM-DD', 'formd.signaturedate') AS signaturedate
FROM raw.formd_signatures;
CREATE INDEX ON clean.formd_relatedperson (accession_number);
CREATE INDEX ON clean.formd_recipient (accession_number);
CREATE INDEX ON clean.formd_signature (accession_number);
ANALYZE clean.formd_filing, clean.formd_issuer, clean.formd_relatedperson,
        clean.formd_recipient, clean.formd_signature;

-- City check (FD-11 to FD-13): issuer city vs the HUD cities of its ZIP (any quarter),
-- both standardized. Only mismatches. best_city = nearest HUD city by Levenshtein.
DROP TABLE IF EXISTS clean.formd_city_check;
CREATE TABLE clean.formd_city_check AS
WITH hud_city AS (SELECT DISTINCT zip, lib.std_city(city) AS city FROM clean.dict_zip_city),
mismatch AS (
    SELECT i.* FROM clean.formd_issuer i
    WHERE i.city_std IS NOT NULL
      AND EXISTS (SELECT 1 FROM hud_city h WHERE h.zip = i.zip5)
      AND NOT EXISTS (SELECT 1 FROM hud_city h WHERE h.zip = i.zip5 AND h.city = i.city_std))
SELECT m.file_id, m.row_no, m.accession_number, m.zip5, m.city, m.city_std,
       b.city AS best_city, b.lev, lib.soundex(m.city_std) = lib.soundex(b.city) AS same_soundex
FROM mismatch m
CROSS JOIN LATERAL (SELECT h.city, lib.levenshtein(m.city_std, h.city) AS lev
                    FROM hud_city h WHERE h.zip = m.zip5
                    ORDER BY 2, 1 LIMIT 1) b;
