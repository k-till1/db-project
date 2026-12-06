-- ARWU helper function (teammates' code, moved unchanged from convert.sql).
-- The repair functions for the scrambled file (unquote, arwu_score,
-- arwu_band, region_key) were replaced by the reference repair in
-- sql/clean/arwu.sql (teammate's cleaning).

-- University name for matching ARWU with IPEDS: lower case, '&' -> 'and',
-- without a leading 'the', punctuation replaced by spaces.
-- 'The University of California - Berkeley' -> 'university of california berkeley'
CREATE OR REPLACE FUNCTION lib.uni_key(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
    SELECT btrim(regexp_replace(regexp_replace(regexp_replace(lower(v), '&', ' and ', 'g'),  -- '&' -> ' and '
                                               '^\s*the\s+', ''), '[^a-z0-9]+', ' ', 'g')) $$;  -- drop leading 'the'; non-alphanumerics -> space
