-- SEC Form D: staging.formd_* -> company, offering, filing, issuer,
-- relatedperson, salesrecipient, signature.

-- FORMDSUBMISSION and OFFERING describe the same filing (1:1 on the
-- accession number). Both are merged into filing, so check this first.
SELECT clean.assert_zero((SELECT count(*) FROM staging.formd_submission s
                          FULL JOIN staging.formd_offering o USING (accessionnumber)
                          WHERE s.accessionnumber IS NULL OR o.accessionnumber IS NULL),
                         'FORMDSUBMISSION and OFFERING are not 1:1');

-- FILE_NUM has trailing spaces in the TSV, clean.to_text trims them.
INSERT INTO offering (file_num)
SELECT DISTINCT clean.to_text(file_num) FROM staging.formd_submission
WHERE NOT clean.blank(file_num);

-- 'Indefinite' is a valid answer for the offering amount and the remaining
-- amount. The number becomes NULL and the _indefinite flag keeps the answer.
INSERT INTO filing
SELECT s.accessionnumber,
       clean.to_text(s.file_num),
       -- two formats: '2008-09-17 10:14:28' up to 2020 Q2, '01-APR-2021' after
       CASE WHEN s.filing_date LIKE '% %'
            THEN clean.to_date(split_part(s.filing_date, ' ', 1), 'YYYY-MM-DD', 'formd.filing_date')
            ELSE clean.to_date(s.filing_date, 'DD-MON-YYYY', 'formd.filing_date') END,
       s.submissiontype,
       clean.to_text(o.industrygrouptype),
       CASE WHEN lower(btrim(o.totalofferingamount)) = 'indefinite' THEN NULL
            ELSE clean.to_num(o.totalofferingamount, 'formd.totalofferingamount') END,
       clean.to_num(o.totalamountsold, 'formd.totalamountsold'),
       clean.to_text(o.previousaccessionnumber),
       clean.to_text(o.federalexemptions_items_list),
       clean.to_text(s.sic_code),
       clean.to_text(s.schemaversion),
       clean.to_text(s.testorlive),
       clean.to_bool(s.over100personsflag, 'formd.over100personsflag'),
       clean.to_bool(s.over100issuerflag, 'formd.over100issuerflag'),
       clean.to_text(o.investmentfundtype),
       clean.to_bool(o.is40act, 'formd.is40act'),
       clean.to_text(o.revenuerange),
       clean.to_text(o.aggregatenetassetvaluerange),
       clean.to_bool(o.isamendment, 'formd.isamendment'),
       clean.to_date(o.sale_date, 'YYYY-MM-DD', 'formd.sale_date'),
       clean.to_bool(o.yettooccur, 'formd.yettooccur'),
       clean.to_bool(o.morethanoneyear, 'formd.morethanoneyear'),
       clean.to_bool(o.isequitytype, 'formd.isequitytype'),
       clean.to_bool(o.isdebttype, 'formd.isdebttype'),
       clean.to_bool(o.isoptiontoacquiretype, 'formd.isoptiontoacquiretype'),
       clean.to_bool(o.issecuritytobeacquiredtype, 'formd.issecuritytobeacquiredtype'),
       clean.to_bool(o.ispooledinvestmentfundtype, 'formd.ispooledinvestmentfundtype'),
       clean.to_bool(o.istenantincommontype, 'formd.istenantincommontype'),
       clean.to_bool(o.ismineralpropertytype, 'formd.ismineralpropertytype'),
       clean.to_bool(o.isothertype, 'formd.isothertype'),
       clean.to_text(o.descriptionofothertype),
       clean.to_bool(o.isbusinesscombinationtrans, 'formd.isbusinesscombinationtrans'),
       clean.to_text(o.buscombclarificationofresp),
       clean.to_num(o.minimuminvestmentaccepted, 'formd.minimuminvestmentaccepted'),
       clean.to_bool(o.over100recipientflag, 'formd.over100recipientflag'),
       CASE WHEN lower(btrim(o.totalremaining)) = 'indefinite' THEN NULL
            ELSE clean.to_num(o.totalremaining, 'formd.totalremaining') END,
       clean.to_text(o.salesamtclarificationofresp),
       clean.to_bool(o.hasnonaccreditedinvestors, 'formd.hasnonaccreditedinvestors'),
       clean.to_int(o.numbernonaccreditedinvestors, 'formd.numbernonaccreditedinvestors'),
       clean.to_int(o.totalnumberalreadyinvested, 'formd.totalnumberalreadyinvested'),
       clean.to_num(o.salescomm_dollaramount, 'formd.salescomm_dollaramount'),
       clean.to_bool(o.salescomm_isestimate, 'formd.salescomm_isestimate'),
       clean.to_num(o.findersfee_dollaramount, 'formd.findersfee_dollaramount'),
       clean.to_bool(o.findersfee_isestimate, 'formd.findersfee_isestimate'),
       clean.to_text(o.finderfeeclarificationofresp),
       clean.to_num(o.grossproceedsused_dollaramount, 'formd.grossproceedsused_dollaramount'),
       clean.to_bool(o.grossproceedsused_isestimate, 'formd.grossproceedsused_isestimate'),
       clean.to_text(o.grossproceedsused_clarofresp),
       clean.to_bool(o.authorizedrepresentative, 'formd.authorizedrepresentative'),
       -- MS2 additions: time of filing and the two 'Indefinite' answers
       CASE WHEN s.filing_date LIKE '% %'
            THEN clean.to_time(split_part(s.filing_date, ' ', 2), 'formd.filing_date') END,
       coalesce(lower(btrim(o.totalofferingamount)) = 'indefinite', FALSE),
       coalesce(lower(btrim(o.totalremaining)) = 'indefinite', FALSE)
