"""Clean rules, one file per source. Order = run order (TIGER and IPEDS first:
dict_county and dict_state for the others. HUD before Form D: dict_zip)."""
from clean.rules import acs, arwu, bds, bfs, cpi, formd, hud, ipeds, osm, tiger

SOURCES = {"tiger": tiger.RULES, "ipeds": ipeds.RULES, "cpi": cpi.RULES, "bfs": bfs.RULES, "bds": bds.RULES, "hud": hud.RULES, "formd": formd.RULES,
           "arwu": arwu.RULES, "acs": acs.RULES,
           "osm": osm.RULES}

# Only on request (--only osm): the OSM file is 12 GB and takes hours.
OPTIONAL = {"osm"}
DEFAULT = [s for s in SOURCES if s not in OPTIONAL]
