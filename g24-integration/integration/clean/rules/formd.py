"""Clean rules for SEC Form D (clean tables: sql/clean/formd.sql)."""
from clean.rules.base import NO_ROW, Rule

RULES = [
    Rule("FD-01", "formd", "raw", "filing_date", "3-69, 3-71", "non-standardized values", "interpretability", "standardize",
         "Two date formats: YYYY-MM-DD HH:MM:SS up to 2020 Q2, then DD-MON-YYYY. Both become DATE, time in filing_time. Counts DD-MON-YYYY.",
         "SELECT file_id, row_no, accessionnumber AS item, filing_date AS value FROM raw.formd_submission "
         "WHERE filing_date ~ '^[0-9]{2}-[A-Za-z]{3}-[0-9]{4}$'", 359599, "clean/formd.sql lib.to_date", 'SELECT file_id, row_no FROM clean.formd_filing WHERE filing_date IS NULL', False),
    Rule("FD-02", "formd", "raw", "filing_date", "3-88", "accuracy", "syntactic accuracy", "flag",
         "filing_date has one of the two known formats",
         "SELECT file_id, row_no, accessionnumber AS item, filing_date AS value FROM raw.formd_submission "
         "WHERE filing_date !~ '^[0-9]{2}-[A-Za-z]{3}-[0-9]{4}$' "
         "AND filing_date !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$'", 0),
    Rule("FD-03", "formd", "raw", "is_primaryissuer_flag", "3-69, 3-71", "non-standardized values", "interpretability", "standardize",
         "Booleans as YES/NO here, true/false elsewhere. Both become BOOLEAN.",
         "SELECT file_id, row_no, accessionnumber AS item, is_primaryissuer_flag AS value FROM raw.formd_issuers "
         "WHERE upper(btrim(is_primaryissuer_flag)) IN ('YES', 'NO')", 790868, "clean/formd.sql lib.to_bool", 'SELECT file_id, row_no FROM clean.formd_issuer WHERE is_primaryissuer_flag IS NULL', False),
    Rule("FD-04", "formd", "raw", "Form D flags", "3-88, 3-96", "accuracy", "syntactic accuracy", "flag",
         "Every flag of OFFERING and SUBMISSION is true, false or empty",
         """SELECT file_id, row_no, accessionnumber || ' ' || v.col AS item, v.val AS value
            FROM (SELECT o.file_id, o.row_no, o.accessionnumber, o.is40act, o.isamendment, o.yettooccur, o.morethanoneyear,
                         o.isequitytype, o.isdebttype, o.isoptiontoacquiretype, o.issecuritytobeacquiredtype,
                         o.ispooledinvestmentfundtype, o.istenantincommontype, o.ismineralpropertytype, o.isothertype,
                         o.isbusinesscombinationtrans, o.over100recipientflag, o.hasnonaccreditedinvestors,
                         o.salescomm_isestimate, o.findersfee_isestimate, o.grossproceedsused_isestimate,
                         o.authorizedrepresentative, s.over100personsflag, s.over100issuerflag
                  FROM raw.formd_offering o JOIN raw.formd_submission s USING (accessionnumber)) f
            CROSS JOIN LATERAL (VALUES ('is40act', is40act), ('isamendment', isamendment), ('yettooccur', yettooccur),
                ('morethanoneyear', morethanoneyear), ('isequitytype', isequitytype), ('isdebttype', isdebttype),
                ('isoptiontoacquiretype', isoptiontoacquiretype), ('issecuritytobeacquiredtype', issecuritytobeacquiredtype),
                ('ispooledinvestmentfundtype', ispooledinvestmentfundtype), ('istenantincommontype', istenantincommontype),
                ('ismineralpropertytype', ismineralpropertytype), ('isothertype', isothertype),
                ('isbusinesscombinationtrans', isbusinesscombinationtrans), ('over100recipientflag', over100recipientflag),
                ('hasnonaccreditedinvestors', hasnonaccreditedinvestors), ('salescomm_isestimate', salescomm_isestimate),
                ('findersfee_isestimate', findersfee_isestimate), ('grossproceedsused_isestimate', grossproceedsused_isestimate),
                ('authorizedrepresentative', authorizedrepresentative), ('over100personsflag', over100personsflag),
                ('over100issuerflag', over100issuerflag)) v(col, val)
            WHERE btrim(coalesce(v.val, '')) <> '' AND lower(btrim(v.val)) NOT IN ('true', 'false')""", 0),
    Rule("FD-05", "formd", "raw", "totalofferingamount, totalremaining", "3-69", "non-standardized values", "interpretability", "standardize",
         "Indefinite instead of an amount. Becomes NULL plus the flag *_indefinite.",
         """SELECT file_id, row_no, accessionnumber AS item, concat_ws(' / ', totalofferingamount, totalremaining) AS value
            FROM raw.formd_offering
            WHERE lower(btrim(totalofferingamount)) = 'indefinite' OR lower(btrim(totalremaining)) = 'indefinite'""",
         330633, "clean/formd.sql", 'SELECT file_id, row_no FROM clean.formd_filing WHERE (total_offering_amount_indefinite AND total_offering_amount IS NOT NULL) OR (totalremaining_indefinite AND totalremaining IS NOT NULL)', False),
    Rule("FD-06", "formd", "raw", "file_num", "3-71", "non-standardized values", "syntactic accuracy", "standardize",
         "file_num has leading or trailing spaces. Trimmed.",
         "SELECT file_id, row_no, accessionnumber AS item, file_num AS value FROM raw.formd_submission "
         "WHERE file_num <> btrim(file_num)", 778965, "clean/formd.sql lib.to_text", 'SELECT file_id, row_no FROM clean.formd_filing WHERE file_num <> btrim(file_num)', False),
    Rule("FD-07", "formd", "clean", "zipcode (issuer)", "3-69, 3-71", "non-standardized values", "interpretability", "standardize",
         "ZIP+4 of a US issuer (12345-6789, 123456789, 12345 6789) becomes ZIP5 (decision 4). Raw value kept in zipcode.",
         "SELECT file_id, row_no, accession_number AS item, zipcode AS value FROM clean.formd_issuer "
         "WHERE us AND zipcode ~ '^[0-9]{5}[- ]?[0-9]{4}$'", 12261, "clean/formd.sql", "SELECT file_id, row_no FROM clean.formd_issuer WHERE zip !~ '^[0-9]{5}$'", False),
    Rule("FD-08", "formd", "clean", "zipcode (issuer)", "3-69, 3-88", "accuracy", "syntactic accuracy", "flag",
         "Malformed ZIP of a US issuer. Flagged, not repaired (6 digit codes: FD-31).",
         "SELECT file_id, row_no, accession_number AS item, zipcode AS value FROM clean.formd_issuer "
         "WHERE us AND coalesce(btrim(zipcode), '') !~ '^[0-9]{5}([- ]?[0-9]{4})?$'", 976),
    Rule("FD-09", "formd", "clean", "zipcode (issuer)", "3-72, 3-96", "accuracy", "syntactic accuracy", "flag",
         "Well formed ZIP of a US issuer not in HUD. zip stays NULL.",
         "SELECT file_id, row_no, accession_number AS item, zipcode AS value FROM clean.formd_issuer "
         "WHERE us AND zip5 IS NOT NULL AND zip5 NOT IN (SELECT zip FROM clean.dict_zip)", 1284),
    Rule("FD-10", "formd", "clean", "stateorcountry (issuer)", "3-72, 3-65", "consistency", "consistency", "flag",
         "Issuer state equals the HUD state of its ZIP",
         """SELECT i.file_id, i.row_no, i.accession_number || ' zip ' || i.zip5 AS item,
                   i.stateorcountry || ' vs HUD ' || z.state AS value
            FROM clean.formd_issuer i JOIN clean.dict_zip z ON z.zip = i.zip5
            WHERE i.us AND z.state IS NOT NULL AND i.stateorcountry <> z.state""", 1058),
    Rule("FD-11", "formd", "clean", "city (issuer)", "3-71, 3-72, 3-77", "accuracy", "syntactic accuracy", "flag",
         "City not among the HUD cities of its ZIP, Levenshtein 1 or 2 to one (typo, spacing). Candidate only.",
         "SELECT file_id, row_no, accession_number || ' zip ' || zip5 || ' HUD: ' || best_city AS item, "
         "city || ' (Levenshtein ' || lev || ')' AS value FROM clean.formd_city_check WHERE lev <= 2", 2686),
    Rule("FD-12", "formd", "clean", "city (issuer)", "3-72, 3-75, 3-76", "accuracy", "syntactic accuracy", "flag",
         "As FD-11, Levenshtein above 2 but same Soundex (phonetic variant)",
         "SELECT file_id, row_no, accession_number || ' zip ' || zip5 || ' HUD: ' || best_city AS item, "
         "city AS value FROM clean.formd_city_check WHERE lev > 2 AND same_soundex", 2075),
    Rule("FD-13", "formd", "clean", "city (issuer)", "3-72, 3-88", "consistency", "semantic accuracy", "flag",
         "As FD-11, no similar HUD city (other place name or wrong ZIP). Reported only.",
         "SELECT file_id, row_no, accession_number || ' zip ' || zip5 || ' HUD: ' || best_city AS item, "
         "city AS value FROM clean.formd_city_check WHERE lev > 2 AND NOT same_soundex", 30233),
    Rule("FD-14", "formd", "clean", "dollar amounts", "3-96", "accuracy", "syntactic accuracy", "flag",
         "Every dollar amount >= 0",
         """SELECT file_id, row_no, accession_number AS item, 'negative amount' AS value FROM clean.formd_filing
            WHERE total_offering_amount < 0 OR total_amount_sold < 0 OR totalremaining < 0 OR minimuminvestmentaccepted < 0
               OR salescomm_dollaramount < 0 OR findersfee_dollaramount < 0 OR grossproceedsused_dollaramount < 0""", 0),
    Rule("FD-15", "formd", "clean", "yearofinc_value_entered", "3-96", "accuracy", "syntactic accuracy", "flag",
         "Year of incorporation between filing year - 5 and filing year",
         """SELECT i.file_id, i.row_no, i.accession_number || ' filed ' || f.filing_date AS item, i.yearofinc_value_entered AS value
            FROM clean.formd_issuer i JOIN clean.formd_filing f USING (accession_number)
            WHERE btrim(i.yearofinc_value_entered) <> ''
              AND (btrim(i.yearofinc_value_entered) !~ '^[0-9]{4}$'
                   OR btrim(i.yearofinc_value_entered)::INT NOT BETWEEN extract(YEAR FROM f.filing_date) - 5
                                                                AND extract(YEAR FROM f.filing_date))""", 12),
    Rule("FD-16", "formd", "clean", "yearofinc_timespan_choice, yearofinc_value_entered", "3-91", "consistency", "consistency", "flag",
         "A year is entered if and only if the choice is withinFiveYears",
         """SELECT file_id, row_no, accession_number AS item, coalesce(yearofinc_timespan_choice, '') || ' / ' || coalesce(yearofinc_value_entered, '') AS value
            FROM clean.formd_issuer
            WHERE (coalesce(yearofinc_timespan_choice, '') = 'withinFiveYears') <> (btrim(coalesce(yearofinc_value_entered, '')) <> '')""", 520),
    Rule("FD-17", "formd", "clean", "sale_date", "3-96", "accuracy", "semantic accuracy", "flag",
         "Date of first sale not after the filing date",
         "SELECT file_id, row_no, accession_number || ' filed ' || filing_date AS item, sale_date::TEXT AS value "
         "FROM clean.formd_filing WHERE sale_date > filing_date", 21),
    Rule("FD-18", "formd", "clean", "sale_date", "3-96", "accuracy", "semantic accuracy", "flag",
         "Date of first sale not before 1900",
         "SELECT file_id, row_no, accession_number AS item, sale_date::TEXT AS value FROM clean.formd_filing "
         "WHERE sale_date < '1900-01-01'", 1),
    Rule("FD-19", "formd", "clean", "numbernonaccreditedinvestors", "3-91, 3-96", "consistency", "consistency", "flag",
         "Non-accredited investors <= all investors",
         "SELECT file_id, row_no, accession_number AS item, numbernonaccreditedinvestors || ' > ' || totalnumberalreadyinvested AS value "
         "FROM clean.formd_filing WHERE numbernonaccreditedinvestors > totalnumberalreadyinvested", 666),
    Rule("FD-20", "formd", "clean", "hasnonaccreditedinvestors", "3-91", "consistency", "consistency", "flag",
         "hasnonaccreditedinvestors false implies the number is empty or 0",
         "SELECT file_id, row_no, accession_number AS item, numbernonaccreditedinvestors::TEXT AS value "
         "FROM clean.formd_filing WHERE NOT hasnonaccreditedinvestors AND numbernonaccreditedinvestors > 0", 5),
    Rule("FD-21", "formd", "clean", "is_primaryissuer_flag", "3-91, ch. 4", "consistency", "consistency", "flag",
         "Exactly one primary issuer per filing",
         """SELECT """ + NO_ROW + """, f.accession_number AS item,
                   (SELECT count(*) FROM clean.formd_issuer i WHERE i.accession_number = f.accession_number
                    AND i.is_primaryissuer_flag)::TEXT AS value
            FROM clean.formd_filing f
            WHERE (SELECT count(*) FROM clean.formd_issuer i WHERE i.accession_number = f.accession_number
                   AND i.is_primaryissuer_flag) <> 1""", 0),
    Rule("FD-22", "formd", "clean", "isamendment, submissiontype, previousaccessionnumber", "3-91", "consistency", "consistency", "flag",
         "isamendment is true exactly when the type is D/A and a previous accession number is set",
         """SELECT file_id, row_no, accession_number AS item,
                   concat_ws(' / ', submission_type, isamendment, previous_accession_number IS NOT NULL) AS value
            FROM clean.formd_filing
            WHERE NOT (isamendment = (submission_type = 'D/A') AND isamendment = (previous_accession_number IS NOT NULL))""", 4),
    Rule("FD-23", "formd", "clean", "yettooccur, sale_date", "3-91", "consistency", "consistency", "flag",
         "yettooccur true implies no sale date",
         "SELECT file_id, row_no, accession_number AS item, sale_date::TEXT AS value FROM clean.formd_filing "
         "WHERE yettooccur AND sale_date IS NOT NULL", 0),
    Rule("FD-24", "formd", "clean", "totalremaining", "3-91, 3-100", "consistency", "consistency", "flag",
         "Derived value totalremaining = offered - sold. Differences: sold more than offered.",
         """SELECT file_id, row_no, accession_number AS item,
                   totalremaining || ' vs ' || (total_offering_amount - total_amount_sold) AS value
            FROM clean.formd_filing WHERE totalremaining <> total_offering_amount - total_amount_sold""", 37),
    Rule("FD-25", "formd", "clean", "totalamountsold", "3-91, 3-90", "consistency", "currency", "flag",
         "Amount sold does not decrease within one offering (file_num)",
         """SELECT file_id, row_no, file_num || ' ' || accession_number AS item, total_amount_sold || ' after ' || prev AS value
            FROM (SELECT f.*, lag(total_amount_sold) OVER (PARTITION BY file_num ORDER BY filing_date, accession_number) AS prev
                  FROM clean.formd_filing f WHERE file_num IS NOT NULL) x
            WHERE total_amount_sold < prev""", 16412),
    Rule("FD-26", "formd", "clean", "street1, zipcode (issuer)", "3-88, 3-98", "accuracy", "semantic accuracy", "flag",
         "Addresses shared by >= 500 companies (registered agents). County probably wrong. Open: decision 2.",
         """WITH peak AS (SELECT zip5, street_std FROM clean.formd_issuer WHERE us AND zip5 IS NOT NULL
                          GROUP BY zip5, street_std HAVING count(DISTINCT cik) >= 500)
            SELECT i.file_id, i.row_no, i.accession_number AS item, i.zip5 || ' ' || i.street_std AS value
            FROM clean.formd_issuer i JOIN peak p USING (zip5, street_std) WHERE i.us""", 49693),
    Rule("FD-27", "formd", "clean", "cik, entityname", "3-62, 3-80", "consistency", "consistency", "none",
         "One CIK with several entity names (variants, not duplicates). One finding per CIK.",
         """SELECT """ + NO_ROW + """, 'cik ' || cik AS item, string_agg(DISTINCT entityname, ' | ') AS value
            FROM clean.formd_issuer GROUP BY cik HAVING count(DISTINCT lib.std_name(entityname)) > 1""", 12354),
    Rule("FD-28", "formd", "raw", "accessionnumber", "3-61, 3-86", "consistency", "conciseness", "reconcile",
         "Same filing in more than one quarterly archive",
         """SELECT """ + NO_ROW + """, accessionnumber AS item, count(*)::TEXT AS value
            FROM raw.formd_submission GROUP BY accessionnumber HAVING count(*) > 1""", 0),
    Rule("FD-29", "formd", "raw", "archive", "3-89", "completeness", "population completeness", "flag",
         "An archive for every quarter 2008 Q1 to 2026 Q3",
         """SELECT """ + NO_ROW + """, 'missing quarter' AS item, to_char(q, 'YYYY"q"Q') AS value
            FROM generate_series('2008-01-01'::DATE, '2026-07-01', '3 months') q
            WHERE NOT EXISTS (SELECT 1 FROM raw.load_log l WHERE l.source = 'formd'
                              AND l.file_name LIKE to_char(q, 'YYYY"q"Q') || '%')""", 0),
    Rule("FD-30", "formd", "raw", "RECIPIENTS.tsv", "3-89", "completeness", "population completeness", "flag",
         "Archives without RECIPIENTS file (known: 2008 Q2)",
         """SELECT """ + NO_ROW + """, 'archive without recipients' AS item, a AS value
            FROM (SELECT DISTINCT split_part(file_name, '/', 1) AS a FROM raw.load_log WHERE source = 'formd') x
            WHERE NOT EXISTS (SELECT 1 FROM raw.load_log l WHERE l.source = 'formd'
                              AND l.file_name LIKE x.a || '/%/RECIPIENTS.tsv')""", 1),
    Rule("FD-31", "formd", "clean", "zipcode (issuer)", "3-72, 3-88", "accuracy", "syntactic accuracy", "flag",
         "6 digit ZIP starting with 0. Candidate H1 (digits 2-6) or H2 (1-5) confirmed if HUD state and city match. Open: decision 5.",
         """WITH hc AS (SELECT DISTINCT zip, lib.std_city(city) AS city FROM clean.dict_zip_city),
                 z AS (SELECT i.*, substr(btrim(i.zipcode), 2, 5) AS h1, substr(btrim(i.zipcode), 1, 5) AS h2
                       FROM clean.formd_issuer i WHERE i.us AND btrim(i.zipcode) ~ '^0[0-9]{5}$')
            SELECT file_id, row_no, accession_number || ' ' || zipcode || ' ' || stateorcountry || ' ' || coalesce(city_std, '') AS item,
                   CASE WHEN ok1 AND ok2 THEN 'both ' || h1 || ' ' || h2
                        WHEN ok1 THEN 'H1 ' || h1 WHEN ok2 THEN 'H2 ' || h2 ELSE 'none' END AS value
            FROM (SELECT z.*,
                         EXISTS (SELECT 1 FROM clean.dict_zip d JOIN hc ON hc.zip = d.zip
                                 WHERE d.zip = z.h1 AND d.state = z.stateorcountry AND hc.city = z.city_std) AS ok1,
                         EXISTS (SELECT 1 FROM clean.dict_zip d JOIN hc ON hc.zip = d.zip
                                 WHERE d.zip = z.h2 AND d.state = z.stateorcountry AND hc.city = z.city_std) AS ok2
                  FROM z) x""", 423),
    Rule("FD-32", "formd", "raw", "accessionnumber", "3-91", "consistency", "consistency", "flag",
         "SUBMISSION and OFFERING are 1:1 on the accession number",
         """SELECT coalesce(s.file_id, o.file_id) AS file_id, coalesce(s.row_no, o.row_no) AS row_no,
                   accessionnumber AS item, CASE WHEN s.file_id IS NULL THEN 'no submission' ELSE 'no offering' END AS value
            FROM raw.formd_submission s FULL JOIN raw.formd_offering o USING (accessionnumber)
            WHERE s.file_id IS NULL OR o.file_id IS NULL""", 0),
    Rule("FD-33", "formd", "raw", "cik (issuer)", "3-69, 3-71", "non-standardized values", "interpretability", "standardize",
         "CIK written in two forms: 10 digits with leading zeros, or without padding. Both become one integer.",
         "SELECT file_id, row_no, accessionnumber AS item, cik AS value FROM raw.formd_issuers "
         "WHERE btrim(cik) !~ '^[0-9]{10}$'", 242, "clean/formd.sql lib.to_int",
         "SELECT file_id, row_no FROM clean.formd_issuer WHERE cik IS NULL"),
    Rule("FD-34", "formd", "clean", "signaturedate", "3-91", "consistency", "consistency", "flag",
         "A filing is signed before it is filed: signature date not after the filing date",
         """SELECT s.file_id, s.row_no, s.accession_number || ' filed ' || f.filing_date AS item, s.signaturedate::TEXT AS value
            FROM clean.formd_signature s JOIN clean.formd_filing f USING (accession_number)
            WHERE s.signaturedate > f.filing_date""", 27),
    Rule("FD-35", "formd", "clean", "signaturedate", "3-88, 3-96", "accuracy", "semantic accuracy", "flag",
         "Signature date before 2008-01-01, the start of the archives (first filing 2008-01-02). "
         "The days between signature and filing show no gap, so no other bound is used.",
         "SELECT file_id, row_no, accession_number AS item, signaturedate::TEXT AS value FROM clean.formd_signature "
         "WHERE signaturedate < '2008-01-01'", 56),
    Rule("FD-36", "formd", "clean", "relationship_1..3", "3-72", "accuracy", "syntactic accuracy", "flag",
         "Relationship is Executive Officer, Director or Promoter (Form D field values). The first is always set.",
         """SELECT file_id, row_no, accession_number AS item, concat_ws(' / ', relationship_1, relationship_2, relationship_3) AS value
            FROM clean.formd_relatedperson
            WHERE relationship_1 IS NULL
               OR relationship_1 NOT IN ('Executive Officer', 'Director', 'Promoter')
               OR relationship_2 NOT IN ('Executive Officer', 'Director', 'Promoter')
               OR relationship_3 NOT IN ('Executive Officer', 'Director', 'Promoter')""", 0),
    Rule("FD-37", "formd", "clean", "stateorcountry (person, recipient)", "3-88, 3-96", "accuracy", "syntactic accuracy", "flag",
         "State or country is a 2 character EDGAR code. Only the format can be checked: no country list in our sources.",
         """SELECT file_id, row_no, 'person ' || accession_number AS item, stateorcountry AS value
            FROM clean.formd_relatedperson WHERE stateorcountry !~ '^[A-Z0-9]{2}$'
            UNION ALL
            SELECT file_id, row_no, 'recipient ' || accession_number, stateorcountry
            FROM clean.formd_recipient WHERE stateorcountry !~ '^[A-Z0-9]{2}$'""", 0),
    Rule("FD-38", "formd", "clean", "stateorcountry (person, recipient)", "3-89", "completeness", "column completeness", "flag",
         "Code XX = location unknown. Persons 265, recipients 7,529.",
         """SELECT file_id, row_no, 'person ' || accession_number AS item, stateorcountry AS value
            FROM clean.formd_relatedperson WHERE stateorcountry = 'XX'
            UNION ALL
            SELECT file_id, row_no, 'recipient ' || accession_number, stateorcountry
            FROM clean.formd_recipient WHERE stateorcountry = 'XX'""", 7794),
    Rule("FD-39", "formd", "clean", "accession_number", "3-89", "completeness", "population completeness", "flag",
         "Every filing has at least one issuer, one related person and one signature",
         """SELECT f.file_id, f.row_no, f.accession_number AS item,
                   concat_ws(', ', CASE WHEN NOT EXISTS (SELECT 1 FROM clean.formd_issuer x WHERE x.accession_number = f.accession_number) THEN 'no issuer' END,
                                   CASE WHEN NOT EXISTS (SELECT 1 FROM clean.formd_relatedperson x WHERE x.accession_number = f.accession_number) THEN 'no related person' END,
                                   CASE WHEN NOT EXISTS (SELECT 1 FROM clean.formd_signature x WHERE x.accession_number = f.accession_number) THEN 'no signature' END) AS value
            FROM clean.formd_filing f
            WHERE NOT EXISTS (SELECT 1 FROM clean.formd_issuer x WHERE x.accession_number = f.accession_number)
               OR NOT EXISTS (SELECT 1 FROM clean.formd_relatedperson x WHERE x.accession_number = f.accession_number)
               OR NOT EXISTS (SELECT 1 FROM clean.formd_signature x WHERE x.accession_number = f.accession_number)""", 0),
]
