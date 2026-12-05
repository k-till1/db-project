-- Integrate SEC Form D: clean.formd_* -> company, offering, filing, issuer,
-- relatedperson, salesrecipient, signature.

INSERT INTO offering (file_num)
SELECT DISTINCT file_num FROM clean.formd_filing WHERE file_num IS NOT NULL;

INSERT INTO filing (accession_number, file_num, filing_date, submission_type, industry_group,
                    total_offering_amount, total_amount_sold, previous_accession_number,
                    federalexemptions_items_list, sic_code, schemaversion, testorlive, over100personsflag,
                    over100issuerflag, investmentfundtype, is40act, revenuerange, aggregatenetassetvaluerange,
                    isamendment, sale_date, yettooccur, morethanoneyear, isequitytype, isdebttype,
                    isoptiontoacquiretype, issecuritytobeacquiredtype, ispooledinvestmentfundtype,
                    istenantincommontype, ismineralpropertytype, isothertype, descriptionofothertype,
                    isbusinesscombinationtrans, buscombclarificationofresp, minimuminvestmentaccepted,
                    over100recipientflag, totalremaining, salesamtclarificationofresp,
                    hasnonaccreditedinvestors, numbernonaccreditedinvestors, totalnumberalreadyinvested,
                    salescomm_dollaramount, salescomm_isestimate, findersfee_dollaramount,
                    findersfee_isestimate, finderfeeclarificationofresp, grossproceedsused_dollaramount,
                    grossproceedsused_isestimate, grossproceedsused_clarofresp, authorizedrepresentative,
                    filing_time, total_offering_amount_indefinite, totalremaining_indefinite)
SELECT accession_number, file_num, filing_date, submission_type, industry_group,
       total_offering_amount, total_amount_sold, previous_accession_number,
       federalexemptions_items_list, sic_code, schemaversion, testorlive, over100personsflag,
       over100issuerflag, investmentfundtype, is40act, revenuerange, aggregatenetassetvaluerange,
       isamendment, sale_date, yettooccur, morethanoneyear, isequitytype, isdebttype,
       isoptiontoacquiretype, issecuritytobeacquiredtype, ispooledinvestmentfundtype,
       istenantincommontype, ismineralpropertytype, isothertype, descriptionofothertype,
       isbusinesscombinationtrans, buscombclarificationofresp, minimuminvestmentaccepted,
       over100recipientflag, totalremaining, salesamtclarificationofresp,
       hasnonaccreditedinvestors, numbernonaccreditedinvestors, totalnumberalreadyinvested,
       salescomm_dollaramount, salescomm_isestimate, findersfee_dollaramount,
       findersfee_isestimate, finderfeeclarificationofresp, grossproceedsused_dollaramount,
       grossproceedsused_isestimate, grossproceedsused_clarofresp, authorizedrepresentative,
       filing_time, total_offering_amount_indefinite, totalremaining_indefinite
FROM clean.formd_filing;

INSERT INTO company (cik) SELECT DISTINCT cik FROM clean.formd_issuer;

INSERT INTO issuer
SELECT accession_number, issuer_seq_key, cik, zip, zipcode, is_primaryissuer_flag, entityname,
       entitytype, entitytypeotherdesc, issuer_previousname_1, issuer_previousname_2,
       issuer_previousname_3, edgar_previousname_1, edgar_previousname_2, edgar_previousname_3,
       street1, street2, city, stateorcountry, stateorcountrydescription, issuerphonenumber,
       jurisdictionofinc, yearofinc_timespan_choice, yearofinc_value_entered
FROM clean.formd_issuer;

INSERT INTO relatedperson
SELECT accession_number, person_seq_key, first_name, middlename, last_name, relationship_1,
       relationship_2, relationship_3, relationshipclarification, street1, street2, city,
       stateorcountry, stateorcountrydescription, zipcode
FROM clean.formd_relatedperson;

INSERT INTO salesrecipient
SELECT accession_number, recipient_seq_key, recipientname, recipientcrdnumber, associatedbdname,
       associatedbdcrdnumber, street1, street2, city, stateorcountry, stateorcountrydescription,
       zipcode, foreignsolicitation, states_or_value_list, descriptions_list
FROM clean.formd_recipient;

INSERT INTO signature
SELECT accession_number, signature_seq_key, signer_name, issuername, signaturename,
       signaturetitle, signaturedate
FROM clean.formd_signature;
