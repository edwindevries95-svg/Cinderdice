#!/usr/bin/env python3
"""Cinderdice P2-4 (RunScreen, shop prices, panel titles) - mutation tests (Linux and macOS).

Usage (from the repo root):
    python3 mutate_p24.py            # all mutations
    python3 mutate_p24.py R05 P02    # selection (name prefix)
    python3 mutate_p24.py --check    # only check that every pattern occurs once; changes nothing

Per mutation: backup -> apply (pattern must occur exactly once) -> build -> filtered test
-> restore from backup -> cmp check. Logs go to ./mutlogs (outside Packages/).
Stops immediately if a restore is not byte-identical.
"""
import filecmp, os, re, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
PKG = os.path.join(ROOT, "Packages", "CinderCore")
LOGS = os.path.join(ROOT, "mutlogs")
RS="Sources/CinderSession/RunScreen.swift"
SP="Sources/CinderCore/Shop/ShopPrices.swift"
HW="Sources/CinderSession/HeroWalk.swift"
UL="Sources/CinderSession/Resources/loc/ui/en.json"
F="RunScreenTests"
U="UITextTests"
muts=[
("R01_leftSideDown", RS, "case 0: return (last - offset, 0)", "case 0: return (offset, 0)", F),
("R02_topReversed", RS, "case 1: return (0, offset)", "case 1: return (0, last - offset)", F),
("R03_wrongCorners", RS, "index % (boardSize / 4) == 0", "index % (boardSize / 4) == 1", F),
("R04_oddSizeAccepted", RS, "guard boardSize > 0, boardSize % 4 == 0, (0..<boardSize).contains(index)", "guard boardSize > 0, (0..<boardSize).contains(index)", F),
("R05_heroOffByOne", RS, "isHero: index == run.board.position,", "isHero: index == run.board.position + 1,", F),
("R06_shopNotMarked", RS, "isShop: index == run.board.shopIndex,", "isShop: false,", F),
("R07_pathIncludesLanding", RS, "let path = Set(preview?.path.dropLast() ?? [])", "let path = Set(preview?.path ?? [])", F),
("R08_floorNeverCompleted", RS, "case .completedFloor: completes = true", "case .completedFloor: completes = false", F),
("R09_landingNotEntered", RS, "case .passed(let index), .landed(let index): path.append(index)", "case .passed(let index): path.append(index)\n            case .landed: break", F),
("R10_hpShowsMax", RS, "RunHUD(hp: run.hero.hp,", "RunHUD(hp: maxHP,", F),
("R11_potionsShowCapacity", RS, "potions: run.hero.potionCharges,", "potions: run.hero.potionCapacity,", F),
("R12_rowCountsReserve", RS, "$0.location.area == .row", "$0.location.area == .reserve", F),
("R13_offerTakenTwice", RS, "            used.append(action)\n            return action\n", "            return action\n", F),
("R14_illegalOffer", RS, "guard legal.contains(action), !used.contains(action) else { return nil }", "guard !used.contains(action) else { return nil }", F),
("R15_dieGetsAllActions", RS, "wanted($0) == die.iid && !used.contains($0)", "wanted($0) != nil && !used.contains($0)", F),
("R16_rerollNotOffered", RS, "if let reroll = shop.nextRerollPrice {", "if let reroll = shop.nextRerollPrice, reroll < 0 {", F),
("R17_rollShownAsWaiting", RS, "return make(legal.contains(.rollMovement) ? .roll : .waiting)", "return make(.waiting)", F),
("R18_engravingPriceIgnoresEngravings", RS, "shop.engravingPrice(existingEngravings: die.engravings.reduce(0, +))", "shop.engravingPrice(existingEngravings: 0)", F),
("R19_twentyOneTotalIsCount", RS, "total: game.total,", "total: game.draws.count,", F),
("R20_sameTitleTwice", RS, "case .shop: return .panelShop", "case .shop: return .panelReward", F),
("H01_stepStartsOnTarget", HW, "return HeroStep(from: before(index), to: index, progress: progress)", "return HeroStep(from: index, to: index, progress: progress)", F),
("H02_progressReversed", HW, "min(max(1 - remaining / total, 0), 1) : 1", "min(max(remaining / total, 0), 1) : 1", F),
("H03_noWaitBetweenSteps", HW, "guard let next = queue.lazy.compactMap({ Self.entered($0.event) }).first else { return nil }", "guard let next = Optional<Int>.none else { return nil }", F),
("H04_landingNotAStep", HW, "case .passed(let index), .landed(let index): return index\n        case .completedFloor, .stoppedAtFinalGate: return nil", "case .passed(let index): return index\n        case .landed, .completedFloor, .stoppedAtFinalGate: return nil", F),
("H05_waitOnNextTile", HW, "return HeroStep(from: before(next), to: before(next), progress: 1)", "return HeroStep(from: next, to: next, progress: 1)", F),
("R21_noShapeBeforeBegin", RS, "BoardLayout.side(boardSize: size > 0 ? size : balance.structure.boardSize)", "BoardLayout.side(boardSize: size)", F),
("P01_soldDiePriced", SP, "dice[index].die != nil, !dice[index].sold else { return nil }", "dice[index].die != nil else { return nil }", F),
("P02_potionIgnoresPurchases", SP, "ShopPricing.price(base: factors.potionPrice, purchases: purchases, factors: factors)", "ShopPricing.price(base: factors.potionPrice, purchases: 0, factors: factors)", F),
("P03_gearPriceOffByOne", SP, "ShopPricing.price(base: gear[index].basePrice, purchases: purchases, factors: factors)", "ShopPricing.price(base: gear[index].basePrice + 1, purchases: purchases, factors: factors)", F),
("P04_dieIgnoresPurchases", SP, "ShopPricing.price(base: dice[index].basePrice, purchases: purchases, factors: factors)", "ShopPricing.price(base: dice[index].basePrice, purchases: 0, factors: factors)", F),
("P05_rerollAtNightMarket", SP, "guard kind == .peddler, dice.contains", "guard dice.contains", F),
("P06_rerollPriceNoStep", SP, "ShopPricing.rerollPrice(rerolls: rerolls, factors: factors)", "ShopPricing.rerollPrice(rerolls: 0, factors: factors)", F),
("L01_englishTitleMissing", UL, "  \"ui.panel.shop\": \"Trade\",\n", "", U),
("L02_placeholderRenamed", UL, "\"Total {total} of {target}\"", "\"Total {sum} of {target}\"", U),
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
