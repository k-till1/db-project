-- Integrated schema (MS1 relational schema, Group 24).
-- Only primary keys, NOT NULL and CHECK constraints here. Foreign keys and
-- indexes are added AFTER the bulk load (constraints.sql):
-- checking each FK row by row during the load is much slower than one
-- check over the full table at the end.
-- Lines marked "MS2:" are additions to the MS1 schema (see Revision).

DROP TABLE IF EXISTS
    state, panelunit, county, zipcode, zipcountyshare,
    businessapplications, firmageclass, businessdynamics, businessdynamicsflag,
    demographics, demographicsflag, cpiseries, cpivalue,
    institution, region, rankeduniversity, ranking, rankingrawvalue,
    company, offering, filing, issuer, relatedperson, salesrecipient, signature,
    mapfeature, point, line, area, multilinestrings, other_relations
    CASCADE;

-- ===================================================================== Geography
CREATE TABLE state (
    state_fips CHAR(2) PRIMARY KEY,
    state_abbr CHAR(2) UNIQUE                -- NULL if no source names the state
);

-- A panel unit groups county codes that describe the same territory over
-- time (e.g. the 8 old Connecticut counties and the 9 planning regions).
CREATE TABLE panelunit (
    unit_id   VARCHAR(5) PRIMARY KEY,
    unit_name TEXT NOT NULL
);

-- Holds EVERY county code used by any source, also retired codes that are
-- not in TIGER 2026. TIGER columns are NULL for those.
CREATE TABLE county (
    geoid      CHAR(5) PRIMARY KEY CHECK (geoid ~ '^[0-9]{5}$'),  -- exactly 5 digits
    state_fips CHAR(2),                     -- NULL only for HUD placeholder 99999
    unit_id    VARCHAR(5) NOT NULL,
    name       TEXT,                        -- TIGER NAMELSAD, e.g. 'Autauga County'
    bfs_name   TEXT,                        -- name in the BFS file
    land_area  BIGINT,                      -- m2 (TIGER ALAND)
    water_area BIGINT,                      -- m2 (TIGER AWATER)
    shape      geometry(MultiPolygon, 4269),
    short_name TEXT,                        -- TIGER NAME, e.g. 'Autauga'
    countyns   CHAR(8),
    geoidfq    TEXT,
    lsad       CHAR(2),
    classfp    CHAR(2),
    mtfcc      CHAR(5),
    metdivfp   CHAR(5),
    cbsafp     CHAR(5),
    csafp      CHAR(3),
    funcstat   CHAR(1),
    intptlat   NUMERIC(10, 7),
    intptlon   NUMERIC(11, 7)
);

CREATE TABLE zipcode (
    zip   CHAR(5) PRIMARY KEY CHECK (zip ~ '^[0-9]{5}$'),  -- exactly 5 digits
    state CHAR(2)                            -- HUD gives the state only from 2021 on
);

-- HUD crosswalk: share of the addresses of a ZIP that lie in a county.
-- quarter = first day of the quarter (file ZIP-COUNTY_032010 -> 2010-01-01).
CREATE TABLE zipcountyshare (
    zip       CHAR(5) NOT NULL,
    geoid     CHAR(5) NOT NULL,
    quarter   DATE NOT NULL CHECK (extract(day FROM quarter) = 1
                                   AND extract(month FROM quarter) IN (1, 4, 7, 10)),
    city      TEXT,
    res_ratio NUMERIC NOT NULL CHECK (res_ratio BETWEEN 0 AND 1),
    bus_ratio NUMERIC NOT NULL CHECK (bus_ratio BETWEEN 0 AND 1),
    oth_ratio NUMERIC NOT NULL CHECK (oth_ratio BETWEEN 0 AND 1),
    tot_ratio NUMERIC NOT NULL CHECK (tot_ratio BETWEEN 0 AND 1),
    PRIMARY KEY (zip, geoid, quarter)
);

-- ================================================================= Economic panel
-- Wide as delivered: one column per year. NULL = county did not exist.
CREATE TABLE businessapplications (
    geoid  CHAR(5) PRIMARY KEY,
    ba2005 INT, ba2006 INT, ba2007 INT, ba2008 INT, ba2009 INT, ba2010 INT, ba2011 INT,
    ba2012 INT, ba2013 INT, ba2014 INT, ba2015 INT, ba2016 INT, ba2017 INT, ba2018 INT,
    ba2019 INT, ba2020 INT, ba2021 INT, ba2022 INT, ba2023 INT, ba2024 INT, ba2025 INT
);

