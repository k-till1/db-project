-- Standardization (slide 3-71) and distance functions (slides 3-73 to 3-79), schema lib.
-- Own PL/pgSQL, no extension (decision D1). IMMUTABLE STRICT: NULL in, NULL out.

CREATE SCHEMA IF NOT EXISTS lib;

-- ------------------------------------------------------- standardization
-- Slide 3-71: one capitalization, one spelling, one form of abbreviations.
-- Used to compare names and cities. The original value is never replaced,
-- it stays in raw and in the integrated tables.
--   upper case                         'Doña Ana'      -> 'DONA ANA'
--   letters with diacritics -> base    'Añasco'        -> 'ANASCO'
--   'ß' -> 'SS' (slide 3-71 example)
--   '&' -> 'AND'
--   '.' and apostrophe removed         'St. Mary's'    -> 'ST MARYS'
--   other punctuation -> space, runs of spaces -> one space, trimmed
--   blank -> NULL
CREATE OR REPLACE FUNCTION lib.std_name(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT nullif(btrim(regexp_replace(regexp_replace(regexp_replace(
               replace(replace(
                   translate(upper(v),
                             'ÀÁÂÃÄÅÇÈÉÊËÌÍÎÏÑÒÓÔÕÖØÙÚÛÜÝ',
                             'AAAAAACEEEEIIIINOOOOOOUUUUY'),
                   'ß', 'SS'), '&', ' AND '),
               '[.'']', '', 'g'),            -- remove dots and apostrophes
               '[^A-Z0-9]+', ' ', 'g'),      -- other characters -> space
               ' +', ' ', 'g')), '') $$;

-- ------------------------------------------------- distance functions
-- Slide 3-73: distance functions for codes (Hamming) and strings
-- (Soundex, Levenshtein, N-grams).

-- Hamming distance (slide 3-74): number of positions with different
-- symbols. Only defined for codes of the same length, otherwise NULL.
-- lib.hamming('01010101', '01110001') = 2
CREATE OR REPLACE FUNCTION lib.hamming(a TEXT, b TEXT) RETURNS INT
LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT CASE WHEN length(a) = length(b) THEN
        (SELECT count(*)::INT FROM generate_series(1, length(a)) i
         WHERE substr(a, i, 1) <> substr(b, i, 1)) END $$;

-- Soundex (slides 3-75, 3-76): first letter + three digits.
--   B F P V -> 1   C G J K Q S X Z -> 2   D T -> 3   L -> 4   M N -> 5   R -> 6
--   vowels, Y, H and W are dropped
--   a digit equal to the one before is written once (double consonants)
--   stop after three digits, fill short codes with 0
-- lib.soundex('Keller-Sutter') = lib.soundex('Käller-Zuter') = 'K462'
CREATE OR REPLACE FUNCTION lib.soundex(v TEXT) RETURNS TEXT
LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    s      TEXT := regexp_replace(lib.std_name(v), '[^A-Z]', '', 'g');  -- letters only
    code   TEXT;
    last   TEXT;
    digit  TEXT;
    i      INT;
BEGIN
    IF s IS NULL OR s = '' THEN RETURN NULL; END IF;
    code := substr(s, 1, 1);
    last := translate(code, 'BFPVCGJKQSXZDTLMNRAEIOUYHW', '11112222222233455600000000');
    FOR i IN 2 .. length(s) LOOP
        digit := translate(substr(s, i, 1), 'BFPVCGJKQSXZDTLMNRAEIOUYHW', '11112222222233455600000000');
        IF digit <> '0' AND digit <> last THEN
            code := code || digit;
            last := digit;
        END IF;
        EXIT WHEN length(code) = 4;
    END LOOP;
    RETURN rpad(code, 4, '0');
END $$;

-- Levenshtein distance (slide 3-77): smallest number of insertions,
-- deletions and substitutions that turn a into b. Dynamic programming,
-- one row of the m x n table at a time, cost O(m * n).
-- prev[j + 1] = distance between the first i - 1 letters of a and the
-- first j letters of b (arrays start at 1, so index j + 1 holds column j).
-- lib.levenshtein('SWITZERLAND', 'SWAZILAND') = 4
CREATE OR REPLACE FUNCTION lib.levenshtein(a TEXT, b TEXT) RETURNS INT
LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    m    INT := length(a);
    n    INT := length(b);
    prev INT[];
    cur  INT[];
    cost INT;
    i    INT;
    j    INT;
BEGIN
    IF m = 0 THEN RETURN n; END IF;
    IF n = 0 THEN RETURN m; END IF;
    prev := ARRAY(SELECT generate_series(0, n));          -- row 0: 0, 1, ..., n
    FOR i IN 1 .. m LOOP
        cur := ARRAY[i];                                  -- column 0: i deletions
        FOR j IN 1 .. n LOOP
            cost := CASE WHEN substr(a, i, 1) = substr(b, j, 1) THEN 0 ELSE 1 END;
            cur := cur || least(prev[j + 1] + 1,          -- delete a letter of a
                                cur[j] + 1,               -- insert a letter of b
                                prev[j] + cost);          -- substitute (or keep)
        END LOOP;
        prev := cur;
    END LOOP;
    RETURN prev[n + 1];
END $$;

-- Trigrams (slide 3-78): the set of all 3 letter fragments of the string,
-- padded with '#' so the first and last letters also form trigrams.
-- lib.trigrams('ABC') = {##A, #AB, ABC, BC#, C##}
CREATE OR REPLACE FUNCTION lib.trigrams(v TEXT) RETURNS TEXT[]
LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT ARRAY(SELECT DISTINCT substr(p, k, 3)
                 FROM (SELECT '##' || v || '##' AS p) x, generate_series(1, length(p) - 2) k) $$;

-- Jaccard distance (slide 3-79) of two sets: 1 - |A n B| / |A u B|.
-- 0 = same sets, 1 = nothing in common.
CREATE OR REPLACE FUNCTION lib.jaccard_distance(a TEXT[], b TEXT[]) RETURNS NUMERIC
LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT 1 - (SELECT count(*) FROM (SELECT unnest(a) INTERSECT SELECT unnest(b)) i)::NUMERIC
             / nullif((SELECT count(*) FROM (SELECT unnest(a) UNION SELECT unnest(b)) u), 0) $$;

-- Trigram distance of two strings after standardization (3-71 + 3-78 + 3-79).
CREATE OR REPLACE FUNCTION lib.trigram_distance(a TEXT, b TEXT) RETURNS NUMERIC
LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT lib.jaccard_distance(lib.trigrams(lib.std_name(a)),
                                     lib.trigrams(lib.std_name(b))) $$;

-- City names: std_name plus the long form of the abbreviations Saint,
-- Fort and Mount as a separate word (slide 3-71: "consistently use long
-- form for abbreviations"). HUD writes 'SAINT LOUIS', issuers 'St. Louis'.
-- Not used for streets, where 'ST' means 'STREET'.
CREATE OR REPLACE FUNCTION lib.std_city(v TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT btrim(regexp_replace(regexp_replace(regexp_replace(' ' || lib.std_name(v) || ' ',
               ' ST ', ' SAINT ', 'g'), ' FT ', ' FORT ', 'g'), ' MT ', ' MOUNT ', 'g')) $$;
