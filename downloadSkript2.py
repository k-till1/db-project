import json
import os
import pathlib

import requests

VARS = (
    "NAME,"
    "B01003_001E,B01003_001M,"
    "B19013_001E,B19013_001M,"
    "B17001_001E,B17001_001M,"
    "B17001_002E,B17001_002M,"
    "B14001_008E,B14001_008M,"
    "B14001_009E,B14001_009M"
)

out = pathlib.Path("data/raw/acs")
out.mkdir(parents=True, exist_ok=True)

for year in range(2009, 2024):
    r = requests.get(
        f"https://api.census.gov/data/{year}/acs/acs5",
        params={"get": VARS, "for": "county:*", "key": os.environ["CENSUS_API_KEY"]},
        timeout=60,
    )
    r.raise_for_status()
    (out / f"acs5_{year}.json").write_text(r.text)
    print(year, len(json.loads(r.text)) - 1, "rows")
