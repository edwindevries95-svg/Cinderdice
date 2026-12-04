#!/usr/bin/env python3
"""Fail-closed test bookkeeping for Tools/ci_fast.sh (and the proof script Tools/ci_compare.sh).

Subcommands (run from anywhere; paths are taken literally):
  inventory --list FILE --tests-dir DIR
      Checks the output of `swift test list`: every line is `Target.Class/testName`, no duplicates, every test
      target directory under DIR appears, and the test names per target equal the `func test…()` declarations
      in that target's sources (so a test that exists in the code but is not discovered turns CI red).
  results --list FILE [--parallel-log FILE]... [--log FILE]... [--serial-class NAME]... [--results-out FILE]
      Checks the test results against the inventory: the text logs of the parallel round (one per test class) plus
      the text log of the serial round together must contain every inventory test exactly once, passed; nothing failed, was skipped,
      started without a result, or ran without being listed; classes named with --serial-class ran only (and
      completely) in the serial round. Prints the per-target counts in the same format as Tools/ci.sh.
  extract --log FILE
      Prints `Class/test status` for every finished test case, sorted (used to compare two CI runs).
  compare --old-out F --old-log F --new-out F --new-results F [--new-out F --new-results F ...]
      Compares the reference CI (Tools/ci.sh) with one or more runs of Tools/ci_fast.sh.
  selftest
      Runs the parser and checks on synthetic Linux and macOS logs, including the failure cases.

Exit code 0 only when every check holds; anything unexpected (unknown line format, empty input) is an error.
"""
import argparse
import collections
import os
import re
import sys

NAME = r"[A-Za-z_][A-Za-z0-9_]*"
INVENTORY_LINE = re.compile(rf"^({NAME})\.({NAME})/({NAME})$")
# Linux (swift-corelibs-xctest): Test Case 'Class.test' passed (0.012 seconds)
LINUX_CASE = re.compile(rf"^Test Case '({NAME})\.({NAME})' (started|passed|failed|skipped)\b")
# macOS (XCTest):                 Test Case '-[Module.Class test]' passed (0.012 seconds).
MAC_CASE = re.compile(rf"^Test Case '-\[({NAME})\.({NAME}) ({NAME})\]' (started|passed|failed|skipped)\b")
SOURCE_TEST = re.compile(r"^\s*(?:@\w+\s+)*(?:(?:override|final|public|internal|private|fileprivate)\s+)*func (test[A-Za-z0-9_]*)\(\)")
VERDICTS = ("passed", "failed", "skipped")


class CheckError(Exception):
    pass


# ---------------------------------------------------------------- parsing

def parse_inventory(lines):
    """Returns {(class, test): target}. Raises on any malformed line, duplicate or empty inventory."""
    tests = {}
    for raw in lines:
        line = raw.rstrip("\n")
        if not line.strip():
            continue
        m = INVENTORY_LINE.match(line)
        if not m:
            raise CheckError(f"onbekende regel in de testinventaris: {line!r}")
        target, cls, test = m.groups()
        key = (cls, test)
        if key in tests:
            raise CheckError(f"dubbele test in de inventaris (klasse+naam niet uniek): {cls}/{test}")
        tests[key] = target
    if not tests:
        raise CheckError("de testinventaris is leeg")
    return tests


def parse_log(lines):
    """Returns (events, problems): events is a list of (class, test, module_or_None, state)."""
    events, problems = [], []
    for raw in lines:
        line = raw.rstrip("\n")
        if not line.startswith("Test Case '"):
            continue
        m = MAC_CASE.match(line)
        if m:
            module, cls, test, state = m.groups()
            events.append((cls, test, module, state))
            continue
        m = LINUX_CASE.match(line)
        if m:
            cls, test, state = m.groups()
            events.append((cls, test, None, state))
            continue
        problems.append(f"onbekend formaat van een testregel: {line!r}")
    return events, problems


