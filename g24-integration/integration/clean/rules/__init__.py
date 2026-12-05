"""Clean rules, one file per source. Order = run order (HUD before Form D: dict_zip)."""
from clean.rules import bds, bfs, cpi, formd, hud

SOURCES = {"cpi": cpi.RULES, "bfs": bfs.RULES, "bds": bds.RULES, "hud": hud.RULES, "formd": formd.RULES}
