"""Clean phase (phase A, slide 3-64 step 1): raw.* -> clean.*

Per source, in this order:
  1. rules with stage 'raw'    format checks on the raw text
  2. sql/clean/<source>.sql    build the clean tables (typed, standardized, with file_id/row_no)
  3. rules with stage 'clean'  consistency and dictionary checks on the clean tables
  4. after_sql                 standardize rules: rows still non-standard (rows_after)
Every rule: apply, verify against `expected`, backtrack on difference (slide 3-68).
raw.* is never changed (slide 3-100).

Usage (fish, from integration/):
    python -m clean.run --dsn "dbname=g24"
    python -m clean.run --dsn "dbname=g24" --only hud,formd --no-profile
    python -m clean.run --dsn "dbname=g24" --catalogue ../CLEANING_RULES.md
"""
import argparse
import pathlib
import time

import psycopg

from clean import rules
from extract.common import raw_columns

SQL = pathlib.Path(__file__).parent.parent / "sql"

PROFILE_TABLES = {
    # raw.tiger_county is typed by ogr2ogr (numbers, geometry), not TEXT like the
    # other raw tables, so the text profile does not apply. TIG-04 measures NULLs.
    "tiger": [],
    "cpi": ["raw.cpi", "raw.cpi_header"],
    "bfs": ["raw.bfs"],
    "bds": ["raw.bds_cty", "raw.bds_cty_fac"],
    "hud": ["raw.hud"],
    "osm": [],                    # typed by ogr2ogr, like TIGER
    "acs": ["raw.acs"],
    "ipeds": ["raw.ipeds_hd"],
    "arwu": ["raw.arwu", "raw.arwu_reference"],
    "formd": ["raw.formd_submission", "raw.formd_offering", "raw.formd_issuers",
              "raw.formd_relatedpersons", "raw.formd_recipients", "raw.formd_signatures"],
}
NUMBER = r"'^-?[0-9]+(\.[0-9]+)?$'"
TOP = 5


class Backtrack(Exception):
    """Raised inside a savepoint to undo one rule."""


def run_sql(conn, path):
    t = time.time()
    conn.execute(path.read_text())
    print(f"  {path.relative_to(SQL)} {time.time() - t:.0f} s")


def setup(conn):
    for f in ("lib/convert.sql", "lib/similarity.sql", "clean/setup.sql"):
        run_sql(conn, SQL / f)


def profile(conn, source):
    """Domain, completeness (3-89, 3-94), most and least frequent values (3-98)."""
    for table in PROFILE_TABLES[source]:
        t = time.time()
        conn.execute("DELETE FROM clean.profile WHERE table_name = %s", (table,))
        conn.execute("DELETE FROM clean.profile_value WHERE table_name = %s", (table,))
        for col in raw_columns(conn, table):
            conn.execute(f"""
                INSERT INTO clean.profile
                SELECT %s, %s, %s, count(*),
                       count(*) FILTER (WHERE {col} IS NULL OR btrim({col}) = ''),
                       count(DISTINCT {col}), min({col}), max({col}),
                       count(*) FILTER (WHERE {col} ~ {NUMBER}),
                       min(CASE WHEN {col} ~ {NUMBER} THEN {col}::NUMERIC END),
                       max(CASE WHEN {col} ~ {NUMBER} THEN {col}::NUMERIC END)
                FROM {table}""", (source, table, col))
            for kind, order in (("most", "DESC"), ("least", "ASC")):
                conn.execute(f"""
                    INSERT INTO clean.profile_value
                    SELECT %s, %s, %s, row_number() OVER (ORDER BY cnt {order}, value), value, cnt
                    FROM (SELECT {col} AS value, count(*) AS cnt FROM {table}
                          GROUP BY {col} ORDER BY cnt {order}, value LIMIT {TOP}) g""",
                             (table, col, kind))
        print(f"  profile {table} {time.time() - t:.0f} s")


def register(conn, source_rules):
    """Replace the rules (and by cascade the findings) of one source."""
    conn.execute("DELETE FROM clean.rule WHERE source = %s", (source_rules[0].source,))
    for r in source_rules:
        conn.execute("""INSERT INTO clean.rule (rule_id, source, stage, attribute, slide, problem, criterion,
                                                action, applied_in, description, check_sql, after_sql, expected)
                        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)""",
                     (r.rule_id, r.source, r.stage, r.attribute, r.slide, r.problem, r.criterion,
                      r.action, r.applied_in, r.description, r.sql, r.after_sql, r.expected))


def apply(conn, run_id, r):
    """Apply, verify, backtrack. Returns True if the count is as expected."""
    t = time.time()
    n = None
    try:
        with conn.transaction():                          # SAVEPOINT
            # Rule SQL is our own constant text, sent without parameters ('%' in LIKE).
            if r.store:
                n = conn.execute(f"INSERT INTO clean.finding (rule_id, file_id, row_no, item, value) "
                                 f"SELECT '{r.rule_id}', file_id, row_no, item, value FROM ({r.sql}) q").rowcount
            else:
                n = conn.execute(f"SELECT count(*) FROM ({r.sql}) q").fetchone()[0]
            if r.expected is not None and n != r.expected:
                raise Backtrack()                         # ROLLBACK TO SAVEPOINT
        status = "ok" if r.expected is not None else "new"
    except Backtrack:
        status = "reverted"
    conn.execute("INSERT INTO clean.rule_run (run_id, rule_id, rows_before, expected, status) "
                 "VALUES (%s, %s, %s, %s, %s)", (run_id, r.rule_id, n, r.expected, status))
    mark = "!!" if status == "reverted" else "  "
    exp = "-" if r.expected is None else f"{r.expected:,}"
    print(f"{mark} {r.rule_id:<7} {n:>10,} expected {exp:>10} {time.time() - t:4.0f} s  {r.description[:50]}")
    return status != "reverted"


