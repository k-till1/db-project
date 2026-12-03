-- BDS: county file (all ages, fagecoarse = 'ALL') and firm age file together.

CREATE TEMP TABLE bds_all ON COMMIT DROP AS
SELECT st || cty AS geoid, year, 'ALL' AS fagecoarse,
       firms, estabs, emp, denom, estabs_entry, estabs_entry_rate, estabs_exit,
       estabs_exit_rate, job_creation, job_creation_births, job_creation_continuers,
       job_creation_rate_births, job_creation_rate, job_destruction, job_destruction_deaths,
       job_destruction_continuers, job_destruction_rate_deaths, job_destruction_rate,
       net_job_creation, net_job_creation_rate, reallocation_rate, firmdeath_firms,
       firmdeath_estabs, firmdeath_emp
FROM staging.bds_cty
UNION ALL
SELECT st || cty, year, fagecoarse,
       firms, estabs, emp, denom, estabs_entry, estabs_entry_rate, estabs_exit,
       estabs_exit_rate, job_creation, job_creation_births, job_creation_continuers,
       job_creation_rate_births, job_creation_rate, job_destruction, job_destruction_deaths,
       job_destruction_continuers, job_destruction_rate_deaths, job_destruction_rate,
       net_job_creation, net_job_creation_rate, reallocation_rate, firmdeath_firms,
       firmdeath_estabs, firmdeath_emp
FROM staging.bds_cty_fac;

INSERT INTO firmageclass SELECT DISTINCT fagecoarse FROM bds_all;

INSERT INTO businessdynamics
SELECT geoid, clean.to_int(year, 'bds.year'), fagecoarse,
       clean.to_int(clean.unflag(firms), 'bds.firms'),
       clean.to_int(clean.unflag(estabs), 'bds.estabs'),
       clean.to_int(clean.unflag(emp), 'bds.emp'),
       clean.to_int(clean.unflag(denom), 'bds.denom'),
       clean.to_int(clean.unflag(estabs_entry), 'bds.estabs_entry'),
       clean.to_num(clean.unflag(estabs_entry_rate), 'bds.estabs_entry_rate'),
       clean.to_int(clean.unflag(estabs_exit), 'bds.estabs_exit'),
       clean.to_num(clean.unflag(estabs_exit_rate), 'bds.estabs_exit_rate'),
       clean.to_int(clean.unflag(job_creation), 'bds.job_creation'),
       clean.to_int(clean.unflag(job_creation_births), 'bds.job_creation_births'),
       clean.to_int(clean.unflag(job_creation_continuers), 'bds.job_creation_continuers'),
       clean.to_num(clean.unflag(job_creation_rate_births), 'bds.job_creation_rate_births'),
       clean.to_num(clean.unflag(job_creation_rate), 'bds.job_creation_rate'),
       clean.to_int(clean.unflag(job_destruction), 'bds.job_destruction'),
       clean.to_int(clean.unflag(job_destruction_deaths), 'bds.job_destruction_deaths'),
       clean.to_int(clean.unflag(job_destruction_continuers), 'bds.job_destruction_continuers'),
       clean.to_num(clean.unflag(job_destruction_rate_deaths), 'bds.job_destruction_rate_deaths'),
       clean.to_num(clean.unflag(job_destruction_rate), 'bds.job_destruction_rate'),
       clean.to_int(clean.unflag(net_job_creation), 'bds.net_job_creation'),
       clean.to_num(clean.unflag(net_job_creation_rate), 'bds.net_job_creation_rate'),
       clean.to_num(clean.unflag(reallocation_rate), 'bds.reallocation_rate'),
       clean.to_int(clean.unflag(firmdeath_firms), 'bds.firmdeath_firms'),
       clean.to_int(clean.unflag(firmdeath_estabs), 'bds.firmdeath_estabs'),
       clean.to_int(clean.unflag(firmdeath_emp), 'bds.firmdeath_emp')
FROM bds_all;

-- One row per flagged cell: turn the 24 measure columns into rows
-- (measure name, cell value) and keep the cells holding D, N or X.
INSERT INTO businessdynamicsflag
SELECT b.geoid, clean.to_int(b.year, 'bds.year'), b.fagecoarse, m.measure, m.value
FROM bds_all b
CROSS JOIN LATERAL (VALUES
    ('firms', firms), ('estabs', estabs), ('emp', emp), ('denom', denom),
    ('estabs_entry', estabs_entry), ('estabs_entry_rate', estabs_entry_rate),
    ('estabs_exit', estabs_exit), ('estabs_exit_rate', estabs_exit_rate),
    ('job_creation', job_creation), ('job_creation_births', job_creation_births),
    ('job_creation_continuers', job_creation_continuers),
    ('job_creation_rate_births', job_creation_rate_births),
    ('job_creation_rate', job_creation_rate), ('job_destruction', job_destruction),
    ('job_destruction_deaths', job_destruction_deaths),
    ('job_destruction_continuers', job_destruction_continuers),
    ('job_destruction_rate_deaths', job_destruction_rate_deaths),
    ('job_destruction_rate', job_destruction_rate), ('net_job_creation', net_job_creation),
    ('net_job_creation_rate', net_job_creation_rate), ('reallocation_rate', reallocation_rate),
    ('firmdeath_firms', firmdeath_firms), ('firmdeath_estabs', firmdeath_estabs),
    ('firmdeath_emp', firmdeath_emp)) AS m(measure, value)
WHERE m.value IN ('D', 'N', 'X');
