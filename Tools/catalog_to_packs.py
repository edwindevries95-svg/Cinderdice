#!/usr/bin/env python3
"""Synchronises the content packs with CONTENT_CATALOG.md (TECH §4, docs/PHASE2_PLAN.md).

The JSON packs in Packages/CinderCore/Sources/CinderCore/Content/Packs are the source for the code; the
catalog is the design document. This tool:

  * adds a `stub` record for every catalog ID that has no record yet (ID, kind, pack, NL name/description,
    rarity, tags, and the raw catalog columns under "design" for later conversion);
  * adds missing Dutch loc strings for those stubs;
  * NEVER modifies or deletes an existing record (records that were completed by hand stay as they are);
  * writes the catalog ID list fixture used by the Swift tests;
  * with --refresh-stubs: also rebuilds existing `stub` records (and their Dutch loc strings) from the catalog;
    `ready` records are never touched;
  * with --check: changes nothing and exits 1 if the ID sets or packs of catalog and packs differ.

usage: catalog_to_packs.py [--check | --refresh-stubs]
"""
import json, pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CATALOG = ROOT / "CONTENT_CATALOG.md"
PACKS = ROOT / "Packages/CinderCore/Sources/CinderCore/Content/Packs"
FIXTURE = ROOT / "Packages/CinderCore/Tests/CinderCoreTests/Fixtures/catalog_ids.txt"

sys.path.insert(0, str(ROOT / "Tools"))
from check_catalog_ids import PAT, defined_ids  # same ID rules as the catalog checker

PACK_MAP = {"core": "core", "exp": "expansion", "expansion": "expansion", "lab": "lab"}
NAME_COLS = ("Naam", "Titel")
DESC_COLS = ("Effect (exact)", "Effect (☆1)", "Effect", "Uniek effect", "Voorwaarde", "Definitie", "Systeem",
             "Setbonus", "Opties (exact)", "Vaardigheid (cooldown in rondes)", "Fase 1")
# Sections without a Pack column: default pack per catalog section.
SECTION_DEFAULT = {"3.3": "expansion", "6.2": "expansion", "8.1": "core", "8.2": "core", "8.3": "expansion",
                   "8.4": "expansion", "8.5": "expansion", "12": "expansion", "15": "expansion",
                   "16": "expansion", "17": "expansion", "19": "lab"}
SKIP_SECTIONS = ("5.3", "14", "20", "0.1", "0.2", "0.3", "0.4", "0.5")


def clean(cell):
    return re.sub(r"\s+", " ", cell.replace("**", "").replace("`", "")).strip()


def parse_catalog():
    """Returns {id: {"section", "pack", "name", "desc", "design", "rarity", "tags", "origin"}}."""
    rows, section, header = {}, None, None
    for line in CATALOG.read_text().splitlines():
        m = re.match(r"#{2,3} (\d+(?:\.\d+)?)[. ]", line)
        if m:
            section, header = m.group(1), None
            continue
        if not line.startswith("|") or section is None or section in SKIP_SECTIONS:
            continue
        cols = [clean(c) for c in line.strip().strip("|").split("|")]
        if all(set(c) <= set("-: ") for c in cols):
            continue
        if cols and cols[0] in ("ID", "Set-ID"):
            header = cols
            continue
        if header is None:
            continue
        cells = dict(zip(header, cols))
        ids = [i.rstrip(".") for i in PAT.findall(cols[0])]
        if section == "8.4":  # gear-set pieces are defined in the second column
            pieces = [i.rstrip(".") for i in PAT.findall(cols[1])]
        else:
            pieces = []
        for cid in ids + pieces:
            if "*" in cid:
                continue
            rec = {"section": section, "design": {k: v for k, v in cells.items() if k not in ("ID", "Set-ID", "Δ")}}
            pack = cells.get("Pack", "")
            rec["pack"] = PACK_MAP.get(pack) if pack in PACK_MAP else SECTION_DEFAULT.get(section.split(".")[0] if section in ("12", "15", "16", "17", "19") else section)
            if cid in pieces:
                rec["pack"] = "expansion"
                rec["design"] = {"set": ids[0], "Setbonus": cells.get("Setbonus", "")}
            rec["name"] = next((cells[c] for c in NAME_COLS if cells.get(c) and cells[c] != "—"), None)
            rec["desc"] = next((cells[c] for c in DESC_COLS if cells.get(c) and cells[c] not in ("—", "")), None)
            if rec["desc"] is None:  # e.g. "Effect (Slag-context; ...)"
                rec["desc"] = next((v for k, v in cells.items() if k.startswith("Effect") and v not in ("—", "")), None)
            if rec["desc"] is None:  # tables without a text column: summarise the catalog columns verbatim
                rec["desc"] = "; ".join(f"{k}: {v}" for k, v in cells.items() if k not in ("ID", "Pack", "Δ") and v not in ("—", ""))
            rar = cells.get("Zeld.")
            rec["rarity"] = rar if rar in ("common", "uncommon", "rare", "legendary", "mythic") else None
            tags = cells.get("Tags") or cells.get("Resonantie")
            rec["tags"] = [] if not tags or tags == "—" else [t.strip() for t in tags.split(",") if t.strip()]
            org = re.match(r"\[(H\?|H|A|X|E)\]", cells.get("Herkomst", ""))
            rec["origin"] = org.group(1) if org else None
            rows.setdefault(cid, rec)
    # Packs that depend on other rows.
    for cid, rec in rows.items():
        kind = cid.split(".")[0]
        if kind == "trait":
            users = [r for r in rows.values() if r["section"] in ("3.1", "4") and cid in json.dumps(r["design"], ensure_ascii=False)]
            rec["pack"] = "core" if any(u["pack"] == "core" for u in users) else "expansion"
        elif kind == "heirloom":
            die = rec["design"].get("Steen", "").split(" ")[0]
            rec["pack"] = rows.get(die, {}).get("pack") or "core"
        elif cid.startswith("meta.pet_level."):
            rec["pack"] = rows.get("pet." + cid.split(".")[-1], {}).get("pack") or "core"
            rec["name"] = rec["name"] or "Gezeltraining"
        elif kind == "lab":
            rec["pack"] = "lab"
        if rec["pack"] is None:
            raise SystemExit(f"no pack for {cid} (section {rec['section']})")
    return rows


