"""Extract: BLS CPI-U export (SeriesReport-*.xlsx) -> raw.cpi_header, raw.cpi.

Layout of the file: metadata rows ("Series Id:", "CUUR0000SA0"), three of
them without a label (survey name, data type, seasonality), then a header
row starting with "Year", then one row per year.
"""
import openpyxl

from extract.common import SourceFormatError, cell_text, check_header, copy_rows, finish_file, register_file


def load(conn, data_dir):
    files = sorted(data_dir.glob("SeriesReport-*.xlsx"))  # BLS export, any timestamp
    if len(files) != 1:
        raise SourceFormatError(f"expected exactly one SeriesReport-*.xlsx, found {len(files)}")
    path = files[0]
    file_id = register_file(conn, "cpi", path)
    ws = openpyxl.load_workbook(path, data_only=True).worksheets[0]
    meta, data, header = [], [], None
    for row_no, row in enumerate(ws.iter_rows(values_only=True), start=1):
        cells = [cell_text(c) for c in row]
        filled = [c for c in cells if c not in (None, "")]
        if not filled:
            continue
        if header is None:
            if cells[0] == "Year":
                header = check_header(conn, "raw.cpi", cells, path.name)
            elif len(filled) == 1:                       # unlabelled metadata row
                meta.append((file_id, row_no, None, filled[0]))
            elif len(filled) == 2 and cells[0].endswith(":"):
                meta.append((file_id, row_no, cells[0].rstrip(":"), cells[1]))
            else:
                raise SourceFormatError(f"{path.name} row {row_no}: unexpected metadata {filled}")
        else:
            data.append((file_id, row_no, *cells[:len(header)]))
    if header is None:
        raise SourceFormatError(f"{path.name}: no 'Year' header row")
    copy_rows(conn, "raw.cpi_header", ["file_id", "row_no", "label", "value"], meta)
    n = copy_rows(conn, "raw.cpi", ["file_id", "row_no", *header], data)
    finish_file(conn, file_id, n)
    print(f"  cpi: {path.name}: {len(meta)} metadata rows, {n} years")
