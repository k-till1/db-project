import argparse
import re
from functools import lru_cache

import osmium

CONTROL_CHARS = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")
WRONG_ENCODINGS = ["cp1252", "cp437"]
LOST_LETTER = "�"
DICTIONARY_KEYS = ("name", "addr:street")


def remove_control_chars(value):
    return CONTROL_CHARS.sub("", value)


def fix_broken_letters(value):
    if value.isascii():
        return value
    for encoding in WRONG_ENCODINGS:
        try:
            repaired = value.encode(encoding).decode("utf-8")
        except (UnicodeEncodeError, UnicodeDecodeError):
            continue
        if repaired != value:
            return repaired
    return value


class LostLetterRepair:

    def __init__(self, known_names):
        self.known_names = [n for n in known_names if LOST_LETTER not in n and not n.isascii()]

    @lru_cache(maxsize=None)
    def repair(self, value):
        if LOST_LETTER not in value:
            return value
        # 'Calle Ruise�or' -> pattern ^Calle Ruise[one non-ASCII letter]or$
        pattern = re.compile("^" + re.escape(value).replace(LOST_LETTER, "[^\\x00-\\x7f]") + "$")
        candidates = [name for name in self.known_names if pattern.match(name)]
        if len(candidates) == 1:
            return candidates[0]
        return value


def clean_value(value, lost_letters):
    value = remove_control_chars(value)
    value = fix_broken_letters(value)
    return lost_letters.repair(value)


def collect_known_names(pbf):
    names = set()
    for obj in osmium.FileProcessor(pbf).with_filter(osmium.filter.KeyFilter(*DICTIONARY_KEYS)):
        for key in DICTIONARY_KEYS:
            if key in obj.tags:
                names.add(obj.tags[key])
    return names


def clean_file(pbf_in, pbf_out, lost_letters):
    changes = {}                                                  # (before, after) -> count
    counts = {"node": 0, "way": 0, "relation": 0}

    def clean_and_count(value):
        cleaned = clean_value(value, lost_letters)
        if cleaned != value:
            changes[(value, cleaned)] = changes.get((value, cleaned), 0) + 1
        return cleaned

    with osmium.SimpleWriter(pbf_out, overwrite=True) as writer:
        for obj in osmium.FileProcessor(pbf_in):
            kind = "node" if obj.is_node() else "way" if obj.is_way() else "relation"
            counts[kind] += 1
            tags = {tag.k: clean_and_count(tag.v) for tag in obj.tags}
            changed = tags != {tag.k: tag.v for tag in obj.tags}

            if kind == "relation":
                members = [(m.type, m.ref, clean_and_count(m.role)) for m in obj.members]
                changed = changed or any(new[2] != m.role for new, m in zip(members, obj.members))
                if changed:
                    obj = obj.replace(tags=tags, members=members)
            elif changed:
                obj = obj.replace(tags=tags)                      # editable copy with the cleaned tags

            writer.add(obj)                                       # unchanged objects are copied as they are
    return counts, changes


def count_objects(pbf):
    counts = {"node": 0, "way": 0, "relation": 0}
    for obj in osmium.FileProcessor(pbf):
        counts["node" if obj.is_node() else "way" if obj.is_way() else "relation"] += 1
    return counts


def main():
    parser = argparse.ArgumentParser(description="Clean an OSM .pbf extract and write a cleaned .pbf")
    parser.add_argument("pbf_in", help="input .osm.pbf file (not modified)")
    parser.add_argument("pbf_out", help="output file for the cleaned data, e.g. puerto-rico_clean.osm.pbf")
    args = parser.parse_args()

    known_names = collect_known_names(args.pbf_in)
    print(f"dictionary: {len(known_names)} distinct name / addr:street values")

    counts_in, changes = clean_file(args.pbf_in, args.pbf_out, LostLetterRepair(known_names))
    counts_out = count_objects(args.pbf_out)
    print(f"objects in  : {counts_in}")
    print(f"objects out : {counts_out}  {'OK' if counts_in == counts_out else 'MISMATCH'}")

    print("\nchanges (before -> after, count):")
    for (before, after), count in sorted(changes.items(), key=lambda x: -x[1]):
        print(f"  {before!r} -> {after!r}  x{count}")
    print(f"total values changed: {sum(changes.values())}")


if __name__ == "__main__":
    main()