CREATE TABLE firmageclass (
    fagecoarse TEXT PRIMARY KEY              -- 'a) 0' ... 'e) Left Censored', MS2: 'ALL'
);

CREATE TABLE businessdynamics (
    geoid                       CHAR(5) NOT NULL,
    year                        SMALLINT NOT NULL CHECK (year BETWEEN 1976 AND 2100),
    fagecoarse                  TEXT NOT NULL,
    firms                       INT,
    estabs                      INT,
    emp                         INT,
    denom                       INT,
    estabs_entry                INT,
    estabs_entry_rate           NUMERIC,
    estabs_exit                 INT,
    estabs_exit_rate            NUMERIC,
    job_creation                INT,
    job_creation_births         INT,
    job_creation_continuers     INT,
    job_creation_rate_births    NUMERIC,
    job_creation_rate           NUMERIC,
    job_destruction             INT,
    job_destruction_deaths      INT,
    job_destruction_continuers  INT,
    job_destruction_rate_deaths NUMERIC,
    job_destruction_rate        NUMERIC,
    net_job_creation            INT,
    net_job_creation_rate       NUMERIC,
    reallocation_rate           NUMERIC,
    firmdeath_firms             INT,
    firmdeath_estabs            INT,
    firmdeath_emp               INT,
    PRIMARY KEY (geoid, year, fagecoarse)
);

-- MS2: BDS cells holding a letter instead of a number. The measure is NULL in
-- businessdynamics and the letter is kept here, so no information is lost.
-- D = suppressed (disclosure), N = not available, X = structurally impossible.
CREATE TABLE businessdynamicsflag (
    geoid      CHAR(5) NOT NULL,
    year       SMALLINT NOT NULL,
    fagecoarse TEXT NOT NULL,
    measure    TEXT NOT NULL,
    flag       CHAR(1) NOT NULL CHECK (flag IN ('D', 'N', 'X')),
    PRIMARY KEY (geoid, year, fagecoarse, measure)
);

-- ACS 5-year estimates (_e) and margins of error (_m).
CREATE TABLE demographics (
    geoid                CHAR(5) NOT NULL,
    release_year         SMALLINT NOT NULL,     -- last year of the 5-year period
    series_id            TEXT NOT NULL,         -- CPI series used to deflate income
    name                 TEXT NOT NULL,
    population_e         INT,
    population_m         INT,
    median_hh_income_e   INT,
    median_hh_income_m   INT,
    poverty_universe_e   INT,
    poverty_universe_m   INT,
    below_poverty_e      INT,
    below_poverty_m      INT,
    enrolled_undergrad_e INT,
    enrolled_undergrad_m INT,
    enrolled_graduate_e  INT,
    enrolled_graduate_m  INT,
    PRIMARY KEY (geoid, release_year)
);

-- MS2: ACS annotation values (negative codes like -666666666 instead of a
-- number). The value is NULL in demographics and the code is kept here.
CREATE TABLE demographicsflag (
    geoid        CHAR(5) NOT NULL,
    release_year SMALLINT NOT NULL,
    measure      TEXT NOT NULL,
    code         BIGINT NOT NULL CHECK (code < 0),
    PRIMARY KEY (geoid, release_year, measure)
);

-- ================================================================ Consumer prices
CREATE TABLE cpiseries (
    series_id    TEXT PRIMARY KEY,
    series_title TEXT NOT NULL,
    area         TEXT,
    item         TEXT,
    base_period  TEXT,
    years        TEXT,
    survey       TEXT,      -- MS2: unlabelled header rows of the BLS export
    data_type    TEXT,      -- MS2
    seasonality  TEXT       -- MS2
);

-- NULL = no value published (October 2025, months after the export date).
CREATE TABLE cpivalue (
    series_id TEXT NOT NULL,
    year      SMALLINT NOT NULL,
    jan NUMERIC(8, 3), feb NUMERIC(8, 3), mar NUMERIC(8, 3), apr NUMERIC(8, 3),
    may NUMERIC(8, 3), jun NUMERIC(8, 3), jul NUMERIC(8, 3), aug NUMERIC(8, 3),
    sep NUMERIC(8, 3), oct NUMERIC(8, 3), nov NUMERIC(8, 3), dec NUMERIC(8, 3),
    annual NUMERIC(8, 3), half1 NUMERIC(8, 3), half2 NUMERIC(8, 3),
    PRIMARY KEY (series_id, year)
);

