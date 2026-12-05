-- ARWU helper functions (teammates' code, moved unchanged from convert.sql).

-- ---------------------------------------------------------------------
-- ARWU (predefined, deliberately scrambled file). Unlike the strict
-- functions above, these return NULL for a damaged value instead of
-- stopping, because damage is expected here. integrate/arwu.sql keeps every
-- original value that became NULL or was replaced in rankingrawvalue.

-- Remove the single quotes some cells are wrapped in: '2004' -> 2004.
CREATE OR REPLACE FUNCTION lib.unquote(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$ SELECT nullif(btrim(v, ''' '), '') $$;

-- Score and indicators: 0 to 100 with at most one decimal (ARWU format).
-- Anything else (letters inside, two decimals, > 100) is damaged.
CREATE OR REPLACE FUNCTION lib.arwu_score(v TEXT) RETURNS NUMERIC
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE WHEN lib.unquote(v) ~ '^[0-9]{1,3}(\.[0-9])?$'
                 AND lib.unquote(v)::NUMERIC <= 100
                THEN lib.unquote(v)::NUMERIC END $$;

-- Rank and region rank: a number ('12') or a band ('401-500') with lower < upper.
CREATE OR REPLACE FUNCTION lib.arwu_band(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE WHEN lib.unquote(v) ~ '^[1-9][0-9]*$' THEN lib.unquote(v)
                WHEN lib.unquote(v) ~ '^[1-9][0-9]*-[1-9][0-9]*$'
                 AND split_part(lib.unquote(v), '-', 1)::INT < split_part(lib.unquote(v), '-', 2)::INT
                THEN lib.unquote(v) END $$;

-- Country name for comparison: 'UNITED_STATES' and 'United States' -> 'united states'.
CREATE OR REPLACE FUNCTION lib.region_key(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$ SELECT replace(lower(lib.unquote(v)), '_', ' ') $$;

-- University name for matching ARWU with IPEDS: lower case, '&' -> 'and',
-- without a leading 'the', punctuation replaced by spaces.
-- 'The University of California - Berkeley' -> 'university of california berkeley'
CREATE OR REPLACE FUNCTION lib.uni_key(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
    SELECT btrim(regexp_replace(regexp_replace(regexp_replace(lower(v), '&', ' and ', 'g'),
                                               '^\s*the\s+', ''), '[^a-z0-9]+', ' ', 'g')) $$;
