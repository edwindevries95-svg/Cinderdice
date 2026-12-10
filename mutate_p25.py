#!/usr/bin/env python3
"""Cinderdice P2-5 (CombatScreen, step marks) - mutation tests (Linux and macOS).

Usage (from the repo root):
    python3 mutate_p25.py            # all mutations
    python3 mutate_p25.py C05 G02    # selection (name prefix)
    python3 mutate_p25.py --check    # only check that every pattern occurs once; changes nothing

Per mutation: backup -> apply (pattern must occur exactly once) -> build -> filtered test
-> restore from backup -> cmp check. Logs go to ./mutlogs (outside Packages/).
Stops immediately if a restore is not byte-identical.
"""
import filecmp, os, re, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
PKG = os.path.join(ROOT, "Packages", "CinderCore")
LOGS = os.path.join(ROOT, "mutlogs")
CS="Sources/CinderSession/CombatScreen.swift"
GS="Sources/CinderSession/GameSession.swift"
EP="Sources/CinderSession/EventPlayer.swift"
F="CombatScreenTests"
RS="Sources/CinderSession/RunScreen.swift"
FR="RunScreenTests"
EQ="Sources/CinderSession/Equipment.swift"
ET="Sources/CinderSession/EventTiming.swift"
FE="EventPlayerTests"
muts=[
("C01_noReplayFromMark", CS, "if playing, let first = waiting.map(\\.sequence).min(),", "if false, let first = waiting.map(\\.sequence).min(),", F),
("C02_heroStrikeSidesSwapped", CS, "case .hero: heroHP = trace.attackerHPLeft; foeHP = trace.defenderHPLeft", "case .hero: heroHP = trace.defenderHPLeft; foeHP = trace.attackerHPLeft", F),
("C03_enemyStrikeIgnored", CS, "case .enemy: foeHP = trace.attackerHPLeft; heroHP = trace.defenderHPLeft", "case .enemy: break", F),
("C04_healIgnored", CS, "if side == .hero { heroHP = hpLeft } else if side == .enemy { foeHP = hpLeft }", "_ = (side, hpLeft)", F),
("C05_potionIgnored", CS, "case .potion(let healed, _): heroHP += healed", "case .potion(let healed, _): _ = healed", F),
("C06_startEnemyNotFull", CS, "foeHP = mark.enemyHP ?? foeMax", "foeHP = mark.enemyHP ?? 0", F),
("C07_roundFromEngine", CS, "            shownRound = mark.round\n", "", F),
("C08_unrolledDiceShown", CS, "if !rolledHero, waiting.contains(where: { Self.rolls(.hero, $0.event) }) { heroDice = []; heroRite = nil }", "", F),
("C09_rollingProgressFixed", CS, "rite: rite, progress: currentProgress)", "rite: rite, progress: 1)", F),
("C10_currentStrikeNotShown", CS, "strike = CombatStrikeView(sequence: current.sequence, trace: trace, progress: currentProgress)", "_ = trace", F),
("C11_decisionWhilePlaying", CS, "decision = playing ? nil : combat.pendingDecision", "decision = combat.pendingDecision", F),
("C12_buttonsWhilePlaying", CS, "actions = playing ? [] : fight", "actions = fight", F),
("C13_autoWhilePlaying", CS, "automatic = !playing && legal.contains(.combatStep) ? .combatStep : nil", "automatic = legal.contains(.combatStep) ? .combatStep : nil", F),
("C19_gateHealIgnored", CS, "if case .run(.gatePassed(_, _, let healed)) = item.event { heroHP += healed; continue }", "if case .run(.gatePassed(_, _, let healed)) = item.event { _ = healed; continue }", F),
("C14_stepIsAButton", CS, "case .combatDecide, .finishCombat: return true", "case .combatDecide, .finishCombat, .combatStep: return true", F),
("C15_outcomeWhilePlaying", CS, "            ended = nil\n", "", F),
("C16_tickIgnored", CS, "if tick.side == .hero { heroHP = tick.hpLeft } else if tick.side == .enemy { foeHP = tick.hpLeft }", "_ = tick", F),
("C17_idleStrikeOfOldFight", CS, "let fight = start.map { items[$0...] } ?? items[...]", "let fight = items[...]", F),
("C18_foeDiceFromHero", CS, "var heroDice = Self.values(combat.lastRolls.hero), foeDice = Self.values(combat.lastRolls.enemy)", "var heroDice = Self.values(combat.lastRolls.hero), foeDice = Self.values(combat.lastRolls.hero)", F),
("G01_markAfterStep", GS, "let mark = StepMark(firstSequence: player.enqueuedCount, heroHP: current.run.hero.hp,", "let mark = StepMark(firstSequence: player.enqueuedCount + 1, heroHP: current.run.hero.hp,", F),
("G02_marksNotKept", GS, "        stepMarks.append(mark)\n", "", F),
("G03_tooManyMarks", GS, "    private static let keptMarks = 16", "    private static let keptMarks = 1000", F),
("E01_enqueuedCountOff", EP, "    public var enqueuedCount: Int { nextSequence }", "    public var enqueuedCount: Int { nextSequence - 1 }", F),
("C20_strikeForgottenAtStep", CS, "            strike = Self.lastStrike(in: played.filter { $0.sequence < mark.firstSequence })\n", "", F),
("C21_oldFightStrikeInStep", CS, "                if case .run(.combatStarted) = item.event { strike = nil; continue }", "                if case .run(.combatStarted) = item.event { continue }", F),
# F5-116: event options and the move that confirms itself (UT-SCR-09, UT-SCR-10)
("S01_optionAlwaysTakeable", RS, "PanelEventOption(index: index, key: option.key, action: take(.resolveEvent(.option(index))))", "PanelEventOption(index: index, key: option.key, action: .resolveEvent(.option(index)))", FR),
("S02_noOptions", RS, "            if case .options = event.node, let data = database[event.event]?.eventData {", "            if false, let data = database[event.event]?.eventData {", FR),
("S03_splitInsideParentheses", RS, '            if character == "(" { depth += 1 } else if character == ")" { depth = max(0, depth - 1) }', "            _ = character", FR),
("S04_fullStopKept", RS, '            if label.hasSuffix(".") { label.removeLast() }', "", FR),
("S05_anyPartCount", RS, "        guard parts.count == count, !parts.contains(where: \\.isEmpty) else { return nil }", "        guard !parts.contains(where: \\.isEmpty) else { return nil }", FR),
("S06_noAutomaticMove", RS, "        kind == .preview && allActions == [.confirmMovement] ? .confirmMovement : nil", "        nil", FR),
("Q01_equipmentAlwaysShown", EQ, "phase == .combat || phase == .reward }", "phase == .combat || phase == .reward || true }", FR),
("Q02_equipmentNotInReward", EQ, "phase == .combat || phase == .reward }", "phase == .combat }", FR),
("Q03_minorStatsAlwaysShown", EQ, "public static func shows(_ stat: HeroStat, milli: Int) -> Bool { stat.isMain || milli != 0 }", "public static func shows(_ stat: HeroStat, milli: Int) -> Bool { stat.isMain || true }", FR),
("Q04_mainStatsHiddenWhenZero", EQ, "public static func shows(_ stat: HeroStat, milli: Int) -> Bool { stat.isMain || milli != 0 }", "public static func shows(_ stat: HeroStat, milli: Int) -> Bool { milli != 0 }", FR),
("Q05_wrongSlotMapping", EQ, "Slot(slot: $0, gear: run.hero.gear[$0.rawValue])", "Slot(slot: $0, gear: run.hero.gear[GearSlot.weapon.rawValue])", FR),
("Q06_maxHPNotScaled", EQ, "case .maxHP: return stats.maxHP * 1000", "case .maxHP: return stats.maxHP", FR),
("Q07_defIsAtk", EQ, "case .def: return stats.defMilli", "case .def: return stats.atkMilli", FR),
("Q08_percentWrongScale", EQ, "Double(milli) / 10, decimals: 1", "Double(milli) / 1000, decimals: 1", FR),
("Q09_noSign", EQ, "let sign = signed && milli >= 0 ? \"+\" : \"\"", "let sign = \"\"", FR),
("Q10_trailingZerosKept", EQ, "while text.hasSuffix(\"0\") { text.removeLast() }", "", FR),
("Q11_regenAsPercent", EQ, "case .maxHP, .atk, .def, .regen: return .flat", "case .maxHP, .atk, .def: return .flat\n        case .regen: return .percent", FR),
("Q12_screenWithoutEquipment", RS, "EquipmentView.isShown(in: run.phase) ?", "false ?", FR),
("V01_rowSlotsReversed", RS, "for die in row where die.location.index >= 0 { slots[die.location.index] = die.defID }", "for die in row where die.location.index >= 0 { slots[slots.count - 1 - die.location.index] = die.defID }", FR),
("V02_curseFloorsFixed", RS, "curses = (run.curses ?? []).map { Curse(modifier: $0.modifier, floorsLeft: $0.floorsLeft) }", "curses = (run.curses ?? []).map { Curse(modifier: $0.modifier, floorsLeft: RunCurse.floors) }", FR),
("V03_foeStatusesFromHero", CS, "statuses: CombatStatusView.of(combat.enemySide), shield: foeShield)", "statuses: CombatStatusView.of(combat.hero), shield: foeShield)", F),
("V04_heroShieldZero", CS, "var heroShield = combat.hero.shield, foeShield = combat.enemySide.shield", "var heroShield = 0, foeShield = combat.enemySide.shield", F),
("V05_phaseNotHeldBack", CS, "if case .combat(.bossPhase(let from, _, _, _)) = item.event { shownPhase = min(shownPhase, from) }", "if case .combat(.bossPhase(let from, _, _, _)) = item.event { _ = from }", F),
("V06_sceneAsRoll", ET, "public static let scene: Duration = .milliseconds(1400)", "public static let scene: Duration = .milliseconds(600)", FE),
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
            # Linux: "error: RunScreenTests.test_x"; macOS: "-[CinderSessionTests.RunScreenTests test_x]' failed"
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
