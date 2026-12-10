#!/usr/bin/env python3
"""Cinderdice P2-3 (SessionSetup, UIText) - mutation tests (Linux and macOS).

Usage (from the repo root):
    python3 mutate_p23.py            # all mutations
    python3 mutate_p23.py M05 M16    # selection (name prefix, e.g. B05)
    python3 mutate_p23.py --check    # only check that every pattern occurs once; changes nothing

Per mutation: backup -> apply (pattern must occur exactly once) -> build -> filtered test
-> restore from backup -> cmp check. Logs go to ./mutlogs (outside Packages/).
Stops immediately if a restore is not byte-identical.
"""
import filecmp, os, re, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
PKG = os.path.join(ROOT, "Packages", "CinderCore")
LOGS = os.path.join(ROOT, "mutlogs")
SS="Sources/CinderSession/SessionSetup.swift"
F="SessionSetupTests"
UT="Sources/CinderSession/UIText.swift"
UL="Sources/CinderSession/Resources/loc/ui/en.json"
U="UITextTests"
muts=[
("S01_wrongFolderName", SS, "public static let folderName = \"Cinderdice\"", "public static let folderName = \"CinderDice\"", F),
("S02_folderNotCreated", SS, "            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)\n", "", F),
("S03_fileInPlaceAccepted", SS, "guard isDirectory.boolValue else {", "guard true else {", F),
("S04_anyDutchPreferenceWins", SS, "guard let first = preferred.first else { return .en }", "guard let first = preferred.first(where: { $0.lowercased().hasPrefix(\"nl\") }) ?? preferred.first else { return .en }", F),
("S05_prefixInsteadOfLanguageCode", SS, "return code == \"nl\" ? .nl : .en", "return first.lowercased().hasPrefix(\"n\") ? .nl : .en", F),
("S06_choiceIgnored", SS, "if let stored = defaults.string(forKey: languageKey), let language = Language(rawValue: stored) {", "if false, let stored = defaults.string(forKey: languageKey), let language = Language(rawValue: stored) {", F),
("S07_choiceNotStored", SS, "        defaults.set(language.rawValue, forKey: languageKey)\n", "", F),
("S08_unknownChoiceBecomesDutch", SS, "        return systemLanguage(preferred: preferred)\n    }\n\n    /// Remembers", "        return defaults.string(forKey: languageKey) == nil ? systemLanguage(preferred: preferred) : .nl\n    }\n\n    /// Remembers", F),
("S09_sessionDoesNotResume", SS, "        session.resume()\n", "", F),
("S10_appVersionIgnored", SS, "let saves = SaveManager(directory: directory, appVersion: appVersion)", "let saves = SaveManager(directory: directory, appVersion: \"0.0.0\")", F),
("S11_languageIgnored", SS, "player: EventPlayer(speed: speed), language: language)", "player: EventPlayer(speed: speed), language: .nl)", F),
("S12_speedIgnored", SS, "player: EventPlayer(speed: speed), language: language)", "player: EventPlayer(speed: .instant), language: language)", F),
("S13_fixedSeed", SS, "let seed = RunSeed.random(using: &generator)", "let seed = RunSeed(0x5E5D)", F),
("S14_noVersionBits", SS, "        bytes[6] = (bytes[6] & 0x0F) | 0x40 // version 4 (random)\n", "", F),
("S15_noVariantBits", SS, "        bytes[8] = (bytes[8] & 0x3F) | 0x80 // RFC 4122 variant\n", "", F),
("S16_idRepeatsHalf", SS, "for half in 0..<2 {", "for half in 0..<1 {", F),
("S17_wrongAppVersion", SS, "public static let appVersion = \"0.2.0\"", "public static let appVersion = \"0.1.0\"", F),
("U01_wrongSubdirectory", UT, "subdirectory: \"loc/ui\")", "subdirectory: \"loc\")", U),
("U02_argsNotFilledIn", UT, "        for (name, value) in line.args { result = result.replacingOccurrences(of: \"{\\(name)}\", with: value) }\n", "", U),
("U03_damagedAsIncompatible", UT, "case .unreadable: return UILine(.problemLoadDamaged)", "case .unreadable: return UILine(.problemLoadIncompatible)", U),
("U04_reasonDropped", UT, "case .saveFailed(let reason): return UILine(.problemSaveFailed, [\"reason\": reason])", "case .saveFailed: return UILine(.problemSaveFailed)", U),
("U05_newerSaveAsRunExists", UT, "case .newerSave: return UILine(.problemNewerSave)", "case .newerSave: return UILine(.problemRunExists)", U),
("U06_hpShowsGold", UT, "\"hp\": \"\\(run.hero.hp)\"", "\"hp\": \"\\(run.hero.gold)\"", U),
("U07_englishTextMissing", UL, "  \"ui.start.continue\": \"Continue\",\n", "", U),
("U08_placeholderRenamed", UL, "\"Saving failed: {reason}\"", "\"Saving failed: {why}\"", U),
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
