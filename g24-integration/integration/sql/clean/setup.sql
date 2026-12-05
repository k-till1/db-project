-- Clean phase (phase A, slide 3-64 step 1): shared tables and dictionaries.
-- Created once and kept. clean/run.py replaces the rows of the sources it runs.

CREATE SCHEMA IF NOT EXISTS clean;

-- Rule catalogue, filled from clean/rules/<source>.py.
CREATE TABLE IF NOT EXISTS clean.rule (
    rule_id     TEXT PRIMARY KEY,         -- e.g. HUD-03
    source      TEXT NOT NULL,
    stage       TEXT NOT NULL CHECK (stage IN ('raw', 'clean')),  -- table the check reads
    attribute   TEXT NOT NULL,
    slide       TEXT NOT NULL,
    problem     TEXT NOT NULL,            -- problem type, slide 3-93
    criterion   TEXT NOT NULL,            -- quality criterion, slides 3-88 to 3-92
    action      TEXT NOT NULL CHECK (action IN ('standardize', 'flag', 'reconcile', 'none')),
    applied_in  TEXT,                     -- file that applies a standardization
    description TEXT NOT NULL,
    check_sql   TEXT NOT NULL,
    after_sql   TEXT,                     -- standardize: rows still non-standard in clean
    expected    BIGINT
);

-- Affected rows. file_id/row_no = line in the raw file (NULL for groups).
CREATE TABLE IF NOT EXISTS clean.finding (
    rule_id TEXT NOT NULL REFERENCES clean.rule ON DELETE CASCADE,
    file_id INT,
    row_no  INT,
    item    TEXT,
    value   TEXT
);

-- History of all runs (slide 3-68: apply, verify, backtrack).
CREATE TABLE IF NOT EXISTS clean.rule_run (
    run_id      INT NOT NULL,
    rule_id     TEXT NOT NULL,
    run_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    rows_before BIGINT,                   -- rows the check finds
    rows_after  BIGINT,                   -- standardize: rows still non-standard after cleaning
    expected    BIGINT,
    status      TEXT NOT NULL,            -- ok | new | reverted
    PRIMARY KEY (run_id, rule_id)
);

-- Data analysis per attribute of the raw tables (slides 3-93 to 3-98).
CREATE TABLE IF NOT EXISTS clean.profile (
    source     TEXT NOT NULL,
    table_name TEXT NOT NULL,
    attribute  TEXT NOT NULL,
    n_rows     BIGINT NOT NULL,
    n_blank    BIGINT NOT NULL,           -- column completeness (3-89)
    n_distinct BIGINT NOT NULL,           -- domain (3-94)
    min_text   TEXT,
    max_text   TEXT,
    n_numeric  BIGINT NOT NULL,
    min_num    NUMERIC,
    max_num    NUMERIC,
    PRIMARY KEY (table_name, attribute)
);
CREATE TABLE IF NOT EXISTS clean.profile_value (  -- most and least frequent values (3-94, 3-98)
    table_name TEXT NOT NULL,
    attribute  TEXT NOT NULL,
    kind       TEXT NOT NULL CHECK (kind IN ('most', 'least')),
    rank       INT NOT NULL,
    value      TEXT,
    cnt        BIGINT NOT NULL,
    PRIMARY KEY (table_name, attribute, kind, rank)
);

-- Dictionaries (slide 3-72). A source is never its own dictionary.
-- HUD ZIP dictionaries are in clean/hud.sql (built from clean.hud).
CREATE OR REPLACE VIEW clean.dict_state AS          -- IPEDS: 59 states and territories
SELECT DISTINCT lpad(btrim(fips), 2, '0') AS state_fips, btrim(stabbr) AS state_abbr
FROM raw.ipeds_hd;

CREATE OR REPLACE VIEW clean.dict_county AS         -- TIGER 2026
SELECT geoid, name, namelsad FROM raw.tiger_county;
