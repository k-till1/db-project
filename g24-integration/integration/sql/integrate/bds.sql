-- Integrate BDS: clean.bds, clean.bds_flag -> firmageclass, businessdynamics, businessdynamicsflag.

INSERT INTO firmageclass SELECT DISTINCT fagecoarse FROM clean.bds;

INSERT INTO businessdynamics (geoid, year, fagecoarse,
       firms, estabs, emp, denom, estabs_entry, estabs_entry_rate, estabs_exit, estabs_exit_rate,
       job_creation, job_creation_births, job_creation_continuers, job_creation_rate_births,
       job_creation_rate, job_destruction, job_destruction_deaths, job_destruction_continuers,
       job_destruction_rate_deaths, job_destruction_rate, net_job_creation,
       net_job_creation_rate, reallocation_rate, firmdeath_firms, firmdeath_estabs, firmdeath_emp)
SELECT geoid, year, fagecoarse,
       firms, estabs, emp, denom, estabs_entry, estabs_entry_rate, estabs_exit, estabs_exit_rate,
       job_creation, job_creation_births, job_creation_continuers, job_creation_rate_births,
       job_creation_rate, job_destruction, job_destruction_deaths, job_destruction_continuers,
       job_destruction_rate_deaths, job_destruction_rate, net_job_creation,
       net_job_creation_rate, reallocation_rate, firmdeath_firms, firmdeath_estabs, firmdeath_emp
FROM clean.bds;

INSERT INTO businessdynamicsflag (geoid, year, fagecoarse, measure, flag)
SELECT geoid, year, fagecoarse, measure, flag FROM clean.bds_flag;
