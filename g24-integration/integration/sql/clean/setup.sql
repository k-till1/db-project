-- Cleaning: shared tables and dictionaries.
-- Created once and kept. clean/run.py replaces the rows of the sources it runs.

CREATE SCHEMA IF NOT EXISTS clean;

-- Rule catalogue, filled from clean/rules/<source>.py.
CREATE TABLE IF NOT EXISTS clean.rule (
    rule_id     TEXT PRIMARY KEY,         -- e.g. HUD-03
    source      TEXT NOT NULL,
    stage       TEXT NOT NULL CHECK (stage IN ('raw', 'clean')),  -- table the check reads
    attribute   TEXT NOT NULL,
    problem     TEXT NOT NULL,            -- problem type
    criterion   TEXT NOT NULL,            -- quality criterion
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

-- History of all runs (apply, verify, backtrack).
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

-- Data analysis (profiling) per attribute of the raw tables.
CREATE TABLE IF NOT EXISTS clean.profile (
    source     TEXT NOT NULL,
    table_name TEXT NOT NULL,
    attribute  TEXT NOT NULL,
    n_rows     BIGINT NOT NULL,
    n_blank    BIGINT NOT NULL,           -- column completeness
    n_distinct BIGINT NOT NULL,           -- domain
    min_text   TEXT,
    max_text   TEXT,
    n_numeric  BIGINT NOT NULL,
    min_num    NUMERIC,
    max_num    NUMERIC,
    PRIMARY KEY (table_name, attribute)
);
CREATE TABLE IF NOT EXISTS clean.profile_value (  -- most and least frequent values
    table_name TEXT NOT NULL,
    attribute  TEXT NOT NULL,
    kind       TEXT NOT NULL CHECK (kind IN ('most', 'least')),
    rank       INT NOT NULL,
    value      TEXT,
    cnt        BIGINT NOT NULL,
    PRIMARY KEY (table_name, attribute, kind, rank)
);

-- Dictionaries (look-up). A source is never its own dictionary.
-- HUD ZIP dictionaries are in clean/hud.sql (built from clean.hud).
-- clean.dict_state (IPEDS: 59 states and territories) is built in clean/ipeds.sql.

-- clean.dict_county (TIGER 2026) is built in clean/tiger.sql.
