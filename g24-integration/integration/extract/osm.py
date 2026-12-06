"""Extract: OpenStreetMap extract (*.osm.pbf) -> raw.osm_node, raw.osm_way, raw.osm_relation.

Read with osm2pgsql (flex output, style extract/osm.lua): every tagged node,
way and relation with all its tags; relations also with their members
(type, ref, role). No tag and no tagged object is filtered out.

Optional source (US file: 12 GB, hours, see HANDOFF_MS2.md). Steps:
    python run_all.py --data-dir ../../data/raw --dsn "dbname=g24" --extract osm --clean skip
    python -m clean.run --dsn "dbname=g24" --only osm
    python run_all.py --data-dir ../../data/raw --dsn "dbname=g24" --extract none --clean skip
--osm-bbox "minlon,minlat,maxlon,maxlat" imports only a region (test run;
the whole file is still read).

osm2pgsql needs the position of every node while it builds the ways. For a
file this size they go to a flat node file (8 bytes x highest node id, about
110 GB for the US file), next to the data directory. --drop removes it and
the helper tables after the import.
"""
import pathlib
import subprocess

from extract.common import SourceFormatError, finish_file, register_file

STYLE = pathlib.Path(__file__).parent / "osm.lua"
TABLES = ["osm_node", "osm_way", "osm_relation"]


def load(conn, data_dir, dsn, bbox=None, cache_mb=4000, processes=8):
    files = sorted(data_dir.glob("*.osm.pbf")) + sorted(data_dir.glob("*.osm"))  # .osm.pbf or .osm files
    if len(files) != 1:
        raise SourceFormatError(f"expected exactly one *.osm.pbf (or *.osm) file, found {len(files)}")
    path = files[0]
    file_id = register_file(conn, "osm", path)
    conn.commit()                # osm2pgsql uses its own connections
    flat_nodes = data_dir.parent / "osm_flat_nodes.bin"
    cmd = ["osm2pgsql", "--create", "--output=flex", f"--style={STYLE}", f"--database={dsn}",
           "--slim", "--drop", f"--flat-nodes={flat_nodes}", f"--cache={cache_mb}",
           f"--number-processes={processes}", "--middle-schema=raw"]
    if bbox:
        cmd.append(f"--bbox={bbox}")
    subprocess.run([*cmd, str(path)], check=True)
    total = 0
    for table in TABLES:
        n = conn.execute(f"SELECT count(*) FROM raw.{table}").fetchone()[0]
        total += n
        print(f"  osm: {table}: {n}")
    finish_file(conn, file_id, total)
    print(f"  osm: {path.name}: {total} tagged objects" + (f" (bbox {bbox})" if bbox else ""))
