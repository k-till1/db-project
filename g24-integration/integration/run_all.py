"""Whole pipeline: extract -> clean -> integrate.

extract    files -> raw.*      all values as TEXT, file_id/row_no per row. One transaction per source.
clean      raw.* -> clean.*    phase A, see clean/run.py. Stops if a rule count differs.
integrate  clean.* -> public   phase B, one transaction. Copies only, no casts or checks.
           OSM is optional (12 GB): only with --extract osm, see extract/osm.py.

Examples (fish):
    python run_all.py --data-dir ../../data/raw --dsn "dbname=g24"
    python run_all.py --data-dir ../../data/raw --dsn "dbname=g24" --extract none --clean rules
    python run_all.py --data-dir ../../data/raw --dsn "dbname=g24" --extract formd --formd-quarters 2026q3
"""
import argparse
import importlib
import pathlib
import time

import psycopg

import clean.run

SQL = pathlib.Path(__file__).parent / "sql"
SOURCES = ["cpi", "bfs", "bds", "hud", "formd", "acs", "ipeds", "arwu", "tiger"]
OPTIONAL = ["osm"]          # only with --extract osm (12 GB, hours), not in "all"

# Geography first: County must hold every code before the foreign keys are added.
INTEGRATE = ["lib/convert.sql", "lib/arwu.sql", "integrate/schema.sql", "integrate/geography.sql",
             "integrate/cpi.sql", "integrate/bfs.sql", "integrate/bds.sql", "integrate/hud.sql",
             "integrate/formd.sql", "integrate/acs.sql", "integrate/ipeds.sql", "integrate/arwu.sql",
             "integrate/constraints.sql", "integrate/views.sql"]


def extract(conn, source, args):
    conn.execute((SQL / "raw" / f"{source}.sql").read_text())
    conn.execute("DELETE FROM raw.load_log WHERE source = %s", (source,))
    module = importlib.import_module(f"extract.{source}")
    if source == "tiger":
        module.load(conn, args.data_dir, args.dsn)
    elif source == "osm":
        module.load(conn, args.data_dir, args.dsn, args.osm_bbox, args.osm_cache)
    elif source == "formd":
        module.load(conn, args.data_dir, args.formd_quarters)
    else:
        module.load(conn, args.data_dir)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--data-dir", type=pathlib.Path, required=True)
    p.add_argument("--dsn", required=True, help='e.g. "dbname=g24"')
    p.add_argument("--extract", default="all", help="sources to (re)load, 'all' or 'none'")
    p.add_argument("--formd-quarters", type=lambda s: s.split(","), help="e.g. 2026q3 (tests)")
    p.add_argument("--osm-bbox", help='OSM test run on a region: "minlon,minlat,maxlon,maxlat"')
    p.add_argument("--osm-cache", type=int, default=4000, help="osm2pgsql node cache in MB")
    p.add_argument("--clean", choices=["full", "rules", "skip"], default="full",
                   help="full = profile + rules, rules = no profile, skip = reuse clean.* of the last run")
    args = p.parse_args()
    todo = SOURCES if args.extract == "all" else [] if args.extract == "none" else args.extract.split(",")

    with psycopg.connect(args.dsn) as conn:
        conn.execute((SQL / "raw" / "base.sql").read_text())
        conn.commit()
        for source in todo:
            t = time.time()
            print(f"extract {source}")
            extract(conn, source, args)
            conn.execute("ANALYZE")
            conn.commit()
            print(f"  {time.time() - t:.0f} s")

        if args.clean != "skip":
            clean.run.run(conn, clean.run.rules.DEFAULT, args.clean == "full")

        print("integrate (one transaction)")
        todo_sql = list(INTEGRATE)
        # OSM is optional: integrate it only if its clean step has run.
        if conn.execute("SELECT to_regclass('clean.osm_feature')").fetchone()[0]:
            todo_sql.insert(todo_sql.index("integrate/constraints.sql"), "integrate/osm.sql")
        for name in todo_sql:
            t = time.time()
            conn.execute((SQL / name).read_text())
            print(f"  {name} {time.time() - t:.0f} s")
        conn.commit()
    print("finished")


if __name__ == "__main__":
    main()
