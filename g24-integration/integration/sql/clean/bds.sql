-- Clean BDS: raw.bds_cty (all ages, fagecoarse 'ALL') and raw.bds_cty_fac ->
-- clean.bds (typed) and clean.bds_flag. A cell D/N/X becomes NULL in clean.bds,
-- the letter is kept in clean.bds_flag (BDS-02).

CREATE TEMP TABLE bds_text ON COMMIT DROP AS
SELECT file_id, row_no, st || cty AS geoid, year, 'ALL' AS fagecoarse, firms, estabs, emp, denom, estabs_entry, estabs_entry_rate, estabs_exit, estabs_exit_rate, job_creation, job_creation_births, job_creation_continuers, job_creation_rate_births, job_creation_rate, job_destruction, job_destruction_deaths, job_destruction_continuers, job_destruction_rate_deaths, job_destruction_rate, net_job_creation, net_job_creation_rate, reallocation_rate, firmdeath_firms, firmdeath_estabs, firmdeath_emp
FROM raw.bds_cty
UNION ALL
SELECT file_id, row_no, st || cty, year, fagecoarse, firms, estabs, emp, denom, estabs_entry, estabs_entry_rate, estabs_exit, estabs_exit_rate, job_creation, job_creation_births, job_creation_continuers, job_creation_rate_births, job_creation_rate, job_destruction, job_destruction_deaths, job_destruction_continuers, job_destruction_rate_deaths, job_destruction_rate, net_job_creation, net_job_creation_rate, reallocation_rate, firmdeath_firms, firmdeath_estabs, firmdeath_emp
FROM raw.bds_cty_fac;

DROP TABLE IF EXISTS clean.bds;
CREATE TABLE clean.bds AS
SELECT file_id, row_no, geoid, lib.to_int(year, 'bds.year') AS year, fagecoarse,
       lib.to_int(lib.unflag(firms), 'bds.firms') AS firms,
       lib.to_int(lib.unflag(estabs), 'bds.estabs') AS estabs,
       lib.to_int(lib.unflag(emp), 'bds.emp') AS emp,
       lib.to_int(lib.unflag(denom), 'bds.denom') AS denom,
       lib.to_int(lib.unflag(estabs_entry), 'bds.estabs_entry') AS estabs_entry,
       lib.to_num(lib.unflag(estabs_entry_rate), 'bds.estabs_entry_rate') AS estabs_entry_rate,
       lib.to_int(lib.unflag(estabs_exit), 'bds.estabs_exit') AS estabs_exit,
       lib.to_num(lib.unflag(estabs_exit_rate), 'bds.estabs_exit_rate') AS estabs_exit_rate,
       lib.to_int(lib.unflag(job_creation), 'bds.job_creation') AS job_creation,
       lib.to_int(lib.unflag(job_creation_births), 'bds.job_creation_births') AS job_creation_births,
       lib.to_int(lib.unflag(job_creation_continuers), 'bds.job_creation_continuers') AS job_creation_continuers,
       lib.to_num(lib.unflag(job_creation_rate_births), 'bds.job_creation_rate_births') AS job_creation_rate_births,
       lib.to_num(lib.unflag(job_creation_rate), 'bds.job_creation_rate') AS job_creation_rate,
       lib.to_int(lib.unflag(job_destruction), 'bds.job_destruction') AS job_destruction,
       lib.to_int(lib.unflag(job_destruction_deaths), 'bds.job_destruction_deaths') AS job_destruction_deaths,
       lib.to_int(lib.unflag(job_destruction_continuers), 'bds.job_destruction_continuers') AS job_destruction_continuers,
       lib.to_num(lib.unflag(job_destruction_rate_deaths), 'bds.job_destruction_rate_deaths') AS job_destruction_rate_deaths,
       lib.to_num(lib.unflag(job_destruction_rate), 'bds.job_destruction_rate') AS job_destruction_rate,
       lib.to_int(lib.unflag(net_job_creation), 'bds.net_job_creation') AS net_job_creation,
       lib.to_num(lib.unflag(net_job_creation_rate), 'bds.net_job_creation_rate') AS net_job_creation_rate,
       lib.to_num(lib.unflag(reallocation_rate), 'bds.reallocation_rate') AS reallocation_rate,
       lib.to_int(lib.unflag(firmdeath_firms), 'bds.firmdeath_firms') AS firmdeath_firms,
       lib.to_int(lib.unflag(firmdeath_estabs), 'bds.firmdeath_estabs') AS firmdeath_estabs,
       lib.to_int(lib.unflag(firmdeath_emp), 'bds.firmdeath_emp') AS firmdeath_emp
FROM bds_text;

DROP TABLE IF EXISTS clean.bds_flag;
CREATE TABLE clean.bds_flag AS
SELECT b.file_id, b.row_no, b.geoid, lib.to_int(b.year, 'bds.year') AS year, b.fagecoarse,
       m.measure, m.value AS flag
FROM bds_text b
CROSS JOIN LATERAL (VALUES
    ('firms', firms),
    ('estabs', estabs),
    ('emp', emp),
    ('denom', denom),
    ('estabs_entry', estabs_entry),
    ('estabs_entry_rate', estabs_entry_rate),
    ('estabs_exit', estabs_exit),
    ('estabs_exit_rate', estabs_exit_rate),
    ('job_creation', job_creation),
    ('job_creation_births', job_creation_births),
    ('job_creation_continuers', job_creation_continuers),
    ('job_creation_rate_births', job_creation_rate_births),
    ('job_creation_rate', job_creation_rate),
    ('job_destruction', job_destruction),
    ('job_destruction_deaths', job_destruction_deaths),
    ('job_destruction_continuers', job_destruction_continuers),
    ('job_destruction_rate_deaths', job_destruction_rate_deaths),
    ('job_destruction_rate', job_destruction_rate),
    ('net_job_creation', net_job_creation),
    ('net_job_creation_rate', net_job_creation_rate),
    ('reallocation_rate', reallocation_rate),
    ('firmdeath_firms', firmdeath_firms),
    ('firmdeath_estabs', firmdeath_estabs),
    ('firmdeath_emp', firmdeath_emp)) AS m(measure, value)
WHERE m.value IN ('D', 'N', 'X');

ANALYZE clean.bds, clean.bds_flag;
