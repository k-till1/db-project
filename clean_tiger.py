import argparse

import pandas as pd
import psycopg
from psycopg import sql

# Code pages that Excel / Windows often use by mistake to read UTF-8 text.
# CP437 produces 'Do├▒a Ana', Windows-1252 produces 'DoÃ±a Ana'.
WRONG_ENCODINGS = ["cp437", "cp1252"]


def fix_broken_letters(text):
    if not isinstance(text, str) or text.isascii():
        return text                                    # plain ASCII cannot be broken
    for encoding in WRONG_ENCODINGS:
        try:
            repaired = text.encode(encoding).decode("utf-8")
        except (UnicodeEncodeError, UnicodeDecodeError):
            continue                                   # not broken in this way -> try the next one
        if repaired != text:
            return repaired
    return text                                        # e.g. a correct 'Doña Ana' stays as it is


def empty_to_none(value):
    if value is None or pd.isna(value):
        return None
    if isinstance(value, str) and value.strip() == "":
        return None
    return value


def read_excel(path):
    # dtype=str: read every cell as text, so codes keep their leading zeros
    # ('01003' must not become 1003). keep_default_na=False: only really empty
    # cells are missing - a value like 'NA' is kept as text.
    df = pd.read_excel(path, dtype=str, keep_default_na=False, na_values=[""])
    df.columns = [c.strip().lower() for c in df.columns]   # STATEFP -> statefp (easier to write in SQL)
    return df.astype(object)                                # plain Python values, so None can be stored


def clean(df):
    cleaned = df.copy()
    for column in cleaned.columns:
        cleaned[column] = cleaned[column].map(empty_to_none).map(fix_broken_letters)
    return cleaned


def load_table(conn, table, df):
    """Create `table` with one TEXT column per Excel column and bulk-load it with COPY."""
    schema, name = table.split(".")
    columns = [sql.Identifier(c) for c in df.columns]
    conn.execute(sql.SQL("CREATE SCHEMA IF NOT EXISTS {}").format(sql.Identifier(schema)))
    conn.execute(sql.SQL("DROP TABLE IF EXISTS {}.{}").format(sql.Identifier(schema), sql.Identifier(name)))
    conn.execute(sql.SQL("CREATE TABLE {}.{} ({})").format(
        sql.Identifier(schema), sql.Identifier(name),
        sql.SQL(", ").join(sql.SQL("{} TEXT").format(c) for c in columns)))
    copy_sql = sql.SQL("COPY {}.{} ({}) FROM STDIN").format(
        sql.Identifier(schema), sql.Identifier(name), sql.SQL(", ").join(columns))
    with conn.cursor().copy(copy_sql) as copy:
        for row in df.itertuples(index=False):
            copy.write_row([None if pd.isna(v) else v for v in row])   # None -> NULL


def report(raw, cleaned):
    print(f"rows: raw={len(raw)}  clean={len(cleaned)}  (must be equal)")
    print("\nNULL cells per column after cleaning:")
    nulls = cleaned.isna().sum()
    print(nulls[nulls > 0].to_string() if nulls.any() else "  none")
    print("\nrepaired letters:")
    for column in cleaned.columns:
        changed = raw[column].map(empty_to_none) != cleaned[column]
        changed &= cleaned[column].notna()
        for before, after in sorted(set(zip(raw[column][changed], cleaned[column][changed]))):
            print(f"  {column}: {before!r} -> {after!r}")


def main():
    parser = argparse.ArgumentParser(description="Clean tl_2026_us_county.xlsx and load it into PostgreSQL")
    parser.add_argument("xlsx", help="path to tl_2026_us_county.xlsx")
    parser.add_argument("--dsn", default="host=localhost dbname=project user=postgres",
                        help="PostgreSQL connection string")
    args = parser.parse_args()

    raw = read_excel(args.xlsx)
    cleaned = clean(raw)
    report(raw, cleaned)

    with psycopg.connect(args.dsn) as conn:            # one transaction: all or nothing
        load_table(conn, "raw.tl_county", raw)
        load_table(conn, "clean.tl_county", cleaned)
    print("\nloaded raw.tl_county and clean.tl_county")


if __name__ == "__main__":
    main()