-- ============================================================= Higher education
-- IPEDS HD2025, all columns in lower case. Codes keep the IPEDS values
-- (-1 = not reported, -2 = not applicable), except the three columns used
-- as keys or dates, where -2 becomes NULL (marked below).
CREATE TABLE institution (
    unitid       INT PRIMARY KEY,
    newid        INT,                      -- -2 -> NULL (FK to institution, MS1 merged_into)
    countycd     CHAR(5),                  -- -2 -> NULL, leading zero restored (MS1 located_in)
    instnm       TEXT NOT NULL,
    ialias       TEXT,
    addr         TEXT,
    city         TEXT,
    stabbr       CHAR(2),
    zip          TEXT,                     -- 5 digit or ZIP+4, as delivered
    fips         INT,
    obereg       INT,
    chfnm        TEXT,
    chftitle     TEXT,
    gentele      TEXT,
    ein          TEXT,                     -- text: leading zeros
    ueis         TEXT,
    opeid        TEXT,                     -- text: leading zeros
    opeflag      INT,
    webaddr      TEXT,
    adminurl     TEXT,
    faidurl      TEXT,
    applurl      TEXT,
    npricurl     TEXT,
    veturl       TEXT,
    athurl       TEXT,
    disaurl      TEXT,
    sector       INT,
    iclevel      INT,
    control      INT,
    hloffer      INT,
    ugoffer      INT,
    groffer      INT,
    hdegofr1     INT,
    deggrant     INT,
    hbcu         INT,
    hospital     INT,
    medical      INT,
    tribal       INT,
    locale       INT,
    openpubl     INT,
    act          CHAR(1),
    deathyr      INT,
    closedat     DATE,                     -- -2 -> NULL
    cyactive     INT,
    postsec      INT,
    pseflag      INT,
    pset4flg     INT,
    rptmth       INT,
    instcat      INT,
    c00carnegie  INT,
    c21basic     INT,
    carnegieic   INT,
    carnegiesaec INT,
    carnegiersch INT,
    carnegiesize INT,
    carnegiealf  INT,
    carnegieapm  INT,
    carnegiegpm  INT,
    landgrnt     INT,
    instsize     INT,
    f1systyp     INT,
    f1sysnam     TEXT,
    f1syscod     INT,
    cbsa         INT,
    cbsatype     INT,
    csa          INT,
    countynm     TEXT,
    cngdstcd     INT,
    longitud     NUMERIC(10, 6),
    latitude     NUMERIC(10, 6)
);

CREATE TABLE region (
    region_code CHAR(2) PRIMARY KEY,
    region      TEXT NOT NULL
);

CREATE TABLE rankeduniversity (
    code        TEXT PRIMARY KEY,          -- ARWU url name, e.g. 'harvard-university'
    unitid      INT,                       -- IPEDS institution, US only, NULL if no match
    name        TEXT NOT NULL,             -- name in the latest edition
    logo        TEXT,
    region_code CHAR(2) NOT NULL
);

-- Indicator columns: MS1 names indicator_Alumni ... indicator_N&S, written
-- here in lower case and without '&' so they need no quoting in SQL.
CREATE TABLE ranking (
    code             TEXT NOT NULL,
    year             SMALLINT NOT NULL CHECK (year BETWEEN 2003 AND 2100),
    rank             TEXT,                 -- '1' or a band like '401-500'
    score            NUMERIC(4, 1),        -- published for the top 100 only
    region_ranking   TEXT,                 -- '1' or a band like '27-36'
    indicator_alumni NUMERIC(4, 1),
    indicator_award  NUMERIC(4, 1),
    indicator_hici   NUMERIC(4, 1),
    indicator_ns     NUMERIC(4, 1),
    indicator_pub    NUMERIC(4, 1),
    indicator_pcp    NUMERIC(4, 1),
    name             TEXT NOT NULL,        -- MS2: name as published in that edition
    rank_min         INT,                  -- MS2: rank band split, '401-500' -> 401, 500
    rank_max         INT,                  --      a single rank '12' -> 12, 12
    region_rank_min  INT,
    region_rank_max  INT,
    PRIMARY KEY (code, year)
);