def source_test_names(tests_dir):
    """Returns {target: Counter(test names)} from `func test…()` declarations in Tests/<target>/**.swift."""
    out = {}
    for target in sorted(os.listdir(tests_dir)):
        folder = os.path.join(tests_dir, target)
        if not os.path.isdir(folder):
            continue
        names = collections.Counter()
        swift_files = 0
        for root, _, files in os.walk(folder):
            for name in files:
                if name.endswith(".swift"):
                    swift_files += 1
                    with open(os.path.join(root, name), encoding="utf-8") as fh:
                        for line in fh:
                            m = SOURCE_TEST.match(line)
                            if m:
                                names[m.group(1)] += 1
        if swift_files:
            out[target] = names
    return out


# ---------------------------------------------------------------- checks

def check_inventory(inventory, sources):
    errors = []
    per_target = collections.defaultdict(collections.Counter)
    for (cls, test), target in inventory.items():
        per_target[target][test] += 1
    for target in sorted(set(per_target) | set(sources)):
        listed, declared = per_target.get(target, collections.Counter()), sources.get(target, collections.Counter())
        if target not in per_target:
            errors.append(f"testtarget {target} staat niet in de inventaris (0 tests ontdekt)")
            continue
        if target not in sources:
            errors.append(f"testtarget {target} staat in de inventaris maar heeft geen bronmap")
            continue
        missing, extra = declared - listed, listed - declared
        for name in sorted(missing.elements()):
            errors.append(f"{target}: test '{name}' staat in de broncode maar niet in de inventaris")
        for name in sorted(extra.elements()):
            errors.append(f"{target}: test '{name}' staat in de inventaris maar niet als func test…() in de broncode")
    return errors


def check_results(inventory, events, problems):
    """Returns (errors, per_target_passed)."""
    errors = list(problems)
    started = collections.Counter()
    verdicts = collections.defaultdict(list)
    for cls, test, module, state in events:
        key = (cls, test)
        if key not in inventory:
            errors.append(f"uitgevoerd maar niet in de inventaris: {cls}/{test} ({state})")
            continue
        if module is not None and module != inventory[key]:
            errors.append(f"{cls}/{test}: module {module} in het log, {inventory[key]} in de inventaris")
        if state == "started":
            started[key] += 1
        else:
            verdicts[key].append(state)
    per_target = collections.Counter()
    for key in sorted(inventory):
        cls, test = key
        got = verdicts.get(key, [])
        if not got:
            if started[key]:
                errors.append(f"gestart zonder uitslag (afgebroken?): {cls}/{test}")
            else:
                errors.append(f"niet uitgevoerd: {cls}/{test}")
            continue
        if got != ["passed"]:
            errors.append(f"{cls}/{test}: uitslag {got}, verwacht precies één keer 'passed'")
            continue
        if started[key] > 1:
            errors.append(f"{cls}/{test}: {started[key]} keer gestart")
            continue
        per_target[inventory[key]] += 1
    return errors, per_target


# ---------------------------------------------------------------- commands

def read_lines(path):
    with open(path, encoding="utf-8", errors="replace") as fh:
        return fh.readlines()


def fail(errors):
    for e in errors[:60]:
        print(f"FOUT: {e}")
    if len(errors) > 60:
        print(f"FOUT: … en nog {len(errors) - 60} meldingen")
    return 1


def cmd_inventory(args):
    try:
        inventory = parse_inventory(read_lines(args.list))
    except CheckError as e:
        return fail([str(e)])
    errors = check_inventory(inventory, source_test_names(args.tests_dir))
    if errors:
        return fail(errors)
    counts = collections.Counter(inventory.values())
    for target in sorted(counts):
        print(f"  inventaris {target}: {counts[target]} tests")
    print(f"inventaris: {len(inventory)} tests, gelijk aan de func test…()-declaraties in de broncode")
    return 0


