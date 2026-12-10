#!/usr/bin/env python3
"""Cinderdice P2-2 (CinderSession) - mutation tests (Linux and macOS).

Usage (from the repo root):
    python3 mutate_p22.py            # all mutations
    python3 mutate_p22.py M05 M16    # selection (name prefix, e.g. B05)
    python3 mutate_p22.py --check    # only check that every pattern occurs once; changes nothing

Per mutation: backup -> apply (pattern must occur exactly once) -> build -> filtered test
-> restore from backup -> cmp check. Logs go to ./mutlogs (outside Packages/).
Stops immediately if a restore is not byte-identical.
"""
import filecmp, os, re, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
PKG = os.path.join(ROOT, "Packages", "CinderCore")
LOGS = os.path.join(ROOT, "mutlogs")
GS="Sources/CinderSession/GameSession.swift"
EP="Sources/CinderSession/EventPlayer.swift"
ET="Sources/CinderSession/EventTiming.swift"
ST="Sources/CinderSession/SessionText.swift"
EN="Sources/CinderSession/Resources/loc/en.json"
F="CinderSessionTests"
muts=[
("P01_needsSaveNotBlocking", GS, "guard !needsSave else { problem = .saveRequired; return }", "guard true else { problem = .saveRequired; return }", F),
("P02_refreshIgnoresNeedsSave", GS, "legalActions = needsSave ? [] : (manager?.legalActions() ?? [])", "legalActions = manager?.legalActions() ?? []", F),
("P03_performDoesNotSave", GS, "try current.apply(action, savingTo: saves, as: Self.saveName)", "try current.apply(action)", F),
("P04_failedStepDropped", GS, "            manager = current\n            needsSave = true\n", "            needsSave = true\n", F),
("P05_failedEventsNotPlayed", GS, "            player.enqueue(failed.events)\n", "", F),
("P06_retryKeepsBlocking", GS, "            manager = current\n            needsSave = false\n", "            manager = current\n", F),
("P07_retryDoesNotWrite", GS, "            try current.persist(to: saves, as: Self.saveName)\n            manager = current\n", "            manager = current\n", F),
("P08_newRunWithoutConfirmation", GS, "guard !exists || replacing else { throw SessionProblem.runExists }", "guard true else { throw SessionProblem.runExists }", F),
("P09_newerSaveOverwritten", GS, "                } catch SaveManager.Error.newerSchema {\n                    throw SessionProblem.newerSave\n", "", F),
("P10_newRunNotSaved", GS, "                try created.persist(to: saves, as: Self.saveName)\n", "", F),
("P11_resumeNewerAsLoadFailed", GS, "if case .newerSchema = error { problem = .newerSave } else", "if false { problem = .newerSave } else", F),
("P12_skipDropsCurrent", EP, "        if let item = current { log.append(item) }\n", "", F),
("P13_x2PlaysAt1x", EP, "case .x2: return 2", "case .x2: return 1", F),
("P14_instantTakesTime", EP, "guard let factor = speed.factor else { return .zero }", "guard let factor = speed.factor else { return EventTiming.duration(of: item) }", F),
("P15_speedChangeNotScaled", EP, "currentEnd = now + remaining * old / new", "currentEnd = now + remaining", F),
("P16_nextStartsAtNowNotAtEnd", EP, "let start = chained ? currentEnd : now", "let start = now", F),
("P17_timeGoesBack", EP, "guard time > now else { settle(); return }", "guard time != now else { settle(); return }", F),
("P18_rollIsAMoment", ET, "case .movementRolled, .beaconsBuilt, .fortuneWheel, .twentyOneDrawn: return roll", "case .movementRolled, .beaconsBuilt, .fortuneWheel, .twentyOneDrawn: return moment", F),
("P19_strikeIsAMoment", ET, "case .diceRolled, .strike: return roll", "case .diceRolled, .strike: return moment", F),
("P20_roundIsAMoment", ET, "case .roundStarted, .roundEnded, .effect: return short", "case .roundStarted, .roundEnded, .effect: return moment", F),
("P21_suppressedTakesTime", ET, "case .suppressed: return none", "case .suppressed: return short", F),
("P22_combatNotSplit", ET, "if case .combat(let moment) = event { return .combat(moment) }", "if false, case .combat(let moment) = event { return .combat(moment) }", F),
("P23_dieWithoutName", GS, "            return name(of: die.defID, language)\n", "            return \"#\\(iid.rawValue)\"\n", F),
("P24_faceNotCountedFromOne", ST, "case .engrave(let die, let face): return SessionLine(.actionEngrave, [\"die\": .die(die), \"face\": .int(face + 1)])", "case .engrave(let die, let face): return SessionLine(.actionEngrave, [\"die\": .die(die), \"face\": .int(face)])", F),
("P25_drinkShownRaw", ST, "case \"drink\": return .key(.optionDrink)", "case \"drink\": return .text(option)", F),
("P26_englishTextMissing", EN, "  \"event.potionPurchased\": \"Potion bought for {price} gold.\",\n", "", F),
("P27_englishPlaceholderWrong", EN, "\"Melted for {gold} gold.\"", "\"Melted for {price} gold.\"", F),
]

