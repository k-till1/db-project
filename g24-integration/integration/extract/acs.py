"""Extract: ACS 5-year Census API responses (acs/acs5_YYYY.json) -> raw.acs.

Each file is a JSON array of arrays, the first inner array is the header.
The release year is in the file name and is parsed in SQL.
"""
import json

from extract.common import SourceFormatError, check_header, copy_rows, finish_file, register_file


def load(conn, data_dir):
    files = sorted(data_dir.glob("acs/acs5_[0-9][0-9][0-9][0-9].json"))  # acs/acs5_<4-digit year>.json
    if not files:
        raise SourceFormatError(f"no acs5_YYYY.json in {data_dir / 'acs'}")
    for path in files:
        file_id = register_file(conn, "acs", path)
        data = json.loads(path.read_text(encoding="utf-8"))
        header = check_header(conn, "raw.acs", data[0], path.name)
        rows = ((file_id, row_no, *r) for row_no, r in enumerate(data[1:], start=2))
        n = copy_rows(conn, "raw.acs", ["file_id", "row_no", *header], rows)
        finish_file(conn, file_id, n)
        print(f"  acs: {path.name}: {n} counties")