def cmd_results(args):
    try:
        inventory = parse_inventory(read_lines(args.list))
    except CheckError as e:
        return fail([str(e)])
    if not args.log and not args.parallel_log:
        return fail(["geef minstens één --log of --parallel-log"])
    events, problems = [], []
    serial_keys = set()
    for path in args.parallel_log:
        ev, pr = parse_log(read_lines(path))
        events += ev; problems += [f"{os.path.basename(path)}: {p}" for p in pr]
        if args.serial_class:
            for cls, test, _, _ in ev:
                if cls in args.serial_class:
                    problems.append(f"{cls}/{test} draaide in de parallelle ronde; hoort in de seriële ronde")
    for path in args.log:
        ev, pr = parse_log(read_lines(path))
        events += ev; problems += [f"{os.path.basename(path)}: {p}" for p in pr]
        for cls, test, _, state in ev:
            serial_keys.add((cls, test))
            if args.serial_class and cls not in args.serial_class:
                problems.append(f"{cls}/{test} draaide in de seriële ronde; daar horen alleen {args.serial_class}")
    if args.serial_class:
        for key, target in inventory.items():
            if key[0] in args.serial_class and key not in serial_keys:
                problems.append(f"{key[0]}/{key[1]} ontbreekt in de seriële ronde")
    errors, per_target = check_results(inventory, events, problems)
    failed = sum(1 for e in events if e[3] == "failed")
    passed = sum(1 for e in events if e[3] == "passed")
    for target in sorted(set(inventory.values())):
        print(f"  {target}: {per_target[target]} geslaagd")
    print(f"tests: {passed} geslaagd, {failed} gefaald")
    if args.results_out:
        with open(args.results_out, "w", encoding="utf-8") as fh:
            for row in sorted(f"{cls}/{test} {state}" for cls, test, _, state in events if state != "started"):
                fh.write(row + "\n")
    if errors:
        return fail(errors)
    print(f"inventaris: {len(inventory)} verwacht = {sum(per_target.values())} uitgevoerd en geslaagd")
    return 0


def extract(lines):
    events, problems = parse_log(lines)
    if problems:
        raise CheckError(problems[0])
    return sorted(f"{cls}/{test} {state}" for cls, test, _, state in events if state in VERDICTS)


def cmd_extract(args):
    try:
        for row in extract(read_lines(args.log)):
            print(row)
    except CheckError as e:
        return fail([str(e)])
    return 0


# SwiftPM progress lines that `swift run` (Tools/ci.sh) prints and the direct cinder-tool call (ci_fast.sh) does not.
BUILD_NOISE = re.compile(r"^(Building for (debugging|production)\.\.\.|\[\d+/\d+\] .*|Build (of product '[^']+' )?complete! \([0-9.]+s\))$")


def section(lines, start):
    """Lines after the `== start` header up to the next `== ` header (exclusive), without SwiftPM progress lines."""
    out, inside = [], False
    for line in lines:
        if line.startswith("== "):
            inside = line.strip() == f"== {start}"
            continue
        if inside and not BUILD_NOISE.match(line.rstrip("\n")):
            out.append(line.rstrip("\n"))
    return out


def summary_lines(lines):
    keep = re.compile(r"^(  \S+Tests: \d+ geslaagd|tests: \d+ geslaagd, \d+ gefaald)$")
    return [l.rstrip("\n") for l in lines if keep.match(l.rstrip("\n"))]


