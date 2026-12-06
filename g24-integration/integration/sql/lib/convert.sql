-- Conversion functions (schema lib). Used only by sql/clean/*.sql.
-- Blank -> NULL, known format -> converted, anything else -> ERROR with the
-- value and its origin. So no value is silently dropped or guessed.

CREATE SCHEMA IF NOT EXISTS lib;

CREATE OR REPLACE FUNCTION lib.blank(v TEXT) RETURNS BOOLEAN
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$ SELECT v IS NULL OR btrim(v) = '' $$;

CREATE OR REPLACE FUNCTION lib.fail(v TEXT, origin TEXT, expected TEXT) RETURNS VOID
LANGUAGE plpgsql PARALLEL SAFE AS $$
BEGIN
    RAISE EXCEPTION 'cannot convert % value ''%'' (expected %)', origin, v, expected;
END $$;

-- Same error, usable inside an expression: returns the type of its first
-- argument (never returns). The conversion functions below are plain SQL
-- with one CASE, so PostgreSQL inlines them into the query (no function
-- call per value) and may run the clean steps in parallel.
CREATE OR REPLACE FUNCTION lib.fail_as(type_of anyelement, v TEXT, origin TEXT, expected TEXT)
RETURNS anyelement LANGUAGE plpgsql IMMUTABLE PARALLEL SAFE AS $$
BEGIN
    RAISE EXCEPTION 'cannot convert % value ''%'' (expected %)', origin, v, expected;
END $$;

-- Whole numbers, e.g. '1234', '-2'.
CREATE OR REPLACE FUNCTION lib.to_int(v TEXT, origin TEXT) RETURNS BIGINT
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
    SELECT CASE WHEN lib.blank(v) THEN NULL
                WHEN btrim(v) ~ '^-?[0-9]+$' THEN btrim(v)::BIGINT  -- digits, optional minus
                ELSE lib.fail_as(NULL::BIGINT, v, origin, 'integer') END $$;

-- Decimal numbers, also with sign or in scientific notation: '12.5', '-86.56',
-- '+32.53' (TIGER coordinates), '9.33e-05' (HUD ratios).
CREATE OR REPLACE FUNCTION lib.to_num(v TEXT, origin TEXT) RETURNS NUMERIC
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
    SELECT CASE WHEN lib.blank(v) THEN NULL
                WHEN btrim(v) ~ '^[-+]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][-+]?[0-9]+)?$' THEN btrim(v)::NUMERIC  -- decimal, optional sign and exponent
                ELSE lib.fail_as(NULL::NUMERIC, v, origin, 'number') END $$;

-- Dates. fmt is a PostgreSQL to_date pattern, e.g. 'YYYY-MM-DD',
-- 'DD-MON-YYYY' or 'MM/DD/YYYY'. The regex check comes first because
-- to_date alone accepts some wrong inputs.
CREATE OR REPLACE FUNCTION lib.to_date(v TEXT, fmt TEXT, origin TEXT) RETURNS DATE
LANGUAGE plpgsql IMMUTABLE PARALLEL SAFE AS $$
DECLARE
    pattern TEXT := CASE fmt
        WHEN 'YYYY-MM-DD'  THEN '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'  -- 2024-03-31
        WHEN 'DD-MON-YYYY' THEN '^[0-9]{2}-[A-Za-z]{3}-[0-9]{4}$'  -- 31-MAR-2024
        WHEN 'MM/DD/YYYY'  THEN '^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$' END;  -- 3/31/2024
    d DATE;
BEGIN
    IF lib.blank(v) THEN RETURN NULL; END IF;
    IF btrim(v) ~ pattern THEN  -- matches the pattern of fmt
        d := to_date(btrim(v), fmt);
        IF to_char(d, fmt) = upper(btrim(v)) OR fmt = 'MM/DD/YYYY' THEN RETURN d; END IF;
    END IF;
    PERFORM lib.fail(v, origin, 'date ' || fmt);
END $$;

-- Time of day 'HH:MM:SS'.
CREATE OR REPLACE FUNCTION lib.to_time(v TEXT, origin TEXT) RETURNS TIME
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
    SELECT CASE WHEN lib.blank(v) THEN NULL
                WHEN btrim(v) ~ '^([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]$' THEN btrim(v)::TIME  -- 00:00:00 to 23:59:59
                ELSE lib.fail_as(NULL::TIME, v, origin, 'time HH:MM:SS') END $$;

-- Flags: true/false and yes/no in any letter case.
CREATE OR REPLACE FUNCTION lib.to_bool(v TEXT, origin TEXT) RETURNS BOOLEAN
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
    SELECT CASE WHEN lib.blank(v) THEN NULL
                WHEN lower(btrim(v)) IN ('true', 'yes', 'y') THEN TRUE
                WHEN lower(btrim(v)) IN ('false', 'no', 'n') THEN FALSE
                ELSE lib.fail_as(NULL::BOOLEAN, v, origin, 'true/false or yes/no') END $$;

-- Text: blank -> NULL, otherwise trimmed. Used for codes and names.
CREATE OR REPLACE FUNCTION lib.to_text(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$ SELECT CASE WHEN lib.blank(v) THEN NULL ELSE btrim(v) END $$;

-- County code. Sources write the 5 digit FIPS code with or without the
-- leading zero ('1089' in IPEDS = '01089'). 2 digit values are state level
-- records without a county (HUD: American Samoa '60', Palau '70', ...).
-- They become 'SS000', the Census convention for "whole state, no county".
CREATE OR REPLACE FUNCTION lib.to_geoid(v TEXT, origin TEXT) RETURNS CHAR(5)
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
    SELECT CASE WHEN lib.blank(v) THEN NULL
                WHEN btrim(v) ~ '^[0-9]{4,5}$' THEN lpad(btrim(v), 5, '0')  -- 4 or 5 digits
                WHEN btrim(v) ~ '^[0-9]{1,2}$' THEN lpad(btrim(v), 2, '0') || '000'  -- 1 or 2 digits (state code)
                ELSE lib.fail_as(NULL::TEXT, v, origin, 'county FIPS code') END::CHAR(5) $$;

-- BDS writes a letter instead of a number when a cell has no value:
-- D = suppressed, N = not available, X = structurally impossible.
-- The letter is stored in businessdynamicsflag, the measure becomes NULL.
CREATE OR REPLACE FUNCTION lib.unflag(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$ SELECT CASE WHEN v IN ('D', 'N', 'X') THEN NULL ELSE v END $$;

-- Stops the transform if a rule check finds rows (n > 0).
CREATE OR REPLACE FUNCTION lib.assert_zero(n BIGINT, message TEXT) RETURNS VOID
LANGUAGE plpgsql AS $$
BEGIN
    IF n > 0 THEN RAISE EXCEPTION 'check failed (% rows): %', n, message; END IF;
END $$;

-- ACS special values (teammate's clean_acs.py): the Census API writes one
-- of these codes instead of a number (-666666666 = estimate cannot be
-- computed, -555555555 = controlled estimate, no margin of error, ...).
-- Source: census.gov, "Notes on ACS estimate and annotation values".
-- The value becomes NULL, the code is kept in clean.acs_flag.
CREATE OR REPLACE FUNCTION lib.acs_special(v TEXT) RETURNS BOOLEAN
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
    SELECT v IN ('-999999999', '-888888888', '-666666666', '-555555555', '-333333333', '-222222222') $$;

CREATE OR REPLACE FUNCTION lib.acs_unflag(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$ SELECT CASE WHEN lib.acs_special(v) THEN NULL ELSE v END $$;

-- Broken letters (teammate's clean_tiger.py and clean_osm.py). UTF-8 text
-- that was read with a wrong Windows code page: CP437 gives 'Do├▒a Ana',
-- Windows-1252 gives 'DoÃ±a Ana'. Repair: write the text back in that code
-- page and read the bytes as UTF-8. The code pages are tried in the given
-- order (TIGER: cp437 first, OSM: cp1252 first); the first one that works
-- and changes the text wins. Plain ASCII and correct text ('Doña Ana') stay
-- as they are. PostgreSQL has no CP437 conversion, so both code pages are
-- given as tables: Unicode code point of byte 128..255 (0 = byte undefined).
DROP FUNCTION IF EXISTS lib.fix_encoding(TEXT);   -- older one-argument version
CREATE OR REPLACE FUNCTION lib.fix_encoding(v TEXT, pages TEXT[] DEFAULT '{cp437,cp1252}') RETURNS TEXT
LANGUAGE plpgsql IMMUTABLE PARALLEL SAFE AS $$
DECLARE
    cp437  INT[] := '{199,252,233,226,228,224,229,231,234,235,232,239,238,236,196,197,201,230,198,244,246,242,251,249,255,214,220,162,163,165,8359,402,225,237,243,250,241,209,170,186,191,8976,172,189,188,161,171,187,9617,9618,9619,9474,9508,9569,9570,9558,9557,9571,9553,9559,9565,9564,9563,9488,9492,9524,9516,9500,9472,9532,9566,9567,9562,9556,9577,9574,9568,9552,9580,9575,9576,9572,9573,9561,9560,9554,9555,9579,9578,9496,9484,9608,9604,9612,9616,9600,945,223,915,960,931,963,181,964,934,920,937,948,8734,966,949,8745,8801,177,8805,8804,8992,8993,247,8776,176,8729,183,8730,8319,178,9632,160}';
    cp1252 INT[] := '{8364,0,8218,402,8222,8230,8224,8225,710,8240,352,8249,338,0,381,0,0,8216,8217,8220,8221,8226,8211,8212,732,8482,353,8250,339,0,382,376,160,161,162,163,164,165,166,167,168,169,170,171,172,173,174,175,176,177,178,179,180,181,182,183,184,185,186,187,188,189,190,191,192,193,194,195,196,197,198,199,200,201,202,203,204,205,206,207,208,209,210,211,212,213,214,215,216,217,218,219,220,221,222,223,224,225,226,227,228,229,230,231,232,233,234,235,236,237,238,239,240,241,242,243,244,245,246,247,248,249,250,251,252,253,254,255}';
    page_name TEXT;
    page      INT[];
    hex       TEXT;
    code      INT;
    pos       INT;
    repaired  TEXT;
BEGIN
    IF v IS NULL OR v ~ '^[\x01-\x7F]*$' THEN  -- only ASCII characters
        RETURN v;                                   -- plain ASCII cannot be broken
    END IF;
    <<pages_loop>>
    FOREACH page_name IN ARRAY pages LOOP
        page := CASE page_name WHEN 'cp437' THEN cp437 WHEN 'cp1252' THEN cp1252 END;
        hex := '';
        FOREACH code IN ARRAY (SELECT array_agg(ascii(c)) FROM regexp_split_to_table(v, '') c) LOOP  -- one row per character
            IF code < 128 THEN
                pos := code;
            ELSE
                pos := array_position(page, code) + 127;
                CONTINUE pages_loop WHEN pos IS NULL;     -- letter not in this code page
            END IF;
            hex := hex || lpad(to_hex(pos), 2, '0');
        END LOOP;
        BEGIN
            repaired := convert_from(decode(hex, 'hex'), 'UTF8');
        EXCEPTION WHEN character_not_in_repertoire THEN
            CONTINUE;                                -- bytes are no valid UTF-8: not broken this way
        END;
        IF repaired <> v THEN
            RETURN repaired;
        END IF;
    END LOOP;
    RETURN v;
END $$;

-- Empty or whitespace-only cell -> NULL. Other values are kept as they are
-- (not trimmed), as in the teammate's clean_tiger.py.
CREATE OR REPLACE FUNCTION lib.empty_to_null(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$ SELECT CASE WHEN v ~ '^\s*$' THEN NULL ELSE v END $$;  -- empty or whitespace only

-- OSM (teammate's clean_osm.py) ---------------------------------------------
-- Control characters (except tab, line feed, carriage return) are removed.
CREATE OR REPLACE FUNCTION lib.remove_control_chars(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$ SELECT regexp_replace(v, '[\x01-\x08\x0b\x0c\x0e-\x1f\x7f]', '', 'g') $$;  -- control characters except tab, LF, CR

-- Lost letter: a letter that was replaced by U+FFFD ('Calle Ruise�or').
-- Each U+FFFD stands for one non-ASCII letter. If exactly one name of the
-- dictionary (clean.osm_dict_name: name and addr:street values of the file
-- with a non-ASCII letter and without U+FFFD) fits, it is taken. No or
-- several candidates: the value stays as it is (no guessing).
CREATE OR REPLACE FUNCTION lib.osm_lost_letter(v TEXT) RETURNS TEXT
LANGUAGE plpgsql STABLE PARALLEL SAFE AS $$
DECLARE
    found TEXT[];
BEGIN
    IF v IS NULL OR strpos(v, U&'\FFFD') = 0 THEN
        RETURN v;
    END IF;
    SELECT array_agg(name) INTO found
    FROM (SELECT name FROM clean.osm_dict_name
          WHERE len = length(v)
            AND name ~ ('^' || replace(regexp_replace(v, '([^[:alnum:]_\s�])', '\\\1', 'g'),  -- escape regex characters, keep U+FFFD
                                       U&'\FFFD', '[^\x01-\x7f]') || '$')  -- U+FFFD = one non-ASCII letter
          LIMIT 2) c;
    RETURN CASE WHEN cardinality(found) = 1 THEN found[1] ELSE v END;
END $$;

-- The three steps in the teammate's order, for one tag value.
CREATE OR REPLACE FUNCTION lib.osm_clean(v TEXT) RETURNS TEXT
LANGUAGE sql STABLE PARALLEL SAFE AS $$
    SELECT lib.osm_lost_letter(lib.fix_encoding(lib.remove_control_chars(v), '{cp1252,cp437}')) $$;

-- Every value of a tag object, keys unchanged.
CREATE OR REPLACE FUNCTION lib.osm_clean_tags(tags JSONB) RETURNS JSONB
LANGUAGE sql STABLE PARALLEL SAFE AS $$
    SELECT coalesce(jsonb_object_agg(key, lib.osm_clean(value)), '{}'::JSONB)
    FROM jsonb_each_text(tags) $$;

-- Relation members [{type, ref, role}, ...]: the role is cleaned, order kept.
CREATE OR REPLACE FUNCTION lib.osm_clean_members(members JSONB) RETURNS JSONB
LANGUAGE sql STABLE PARALLEL SAFE AS $$
    SELECT jsonb_agg(jsonb_set(m, '{role}', to_jsonb(lib.osm_clean(m ->> 'role'))) ORDER BY n)
    FROM jsonb_array_elements(members) WITH ORDINALITY x(m, n) $$;