FROM staging.formd_submission s
JOIN staging.formd_offering o USING (accessionnumber);

INSERT INTO company (cik)
SELECT DISTINCT clean.to_int(cik, 'formd.cik') FROM staging.formd_issuers;

-- zip: the issuer ZIP code reduced to 5 digits, only if the issuer is in a
-- US state or territory (stateorcountry is one of our state abbreviations),
-- the code has the form 12345 or 12345-6789, and HUD knows the ZIP.
-- Everything else (foreign issuers, malformed codes) gives NULL, the raw
-- value stays in zipcode.
INSERT INTO issuer
SELECT i.accessionnumber,
       clean.to_int(i.issuer_seq_key, 'formd.issuer_seq_key'),
       clean.to_int(i.cik, 'formd.cik'),
       z.zip,
       clean.to_text(i.zipcode),
       clean.to_bool(i.is_primaryissuer_flag, 'formd.is_primaryissuer_flag'),
       clean.to_text(i.entityname),
       clean.to_text(i.entitytype),
       clean.to_text(i.entitytypeotherdesc),
       clean.to_text(i.issuer_previousname_1),
       clean.to_text(i.issuer_previousname_2),
       clean.to_text(i.issuer_previousname_3),
       clean.to_text(i.edgar_previousname_1),
       clean.to_text(i.edgar_previousname_2),
       clean.to_text(i.edgar_previousname_3),
       clean.to_text(i.street1),
       clean.to_text(i.street2),
       clean.to_text(i.city),
       clean.to_text(i.stateorcountry),
       clean.to_text(i.stateorcountrydescription),
       clean.to_text(i.issuerphonenumber),
       clean.to_text(i.jurisdictionofinc),
       clean.to_text(i.yearofinc_timespan_choice),
       clean.to_text(i.yearofinc_value_entered)
FROM staging.formd_issuers i
LEFT JOIN zipcode z
       ON z.zip = left(btrim(i.zipcode), 5)
      AND btrim(i.zipcode) ~ '^[0-9]{5}(-?[0-9]{4})?$'
      AND btrim(i.stateorcountry) IN (SELECT state_abbr FROM state);

INSERT INTO relatedperson
SELECT accessionnumber,
       clean.to_int(relatedperson_seq_key, 'formd.relatedperson_seq_key'),
       clean.to_text(firstname), clean.to_text(middlename), clean.to_text(lastname),
       clean.to_text(relationship_1), clean.to_text(relationship_2), clean.to_text(relationship_3),
       clean.to_text(relationshipclarification),
       clean.to_text(street1), clean.to_text(street2), clean.to_text(city),
       clean.to_text(stateorcountry), clean.to_text(stateorcountrydescription),
       clean.to_text(zipcode)
FROM staging.formd_relatedpersons;

INSERT INTO salesrecipient
SELECT accessionnumber,
       clean.to_int(recipient_seq_key, 'formd.recipient_seq_key'),
       clean.to_text(recipientname), clean.to_text(recipientcrdnumber),
       clean.to_text(associatedbdname), clean.to_text(associatedbdcrdnumber),
       clean.to_text(street1), clean.to_text(street2), clean.to_text(city),
       clean.to_text(stateorcountry), clean.to_text(stateorcountrydescription),
       clean.to_text(zipcode),
       clean.to_bool(foreignsolicitation, 'formd.foreignsolicitation'),
       clean.to_text(states_or_value_list), clean.to_text(descriptions_list)
FROM staging.formd_recipients;

INSERT INTO signature
SELECT accessionnumber,
       clean.to_int(signature_seq_key, 'formd.signature_seq_key'),
       clean.to_text(nameofsigner), clean.to_text(issuername),
       clean.to_text(signaturename), clean.to_text(signaturetitle),
       clean.to_date(signaturedate, 'YYYY-MM-DD', 'formd.signaturedate')
FROM staging.formd_signatures;
