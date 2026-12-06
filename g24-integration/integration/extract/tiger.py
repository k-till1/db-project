"""Extract: TIGER/Line county shapefile -> raw.tiger_county (PostGIS).

The shapefile is binary, so it is read with the GDAL command line tool
ogr2ogr (no GUI tool). Attributes keep their shapefile types, the
geometry stays in NAD83 (EPSG:4269) as delivered. PROMOTE_TO_MULTI makes
every shape a MultiPolygon, so one geometry type fits all counties.
"""
import subprocess

from extract.common import SourceFormatError, finish_file, register_file


def load(conn, data_dir, dsn):
    files = sorted(data_dir.glob("tl_*_us_county*/tl_*_us_county.shp"))  # TIGER county shapefile, any year
    if len(files) != 1:
        raise SourceFormatError(f"expected exactly one tl_*_us_county.shp, found {len(files)}")
    path = files[0]
    # A shapefile is a set of files with the same name: .shp (geometry),
    # .dbf (attributes: geoid, names, areas), .shx (index), .prj (projection),
    # .cpg (text encoding) and XML metadata. ogr2ogr reads several of them,
    # so every file of the set is fingerprinted in load_log.
    parts = sorted(p for p in path.parent.iterdir() if p.name.startswith(path.stem + "."))
    if path.with_suffix(".dbf") not in parts:
        raise SourceFormatError(f"{path.name}: attribute file .dbf is missing")
    file_ids = {p.name: register_file(conn, "tiger", p) for p in parts}
    conn.commit()                # ogr2ogr uses its own connection
    subprocess.run(["ogr2ogr", "-f", "PostgreSQL", f"PG:{dsn}", str(path),
                    "-nln", "raw.tiger_county", "-overwrite",
                    "-lco", "GEOMETRY_NAME=shape", "-lco", "FID=row_no",
                    "-nlt", "PROMOTE_TO_MULTI"], check=True)
    n = conn.execute("SELECT count(*) FROM raw.tiger_county").fetchone()[0]
    # One row per county comes from .shp (shape) and .dbf (attributes)
    # together. The other files hold no data rows.
    for name, file_id in file_ids.items():
        finish_file(conn, file_id, n if name.endswith((".shp", ".dbf")) else 0)
    print(f"  tiger: {path.name}: {n} counties, {len(parts)} files fingerprinted")
