"""Extract: HUD ZIP-COUNTY crosswalk files (ZIP-COUNTY_MMYYYY.xlsx) -> raw.hud.

Two header variants exist: without city/state (up to 2020 Q4 and 2022 Q1)
and with city/state. Both are accepted, any other column is an error.
The quarter is in the file name and is parsed in SQL from raw.load_log.
"""
import openpyxl

from extract.common import SourceFormatError, cell_text, check_header, copy_rows, finish_file, register_file


def load(conn, data_dir):
    files = sorted(data_dir.glob("hud*/ZIP-COUNTY_*.xlsx"))  # hud*/ZIP-COUNTY_<MMYYYY>.xlsx
    if not files:
        raise SourceFormatError(f"no ZIP-COUNTY_*.xlsx below {data_dir}")
    for path in files:
        file_id = register_file(conn, "hud", path)
        ws = openpyxl.load_workbook(path, read_only=True, data_only=True).worksheets[0]
        rows = ws.iter_rows(values_only=True)
        header = check_header(conn, "raw.hud", next(rows), path.name,
                              optional={"city", "state"})
        data = ((file_id, row_no, *[cell_text(c) for c in r[:len(header)]])
                for row_no, r in enumerate(rows, start=2)
                if any(c is not None for c in r))
        n = copy_rows(conn, "raw.hud", ["file_id", "row_no", *header], data)
        finish_file(conn, file_id, n)
        print(f"  hud: {path.name}: {n} rows")
