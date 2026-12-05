import argparse
import json

import pandas as pd
import psycopg
from psycopg import sql

# Special values the Census API returns instead of a number:
# https://www.census.gov/data/developers/data-sets/acs-1year/notes-on-acs-estimate-and-annotation-values.html
SPECIAL_CODES = {"-999999999", "-888888888", "-666666666", "-555555555", "-333333333", "-222222222"}


def read_json(path):
    """The API returns a list of lists: first list = column names, then one list per county."""
    with open(path, encoding="utf-8") as f:                # UTF-8, so 'Doña Ana' stays correct
        data = json.load(f)
    header, rows = data[0], data[1:]
    columns, seen = [], {}
    for h in header:                                       # NAME, ..., NAME -> name, ..., name_2
        h = h.lower()
        seen[h] = seen.get(h, 0) + 1
        columns.append(h if seen[h] == 1 else f"{h}_{seen[h]}")
    return pd.DataFrame(rows, columns=columns, dtype=object)


def is_number_column(column):
    return column.startswith("b01001_") and column.endswith(("e", "m"))


def empty_to_none(value):
    if value is None or (isinstance(value, str) and value.strip() == ""):
        return None
    return value


def clean_number(value):
    """'225210' -> 225210; a special code -> None."""
    if value is None or value in SPECIAL_CODES:
        return None
    return int(value)


def clean(df):
    cleaned = df.copy()
    for column in cleaned.columns:
        cleaned[column] = cleaned[column].map(empty_to_none)
        if is_number_column(column):
            # build the column as plain Python values (int or None); pandas' .map would
            # turn the column into floats with NaN (225210.0), which is not an INTEGER
            cleaned[column] = pd.Series([clean_number(v) for v in cleaned[column]],
                                        index=cleaned.index, dtype=object)
    return cleaned


def load_table(conn, table, df, integer_columns=()):
    """Create `table` (INTEGER for integer_columns, TEXT otherwise) and bulk-load it with COPY."""
    schema, name = table.split(".")
    target = sql.SQL("{}.{}").format(sql.Identifier(schema), sql.Identifier(name))
    definitions = [sql.SQL("{} {}").format(sql.Identifier(c),
                                           sql.SQL("INTEGER" if c in integer_columns else "TEXT"))
                   for c in df.columns]
    conn.execute(sql.SQL("CREATE SCHEMA IF NOT EXISTS {}").format(sql.Identifier(schema)))
    conn.execute(sql.SQL("DROP TABLE IF EXISTS {}").format(target))
    conn.execute(sql.SQL("CREATE TABLE {} ({})").format(target, sql.SQL(", ").join(definitions)))
    columns = sql.SQL(", ").join(sql.Identifier(c) for c in df.columns)
    with conn.cursor().copy(sql.SQL("COPY {} ({}) FROM STDIN").format(target, columns)) as copy:
        for row in df.itertuples(index=False):
            copy.write_row(list(row))                      # None -> NULL


def report(raw, cleaned):
    print(f"rows: raw={len(raw)}  clean={len(cleaned)}  (must be equal)")
    codes = {}
    for column in raw.columns:
        if is_number_column(column):
            for code in raw[column][raw[column].isin(SPECIAL_CODES)]:
                codes[code] = codes.get(code, 0) + 1
    print("special codes replaced by NULL:", codes or "none")
    nulls = cleaned.isna().sum()
    print(f"NULL cells after cleaning: {int(nulls.sum())} "
          f"(of which annotation columns: {int(nulls[nulls.index.str.endswith(('ea', 'ma'))].sum())})")


def main():
    parser = argparse.ArgumentParser(description="Clean the ACS B01001 JSON and load it into PostgreSQL")
    parser.add_argument("json_file", help="saved Census API response (JSON)")
    parser.add_argument("--dsn", default="host=localhost port=5433 dbname=project user=postgres",
                        help="PostgreSQL connection string")
    args = parser.parse_args()

    raw = read_json(args.json_file)
    cleaned = clean(raw)
    report(raw, cleaned)

    number_columns = [c for c in cleaned.columns if is_number_column(c)]
    with psycopg.connect(args.dsn) as conn:                # one transaction: all or nothing
        load_table(conn, "raw.acs_b01001", raw)
        load_table(conn, "clean.acs_b01001", cleaned, integer_columns=number_columns)
    print("loaded raw.acs_b01001 and clean.acs_b01001")


if __name__ == "__main__":
    main()