def cmd_compare(args):
    if len(args.new_out) != len(args.new_results) or not args.new_out:
        return fail(["geef per nieuwe run precies één --new-out en één --new-results"])
    old_out, errors = read_lines(args.old_out), []
    try:
        old_results = extract(read_lines(args.old_log))
    except CheckError as e:
        return fail([f"referentielog: {e}"])
    old_validation = section(old_out, "Content validation per profile")
    old_summary = summary_lines(old_out)
    if not old_out or old_out[-1].strip() != "CI groen.":
        errors.append("de referentie-CI (Tools/ci.sh) eindigde niet met 'CI groen.'")
    if not old_results or any(not r.endswith(" passed") for r in old_results):
        errors.append("de referentie-CI heeft geen of niet-geslaagde tests")
    if not old_validation:
        errors.append("de referentie-CI heeft geen contentvalidatie-uitvoer")
    print(f"referentie: {len(old_results)} tests, {len(old_validation)} validatieregels")
    for i, (out_path, results_path) in enumerate(zip(args.new_out, args.new_results), 1):
        new_out = read_lines(out_path)
        new_results = [l.rstrip("\n") for l in read_lines(results_path) if l.strip()]
        label = f"run {i}"
        if not new_out or new_out[-1].strip() != "CI groen.":
            errors.append(f"{label}: Tools/ci_fast.sh eindigde niet met 'CI groen.'")
        if new_results != old_results:
            only_old = sorted(set(old_results) - set(new_results))
            only_new = sorted(set(new_results) - set(old_results))
            errors.append(f"{label}: testuitkomsten verschillen (alleen oud: {only_old[:5]}, alleen nieuw: {only_new[:5]})")
        if summary_lines(new_out) != old_summary:
            errors.append(f"{label}: telling per target verschilt: {summary_lines(new_out)} ≠ {old_summary}")
        new_validation = section(new_out, "Content validation per profile")
        if new_validation != old_validation:
            errors.append(f"{label}: contentvalidatie of contenthash verschilt:\n  oud {old_validation}\n  nieuw {new_validation}")
        if not any(l.startswith("inventaris: ") and " verwacht = " in l for l in new_out):
            errors.append(f"{label}: geen geslaagde inventariscontrole in de uitvoer")
        print(f"{label}: {len(new_results)} tests, {len(new_validation)} validatieregels")
    if errors:
        return fail(errors)
    print("vergelijking: testinventaris, uitkomsten per test, telling per target, contentvalidatie en contenthashes identiek")
    return 0


# ---------------------------------------------------------------- self-test

