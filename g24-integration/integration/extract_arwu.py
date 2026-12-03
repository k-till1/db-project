"""Extract: predefined ARWU dataset (group24-academic_ranking*) -> staging.arwu.

The file has no header in line 1. The header line appears 20 times inside
the file, once before each edition except the first. Those lines are kept
in staging.file_notes. Their positions are used in SQL to find the edition
(year) of each data line, because the year column itself is damaged.
"""
import csv

from common import SourceFormatError, add_note, copy_rows, finish_file, register_file, staging_columns


def load(conn, data_dir):
    files = sorted(data_dir.glob("group24-academic_ranking*"))
    if len(files) != 1:
        raise SourceFormatError(f"expected exactly one group24-academic_ranking* file, found {len(files)}")
    path = files[0]
    file_id = register_file(conn, "arwu", path)
    columns = staging_columns(conn, "staging.arwu")
    data = []
    with open(path, newline="", encoding="utf-8-sig") as f:
        for row_no, r in enumerate(csv.reader(f), start=1):
            if len(r) != len(columns):
                raise SourceFormatError(f"{path.name} line {row_no}: {len(r)} fields, expected {len(columns)}")
            if r[:2] == ["name", "code"]:                 # repeated header line
                add_note(conn, file_id, row_no, ",".join(r))
            else:
                data.append((file_id, row_no, *r))
    n = copy_rows(conn, "staging.arwu", ["file_id", "row_no", *columns], data)
    finish_file(conn, file_id, n)
    print(f"  arwu: {path.name}: {n} rows")
