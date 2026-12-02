#!/usr/bin/env python3
"""Checks content IDs defined in CONTENT_CATALOG.md.

- Every ID defined in the first column of a table row (and gear-set pieces in column 2) is collected.
- Reference-only sections (dice rule card §5.3 and unlock overview §14) are skipped.
- Fails on duplicate definitions.
- Fails if an ID is referenced anywhere but never defined (loc keys *.name/.desc/.flavor excluded).
- With --compare OLD.md: fails if any concrete ID defined in OLD.md is missing in the current catalog
  (IDs must stay stable, DECISION_LOG D36).

usage: check_catalog_ids.py [CATALOG.md] [--compare OLD_CATALOG.md]
"""
import re, sys, collections, pathlib

KINDS = ("stage|tile|enemy|boss|trait|die|face|combo|rite|bless|gearBase|gearSet|gear|affix|relic|pet|"
         "event|upgrade|meta|heirloom|ascension|modifier|start|ach|lore|daily|lab")
PAT = re.compile(r"\b(?:%s)\.[a-z0-9_.*]+" % KINDS)
SKIP = [("### 5.3", "### 5.4"), ("## 14.", "## 15.")]

def strip_sections(txt):
    for a, b in SKIP:
        if a in txt and b in txt:
            txt = txt[: txt.index(a)] + txt[txt.index(b):]
    return txt

def defined_ids(path):
    txt = strip_sections(pathlib.Path(path).read_text())
    ids, in_sets = [], False
    for line in txt.splitlines():
        if line.startswith("### "):
            in_sets = line.startswith("### 8.4")
        if line.startswith("| ") and not line.startswith("|---"):
            cols = line.split("|")
            ids += [m.rstrip(".") for m in PAT.findall(cols[1])]
            if in_sets and len(cols) > 2:
                ids += [m.rstrip(".") for m in PAT.findall(cols[2])]
    # traits defined inline in older catalogs (v0.3)
    ids += sorted(set(re.findall(r"trait\.[a-z_]+", txt)) - set(ids))
    return ids

def main():
    args = sys.argv[1:]
    old = None
    if "--compare" in args:
        i = args.index("--compare"); old = args[i + 1]; del args[i:i + 2]
    cat = args[0] if args else "CONTENT_CATALOG.md"
    ids = defined_ids(cat)
    c = collections.Counter(ids)
    dups = sorted(k for k, v in c.items() if v > 1)
    concrete = sorted(k for k in c if "*" not in k)
    print(f"{cat}: concrete IDs: {len(concrete)}  placeholders: {len(c) - len(concrete)}  duplicates: {dups or 'none'}")
    by_kind = collections.Counter(k.split(".")[0] for k in concrete)
    print("  per kind:", dict(sorted(by_kind.items())))
    ok = not dups
    txt = pathlib.Path(cat).read_text()
    refs = {m.rstrip(".") for m in PAT.findall(txt)}
    loc_keys = {r for r in refs if r.endswith((".name", ".desc", ".flavor"))}
    undefined = sorted(r for r in refs - set(c) - loc_keys if "*" not in r)
    print(f"  referenced but undefined: {undefined or 'none'}")
    ok = ok and not undefined
    if old:
        old_ids = {k for k in defined_ids(old) if "*" not in k}
        missing = sorted(old_ids - set(concrete))
        print(f"compare with {old}: {len(old_ids)} old IDs, missing now: {missing or 'none'}")
        ok = ok and not missing
    sys.exit(0 if ok else 1)

if __name__ == "__main__":
    main()
