"""Clean rules for IPEDS HD2025 (clean tables: sql/clean/ipeds.sql).

IPEDS codes: -1 = not reported, -2 = not applicable. They stay as delivered,
except in the key and date columns newid, countycd, closedat (IPD-03).
"""
from clean.rules.base import NO_ROW, Rule

# All 70 raw columns in long form, for the cell checks.
CELLS = """(SELECT h.file_id, h.row_no, h.unitid, v.col, v.val FROM raw.ipeds_hd h
    CROSS JOIN LATERAL (VALUES ('unitid', unitid),('instnm', instnm),('ialias', ialias),('addr', addr),('city', city),('stabbr', stabbr),('zip', zip),('fips', fips),('obereg', obereg),('chfnm', chfnm),('chftitle', chftitle),('gentele', gentele),('ein', ein),('ueis', ueis),('opeid', opeid),('opeflag', opeflag),('webaddr', webaddr),('adminurl', adminurl),('faidurl', faidurl),('applurl', applurl),('npricurl', npricurl),('veturl', veturl),('athurl', athurl),('disaurl', disaurl),('sector', sector),('iclevel', iclevel),('control', control),('hloffer', hloffer),('ugoffer', ugoffer),('groffer', groffer),('hdegofr1', hdegofr1),('deggrant', deggrant),('hbcu', hbcu),('hospital', hospital),('medical', medical),('tribal', tribal),('locale', locale),('openpubl', openpubl),('act', act),('newid', newid),('deathyr', deathyr),('closedat', closedat),('cyactive', cyactive),('postsec', postsec),('pseflag', pseflag),('pset4flg', pset4flg),('rptmth', rptmth),('instcat', instcat),('c00carnegie', c00carnegie),('c21basic', c21basic),('carnegieic', carnegieic),('carnegiesaec', carnegiesaec),('carnegiersch', carnegiersch),('carnegiesize', carnegiesize),('carnegiealf', carnegiealf),('carnegieapm', carnegieapm),('carnegiegpm', carnegiegpm),('landgrnt', landgrnt),('instsize', instsize),('f1systyp', f1systyp),('f1sysnam', f1sysnam),('f1syscod', f1syscod),('cbsa', cbsa),('cbsatype', cbsatype),('csa', csa),('countycd', countycd),('countynm', countynm),('cngdstcd', cngdstcd),('longitud', longitud),('latitude', latitude)) v(col, val)) c"""

