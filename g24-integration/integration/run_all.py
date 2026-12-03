"""Run the whole integration pipeline.

Phase 1 (extract): raw files -> schema staging, all values as TEXT.
    One transaction per source, so one source can be reloaded alone.
Phase 2 (transform): staging -> integrated tables in schema public.
    All SQL files run in ONE transaction: if any value cannot be
    converted, everything is rolled back and the database stays as before.

Examples (fish):
    python run_all.py --data-dir ../../data/raw --dsn "dbname=g24"
    python run_all.py --data-dir ../../data/raw --dsn "dbname=g24" --extract none
    python run_all.py --data-dir ../../data/raw --dsn "dbname=g24" --extract formd --formd-quarters 2026q3
"""
import argparse
import pathlib
import time

import psycopg

import extract_acs, extract_arwu, extract_bds, extract_bfs, extract_cpi
import extract_formd, extract_hud, extract_ipeds, extract_tiger

HERE = pathlib.Path(__file__).parent
SQL = HERE / "sql"
SOURCES = ["cpi", "bfs", "bds", "hud", "formd", "acs", "ipeds", "arwu", "tiger"]

# Phase 2, in this order. Geography first, because County must hold every
# code used by any source before the foreign keys are added at the end.
TRANSFORM = ["01_functions.sql", "02_schema.sql",
             "10_geography.sql", "11_cpi.sql", "12_bfs.sql", "13_bds.sql", "14_hud.sql",
             "15_formd.sql", "16_acs.sql", "17_ipeds.sql", "18_arwu.sql",
             "20_constraints_indexes.sql", "30_views.sql"]


def extract(conn, source, args):
    """Recreate the staging tables of one source and load its files."""
    conn.execute((SQL / "staging" / f"{source}.sql").read_text())
    conn.execute("DELETE FROM staging.load_log WHERE source = %s", (source,))
    if source == "tiger":
        extract_tiger.load(conn, args.data_dir, args.dsn)
    elif source == "formd":
        extract_formd.load(conn, args.data_dir, args.formd_quarters)
    else:
        globals()[f"extract_{source}"].load(conn, args.data_dir)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--data-dir", type=pathlib.Path, required=True)
    p.add_argument("--dsn", required=True, help='libpq connection string, e.g. "dbname=g24"')
    p.add_argument("--extract", default="all",
                   help="comma separated sources to (re)load into staging, 'all' or 'none'")
    p.add_argument("--formd-quarters", type=lambda s: s.split(","),
                   help="only these Form D archives, e.g. 2026q3 (for tests)")
    args = p.parse_args()
    todo = SOURCES if args.extract == "all" else [] if args.extract == "none" else args.extract.split(",")

    with psycopg.connect(args.dsn) as conn:
        conn.execute((SQL / "staging" / "base.sql").read_text())
        conn.commit()
        for source in todo:
            t = time.time()
            print(f"extract {source}")
            extract(conn, source, args)
            conn.execute(f"ANALYZE")   # fresh statistics for the planner
            conn.commit()
            print(f"  done in {time.time() - t:.0f} s")

        print("transform (one transaction)")
        for name in TRANSFORM:
            t = time.time()
            conn.execute((SQL / name).read_text())
            print(f"  {name} {time.time() - t:.0f} s")
        conn.commit()
    print("finished")


if __name__ == "__main__":
    main()
