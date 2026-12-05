# Revision notes: MS2 integration compared with the MS1 schema

Source for the report section "Revision". All numbers were measured on the
integrated database built by `integration/run_all.py` (3 December 2026).
Tables and columns were compared automatically with the relational schema in
the MS1 report. Every MS1 table exists with every MS1 column in the MS1 order.
The differences are listed below. OpenStreetMap is not integrated yet, so
MapFeature and its subtypes are still missing.

## 1. Changes to the schema

| Where | Change | Why |
|---|---|---|
| BusinessDynamicsFlag (new table) | (geoid, year, fagecoarse, measure, flag). The measure in BusinessDynamics is NULL. | BDS cells hold the letters D (suppressed), N (not available) or X (structurally impossible) instead of numbers. A number column cannot hold a letter. Without this table the information why a value is missing would be lost. 4,232,283 flagged cells. |
| DemographicsFlag (new table) | (geoid, release_year, measure, code). The value in Demographics is NULL. | The Census API writes negative codes instead of numbers, for example -666666666 (estimate cannot be computed) or -555555555 (controlled estimate, no margin of error). Storing them as numbers would distort every average. 43,426 cells. |
| RankingRawValue (new table) | (code, year, column_name, raw_value) | The predefined ARWU file is deliberately damaged. Values that cannot be repaired without guessing become NULL in Ranking and their original text is kept here. 1,849 cells. |
| FirmAgeClass | additional value 'ALL' | The BDS county file has no firm age breakdown. Its rows get fagecoarse = 'ALL' so both BDS files fit into BusinessDynamics with the same key. |
| CpiSeries | additional columns survey, data_type, seasonality | The BLS export has three header rows without a label (survey name, "Original Data Value", "Not Seasonally Adjusted"). MS1 did not model them. |
| Filing | additional column filing_time | Up to 2020 Q2 the SEC gives the filing date with the time of filing ("2008-09-17 10:14:28"), afterwards only the date ("01-APR-2021"). filing_date keeps the MS1 meaning, the time is kept separately. |
| Filing | additional columns total_offering_amount_indefinite, totalremaining_indefinite | "Indefinite" is a valid answer for both amounts. A number column cannot hold it, so the amount is NULL and the flag is true. |
| Ranking | additional column name | The name of a university changes between editions ("The Johns Hopkins University" and "Johns Hopkins University"). RankedUniversity.name holds the name of the latest edition, Ranking.name the name as published in that edition. |
| Ranking | indicator_N&S is called indicator_ns | A name with "&" needs double quotes in every query. The other indicator names are unchanged (PostgreSQL ignores letter case in unquoted names). |
| All tables | data types | MS1 gave no data types. They are defined in `sql/integrate/schema.sql`, for example CHAR(5) for geoid so leading zeros stay, NUMERIC for amounts and ratios, DATE for dates. |

The normalization decisions of MS1 are kept unchanged: the list columns in
Filing and SalesRecipient stay as delivered (1NF), and ZipCountyShare.city and
Demographics.name stay where they are (2NF). BusinessApplications stays wide.

## 2. Value conventions decided during the integration

1. **Missing values are NULL, never 0.** Examples: a BFS cell holding a single space (the county code did not exist that year), CPI October 2025 (not published), CPI 2026 months after September. The CPI file writes October 2025 as an empty text and the 2026 months after the export date as empty cells. Both become NULL, the difference follows from the position (after the last published month). Leading and trailing spaces of text values are removed (FILE_NUM has trailing spaces in every Form D quarter).
2. **HUD state level codes.** From 2024 Q2 HUD uses 2 digit codes for territories without counties: American Samoa (60), Micronesia (64), Marshall Islands (68), Palau (70), and in 2026 Q2 one Texas ZIP (48). They are stored as "SS000" (60000, 64000, ...), the Census convention for "whole state, no county". Each gets a County row without TIGER attributes. This concerns 49 crosswalk rows.
3. **HUD exact duplicates.** The 2014 Q2 file contains 49,140 rows twice, identical in every column. They are stored once. Rows with the same key but different values would stop the load.
4. **HUD quarter.** The file month (03, 06, 09, 12) is converted to the first day of the quarter (ZIP-COUNTY_032010 becomes 2010-01-01).
5. **IPEDS -2 (not applicable).** It becomes NULL in newid, countycd and closedat, because -2 is neither a valid key nor a date. closedat is also blank for 7 institutions. All 7 are active (CYACTIVE 1, no DEATHYR), so blank means the same as -2. All other IPEDS code columns keep -1 and -2 as delivered.
6. **IPEDS countycd.** The leading zero is restored (1089 becomes 01089).
7. **ARWU year.** The file contains 21 editions one after another, separated by a repeated header line. The year of a line is taken from its edition, because the year column itself is damaged in 317 lines (letters inside, digits missing, and even valid looking wrong years such as 2014 inside the 2010 edition).
8. **ARWU region.** Both region columns are damaged. A damaged code often looks like another valid code ("vs" or "ua" for "us"), a damaged name is a typo ("Unied States") and never another country. The region of a line is therefore taken from the name when it is an exact region name, else from the code. The region of a university is the majority over all its editions. This gives 73 regions, all real countries.
9. **ARWU numbers.** Scores and indicators must be between 0 and 100 with at most one decimal, ranks a number or a band with lower < upper ("401-500"). Quotes around values ('2004') are removed. Everything else is damaged and kept in RankingRawValue.
10. **Inflation adjustment and the analysis window 2010 to 2023** happen only in views (`v_cpi_factor_2023`), never at load time.

