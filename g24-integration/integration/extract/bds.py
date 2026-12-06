"""Extract: BDS county files -> raw.bds_cty and raw.bds_cty_fac.

bds2023_st_cty.csv      all firm ages together
bds2023_st_cty_fac.csv  one row per firm age class (fagecoarse)
"""
import csv

from extract.common import SourceFormatError, check_header, copy_rows, finish_file, register_file

FILES = {"bds*_st_cty.csv": "raw.bds_cty", "bds*_st_cty_fac.csv": "raw.bds_cty_fac"}  # glob: any release year


def load(conn, data_dir):
    for pattern, table in FILES.items():
        files = sorted(data_dir.glob(pattern))
        if len(files) != 1:
            raise SourceFormatError(f"expected exactly one {pattern}, found {len(files)}")
        path = files[0]
        file_id = register_file(conn, "bds", path)
        with open(path, newline="", encoding="utf-8") as f:
            reader = csv.reader(f)
            header = check_header(conn, table, next(reader), path.name)
            rows = ((file_id, row_no, *r) for row_no, r in enumerate(reader, start=2))
            n = copy_rows(conn, table, ["file_id", "row_no", *header], rows)
        finish_file(conn, file_id, n)
        print(f"  bds: {path.name}: {n} rows")
