"""Extract: predefined ARWU dataset (group24-academic_ranking*) -> raw.arwu,
reference archive (arwu_reference/data.zip) -> raw.arwu_reference.

The file has no header in line 1. The header line appears 20 times inside
the file, once before each edition except the first. Those lines are kept
in raw.file_notes (the teammate's cleaning removes them, rule ARW-01).

The reference archive is the unscrambled ARWU dataset the teammate's
cleaning (cleaning/arwu/clean_data.py) uses as ground truth: one file
data/csv/<year>.csv per edition 2004 to 2024, with a header line. Only the
columns of the scrambled file are taken, like the teammate's script does.
Extra columns are named in raw.file_notes.
"""
import csv
import io
import zipfile

from extract.common import (SourceFormatError, add_note, copy_rows, finish_file, norm_header,
                            raw_columns, register_file)

YEARS = range(2004, 2025)


def load(conn, data_dir):
    load_scrambled(conn, data_dir)
    load_reference(conn, data_dir)


def load_scrambled(conn, data_dir):
    files = sorted(data_dir.glob("group24-academic_ranking*"))  # name starts with group24-academic_ranking
    if len(files) != 1:
        raise SourceFormatError(f"expected exactly one group24-academic_ranking* file, found {len(files)}")
    path = files[0]
    file_id = register_file(conn, "arwu", path)
    columns = raw_columns(conn, "raw.arwu")
    data = []
    with open(path, newline="", encoding="utf-8-sig") as f:
        for row_no, r in enumerate(csv.reader(f), start=1):
            if len(r) != len(columns):
                raise SourceFormatError(f"{path.name} line {row_no}: {len(r)} fields, expected {len(columns)}")
            if r[:2] == ["name", "code"]:                 # repeated header line
                add_note(conn, file_id, row_no, ",".join(r))
            else:
                data.append((file_id, row_no, *r))
    n = copy_rows(conn, "raw.arwu", ["file_id", "row_no", *columns], data)
    finish_file(conn, file_id, n)
    print(f"  arwu: {path.name}: {n} rows")


def load_reference(conn, data_dir):
    files = sorted(data_dir.glob("arwu_reference/data.zip"))  # exactly this path
    if len(files) != 1:
        raise SourceFormatError(f"expected arwu_reference/data.zip in {data_dir} (reference of the "
                                f"teammate's ARWU cleaning), found {len(files)}")
    path = files[0]
    file_id = register_file(conn, "arwu", path)
    # year is not a file column, it comes from the file name (as in clean_data.py)
    columns = [c for c in raw_columns(conn, "raw.arwu_reference") if c not in ("file_year", "line_no")]
    data, row_no = [], 0
    with zipfile.ZipFile(path) as archive:
        for year in YEARS:
            member = f"data/csv/{year}.csv"
            if member not in archive.namelist():
                raise SourceFormatError(f"{path.name}: {member} is missing")
            with archive.open(member) as raw_file:
                reader = csv.reader(io.TextIOWrapper(raw_file, encoding="utf-8-sig", newline=""))
                header = [norm_header(h) for h in next(reader)]
                missing = [c for c in columns if c not in header]
                if missing:
                    raise SourceFormatError(f"{path.name} {member}: columns {missing} missing")
                extra = [h for h in header if h not in columns]
                if extra:
                    add_note(conn, file_id, row_no, f"{member}: columns not taken over: {','.join(extra)}")
                pos = [header.index(c) for c in columns]
                for line_no, r in enumerate(reader, start=2):
                    if len(r) != len(header):
                        raise SourceFormatError(f"{path.name} {member} line {line_no}: {len(r)} fields")
                    row_no += 1
                    data.append((file_id, row_no, year, line_no, *(r[p] for p in pos)))
    n = copy_rows(conn, "raw.arwu_reference", ["file_id", "row_no", "file_year", "line_no", *columns], data)
    finish_file(conn, file_id, n)
    print(f"  arwu: {path.name}: {n} reference rows")