-- MS2: cells of the scrambled ARWU file that were repaired from the reference
-- (clean.arwu_change). The original non-empty text is kept here, ranking
-- holds the reference value.
CREATE TABLE rankingrawvalue (
    code      TEXT NOT NULL,
    year      SMALLINT NOT NULL,
    column_name TEXT NOT NULL,
    raw_value TEXT NOT NULL,
    PRIMARY KEY (code, year, column_name)
);

-- ================================================================== SEC Form D
CREATE TABLE company (
    cik BIGINT PRIMARY KEY
);

CREATE TABLE offering (
    file_num TEXT PRIMARY KEY                -- SEC file number, e.g. '021-123456'
);

CREATE TABLE filing (
    accession_number                TEXT PRIMARY KEY,
    file_num                        TEXT,
    filing_date                     DATE NOT NULL,
    submission_type                 TEXT NOT NULL,     -- D or D/A
    industry_group                  TEXT,
    total_offering_amount           NUMERIC,
    total_amount_sold               NUMERIC,
    previous_accession_number       TEXT,               -- not an FK: often outside the data
    federalexemptions_items_list    TEXT,
    sic_code                        TEXT,
    schemaversion                   TEXT,
    testorlive                      TEXT,
    over100personsflag              BOOLEAN,
    over100issuerflag               BOOLEAN,
    investmentfundtype              TEXT,
    is40act                         BOOLEAN,
    revenuerange                    TEXT,
    aggregatenetassetvaluerange     TEXT,
    isamendment                     BOOLEAN,
    sale_date                       DATE,
    yettooccur                      BOOLEAN,
    morethanoneyear                 BOOLEAN,
    isequitytype                    BOOLEAN,
    isdebttype                      BOOLEAN,
    isoptiontoacquiretype           BOOLEAN,
    issecuritytobeacquiredtype      BOOLEAN,
    ispooledinvestmentfundtype      BOOLEAN,
    istenantincommontype            BOOLEAN,
    ismineralpropertytype           BOOLEAN,
    isothertype                     BOOLEAN,
    descriptionofothertype          TEXT,
    isbusinesscombinationtrans      BOOLEAN,
    buscombclarificationofresp      TEXT,
    minimuminvestmentaccepted       NUMERIC,
    over100recipientflag            BOOLEAN,
    totalremaining                  NUMERIC,
    salesamtclarificationofresp     TEXT,
    hasnonaccreditedinvestors       BOOLEAN,
    numbernonaccreditedinvestors    BIGINT,
    totalnumberalreadyinvested      BIGINT,           -- values up to 1e11 occur
    salescomm_dollaramount          NUMERIC,
    salescomm_isestimate            BOOLEAN,
    findersfee_dollaramount         NUMERIC,
    findersfee_isestimate           BOOLEAN,
    finderfeeclarificationofresp    TEXT,
    grossproceedsused_dollaramount  NUMERIC,
    grossproceedsused_isestimate    BOOLEAN,
    grossproceedsused_clarofresp    TEXT,
    authorizedrepresentative        BOOLEAN,
    -- MS2 additions (no data dropped):
    filing_time                     TIME,              -- time of filing, given up to 2020 Q2
    total_offering_amount_indefinite BOOLEAN NOT NULL, -- file says 'Indefinite', amount is NULL
    totalremaining_indefinite       BOOLEAN NOT NULL   -- file says 'Indefinite', amount is NULL
);

CREATE TABLE issuer (
    accession_number          TEXT NOT NULL,
    issuer_seq_key            INT NOT NULL,
    cik                       BIGINT NOT NULL,
    zip                       CHAR(5),     -- cleaned US ZIP found in HUD, else NULL
    zipcode                   TEXT,        -- as delivered
    is_primaryissuer_flag     BOOLEAN,
    entityname                TEXT,
    entitytype                TEXT,
    entitytypeotherdesc       TEXT,
    issuer_previousname_1     TEXT,
    issuer_previousname_2     TEXT,
    issuer_previousname_3     TEXT,
    edgar_previousname_1      TEXT,
    edgar_previousname_2      TEXT,
    edgar_previousname_3      TEXT,
    street1                   TEXT,
    street2                   TEXT,
    city                      TEXT,
    stateorcountry            TEXT,
    stateorcountrydescription TEXT,
    issuerphonenumber         TEXT,
    jurisdictionofinc         TEXT,
    yearofinc_timespan_choice TEXT,
    yearofinc_value_entered   TEXT,
    PRIMARY KEY (accession_number, issuer_seq_key)
);

