-- Strict conversion functions used by all transforms (schema "clean").
--
-- Rule for every function:
--   NULL or blank text      -> NULL   (the file had no value)
--   a known format          -> converted value
--   anything else           -> ERROR with the value and where it came from.
-- An error rolls back the whole transform. So no value is ever silently
-- dropped or guessed: every new format must get an explicit rule.

CREATE SCHEMA IF NOT EXISTS clean;

CREATE OR REPLACE FUNCTION clean.blank(v TEXT) RETURNS BOOLEAN
LANGUAGE sql IMMUTABLE AS $$ SELECT v IS NULL OR btrim(v) = '' $$;

CREATE OR REPLACE FUNCTION clean.fail(v TEXT, origin TEXT, expected TEXT) RETURNS VOID
LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'cannot convert % value ''%'' (expected %)', origin, v, expected;
END $$;

-- Whole numbers, e.g. '1234', '-2'.
CREATE OR REPLACE FUNCTION clean.to_int(v TEXT, origin TEXT) RETURNS BIGINT
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF clean.blank(v) THEN RETURN NULL; END IF;
    IF btrim(v) ~ '^-?[0-9]+$' THEN RETURN btrim(v)::BIGINT; END IF;
    PERFORM clean.fail(v, origin, 'integer');
END $$;

-- Decimal numbers, also with sign or in scientific notation: '12.5', '-86.56',
-- '+32.53' (TIGER coordinates), '9.33e-05' (HUD ratios).
CREATE OR REPLACE FUNCTION clean.to_num(v TEXT, origin TEXT) RETURNS NUMERIC
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF clean.blank(v) THEN RETURN NULL; END IF;
    IF btrim(v) ~ '^[-+]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][-+]?[0-9]+)?$' THEN
        RETURN btrim(v)::NUMERIC;
    END IF;
    PERFORM clean.fail(v, origin, 'number');
END $$;

-- Dates. fmt is a PostgreSQL to_date pattern, e.g. 'YYYY-MM-DD',
-- 'DD-MON-YYYY' or 'MM/DD/YYYY'. The regex check comes first because
-- to_date alone accepts some wrong inputs.
CREATE OR REPLACE FUNCTION clean.to_date(v TEXT, fmt TEXT, origin TEXT) RETURNS DATE
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    pattern TEXT := CASE fmt
        WHEN 'YYYY-MM-DD'  THEN '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
        WHEN 'DD-MON-YYYY' THEN '^[0-9]{2}-[A-Za-z]{3}-[0-9]{4}$'
        WHEN 'MM/DD/YYYY'  THEN '^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$' END;
    d DATE;
BEGIN
    IF clean.blank(v) THEN RETURN NULL; END IF;
    IF btrim(v) ~ pattern THEN
        d := to_date(btrim(v), fmt);
        IF to_char(d, fmt) = upper(btrim(v)) OR fmt = 'MM/DD/YYYY' THEN RETURN d; END IF;
    END IF;
    PERFORM clean.fail(v, origin, 'date ' || fmt);
END $$;

-- Time of day 'HH:MM:SS'.
CREATE OR REPLACE FUNCTION clean.to_time(v TEXT, origin TEXT) RETURNS TIME
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF clean.blank(v) THEN RETURN NULL; END IF;
    IF btrim(v) ~ '^([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]$' THEN RETURN btrim(v)::TIME; END IF;
    PERFORM clean.fail(v, origin, 'time HH:MM:SS');
END $$;

-- Flags: true/false and yes/no in any letter case.
CREATE OR REPLACE FUNCTION clean.to_bool(v TEXT, origin TEXT) RETURNS BOOLEAN
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF clean.blank(v) THEN RETURN NULL; END IF;
    CASE lower(btrim(v))
        WHEN 'true', 'yes', 'y' THEN RETURN TRUE;
        WHEN 'false', 'no', 'n' THEN RETURN FALSE;
        ELSE PERFORM clean.fail(v, origin, 'true/false or yes/no');
    END CASE;
END $$;

