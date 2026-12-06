"""Extract: BFS county file (bfs_county_apps_annual*.xlsx) -> raw.bfs.

Wide as delivered: one row per county, one column BAyyyy per year.
Rows above the header (title, disclosure note) go to raw.file_notes.
A cell holding a single space is kept as ' ' (meaning is decided in SQL).
"""
import openpyxl

from extract.common import (SourceFormatError, add_note, cell_text, check_header, copy_rows,
                    finish_file, register_file)


def load(conn, data_dir):
    files = sorted(data_dir.glob("bfs_county_apps_annual*.xlsx"))  # any suffix after the name
    if len(files) != 1:
        raise SourceFormatError(f"expected exactly one bfs_county_apps_annual*.xlsx, found {len(files)}")
    path = files[0]
    file_id = register_file(conn, "bfs", path)
    ws = openpyxl.load_workbook(path, read_only=True, data_only=True).worksheets[0]
    header, data = None, []
    for row_no, row in enumerate(ws.iter_rows(values_only=True), start=1):
        cells = [cell_text(c) for c in row]
        filled = [c for c in cells if c is not None and c.strip() != ""]
        if header is None:
            if "County Code" in cells:
                header = check_header(conn, "raw.bfs", cells, path.name)
            elif filled:
                add_note(conn, file_id, row_no, " | ".join(filled))
        elif filled:
            data.append((file_id, row_no, *cells[:len(header)]))
    if header is None:
        raise SourceFormatError(f"{path.name}: no header row with 'County Code'")
    n = copy_rows(conn, "raw.bfs", ["file_id", "row_no", *header], data)
    finish_file(conn, file_id, n)
    print(f"  bfs: {path.name}: {n} counties")