RULES = [
    # ------------------------------------------------------------ stage raw
    Rule("IPD-01", "ipeds", "raw", "unitid", "3-88, 3-62", "accuracy", "syntactic accuracy", "flag",
         "unitid is 6 digits and unique (primary key of institution)",
         "SELECT min(file_id) AS file_id, min(row_no) AS row_no, unitid AS item, count(*)::TEXT AS value "
         "FROM raw.ipeds_hd GROUP BY unitid HAVING unitid IS NULL OR unitid !~ '^[0-9]{6}$' OR count(*) > 1", 0),
    Rule("IPD-02", "ipeds", "raw", "countycd", "3-88, 3-96", "accuracy", "syntactic accuracy", "standardize",
         "County code written without the leading zero ('1089'). Restored to 5 digits ('01089').",
         "SELECT file_id, row_no, unitid AS item, countycd AS value FROM raw.ipeds_hd WHERE countycd ~ '^[0-9]{4}$'",
         1054, "clean/ipeds.sql lib.to_geoid",
         "SELECT 1 FROM clean.ipeds WHERE countycd !~ '^[0-9]{5}$'"),
    Rule("IPD-03", "ipeds", "raw", "newid, countycd, closedat", "3-89", "completeness", "column completeness",
         "standardize",
         "-2 (not applicable) in a key or date column becomes NULL: it is neither a unitid, a county code nor a date",
         "SELECT file_id, row_no, unitid || ' ' || col AS item, val AS value FROM " + CELLS +
         " WHERE col IN ('newid', 'countycd', 'closedat') AND val = '-2'", 11985, "clean/ipeds.sql CASE"),
    Rule("IPD-04", "ipeds", "raw", "closedat", "3-88, 3-96", "accuracy", "syntactic accuracy", "flag",
         "Closing date is MM/DD/YYYY, -2 or empty (7 empty, become NULL)",
         "SELECT file_id, row_no, unitid AS item, closedat AS value FROM raw.ipeds_hd "
         "WHERE closedat !~ '^(-2|[0-9]{2}/[0-9]{2}/[0-9]{4})$' AND btrim(closedat) <> ''", 0),
    Rule("IPD-11", "ipeds", "raw", "instnm", "3-71", "non-standardized values", "interpretability", "flag",
         "Institution name with leading, trailing or double spaces. Kept as delivered (name as published).",
         "SELECT file_id, row_no, unitid AS item, instnm AS value FROM raw.ipeds_hd "
         "WHERE instnm <> btrim(regexp_replace(instnm, '\\s+', ' ', 'g'))", 8),
    Rule("IPD-12", "ipeds", "raw", "all columns", "3-89", "completeness", "column completeness", "standardize",
         "Empty cell becomes NULL (e.g. 94 institutions without coordinates, 3,769 without alias)",
         "SELECT file_id, row_no, unitid || ' ' || col AS item, val AS value FROM " + CELLS +
         " WHERE val IS NULL OR btrim(val) = ''", 17968, "clean/ipeds.sql lib.to_text, lib.to_int, lib.to_num"),
    Rule("IPD-13", "ipeds", "raw", "all other columns", "3-89", "completeness", "column completeness", "none",
         "IPEDS codes -1 (not reported) and -2 (not applicable) outside newid, countycd, closedat. Kept as delivered.",
         "SELECT file_id, row_no, col AS item, val AS value FROM " + CELLS +
         " WHERE val IN ('-1', '-2') AND col NOT IN ('newid', 'countycd', 'closedat')", 36094, None, None, False),
    # ---------------------------------------------------------- stage clean
    Rule("IPD-05", "ipeds", "clean", "newid", "3-91, 3-62", "consistency", "consistency", "flag",
         "newid (merged into) is the unitid of an institution in the file (foreign key merged_into)",
         "SELECT file_id, row_no, unitid::TEXT AS item, newid::TEXT AS value FROM clean.ipeds "
         "WHERE newid IS NOT NULL AND newid NOT IN (SELECT unitid FROM clean.ipeds)", 0),
    Rule("IPD-06", "ipeds", "clean", "newid, closedat", "3-91", "consistency", "consistency", "flag",
         "Merged institution (newid given) without a closing date. All have deathyr and act = C.",
         "SELECT file_id, row_no, unitid::TEXT AS item, newid || ' ' || deathyr AS value FROM clean.ipeds "
         "WHERE newid IS NOT NULL AND closedat IS NULL", 25),
    Rule("IPD-07", "ipeds", "clean", "countycd", "3-72, 3-96", "accuracy", "syntactic accuracy", "flag",
         "County code in TIGER 2026",
         "SELECT file_id, row_no, unitid::TEXT AS item, countycd AS value FROM clean.ipeds "
         "WHERE countycd NOT IN (SELECT geoid FROM clean.dict_county)", 0),
    Rule("IPD-08", "ipeds", "clean", "countycd, fips", "3-91", "consistency", "consistency", "flag",
         "County lies in the state of the institution. Misses: campuses whose county is in another state "
         "(e.g. University of Arizona Global Campus, San Diego County).",
         "SELECT file_id, row_no, unitid::TEXT AS item, countycd || ' vs ' || fips AS value FROM clean.ipeds "
         "WHERE left(countycd, 2) <> lpad(fips::TEXT, 2, '0')", 5),
    Rule("IPD-09", "ipeds", "clean", "latitude, longitud, countycd", "3-72, 3-91", "consistency", "consistency", "flag",
         "Coordinates lie inside the TIGER polygon of the county code",
         """SELECT i.file_id, i.row_no, i.unitid::TEXT AS item, i.latitude || ', ' || i.longitud AS value
            FROM clean.ipeds i JOIN clean.tiger_county t ON t.geoid = i.countycd
            WHERE i.latitude IS NOT NULL
              AND NOT ST_Contains(t.shape, ST_SetSRID(ST_MakePoint(i.longitud, i.latitude), 4269))""", 0),
    Rule("IPD-10", "ipeds", "clean", "countynm", "3-72", "consistency", "consistency", "flag",
         "County name equals the TIGER name after lib.std_name (case, accents, spaces). Misses: 'Juana Díaz' "
         "without 'Municipio'.",
         """SELECT i.file_id, i.row_no, i.unitid::TEXT AS item, i.countynm || ' vs ' || t.namelsad AS value
            FROM clean.ipeds i JOIN clean.dict_county t ON t.geoid = i.countycd
            WHERE lib.std_name(i.countynm) <> lib.std_name(t.namelsad)""", 2),
]