args = sys.argv[1:]
check = "--check" in args
only = [a for a in args if a != "--check"]
os.makedirs(LOGS, exist_ok=True)
SW = ["-c", "release", "-Xswiftc", "-enable-testing"]

def run(cmd, log):
    with open(log, "w") as fh:
        return subprocess.run(cmd, cwd=PKG, stdout=fh, stderr=subprocess.STDOUT).returncode

results = []
for name, f, old, new, flt in muts:
    if only and not any(name.startswith(o) for o in only):
        continue
    path = os.path.join(PKG, f)
    text = open(path, encoding="utf-8").read()
    n = text.count(old)
    if n != 1:
        print(f"{name}: PATROON {n}x GEVONDEN - mutatie niet toegepast", flush=True)
        results.append((name, "NIET TOEGEPAST")); continue
    if check:
        print(f"{name}: patroon ok", flush=True); continue
    bak = os.path.join(LOGS, name + ".bak")
    shutil.copyfile(path, bak)
    try:
        open(path, "w", encoding="utf-8").write(text.replace(old, new))
        built = run(["swift", "build", "--build-tests"] + SW, os.path.join(LOGS, name + ".build")) == 0
        caught = "build faalde (telt als gevangen door compiler)"
        if built:
            log = os.path.join(LOGS, name + ".log")
            run(["swift", "test", "--skip-build"] + SW + ["--filter", flt], log)
            out = open(log, encoding="utf-8", errors="replace").read()
            # Linux: "error: MinigameTests.test_x"; macOS: "-[CinderCoreTests.MinigameTests test_x]' failed"
            fails = sorted({f"{m.group(1)}.{m.group(2)}" for line in out.splitlines()
                            if "error" in line or "' failed (" in line
                            for m in re.finditer(r"(\w+Tests)[ .](test_\w+)", line)})
            caught = ", ".join(fails) if fails else "NIETS - MUTATIE OVERLEEFT"
    finally:
        shutil.copyfile(bak, path)
    ok = filecmp.cmp(path, bak, shallow=False)
    print(f"{name} | gevangen door: {caught} | herstel: {'byte-identiek' if ok else 'AFWIJKEND'}", flush=True)
    results.append((name, caught))
    if not ok:
        sys.exit(f"STOP: {f} niet byte-identiek hersteld; backup staat in {bak}")

if not check:
    survivors = [n for n, c in results if c.startswith("NIETS") or c == "NIET TOEGEPAST"]
    print(f"\n{len(results)} mutaties, {len(results) - len(survivors)} gevangen; overlevers/niet toegepast: {survivors or 'geen'}")
    print("Controleer daarna: git status && git diff --stat  (moet gelijk zijn aan voor de run)")