## 3. MS1 assumptions checked on the real data

| MS1 statement | Result of the integration |
|---|---|
| County contains every code that appears in any source. | Confirmed and needed: 3,307 codes, of which 72 are not in TIGER 2026. These are 12 retired codes in BFS and ACS (8 old Connecticut counties, 02261, 02270, 46113, 51515), 50 BDS statewide codes SS999, 4 codes only HUD uses in 2010 and 2011 (02201, 02232, 02280, 51560), the HUD placeholder 99999 (2023), and the 5 state level codes from point 2.2. |
| PanelUnit groups the codes of the same area. | The BFS codes form 3,135 panel units. Connecticut is one unit (09000) for all years, because the old counties and the planning regions do not nest. Merged or renamed: 51515 into 51019, 46113 into 46102, 02270 into 02158, and 02261 with its successors 02063 and 02066. |
| Every BDS code appears in BFS (earlier profiling note, not in the MS1 report). | Wrong. The 50 BDS statewide codes SS999 exist only in BDS. |
| state never changes for a ZIP code. | Confirmed for all quarters (the load checks it). But HUD gives city and state only in 2021 Q1 to Q4 and from 2022 Q2 on, so ZipCountyShare.city is NULL before that, and 348 ZIP codes that only appear earlier have no state. |
| For one ZIP code and quarter the ratios over its counties add up to 1. | Approximately. tot_ratio sums differ from 1 by less than 0.01 for all 2,540,258 ZIP quarters. 666,414 ZIP quarters lie in more than one county. In 260,197 ZIP quarters the ZIP has no business addresses (bus_ratio sum 0), so the county assignment falls back to tot_ratio. |
| ZipCountyShare covers the analysis period. | 66 quarters from 2010 Q1 to 2026 Q2 without gaps (2013 Q2 was downloaded later). Form D filings of 2026 Q3 use the crosswalk of 2026 Q2, filings before 2010 have no crosswalk. |
| Filing to Offering is N:1. | Confirmed: 778,966 filings, 483,090 offerings. One filing (0001499046-20-000003, a D/A of 30 June 2020) has no file number, so Filing participates in has_offering with (0,1), not (1,1). |
| Company and Filing are N:M over Issuer. | Confirmed: 372,299 companies, 790,868 issuer rows. |
| located_at is (0,1). | Confirmed: 687,963 of 790,868 issuers get a ZipCode. 100,624 are foreign, the rest have malformed ZIP codes or ZIP codes HUD does not know. 668,668 issuers get a county. |
| The Form D files have the columns of the MS1 diagrams (2026 Q3). | Confirmed for all 75 quarters from 2008 Q1 to 2026 Q3: one header variant per file. SCHEMAVERSION and TESTORLIVE exist in all quarters. The 2008 Q2 archive has no RECIPIENTS file. FILING_DATE has two formats (see Filing above). |
| matched_to links ARWU and IPEDS, many ARWU universities have no match. | 238 ranked universities are in the US. 186 are matched automatically (the cleaned name equals exactly one IPEDS name). Of the 52 others, 42 have another name in IPEDS (for example "Ohio State University-Main Campus"), 1 is ambiguous (University of St Thomas exists in MN and TX), 7 were merged into other institutions and 2 are not in HD2025. |
| merged_into: NEWID gives the successor. | Confirmed: 25 institutions have a NEWID, every one points to an existing UNITID. |
| countycd is missing for some institutions. | 97 institutions have countycd -2 (not applicable). |
| Demographics refers to the CPI value of its release year. | Holds for all 15 releases (2009 to 2023), the CPI covers 2009 to 2026. |
| ARWU editions | 21 editions, 2004 to 2024, 14,316 rows. 500 universities per edition until 2016, 800 in 2017, 1,000 from 2018 on. |
| OSM file us-latest | The file used is the Geofabrik extract dated 14 October 2026 (us-261014.osm.pbf, 12.2 GB). Not yet integrated. |

## 4. Data problems found and fixed

1. Form D 2022 Q2 archive was an empty file (failed download). Downloaded again, checksums regenerated.
2. The ACS checksum file belongs to an older download without margins of error. The JSON files in use include the margins.
3. HUD 2013 Q2 was missing at first and was downloaded later, checksums regenerated.
4. The OSM file from 1 October 2026 was an incomplete download (0.99 GB). The file from 14 October is used.