-- Text: blank -> NULL, otherwise trimmed. Used for codes and names.
CREATE OR REPLACE FUNCTION clean.to_text(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$ SELECT CASE WHEN clean.blank(v) THEN NULL ELSE btrim(v) END $$;

-- County code. Sources write the 5 digit FIPS code with or without the
-- leading zero ('1089' in IPEDS = '01089'). 2 digit values are state level
-- records without a county (HUD: American Samoa '60', Palau '70', ...).
-- They become 'SS000', the Census convention for "whole state, no county".
CREATE OR REPLACE FUNCTION clean.to_geoid(v TEXT, origin TEXT) RETURNS CHAR(5)
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF clean.blank(v) THEN RETURN NULL; END IF;
    IF btrim(v) ~ '^[0-9]{4,5}$' THEN RETURN lpad(btrim(v), 5, '0'); END IF;
    IF btrim(v) ~ '^[0-9]{1,2}$' THEN RETURN lpad(btrim(v), 2, '0') || '000'; END IF;
    PERFORM clean.fail(v, origin, 'county FIPS code');
END $$;

-- BDS writes a letter instead of a number when a cell has no value:
-- D = suppressed, N = not available, X = structurally impossible.
-- The letter is stored in businessdynamicsflag, the measure becomes NULL.
CREATE OR REPLACE FUNCTION clean.unflag(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$ SELECT CASE WHEN v IN ('D', 'N', 'X') THEN NULL ELSE v END $$;

-- Stops the transform if a rule check finds rows (n > 0).
CREATE OR REPLACE FUNCTION clean.assert_zero(n BIGINT, message TEXT) RETURNS VOID
LANGUAGE plpgsql AS $$
BEGIN
    IF n > 0 THEN RAISE EXCEPTION 'check failed (% rows): %', n, message; END IF;
END $$;

-- ACS annotation values: the Census API writes a negative 9 digit code
-- instead of a number (-666666666 = estimate cannot be computed,
-- -555555555 = controlled estimate, no margin of error, ...). The code is
-- stored in demographicsflag, the value becomes NULL.
CREATE OR REPLACE FUNCTION clean.acs_unflag(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$ SELECT CASE WHEN v ~ '^-[0-9]{9}$' THEN NULL ELSE v END $$;

-- ---------------------------------------------------------------------
-- ARWU (predefined, deliberately scrambled file). Unlike the strict
-- functions above, these return NULL for a damaged value instead of
-- stopping, because damage is expected here. 18_arwu.sql keeps every
-- original value that became NULL or was replaced in rankingrawvalue.

-- Remove the single quotes some cells are wrapped in: '2004' -> 2004.
CREATE OR REPLACE FUNCTION clean.unquote(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$ SELECT nullif(btrim(v, ''' '), '') $$;

-- Score and indicators: 0 to 100 with at most one decimal (ARWU format).
-- Anything else (letters inside, two decimals, > 100) is damaged.
CREATE OR REPLACE FUNCTION clean.arwu_score(v TEXT) RETURNS NUMERIC
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE WHEN clean.unquote(v) ~ '^[0-9]{1,3}(\.[0-9])?$'
                 AND clean.unquote(v)::NUMERIC <= 100
                THEN clean.unquote(v)::NUMERIC END $$;

-- Rank and region rank: a number ('12') or a band ('401-500') with lower < upper.
CREATE OR REPLACE FUNCTION clean.arwu_band(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE WHEN clean.unquote(v) ~ '^[1-9][0-9]*$' THEN clean.unquote(v)
                WHEN clean.unquote(v) ~ '^[1-9][0-9]*-[1-9][0-9]*$'
                 AND split_part(clean.unquote(v), '-', 1)::INT < split_part(clean.unquote(v), '-', 2)::INT
                THEN clean.unquote(v) END $$;

-- Country name for comparison: 'UNITED_STATES' and 'United States' -> 'united states'.
CREATE OR REPLACE FUNCTION clean.region_key(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$ SELECT replace(lower(clean.unquote(v)), '_', ' ') $$;

-- University name for matching ARWU with IPEDS: lower case, '&' -> 'and',
-- without a leading 'the', punctuation replaced by spaces.
-- 'The University of California - Berkeley' -> 'university of california berkeley'
CREATE OR REPLACE FUNCTION clean.uni_key(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
    SELECT btrim(regexp_replace(regexp_replace(regexp_replace(lower(v), '&', ' and ', 'g'),
                                               '^\s*the\s+', ''), '[^a-z0-9]+', ' ', 'g')) $$;
