"""Extract: SEC Form D quarterly archives (YYYYqN_d*.zip) -> raw.formd_*.

Each archive holds six TSV files. Fields are separated by tabs, there is
no quoting (a '"' is a normal character) and no line breaks inside fields
(checked on all archives), so a line is split on tabs only.
An archive that cannot be opened stops the load (no silent gaps).
"""
import zipfile

from extract.common import SourceFormatError, check_header, copy_rows, finish_file, register_file, sha256

TABLES = {"FORMDSUBMISSION": "raw.formd_submission", "OFFERING": "raw.formd_offering",
          "ISSUERS": "raw.formd_issuers", "RELATEDPERSONS": "raw.formd_relatedpersons",
          "RECIPIENTS": "raw.formd_recipients", "SIGNATURES": "raw.formd_signatures"}


def load(conn, data_dir, only=None):
    archives = sorted(data_dir.glob("formd*/*_d*.zip"))  # formd*/<quarter>_d*.zip
    if only:                                  # e.g. ["2026q3"] for a test run
        archives = [a for a in archives if a.name.split("_")[0] in only]
    if not archives:
        raise SourceFormatError(f"no Form D archives below {data_dir}")
    for path in archives:
        if not zipfile.is_zipfile(path):
            raise SourceFormatError(f"{path.name} is not a zip archive ({path.stat().st_size} bytes)")
        quarter = path.name.split("_")[0]            # '2026q3'
        archive_sha = sha256(path)
        with zipfile.ZipFile(path) as zf:
            for member in zf.namelist():
                key = member.split("/")[-1].split(".")[0].upper()
                if not member.lower().endswith(".tsv"):
                    continue                            # readme and metadata files
                if key not in TABLES:
                    raise SourceFormatError(f"{path.name}: unknown TSV {member}")
                table = TABLES[key]
                info = zf.getinfo(member)
                file_id = conn.execute(
                    "INSERT INTO raw.load_log (source, file_name, sha256, file_bytes)"
                    " VALUES ('formd', %s, %s, %s) RETURNING file_id",
                    (f"{path.name}/{member}", archive_sha, info.file_size)).fetchone()[0]
                lines = zf.read(member).decode("utf-8").split("\n")
                header = check_header(conn, table, lines[0].split("\t"), f"{path.name}/{member}")
                rows = ((file_id, row_no, *line.split("\t"))
                        for row_no, line in enumerate(lines[1:], start=2) if line != "")
                n = copy_rows(conn, table, ["file_id", "row_no", *header], rows)
                finish_file(conn, file_id, n)
        print(f"  formd: {quarter} loaded")
