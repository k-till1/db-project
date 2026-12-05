-- Foreign keys and indexes, added after all data is loaded (handout tip:
-- one check over the full table is much faster than a check per inserted row).
-- If a foreign key fails here, a source uses a code the referenced table
-- does not have, and the whole transform is rolled back.
--
-- Weak entities (rows that only exist as part of another row) use
-- ON DELETE CASCADE: deleting a filing deletes its issuers, persons, ...

-- ------------------------------------------------------------ geography
ALTER TABLE county ADD FOREIGN KEY (state_fips) REFERENCES state;
ALTER TABLE county ADD FOREIGN KEY (unit_id) REFERENCES panelunit;
ALTER TABLE zipcountyshare ADD FOREIGN KEY (zip) REFERENCES zipcode;
ALTER TABLE zipcountyshare ADD FOREIGN KEY (geoid) REFERENCES county;

-- ------------------------------------------------------- economic panel
ALTER TABLE businessapplications ADD FOREIGN KEY (geoid) REFERENCES county;
ALTER TABLE businessdynamics ADD FOREIGN KEY (geoid) REFERENCES county;
ALTER TABLE businessdynamics ADD FOREIGN KEY (fagecoarse) REFERENCES firmageclass;
ALTER TABLE businessdynamicsflag ADD FOREIGN KEY (geoid, year, fagecoarse)
    REFERENCES businessdynamics ON DELETE CASCADE;
ALTER TABLE demographics ADD FOREIGN KEY (geoid) REFERENCES county;
ALTER TABLE demographics ADD FOREIGN KEY (series_id, release_year) REFERENCES cpivalue (series_id, year);
ALTER TABLE demographicsflag ADD FOREIGN KEY (geoid, release_year)
    REFERENCES demographics ON DELETE CASCADE;
ALTER TABLE cpivalue ADD FOREIGN KEY (series_id) REFERENCES cpiseries;

-- ----------------------------------------------------- higher education
ALTER TABLE institution ADD FOREIGN KEY (newid) REFERENCES institution;
ALTER TABLE institution ADD FOREIGN KEY (countycd) REFERENCES county;
ALTER TABLE rankeduniversity ADD FOREIGN KEY (unitid) REFERENCES institution;
ALTER TABLE rankeduniversity ADD FOREIGN KEY (region_code) REFERENCES region;
ALTER TABLE ranking ADD FOREIGN KEY (code) REFERENCES rankeduniversity ON DELETE CASCADE;
ALTER TABLE rankingrawvalue ADD FOREIGN KEY (code, year) REFERENCES ranking ON DELETE CASCADE;

-- ----------------------------------------------------------- SEC Form D
ALTER TABLE filing ADD FOREIGN KEY (file_num) REFERENCES offering;
ALTER TABLE issuer ADD FOREIGN KEY (accession_number) REFERENCES filing ON DELETE CASCADE;
ALTER TABLE issuer ADD FOREIGN KEY (cik) REFERENCES company;
ALTER TABLE issuer ADD FOREIGN KEY (zip) REFERENCES zipcode;
ALTER TABLE relatedperson ADD FOREIGN KEY (accession_number) REFERENCES filing ON DELETE CASCADE;
ALTER TABLE salesrecipient ADD FOREIGN KEY (accession_number) REFERENCES filing ON DELETE CASCADE;
ALTER TABLE signature ADD FOREIGN KEY (accession_number) REFERENCES filing ON DELETE CASCADE;

-- ------------------------------------------------------------------ OSM
ALTER TABLE mapfeature ADD FOREIGN KEY (geoid) REFERENCES county;
ALTER TABLE point ADD FOREIGN KEY (osm_type, osm_id) REFERENCES mapfeature ON DELETE CASCADE;
ALTER TABLE line ADD FOREIGN KEY (osm_type, osm_id) REFERENCES mapfeature ON DELETE CASCADE;
ALTER TABLE area ADD FOREIGN KEY (osm_type, osm_id) REFERENCES mapfeature ON DELETE CASCADE;
ALTER TABLE multilinestrings ADD FOREIGN KEY (osm_type, osm_id) REFERENCES mapfeature ON DELETE CASCADE;
ALTER TABLE other_relations ADD FOREIGN KEY (osm_type, osm_id) REFERENCES mapfeature ON DELETE CASCADE;

-- --------------------------------------------------------------- indexes
-- PostgreSQL creates a B+ tree index for every primary key automatically.
-- Extra B+ tree indexes on foreign key columns that are not the first
-- column of a primary key (joins and ON DELETE CASCADE checks use them)
-- and on columns used for range selections (years, dates).
CREATE INDEX ON county (state_fips);
CREATE INDEX ON county (unit_id);
CREATE INDEX ON zipcountyshare (geoid);              -- county -> its ZIP codes
CREATE INDEX ON businessdynamics (year);
CREATE INDEX ON institution (countycd);
CREATE INDEX ON rankeduniversity (unitid);
CREATE INDEX ON ranking (year);
CREATE INDEX ON filing (file_num);
CREATE INDEX ON filing (filing_date);
CREATE INDEX ON issuer (cik);
CREATE INDEX ON issuer (zip);
-- Spatial index (GiST, an R-tree like structure) for point-in-county tests.
CREATE INDEX ON county USING gist (shape);

ANALYZE;
CREATE INDEX ON mapfeature (geoid);                 -- county -> its map features
