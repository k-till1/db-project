"""Clean rules, one file per source. Order = run order
(TIGER first: dict_county for BFS, BDS, HUD. HUD before Form D: dict_zip)."""
from clean.rules import arwu, bds, bfs, cpi, formd, hud, tiger

SOURCES = {"tiger": tiger.RULES, "cpi": cpi.RULES, "bfs": bfs.RULES, "bds": bds.RULES, "hud": hud.RULES, "formd": formd.RULES,
           "arwu": arwu.RULES}