def load_packs():
    """Returns ({id: (pack, record)}, {(pack, kind): [records]})."""
    found, files = {}, {}
    for pack in ("core", "expansion", "lab"):
        for f in sorted((PACKS / pack).glob("*.json")):
            records = json.loads(f.read_text())
            files[(pack, f.stem)] = records
            for r in records:
                found[r["id"]] = (pack, r)
    return found, files


def main():
    check = "--check" in sys.argv
    catalog = parse_catalog()
    expected = {i for i in defined_ids(str(CATALOG)) if "*" not in i}
    if set(catalog) != expected:
        raise SystemExit(f"parser/checker mismatch: only parser {sorted(set(catalog) - expected)}, only checker {sorted(expected - set(catalog))}")
    found, files = load_packs()
    if "--refresh-stubs" in sys.argv:
        for key in list(files):
            files[key] = [r for r in files[key] if r.get("status") != "stub"]
        stale = {i for i, (_, r) in found.items() if r.get("status") == "stub"}
        found = {i: v for i, v in found.items() if i not in stale}
        for pack in ("core", "expansion", "lab"):
            p = PACKS / pack / "loc" / "nl.json"
            if p.exists():
                strings = json.loads(p.read_text())
                strings = {k: v for k, v in strings.items() if k.rsplit(".", 1)[0] not in stale}
                p.write_text(json.dumps(dict(sorted(strings.items())), ensure_ascii=False, indent=2) + "\n")
    problems = []
    missing = sorted(set(catalog) - set(found))
    extra = sorted(set(found) - set(catalog))
    wrong_pack = sorted(i for i in set(catalog) & set(found) if found[i][0] != catalog[i]["pack"])
    if extra:
        problems.append(f"records not in the catalog: {extra}")
    if wrong_pack:
        problems.append("pack differs from catalog: " + ", ".join(f"{i} ({found[i][0]} vs {catalog[i]['pack']})" for i in wrong_pack))
    if check:
        if missing:
            problems.append(f"catalog IDs without a record: {missing}")
        fixture = FIXTURE.read_text().split() if FIXTURE.exists() else []
        if sorted(fixture) != sorted(catalog):
            problems.append("fixture catalog_ids.txt is out of date (run without --check)")
        for p in problems:
            print("ERROR:", p)
        ready = sum(1 for _, r in found.values() if r.get("status") == "ready")
        print(f"catalog IDs: {len(catalog)} · records: {len(found)} (ready {ready}, stub {len(found) - ready}) · problems: {len(problems)}")
        sys.exit(1 if problems else 0)

    loc = {}
    for pack in ("core", "expansion", "lab"):
        p = PACKS / pack / "loc" / "nl.json"
        loc[pack] = json.loads(p.read_text()) if p.exists() else {}
    for cid in missing:
        c = catalog[cid]
        kind = cid.split(".")[0]
        rec = {"id": cid, "pack": c["pack"], "status": "stub", "name": f"loc:{cid}.name"}
        if c["desc"]:
            rec["description"] = f"loc:{cid}.desc"
        if c["origin"]:
            rec["origin"] = c["origin"]
        if c["rarity"]:
            rec["rarity"] = c["rarity"]
        rec["tags"] = c["tags"]
        rec["design"] = {"catalogSection": c["section"], **c["design"]}
        files.setdefault((c["pack"], kind), []).append(rec)
        strings = loc[c["pack"]]
        if c["name"]:
            strings.setdefault(f"{cid}.name", c["name"])
        if c["desc"]:
            strings.setdefault(f"{cid}.desc", c["desc"])
    for (pack, kind), records in files.items():
        out = PACKS / pack / f"{kind}.json"
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(sorted(records, key=lambda r: r["id"]), ensure_ascii=False, indent=2) + "\n")
    for pack, strings in loc.items():
        if strings:
            p = PACKS / pack / "loc" / "nl.json"
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(json.dumps(dict(sorted(strings.items())), ensure_ascii=False, indent=2) + "\n")
    FIXTURE.parent.mkdir(parents=True, exist_ok=True)
    FIXTURE.write_text("\n".join(sorted(catalog)) + "\n")
    for p in problems:
        print("ERROR:", p)
    print(f"added {len(missing)} stub records; catalog IDs: {len(catalog)}")
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