CREATE TABLE relatedperson (
    accession_number          TEXT NOT NULL,
    person_seq_key            INT NOT NULL,
    first_name                TEXT,
    middlename                TEXT,
    last_name                 TEXT,
    relationship_1            TEXT,
    relationship_2            TEXT,
    relationship_3            TEXT,
    relationshipclarification TEXT,
    street1                   TEXT,
    street2                   TEXT,
    city                      TEXT,
    stateorcountry            TEXT,
    stateorcountrydescription TEXT,
    zipcode                   TEXT,
    PRIMARY KEY (accession_number, person_seq_key)
);

CREATE TABLE salesrecipient (
    accession_number          TEXT NOT NULL,
    recipient_seq_key         INT NOT NULL,
    recipientname             TEXT,
    recipientcrdnumber        TEXT,
    associatedbdname          TEXT,
    associatedbdcrdnumber     TEXT,
    street1                   TEXT,
    street2                   TEXT,
    city                      TEXT,
    stateorcountry            TEXT,
    stateorcountrydescription TEXT,
    zipcode                   TEXT,
    foreignsolicitation       BOOLEAN,
    states_or_value_list      TEXT,
    descriptions_list         TEXT,
    PRIMARY KEY (accession_number, recipient_seq_key)
);

CREATE TABLE signature (
    accession_number  TEXT NOT NULL,
    signature_seq_key INT NOT NULL,
    signer_name       TEXT,
    issuername        TEXT,
    signaturename     TEXT,
    signaturetitle    TEXT,
    signaturedate     DATE,
    PRIMARY KEY (accession_number, signature_seq_key)
);

-- ====================================================================== OSM
-- MS1: MapFeature with the subtypes Point, Line, Area, MultiLinestrings,
-- Other_Relations (the five layers of the OSM file). Filled only when the
-- optional OSM clean step has run (integrate/osm.sql), empty otherwise.
-- osm_type: OSM element type ('node', 'way', 'relation'); with osm_id it is
-- unique (OSM numbers each element type separately). An area made from a
-- closed way has osm_type 'way' and osm_id = osm_way_id.
-- latitude/longitude: a point's own position, else the centroid of the
-- geometry. geoid: the TIGER county containing that position (situated_in),
-- NULL outside every county (sea, neighbouring countries).
-- MS2: other_tags as JSONB (MS1: hstore text). Import with osm2pgsql: all
-- tags of every tagged node, way and relation are kept (nothing filtered).
CREATE TABLE mapfeature (
    osm_type   TEXT NOT NULL CHECK (osm_type IN ('node', 'way', 'relation')),
    osm_id     BIGINT NOT NULL,
    geoid      CHAR(5),
    name       TEXT,
    other_tags JSONB,
    latitude   NUMERIC(9, 7),
    longitude  NUMERIC(10, 7),
    PRIMARY KEY (osm_type, osm_id)
);

CREATE TABLE point (
    osm_type TEXT NOT NULL, osm_id BIGINT NOT NULL,
    barrier TEXT, highway TEXT, ref TEXT, address TEXT, is_in TEXT, place TEXT, man_made TEXT,
    PRIMARY KEY (osm_type, osm_id)
);

CREATE TABLE line (
    osm_type TEXT NOT NULL, osm_id BIGINT NOT NULL,
    highway TEXT, waterway TEXT, aerialway TEXT, barrier TEXT, man_made TEXT, z_order INT,
    PRIMARY KEY (osm_type, osm_id)
);

CREATE TABLE area (
    osm_type TEXT NOT NULL, osm_id BIGINT NOT NULL,
    osm_way_id BIGINT, type TEXT, aeroway TEXT, amenity TEXT, admin_level TEXT, barrier TEXT,
    boundary TEXT, building TEXT, craft TEXT, geological TEXT, historic TEXT, land_area TEXT,
    landuse TEXT, leisure TEXT, man_made TEXT, military TEXT, "natural" TEXT, office TEXT,
    place TEXT, shop TEXT, sport TEXT, tourism TEXT,
    PRIMARY KEY (osm_type, osm_id)
);

CREATE TABLE multilinestrings (
    osm_type TEXT NOT NULL, osm_id BIGINT NOT NULL, type TEXT,
    PRIMARY KEY (osm_type, osm_id)
);

CREATE TABLE other_relations (
    osm_type TEXT NOT NULL, osm_id BIGINT NOT NULL, type TEXT,
    PRIMARY KEY (osm_type, osm_id)
);