def after(conn, run_id, r):
    n = conn.execute(f"SELECT count(*) FROM ({r.after_sql}) q").fetchone()[0]
    conn.execute("UPDATE clean.rule_run SET rows_after = %s WHERE run_id = %s AND rule_id = %s",
                 (n, run_id, r.rule_id))
    print(f"{'  ' if n == 0 else '!!'} {r.rule_id:<7} after cleaning: {n:,} non-standard")
    return n == 0


def clean_source(conn, run_id, source, do_profile):
    """Steps 1 to 4 for one source. Returns the number of failed checks."""
    print(f"clean {source}")
    source_rules = rules.SOURCES[source]
    register(conn, source_rules)
    if do_profile:
        profile(conn, source)
    failed = sum(not apply(conn, run_id, r) for r in source_rules if r.stage == "raw")
    run_sql(conn, SQL / "clean" / f"{source}.sql")
    failed += sum(not apply(conn, run_id, r) for r in source_rules if r.stage == "clean")
    failed += sum(not after(conn, run_id, r) for r in source_rules if r.after_sql)
    return failed


def run(conn, sources, do_profile=True):
    """Whole clean phase. Raises SystemExit if a count differs (integrate must not run)."""
    setup(conn)
    run_id = conn.execute("SELECT coalesce(max(run_id), 0) + 1 FROM clean.rule_run").fetchone()[0]
    failed = sum(clean_source(conn, run_id, s, do_profile) for s in sources)
    conn.commit()                                         # findings are kept also on failure
    if failed:
        raise SystemExit(f"clean: {failed} check(s) differ from expected (!! above). Integrate not run.")
    print(f"clean: run {run_id} ok")


def write_catalogue(conn, path):
    """Rule catalogue (markdown) from clean.rule and the last clean.rule_run."""
    rows = conn.execute("""
        SELECT r.rule_id, r.source, r.stage, r.attribute, r.slide, r.problem, r.criterion, r.action,
               r.applied_in, r.description, r.check_sql, rr.rows_before, rr.rows_after, rr.status
        FROM clean.rule r
        LEFT JOIN clean.rule_run rr ON rr.rule_id = r.rule_id
             AND rr.run_id = (SELECT max(run_id) FROM clean.rule_run x WHERE x.rule_id = r.rule_id)
        ORDER BY r.source, length(r.rule_id), r.rule_id""").fetchall()
    out = ["# Clean phase: rule catalogue", "",
           "Generated by `python -m clean.run --catalogue`.", "",
           "Stage: table the check reads (`raw` text or `clean` typed).",
           "Action: **standardize** = repaired in `applied_in`, raw value kept. **flag** = recorded in",
           "`clean.finding`, nothing changed. **reconcile** = duplicates resolved. **none** = measured only.",
           "Rows after: standardize rules only, rows still non-standard in `clean`.", "",
           "| Rule | Stage | Attribute | Problem | Criterion | Action | Rows | Rows after | Description |",
           "|---|---|---|---|---|---|---|---|---|"]
    for (rid, _src, stage, attr, _slide, prob, crit, action, applied, desc, _sql,
         before, aft, status) in rows:
        act = action + (f" ({applied})" if applied else "")
        cnt = "" if before is None else f"{before:,}" + (" !!" if status == "reverted" else "")
        aft = "" if aft is None else f"{aft:,}"
        out.append(f"| {rid} | {stage} | {attr} | {prob} | {crit} | {act} | {cnt} | {aft} | "
                   f"{desc.replace('|', '/')} |")
    out += ["", "## Check queries", ""]
    for row in rows:
        out += [f"### {row[0]}", "", "```sql", row[10].strip(), "```", ""]
    pathlib.Path(path).write_text("\n".join(out))
    print(f"catalogue written to {path}")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--dsn", required=True)
    p.add_argument("--no-profile", action="store_true")
    p.add_argument("--only", type=lambda s: s.lower().split(","), default=rules.DEFAULT,
                   help=f"default: all but {sorted(rules.OPTIONAL)}")
    p.add_argument("--catalogue", help="only write the catalogue from the last run")
    args = p.parse_args()
    with psycopg.connect(args.dsn) as conn:
        if args.catalogue:
            write_catalogue(conn, args.catalogue)
            return
        unknown = set(args.only) - set(rules.SOURCES)
        if unknown:
            raise SystemExit(f"unknown source(s) {sorted(unknown)}, known: {list(rules.SOURCES)}")
        run(conn, [s for s in rules.SOURCES if s in args.only], not args.no_profile)


if __name__ == "__main__":
    main()