def cmd_selftest(_args):
    inv_text = ["CinderCoreTests.AlphaTests/test_one\n", "CinderCoreTests.AlphaTests/test_two\n",
                "CinderExpansionTests.BetaTests/test_three\n"]
    inventory = parse_inventory(inv_text)

    def linux(name, state):
        return f"Test Case '{name}' {state} (0.001 seconds)\n"

    def mac(module, cls, test, state):
        return f"Test Case '-[{module}.{cls} {test}]' {state} (0.001 seconds).\n"

    linux_ok = []
    for n in ("AlphaTests.test_one", "AlphaTests.test_two", "BetaTests.test_three"):
        linux_ok += [f"Test Case '{n}' started at 2026-12-04 10:00:00.000\n", linux(n, "passed")]
    mac_ok = []
    for module, cls, test in (("CinderCoreTests", "AlphaTests", "test_one"), ("CinderCoreTests", "AlphaTests", "test_two"),
                              ("CinderExpansionTests", "BetaTests", "test_three")):
        mac_ok += [f"Test Case '-[{module}.{cls} {test}]' started.\n", mac(module, cls, test, "passed")]

    cases = [
        ("Linux: alles geslaagd", linux_ok, True),
        ("macOS: alles geslaagd", mac_ok, True),
        ("Linux: één test gefaald", linux_ok[:-1] + [linux("BetaTests.test_three", "failed")], False),
        ("macOS: één test gefaald", mac_ok[:-1] + [mac("CinderExpansionTests", "BetaTests", "test_three", "failed")], False),
        ("Linux: één test overgeslagen", linux_ok[:-1] + [linux("BetaTests.test_three", "skipped")], False),
        ("macOS: één test overgeslagen", mac_ok[:-1] + [mac("CinderExpansionTests", "BetaTests", "test_three", "skipped")], False),
        ("Linux: test ontbreekt in het log", linux_ok[2:], False),
        ("macOS: test ontbreekt in het log", mac_ok[2:], False),
        ("Linux: afgebroken na 'started'", linux_ok[:-1], False),
        ("macOS: afgebroken na 'started'", mac_ok[:-1], False),
        ("Linux: test twee keer", linux_ok + [linux("AlphaTests.test_one", "passed")], False),
        ("Linux: onbekende test uitgevoerd", linux_ok + [linux("GammaTests.test_x", "passed")], False),
        ("macOS: verkeerde module", mac_ok[:-1] + [mac("CinderCoreTests", "BetaTests", "test_three", "passed")], False),
        ("onbekend formaat", linux_ok + ["Test Case 'weird' passed\n"], False),
        ("leeg log", [], False),
    ]
    bad = []
    for label, log, expect_ok in cases:
        events, problems = parse_log(log)
        errors, per_target = check_results(inventory, events, problems)
        ok = not errors and sum(per_target.values()) == len(inventory)
        if ok != expect_ok:
            bad.append(f"{label}: verwacht {'groen' if expect_ok else 'rood'}, kreeg {'groen' if ok else 'rood'} {errors[:2]}")

    # parallel round (one log per class) + serial round, through the real command
    import contextlib, io, tempfile
    with tempfile.TemporaryDirectory() as tmp:
        inv_path = os.path.join(tmp, "inv.txt")
        with open(inv_path, "w") as fh:
            fh.writelines(inv_text)

        def write(name, lines):
            path = os.path.join(tmp, name)
            with open(path, "w") as fh:
                fh.writelines(lines)
            return path

        def run_results(parallel, serial, serial_class):
            ns = argparse.Namespace(list=inv_path, parallel_log=[write(f"p{i}.log", l) for i, l in enumerate(parallel)],
                                    log=[write("serial.log", serial)], serial_class=serial_class, results_out=None)
            with contextlib.redirect_stdout(io.StringIO()):
                return cmd_results(ns)

        def lx(name, state):
            return [f"Test Case '{name}' started at 2026-12-04 10:00:00.000\n", linux(name, state)]

        def mx(module, cls, test, state):
            return [f"Test Case '-[{module}.{cls} {test}]' started.\n", mac(module, cls, test, state)]

        beta_ok, alpha_ok = lx("BetaTests.test_three", "passed"), lx("AlphaTests.test_one", "passed") + lx("AlphaTests.test_two", "passed")
        split = [
            ("parallel + serieel (Linux): alles geslaagd", [beta_ok], alpha_ok, ["AlphaTests"], 0),
            ("parallel + serieel (macOS): alles geslaagd", [mx("CinderExpansionTests", "BetaTests", "test_three", "passed")],
             mx("CinderCoreTests", "AlphaTests", "test_one", "passed") + mx("CinderCoreTests", "AlphaTests", "test_two", "passed"),
             ["AlphaTests"], 0),
            ("parallel: test overgeslagen", [lx("BetaTests.test_three", "skipped")], alpha_ok, ["AlphaTests"], 1),
            ("parallel: test gefaald", [lx("BetaTests.test_three", "failed")], alpha_ok, ["AlphaTests"], 1),
            ("parallel: log leeg (filter vond niets)", [[]], alpha_ok, ["AlphaTests"], 1),
            ("parallel: afgebroken na 'started'", [beta_ok[:1]], alpha_ok, ["AlphaTests"], 1),
            ("seriële klasse deels in de parallelle ronde", [beta_ok + lx("AlphaTests.test_one", "passed")],
             lx("AlphaTests.test_two", "passed"), ["AlphaTests"], 1),
            ("seriële ronde onvolledig", [beta_ok], lx("AlphaTests.test_two", "passed"), ["AlphaTests"], 1),
            ("andere klasse in de seriële ronde", [[]], alpha_ok + beta_ok, ["AlphaTests"], 1),
            ("test in twee werkers", [beta_ok, beta_ok], alpha_ok, ["AlphaTests"], 1),
        ]
        for label, parallel, serial, serial_class, expect in split:
            got = run_results(parallel, serial, serial_class)
            if got != expect:
                bad.append(f"{label}: verwacht {'groen' if expect == 0 else 'rood'}, kreeg {'groen' if got == 0 else 'rood'}")
        cases += split

    # inventory format and source cross-check
    for label, text in (("lege inventaris", []), ("onbekende inventarisregel", ["[0/1] Planning build\n"]),
                        ("dubbele inventarisregel", inv_text + inv_text[:1])):
        try:
            parse_inventory(text)
            bad.append(f"{label}: verwacht een fout")
        except CheckError:
            pass
    sources = {"CinderCoreTests": collections.Counter({"test_one": 1, "test_two": 1}),
               "CinderExpansionTests": collections.Counter({"test_three": 1})}
    if check_inventory(inventory, sources):
        bad.append("inventaris = broncode: verwacht groen")
    more = {**sources, "CinderCoreTests": collections.Counter({"test_one": 1, "test_two": 1, "test_four": 1})}
    if not check_inventory(inventory, more):
        bad.append("test in broncode zonder inventaris: verwacht rood")
    if not check_inventory(inventory, {**sources, "NewTests": collections.Counter({"test_x": 1})}):
        bad.append("testtarget zonder inventaris: verwacht rood")
    for decl, expect in (("    func test_one() throws {", "test_one"), ("    func testAlpha() {", "testAlpha"),
                         ("    @MainActor func test_main() async throws {", "test_main"),
                         ("    // func test_off() {", None), ("    func helper() {", None),
                         ("    func test_with(arg: Int) {", None)):
        m = SOURCE_TEST.match(decl)
        if (m.group(1) if m else None) != expect:
            bad.append(f"broncodepatroon {decl!r}: verwacht {expect}, kreeg {m.group(1) if m else None}")
    for line, noise in (("Building for debugging...", True), ("[0/2] Write swift-version-6A52383ED409C6A7.txt", True),
                        ("Build of product 'cinder-tool' complete! (0.29s)", True), ("Build complete! (3.29s)", True),
                        ("profile core: 164 records · errors 0 · contentHash 47ebd1837755d16e…", False),
                        ("FOUT: catalogus wijkt af", False)):
        if bool(BUILD_NOISE.match(line)) != noise:
            bad.append(f"bouwregelfilter {line!r}: verwacht {'gefilterd' if noise else 'behouden'}")
    if bad:
        return fail(bad)
    print(f"zelftest: {len(cases)} logscenario's (Linux en macOS) en de inventariscontroles gedragen zich zoals verwacht")
    return 0


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    p = sub.add_parser("inventory"); p.add_argument("--list", required=True); p.add_argument("--tests-dir", required=True)
    p.set_defaults(func=cmd_inventory)
    p = sub.add_parser("results"); p.add_argument("--list", required=True)
    p.add_argument("--log", action="append", default=[], help="text log of the serial round (repeatable)")
    p.add_argument("--parallel-log", action="append", default=[], help="text log of one parallel worker run (repeatable)")
    p.add_argument("--serial-class", action="append", default=[], help="class that must run in the serial round only")
    p.add_argument("--results-out", help="write `Class/test status` rows, sorted, for Tools/ci_compare.sh")
    p.set_defaults(func=cmd_results)
    p = sub.add_parser("extract"); p.add_argument("--log", required=True); p.set_defaults(func=cmd_extract)
    p = sub.add_parser("compare")
    p.add_argument("--old-out", required=True); p.add_argument("--old-log", required=True)
    p.add_argument("--new-out", action="append", default=[]); p.add_argument("--new-results", action="append", default=[])
    p.set_defaults(func=cmd_compare)
    p = sub.add_parser("selftest"); p.set_defaults(func=cmd_selftest)
    args = parser.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
