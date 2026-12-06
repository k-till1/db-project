import argparse
import glob
import json
import os
import re

import pandas as pd

SPECIAL_CODES = {"-999999999", "-888888888", "-666666666", "-555555555", "-333333333", "-222222222"}
NUMBER_COLUMNS = ["b01003_001e", "b19013_001e", "b17001_001e", "b17001_002e", "b14001_008e", "b14001_009e"]
LOST_LETTER = re.compile(r"[?�]")                    # '?' or '�' where a letter was lost


def read_year(path):
    """Read one acs5_YYYY.json file into a DataFrame and add the year from the file name."""
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    df = pd.DataFrame(data[1:], columns=[c.lower() for c in data[0]], dtype=object)
    df.insert(0, "year", int(re.search(r"(\d{4})", os.path.basename(path)).group(1)))
    df.insert(1, "geoid", df["state"] + df["county"])     # '48' + '075' -> '48075'
    return df


def empty_to_none(value):
    if value is None or (isinstance(value, str) and value.strip() == ""):
        return None
    return value


def clean_number(value):
    """'7059' -> 7059; None or a special code -> None."""
    if value is None or value in SPECIAL_CODES:
        return None
    return int(value)


def repair_names(df):
    """'Do?a Ana County, New Mexico' -> 'Doña Ana County, New Mexico', using the
    spelling of the same geoid in the other years (only if exactly one spelling fits)."""
    good = df[~df["name"].str.contains(LOST_LETTER)]
    spellings = good.groupby("geoid")["name"].apply(set)  # geoid -> all correct spellings

    def repair(row):
        if not LOST_LETTER.search(row["name"]):
            return row["name"]
        # 'Do?a Ana County, ...' -> pattern ^Do[one non-ASCII letter]a Ana County, ...$
        pieces = [re.escape(piece) for piece in LOST_LETTER.split(row["name"])]
        pattern = re.compile("^" + r"[^\x00-\x7f]".join(pieces) + "$")
        candidates = [n for n in spellings.get(row["geoid"], set()) if pattern.match(n)]
        return candidates[0] if len(candidates) == 1 else row["name"]

    return df.apply(repair, axis=1)


def clean(raw):
    cleaned = raw.copy()
    for column in cleaned.columns:
        if column != "year":
            # list + dtype=object keeps real None values (pandas' .map would turn them into NaN)
            cleaned[column] = pd.Series([empty_to_none(v) for v in cleaned[column]],
                                        index=cleaned.index, dtype=object)
    cleaned["name"] = repair_names(cleaned)
    for column in NUMBER_COLUMNS:
        # plain Python values (int or None); pandas' .map would give floats (7059.0) and NaN
        cleaned[column] = pd.Series([clean_number(v) for v in cleaned[column]],
                                    index=cleaned.index, dtype=object)
    return cleaned


def report(raw, cleaned):
    print("rows per year:", raw.groupby("year").size().to_dict())
    print(f"rows: raw={len(raw)}  clean={len(cleaned)}  (must be equal)")
    print(f"duplicate (year, geoid): {cleaned.duplicated(['year', 'geoid']).sum()}  (must be 0)")

    print("\nempty cells -> None:")
    for column in NUMBER_COLUMNS:
        for _, row in raw[raw[column].isna()].iterrows():
            print(f"  {row['year']} {row['name']}: {column}")

    print("\nspecial codes -> None:")
    for column in NUMBER_COLUMNS:
        for _, row in raw[raw[column].isin(SPECIAL_CODES)].iterrows():
            print(f"  {row['year']} {row['name']}: {column} = {row[column]}")

    print("\nnames repaired:")
    changed = raw["name"] != cleaned["name"]
    for (year, before), after in zip(raw.loc[changed, ["year", "name"]].values, cleaned.loc[changed, "name"]):
        print(f"  {year}: {before!r} -> {after!r}")
    left = cleaned["name"].str.contains(LOST_LETTER).sum()
    print(f"names still containing '?' or '�': {left}")


def main():
    parser = argparse.ArgumentParser(description="Clean the ACS 5-year county JSON files into one CSV")
    parser.add_argument("folder", help="folder with acs5_YYYY.json files")
    parser.add_argument("csv_out", help="output CSV file")
    args = parser.parse_args()

    paths = sorted(glob.glob(os.path.join(args.folder, "acs5_*.json")))
    if not paths:
        raise SystemExit(f"no acs5_*.json files found in {args.folder}")
    raw = pd.concat([read_year(p) for p in paths], ignore_index=True)

    cleaned = clean(raw)
    report(raw, cleaned)

    cleaned.to_csv(args.csv_out, index=False, encoding="utf-8")   # None -> empty field
    print(f"\nwrote {len(cleaned)} rows from {len(paths)} files to {args.csv_out}")


if __name__ == "__main__":
    main()