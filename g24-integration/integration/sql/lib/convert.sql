-- Conversion functions (schema lib). Used only by sql/clean/*.sql.
-- Blank -> NULL, known format -> converted, anything else -> ERROR with the
-- value and its origin. So no value is silently dropped or guessed.

CREATE SCHEMA IF NOT EXISTS lib;

CREATE OR REPLACE FUNCTION lib.blank(v TEXT) RETURNS BOOLEAN
LANGUAGE sql IMMUTABLE AS $$ SELECT v IS NULL OR btrim(v) = '' $$;

CREATE OR REPLACE FUNCTION lib.fail(v TEXT, origin TEXT, expected TEXT) RETURNS VOID
LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'cannot convert % value ''%'' (expected %)', origin, v, expected;
END $$;

-- Whole numbers, e.g. '1234', '-2'.
CREATE OR REPLACE FUNCTION lib.to_int(v TEXT, origin TEXT) RETURNS BIGINT
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF lib.blank(v) THEN RETURN NULL; END IF;
    IF btrim(v) ~ '^-?[0-9]+$' THEN RETURN btrim(v)::BIGINT; END IF;
    PERFORM lib.fail(v, origin, 'integer');
END $$;

-- Decimal numbers, also with sign or in scientific notation: '12.5', '-86.56',
-- '+32.53' (TIGER coordinates), '9.33e-05' (HUD ratios).
CREATE OR REPLACE FUNCTION lib.to_num(v TEXT, origin TEXT) RETURNS NUMERIC
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF lib.blank(v) THEN RETURN NULL; END IF;
    IF btrim(v) ~ '^[-+]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][-+]?[0-9]+)?$' THEN
        RETURN btrim(v)::NUMERIC;
    END IF;
    PERFORM lib.fail(v, origin, 'number');
END $$;

-- Dates. fmt is a PostgreSQL to_date pattern, e.g. 'YYYY-MM-DD',
-- 'DD-MON-YYYY' or 'MM/DD/YYYY'. The regex check comes first because
-- to_date alone accepts some wrong inputs.
CREATE OR REPLACE FUNCTION lib.to_date(v TEXT, fmt TEXT, origin TEXT) RETURNS DATE
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    pattern TEXT := CASE fmt
        WHEN 'YYYY-MM-DD'  THEN '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
        WHEN 'DD-MON-YYYY' THEN '^[0-9]{2}-[A-Za-z]{3}-[0-9]{4}$'
        WHEN 'MM/DD/YYYY'  THEN '^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$' END;
    d DATE;
BEGIN
    IF lib.blank(v) THEN RETURN NULL; END IF;
    IF btrim(v) ~ pattern THEN
        d := to_date(btrim(v), fmt);
        IF to_char(d, fmt) = upper(btrim(v)) OR fmt = 'MM/DD/YYYY' THEN RETURN d; END IF;
    END IF;
    PERFORM lib.fail(v, origin, 'date ' || fmt);
END $$;

-- Time of day 'HH:MM:SS'.
CREATE OR REPLACE FUNCTION lib.to_time(v TEXT, origin TEXT) RETURNS TIME
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF lib.blank(v) THEN RETURN NULL; END IF;
    IF btrim(v) ~ '^([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]$' THEN RETURN btrim(v)::TIME; END IF;
    PERFORM lib.fail(v, origin, 'time HH:MM:SS');
END $$;

-- Flags: true/false and yes/no in any letter case.
CREATE OR REPLACE FUNCTION lib.to_bool(v TEXT, origin TEXT) RETURNS BOOLEAN
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF lib.blank(v) THEN RETURN NULL; END IF;
    CASE lower(btrim(v))
        WHEN 'true', 'yes', 'y' THEN RETURN TRUE;
        WHEN 'false', 'no', 'n' THEN RETURN FALSE;
        ELSE PERFORM lib.fail(v, origin, 'true/false or yes/no');
    END CASE;
END $$;

-- Text: blank -> NULL, otherwise trimmed. Used for codes and names.
CREATE OR REPLACE FUNCTION lib.to_text(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$ SELECT CASE WHEN lib.blank(v) THEN NULL ELSE btrim(v) END $$;

-- County code. Sources write the 5 digit FIPS code with or without the
-- leading zero ('1089' in IPEDS = '01089'). 2 digit values are state level
-- records without a county (HUD: American Samoa '60', Palau '70', ...).
-- They become 'SS000', the Census convention for "whole state, no county".
CREATE OR REPLACE FUNCTION lib.to_geoid(v TEXT, origin TEXT) RETURNS CHAR(5)
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF lib.blank(v) THEN RETURN NULL; END IF;
    IF btrim(v) ~ '^[0-9]{4,5}$' THEN RETURN lpad(btrim(v), 5, '0'); END IF;
    IF btrim(v) ~ '^[0-9]{1,2}$' THEN RETURN lpad(btrim(v), 2, '0') || '000'; END IF;
    PERFORM lib.fail(v, origin, 'county FIPS code');
END $$;

-- BDS writes a letter instead of a number when a cell has no value:
-- D = suppressed, N = not available, X = structurally impossible.
-- The letter is stored in businessdynamicsflag, the measure becomes NULL.
CREATE OR REPLACE FUNCTION lib.unflag(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$ SELECT CASE WHEN v IN ('D', 'N', 'X') THEN NULL ELSE v END $$;

-- Stops the transform if a rule check finds rows (n > 0).
CREATE OR REPLACE FUNCTION lib.assert_zero(n BIGINT, message TEXT) RETURNS VOID
LANGUAGE plpgsql AS $$
BEGIN
    IF n > 0 THEN RAISE EXCEPTION 'check failed (% rows): %', n, message; END IF;
END $$;

-- ACS annotation values: the Census API writes a negative 9 digit code
-- instead of a number (-666666666 = estimate cannot be computed,
-- -555555555 = controlled estimate, no margin of error, ...). The code is
-- stored in demographicsflag, the value becomes NULL.
CREATE OR REPLACE FUNCTION lib.acs_unflag(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$ SELECT CASE WHEN v ~ '^-[0-9]{9}$' THEN NULL ELSE v END $$;

-- Broken letters (TIGER, teammate's clean_tiger.py). UTF-8 text that was read
-- with a wrong Windows code page: CP437 gives 'Do├▒a Ana', Windows-1252 gives
-- 'DoÃ±a Ana'. Repair: write the text back in that code page and read the
-- bytes as UTF-8. The code pages are tried in this order; the first one that
-- works and changes the text wins. Plain ASCII and correct text ('Doña Ana')
-- stay as they are. PostgreSQL has no CP437 conversion, so both code pages are
-- given as tables: Unicode code point of byte 128..255 (0 = byte undefined).
CREATE OR REPLACE FUNCTION lib.fix_encoding(v TEXT) RETURNS TEXT
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    cp437  INT[] := '{199,252,233,226,228,224,229,231,234,235,232,239,238,236,196,197,201,230,198,244,246,242,251,249,255,214,220,162,163,165,8359,402,225,237,243,250,241,209,170,186,191,8976,172,189,188,161,171,187,9617,9618,9619,9474,9508,9569,9570,9558,9557,9571,9553,9559,9565,9564,9563,9488,9492,9524,9516,9500,9472,9532,9566,9567,9562,9556,9577,9574,9568,9552,9580,9575,9576,9572,9573,9561,9560,9554,9555,9579,9578,9496,9484,9608,9604,9612,9616,9600,945,223,915,960,931,963,181,964,934,920,937,948,8734,966,949,8745,8801,177,8805,8804,8992,8993,247,8776,176,8729,183,8730,8319,178,9632,160}';
    cp1252 INT[] := '{8364,0,8218,402,8222,8230,8224,8225,710,8240,352,8249,338,0,381,0,0,8216,8217,8220,8221,8226,8211,8212,732,8482,353,8250,339,0,382,376,160,161,162,163,164,165,166,167,168,169,170,171,172,173,174,175,176,177,178,179,180,181,182,183,184,185,186,187,188,189,190,191,192,193,194,195,196,197,198,199,200,201,202,203,204,205,206,207,208,209,210,211,212,213,214,215,216,217,218,219,220,221,222,223,224,225,226,227,228,229,230,231,232,233,234,235,236,237,238,239,240,241,242,243,244,245,246,247,248,249,250,251,252,253,254,255}';
    page     INT[];
    hex      TEXT;
    code     INT;
    pos      INT;
    repaired TEXT;
BEGIN
    IF v IS NULL OR v ~ '^[\x01-\x7F]*$' THEN
        RETURN v;                                   -- plain ASCII cannot be broken
    END IF;
    <<pages>>
    FOREACH page SLICE 1 IN ARRAY ARRAY[cp437, cp1252] LOOP
        hex := '';
        FOREACH code IN ARRAY (SELECT array_agg(ascii(c)) FROM regexp_split_to_table(v, '') c) LOOP
            IF code < 128 THEN
                pos := code;
            ELSE
                pos := array_position(page, code) + 127;
                CONTINUE pages WHEN pos IS NULL;     -- letter not in this code page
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
LANGUAGE sql IMMUTABLE AS $$ SELECT CASE WHEN v ~ '^\s*$' THEN NULL ELSE v END $$;
