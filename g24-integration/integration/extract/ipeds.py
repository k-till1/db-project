"""Extract: IPEDS directory file hd2025.csv -> raw.ipeds_hd (UTF-8 with BOM)."""
import csv

from extract.common import SourceFormatError, check_header, copy_rows, finish_file, register_file


def load(conn, data_dir):
    files = sorted(data_dir.glob("hd[0-9][0-9][0-9][0-9].csv"))  # hd<4-digit year>.csv
    if len(files) != 1:
        raise SourceFormatError(f"expected exactly one hdYYYY.csv, found {len(files)}")
    path = files[0]
    file_id = register_file(conn, "ipeds", path)
    with open(path, newline="", encoding="utf-8-sig") as f:
        reader = csv.reader(f)
        header = check_header(conn, "raw.ipeds_hd", next(reader), path.name)
        rows = ((file_id, row_no, *r) for row_no, r in enumerate(reader, start=2))
        n = copy_rows(conn, "raw.ipeds_hd", ["file_id", "row_no", *header], rows)
    finish_file(conn, file_id, n)
    print(f"  ipeds: {path.name}: {n} institutions")
