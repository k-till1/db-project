-- Lineage tables shared by all sources. Created once, never dropped by a
-- normal run, so the history of loaded files stays visible.
CREATE EXTENSION IF NOT EXISTS postgis;   -- TIGER shapes, IPEDS/OSM points
CREATE SCHEMA IF NOT EXISTS raw;

CREATE TABLE IF NOT EXISTS raw.load_log (
    file_id    SERIAL PRIMARY KEY,
    source     TEXT NOT NULL,          -- cpi, bfs, bds, hud, formd, acs, ipeds, arwu, tiger, osm
    file_name  TEXT NOT NULL,          -- for zip members: archive/member
    sha256     TEXT NOT NULL,
    file_bytes BIGINT NOT NULL,
    row_count  BIGINT,                 -- data rows written to raw
    loaded_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Non-data rows (titles, footnotes, repeated header rows). Kept so that
-- nothing in a raw file is lost, not even text outside the table.
CREATE TABLE IF NOT EXISTS raw.file_notes (
    file_id INT NOT NULL REFERENCES raw.load_log ON DELETE CASCADE,
    row_no  INT NOT NULL,
    text    TEXT NOT NULL,
    PRIMARY KEY (file_id, row_no)
);
