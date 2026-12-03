import json, pathlib

def codes(y):
    rows = json.loads(pathlib.Path(f"data/raw/acs/acs5_{y}.json").read_text())
    h = rows[0]; s, c = h.index("state"), h.index("county")
    return {r[s] + r[c] for r in rows[1:]}

prev = codes(2009)
print(2009, "PR:", sum(k.startswith("72") for k in prev))   # expect 78
for y in range(2010, 2024):
    cur = codes(y)
    if cur != prev:
        print(y, "removed:", sorted(prev - cur), "added:", sorted(cur - prev))
    prev = cur
