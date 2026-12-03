"""Helpers shared by all extract scripts (phase 1 of the pipeline).

Phase 1 copies every raw file unchanged into the schema `staging`:
every value is stored as TEXT exactly as it appears in the file. No
cleaning happens here, so the staging tables can always be compared
with the integrated tables (reconciliation in quality_checks.py).

Lineage: every loaded file gets one row in staging.load_log (file name,
SHA-256 checksum, row count). Every staging row carries file_id and
row_no, so each integrated value can be traced back to its file and line.
"""
import hashlib
import pathlib
import re


class SourceFormatError(Exception):
    """A raw file does not have the layout the extract script expects."""


def sha256(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def register_file(conn, source: str, path: pathlib.Path) -> int:
    """Insert one row into staging.load_log and return its file_id."""
    row = conn.execute(
        "INSERT INTO staging.load_log (source, file_name, sha256, file_bytes)"
        " VALUES (%s, %s, %s, %s) RETURNING file_id",
        (source, path.name, sha256(path), path.stat().st_size)).fetchone()
    return row[0]


def finish_file(conn, file_id: int, rows: int) -> None:
    conn.execute("UPDATE staging.load_log SET row_count = %s WHERE file_id = %s",
                 (rows, file_id))


def norm_header(h) -> str:
    """'County Code' -> 'county_code', 'indicator_N&S' -> 'indicator_n_s'."""
    return re.sub(r"[^a-z0-9]+", "_", str(h).strip().lower()).strip("_")


def staging_columns(conn, table: str) -> list:
    """Data columns of a staging table (without file_id and row_no)."""
    schema, name = table.split(".")
    rows = conn.execute(
        "SELECT column_name FROM information_schema.columns"
        " WHERE table_schema = %s AND table_name = %s ORDER BY ordinal_position",
        (schema, name)).fetchall()
    return [r[0] for r in rows if r[0] not in ("file_id", "row_no")]


def check_header(conn, table: str, header: list, file_name: str,
                 optional: set = frozenset()) -> list:
    """Compare a file header with the staging table.

    Every header column must exist in the table (an unknown column would
    otherwise be silently lost) and every table column must be in the
    header, except the ones listed in `optional`. Returns the normalized
    header, which is the column list for COPY.
    """
    cols = [norm_header(h) for h in header]
    expected = staging_columns(conn, table)
    unknown = [c for c in cols if c not in expected]
    missing = [c for c in expected if c not in cols and c not in optional]
    if unknown or missing or len(set(cols)) != len(cols):
        raise SourceFormatError(
            f"{file_name}: header does not match {table}: unknown={unknown} missing={missing}")
    return cols


def cell_text(value):
    """Excel cell -> text as shown in the file. None stays None.

    openpyxl returns numbers as int/float. Whole floats are written without
    '.0' so that e.g. the year 2009.0 becomes '2009'.
    """
    if value is None:
        return None
    if isinstance(value, float) and value.is_integer():
        return str(int(value))
    return str(value)


def copy_rows(conn, table: str, columns: list, rows) -> int:
    """Bulk load with PostgreSQL COPY (much faster than single INSERTs).

    `rows` is an iterable of tuples in the order of `columns`.
    Returns the number of rows written.
    """
    n = 0
    col_list = ", ".join(columns)
    with conn.cursor() as cur:
        with cur.copy(f"COPY {table} ({col_list}) FROM STDIN") as cp:
            for row in rows:
                cp.write_row(row)
                n += 1
    return n


def add_note(conn, file_id: int, row_no: int, text: str) -> None:
    """Rows that are not data (titles, footnotes, repeated headers)."""
    conn.execute("INSERT INTO staging.file_notes (file_id, row_no, text) VALUES (%s, %s, %s)",
                 (file_id, row_no, text))
