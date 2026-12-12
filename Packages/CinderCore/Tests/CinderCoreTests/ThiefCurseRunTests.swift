import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.6-6: the Thief fight and the Ketenvloek in the fight (F5-81, F5-82, F5-85, F5-86, F5-92 T1, F5-96).
/// UT-EVT-25: the Thief built from `scaling.thief` (D-1). UT-EVT-26/27: the curse at every combat start as a modifier of
/// the fight, kept by a fight that is already on, not stacked with the Chill status (D-4). UT-EVT-28: the curse's
/// lifetime through the RunManager (F5-86 a/b, the boss fight at factory level, D-5). UT-EVT-29..31: Diefstal B starts
/// the fight, the fight ends with the payback, a flight or a defeat, and the payback is never made twice (saving,
/// resuming, a crash at every write step). Everything is written in temporary directories only.
final class ThiefCurseRunTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }
    let saveName = "active_run.json"
    static let curse = RunCurse(modifier: "modifier.curse_slow", floorsLeft: 2)

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-thief-curse-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func json(_ run: RunState) throws -> String { try JSONValue.encode(run).canonicalString() }

    func runManager(_ run: RunState) throws -> RunManager { try RunManager(run: run, database: db, balance: balance) }

    func violations(_ run: RunState) -> [String] {
        run.invariantViolations() + run.contentViolations(database: db, balance: balance)
    }

    // MARK: States

    /// A run with a generated board in phase `awaitingRoll` on `floor` (as after the earlier floors); the default seed's
    /// board holds the Onheil.
    func boardRun(floor: Int = 1, gold: Int = 100, seed: UInt64 = 0x56_0301) throws -> RunState {
        var m = try runManager(try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                                     stage: "stage.gravefields", meta: .empty, database: db, balance: balance))
        _ = try m.apply(.beginRun)
        var run = m.run
        run.floor = floor
        run.stats.floorsCleared = floor - 1
        run.hero.combatSlots = DiceLoadout(database: db, balance: balance).combatSlots(onFloor: floor)
        run.hero.gold = gold
        XCTAssertEqual(violations(run), [])
        return run
    }

    /// `run` in phase `event` with `event` pending on the tile of its pool (node `options`).
    func inEvent(_ event: ContentID, _ base: RunState) throws -> RunState {
        let spec = try XCTUnwrap(EventRules.contentSpec(event, in: db))
        var run = base
        let index = try XCTUnwrap(run.board.tiles.firstIndex(of: PendingEvent.tile(of: spec.pool)))
        run.board.position = index
        run.phase = .event
        run.pendingEvent = PendingEvent(event: event, tile: index, pool: spec.pool, node: .options)
        run.setEventCycle(spec.pool, EventCycleState(used: [event], last: event))
        XCTAssertEqual(violations(run), [], "\(event)")
        return run
    }

    /// De Ketenvloek A taken through the RunManager on the run's floor.
    func takeTheCurse(_ run: RunState) throws -> RunState {
        var m = try runManager(try inEvent(EventRules.chainCurse, run))
        _ = try m.apply(.resolveEvent(.option(0)))
        XCTAssertEqual(m.run.phase, .awaitingRoll)
        return m.run
    }

    /// Rolls and passes de Poort through the RunManager, landing on de Poort (index 0); returns the run and the events.
    /// The last floor's Poort raises no floor (since step 5.9 it leads to the boss fight, `toTheBoss`): nil.
    func crossThePoort(_ run: RunState) throws -> (RunState, [RunEvent])? {
        guard run.floor < balance.structure.floorsPerStage else { return nil }
        var crossing = try atThePoort(run)
        guard crossing.legalActions() == [.confirmMovement] else { return nil }
        let events = try crossing.apply(.confirmMovement)
        XCTAssertEqual(crossing.run.floor, run.floor + 1)
        return (crossing.run, events)
    }

    /// The previewed move that lands exactly on de Poort.
    func atThePoort(_ run: RunState) throws -> RunManager {
        var m = try runManager(run)
        _ = try m.apply(.rollMovement)
        var r = m.run
        r.board.position = balance.structure.boardSize - r.pendingMove!.roll.movementTotal
        return try runManager(r)
    }

    /// Step 5.9 (F5-07): the last floor's Poort through the RunManager; returns the run in the boss fight and the events.
    func toTheBoss(_ run: RunState) throws -> (RunState, [RunEvent]) {
        XCTAssertEqual(run.floor, balance.structure.floorsPerStage)
        var crossing = try atThePoort(run)
        XCTAssertEqual(crossing.legalActions(), [.confirmMovement])
        let events = try crossing.apply(.confirmMovement)
        XCTAssertEqual(crossing.run.floor, run.floor, "the last Poort raises no floor")
        XCTAssertEqual(crossing.run.combat?.encounter, .boss)
        return (crossing.run, events)
    }

    /// Rolls and lands on a Bloedpad through the RunManager (without passing de Poort): the fight that starts.
    func bloodPathFight(_ run: RunState) throws -> RunState {
        var m = try runManager(run)
        _ = try m.apply(.rollMovement)
        var r = m.run
        let total = r.pendingMove!.roll.movementTotal
        let generator = try BoardGenerator(database: db, balance: balance, ruleset: r.ruleset)
        let target = try XCTUnwrap(generator.sideIndices.first { $0 >= total && $0 != r.board.shopIndex })
        r.board.position = target - total
        r.board.tiles[target] = TileRules.bloodPath
        r.board.shadows.removeAll { $0 == target }   // step 5.8: a shadow on the target would start the shadow fight
        var landing = try runManager(r)
        _ = try landing.apply(.confirmMovement)
        XCTAssertEqual(landing.run.phase, .combat)
        XCTAssertEqual(landing.run.combat?.encounter, .normal)
        return landing.run
    }

    /// The Thief fight after Diefstal B, through the RunManager.
    func thiefFight(gold: Int, floor: Int = 1, curses: [RunCurse]? = nil, seed: UInt64 = 0x56_0301) throws -> RunManager {
        var run = try boardRun(floor: floor, gold: gold, seed: seed)
        run.curses = curses
        var m = try runManager(try inEvent("event.thief", run))
        _ = try m.apply(.resolveEvent(.option(1)))
        return m
    }

    /// The hero's curse modifiers of the fight in `run`.
    func curseModifiers(_ run: RunState) -> [TimedModifier] {
        (run.combat?.hero.modifiers ?? []).filter { $0.source.id == "modifier.curse_slow" }
    }

    /// The modifier the Ketenvloek gives (F5-81, D-4): Speed −0.2 for the whole fight.
    var expectedCurseModifier: TimedModifier {
        TimedModifier(source: EffectSource("modifier.curse_slow"), stat: "speed", mode: .flat,
                      amountMilli: Milli.from(balance.statuses.curseSlow.speed), roundsLeft: nil)
    }

    // MARK: UT-EVT-25 The Thief (D-1)

    /// The Thief is built from `scaling.thief` in every profile and on every floor: the stub `enemy.thief` with
    /// `trait.flee` and two d6; HP and ATK are the Stage pool average × 0.8 with the floor and Stage factors; Def is always
    /// 0 (no floor or Stage step, unlike the Schaduwwacht); evasion 0.15, speed 1.3. The build draws nothing.
    func test_UT_EVT_25_theThiefIsBuiltFromScalingThief() throws {
        for profile in [RulesetProfile.core, .expanded, .lab] {
            let database = try PackLoader.load(profile: profile).database
            let balance = try BalanceConfig.load(profile: profile)
            let ruleset: Ruleset = profile == .core ? .core : .expanded
            let factory = EnemyFactory(database: database, balance: balance)
            let table = ScalingTable(balance)
            let pool = database.enemyPool(of: "stage.gravefields").filter { $0.isReady && $0.requires.isSubset(of: ruleset.flags) }
                .compactMap(\.enemyData)
            XCTAssertFalse(pool.isEmpty)
            let hp = Double(pool.map(\.stats.hp).reduce(0, +)) / Double(pool.count)
            let atk = Double(pool.map(\.stats.atk).reduce(0, +)) / Double(pool.count)
            var lastHP = 0
            for floor in [1, 4, 7, 10] {
                let label = "\(profile) floor \(floor)"
                let thief = try factory.make(nil, encounter: .thief, floor: floor, stage: "stage.gravefields", ruleset: ruleset)
                XCTAssertEqual(thief.id, "enemy.thief", label)
                XCTAssertEqual(thief.encounter, .thief, label)
                XCTAssertEqual(thief.traits, ["trait.flee"], label)
                XCTAssertEqual(thief.dice, ["die.enemy.d6", "die.enemy.d6"], label)
                let expectedHP = Int((hp * 0.8 * (try table.hpFactor(floor: floor, stage: 1))).rounded(.toNearestOrAwayFromZero))
                XCTAssertEqual(thief.scaled.hp, expectedHP, label)
                XCTAssertEqual(thief.scaled.atk, atk * 0.8 * (try table.atkFactor(floor: floor, stage: 1)), accuracy: 1e-9, label)
                XCTAssertEqual(thief.scaled.def, 0, label)
                XCTAssertEqual(thief.stats.defMilli, 0, "\(label): Def stays 0 on every floor")
                XCTAssertEqual(thief.scaled.evasion, 0.15, label)
                XCTAssertEqual(thief.scaled.speed, 1.3, label)
                XCTAssertEqual(thief.stats.maxHP, expectedHP, label)
                XCTAssertGreaterThan(expectedHP, lastHP, "\(label): HP grows with the floor")
                lastHP = expectedHP
                if floor == 10 {
                    let shadow = try factory.make(nil, encounter: .shadow, floor: floor, stage: "stage.gravefields", ruleset: ruleset)
                    XCTAssertGreaterThan(shadow.stats.defMilli, 0, "\(label): the Schaduwwacht's Def does scale")
                }
            }
        }
        // `enemy.thief` stays a stub; the other encounters do not accept it.
        XCTAssertEqual(db["enemy.thief"]?.status, .stub)
        XCTAssertThrowsError(try EnemyFactory(database: db, balance: balance).make("enemy.thief", encounter: .normal, floor: 1,
                                                                                 stage: "stage.gravefields", ruleset: .expanded))
    }

    // MARK: UT-EVT-26 The curse at combat start (D-4, F5-86 c)

    /// With an active Ketenvloek every fight starts with one modifier from `modifier.curse_slow`, Speed −0.2 for the whole
    /// fight (also the Thief fight and a boss fight on floor 10); the frozen stats and every stream stay as without the
    /// curse, the effective speed is 0.2 lower. Without a curse there is no modifier. A fight that is already on keeps
    /// its stats: removing or adding the curse in the run does not change it, also not after saving and resuming.
    func test_UT_EVT_26_theChainCurseGivesEveryFightSpeedMinus0_2() throws {
        let factory = EnemyFactory(database: db, balance: balance)
        let stack = StatModifierStack(database: db, balance: balance)
        let plain = try boardRun()
        var cursed = plain
        cursed.curses = [Self.curse]
        for (label, encounter, enemy, floor) in [("normal", CombatState.Encounter.normal, ContentID?("enemy.ash_wraith"), 1),
                                                 ("champion", .champion, "enemy.ash_wraith", 4), ("thief", .thief, nil, 6),
                                                 ("boss", .boss, "boss.pale_toll", 10)] {
            var a = plain, b = cursed
            a.floor = floor; b.floor = floor
            try factory.start(&a, enemy: enemy, encounter: encounter)
            try factory.start(&b, enemy: enemy, encounter: encounter)
            XCTAssertEqual(curseModifiers(a), [], label)
            XCTAssertEqual(a.combat?.hero.modifiers, [], label)
            XCTAssertEqual(b.combat?.hero.modifiers, [expectedCurseModifier], label)
            XCTAssertEqual(b.combat?.hero.stats, a.combat?.hero.stats, "\(label): the frozen stats are unchanged")
            XCTAssertEqual(b.combat?.enemySide, a.combat?.enemySide, label)
            XCTAssertEqual(b.rng, a.rng, "\(label): the curse draws nothing")
            let frozen = try XCTUnwrap(b.combat?.hero.stats)
            XCTAssertEqual(stack.effective(frozen, modifiers: b.combat!.hero.modifiers).speedMilli, frozen.speedMilli - 200, label)
        }
        // Through the RunManager: a Bloedpad fight with and without the curse.
        XCTAssertEqual(curseModifiers(try bloodPathFight(plain)), [])
        let fight = try bloodPathFight(cursed)
        XCTAssertEqual(curseModifiers(fight), [expectedCurseModifier])
        // F5-86 c: the fight keeps its stats when the run's curse changes, and after saving and resuming.
        var m = try runManager(fight)
        for _ in 0..<3 where m.legalActions() == [.combatStep] { _ = try m.apply(.combatStep) }
        var gone = m.run
        gone.curses = nil
        XCTAssertEqual(curseModifiers(gone), [expectedCurseModifier])
        let saves = manager("running")
        var goneManager = try runManager(gone)
        try goneManager.persist(to: saves)
        let (resumed, _) = try XCTUnwrap(try RunManager.resume(from: saves, database: db, balance: balance))
        XCTAssertEqual(curseModifiers(resumed.run), [expectedCurseModifier], "a running fight keeps the curse")
        var added = try bloodPathFight(plain)
        added.curses = [Self.curse]
        XCTAssertEqual(curseModifiers(try runManager(added).run), [], "a running fight does not get the curse later")
    }

    // MARK: UT-EVT-27 No stacking with the Chill status (D-4)

    /// The Chill status (`curse_slow`, from `trait.chill`) adds its Speed modifier only when the event's curse is not on
    /// the side: together the Speed loss stays 0.2. Without the event's curse the status works as before.
    func test_UT_EVT_27_theCurseDoesNotStackWithTheChillStatus() throws {
        let factory = EnemyFactory(database: db, balance: balance)
        let stack = StatModifierStack(database: db, balance: balance)
        let statuses = StatusSystem(balance: balance)
        var plain = try boardRun()
        try factory.start(&plain, enemy: "enemy.ash_wraith", encounter: .normal)
        var cursed = try boardRun()
        cursed.curses = [Self.curse]
        try factory.start(&cursed, enemy: "enemy.ash_wraith", encounter: .normal)
        for (label, base, statusMods) in [("chill only", plain, 1), ("curse and chill", cursed, 0)] {
            var run = base
            run.combat!.hero.statuses = [StatusInstance(status: "curse_slow", stacks: 1, roundsLeft: 2)]
            XCTAssertEqual(violations(run), [], label)
            let fromStatus = statuses.modifiers(of: .hero, run)
            XCTAssertEqual(fromStatus.count, statusMods, label)
            let frozen = run.combat!.hero.stats
            let total = stack.effective(frozen, modifiers: run.combat!.hero.modifiers + fromStatus)
            XCTAssertEqual(total.speedMilli, frozen.speedMilli - 200, "\(label): at most −0.2")
        }
        // The curse alone and the status gone: still −0.2; neither: no change.
        XCTAssertEqual(statuses.modifiers(of: .hero, cursed), [])
        XCTAssertEqual(stack.effective(cursed.combat!.hero.stats, modifiers: cursed.combat!.hero.modifiers).speedMilli,
                       cursed.combat!.hero.stats.speedMilli - 200)
        XCTAssertEqual(stack.effective(plain.combat!.hero.stats, modifiers: plain.combat!.hero.modifiers), plain.combat!.hero.stats)
        // The enemy's status is unaffected by the hero's curse.
        var enemyChilled = cursed
        enemyChilled.combat!.enemySide.statuses = [StatusInstance(status: "curse_slow", stacks: 1, roundsLeft: 2)]
        XCTAssertEqual(statuses.modifiers(of: .enemy, enemyChilled).count, 1)
    }

    // MARK: UT-EVT-28 The curse's lifetime (F5-86, D-5)

    /// Through the RunManager: a curse taken on floor f is on in the fights of f and f+1 and gone on f+2; a second
    /// Ketenvloek refreshes it to 2; taken on floor 9 or 10 it is on in the boss fight (D-5; since step 5.9 the real
    /// boss fight after the last Poort), because the last Poort does not raise the floor and counts nothing down.
    /// `floorsLeft` 0 is never in a save.
    func test_UT_EVT_28_theCurseLastsTheFloorItWasTakenOnAndTheNext() throws {
        func checkSave(_ run: RunState, _ label: String) throws {
            let curses = try JSONValue.encode(run)["curses"]
            if case .array(let items)? = curses {
                XCTAssertFalse(items.isEmpty, label)
                for item in items { XCTAssertTrue((1...2).contains(item["floorsLeft"]?.intValue ?? 0), label) }
            } else {
                XCTAssertNil(curses, label)
            }
            let saves = manager("life-\(label.replacingOccurrences(of: " ", with: "-"))")
            try saves.save(run, as: saveName)
            let loaded = try XCTUnwrap(try saves.load(RunState.self, from: saveName, database: db, balance: balance))
            XCTAssertEqual(loaded.document, run, label)
        }
        func cursedFight(_ run: RunState) throws -> Bool { !curseModifiers(try bloodPathFight(run)).isEmpty }

        for f in [1, 4, 8] {
            let taken = try takeTheCurse(try boardRun(floor: f))
            XCTAssertEqual(taken.curses, [Self.curse], "floor \(f)")
            XCTAssertTrue(try cursedFight(taken), "taken on \(f): on in floor \(f)")
            try checkSave(taken, "f\(f)")
            let (next, events1) = try XCTUnwrap(try crossThePoort(taken))
            XCTAssertEqual(next.curses, [left(1)], "floor \(f + 1)")
            XCTAssertTrue(events1.contains(.cursesCountedDown(remaining: [left(1)])))
            XCTAssertTrue(try cursedFight(next), "taken on \(f): on in floor \(f + 1)")
            try checkSave(next, "f\(f)+1")
            let (after, events2) = try XCTUnwrap(try crossThePoort(next))
            XCTAssertNil(after.curses, "floor \(f + 2)")
            XCTAssertTrue(events2.contains(.cursesCountedDown(remaining: [])))
            XCTAssertFalse(try cursedFight(after), "taken on \(f): gone in floor \(f + 2)")
            try checkSave(after, "f\(f)+2")
        }
        // F5-86 b: a second Ketenvloek on f+1 refreshes to 2; it lasts f+1 and f+2.
        let first = try takeTheCurse(try boardRun(floor: 2))
        let (second, _) = try XCTUnwrap(try crossThePoort(first))
        let refreshed = try takeTheCurse(second)
        XCTAssertEqual(refreshed.curses, [Self.curse])
        let (three, _) = try XCTUnwrap(try crossThePoort(refreshed))
        XCTAssertEqual(three.curses, [left(1)])
        XCTAssertTrue(try cursedFight(three))
        let (four, _) = try XCTUnwrap(try crossThePoort(three))
        XCTAssertNil(four.curses)
        XCTAssertFalse(try cursedFight(four))

        // F5-86 a: taken on 9, counted down once on the way to 10, on in the boss fight; taken on 10, on as well. The
        // last Poort raises no floor (step 5.9, F5-07), so nothing counts down on floor 10.
        let nine = try takeTheCurse(try boardRun(floor: 9))
        let (ten, _) = try XCTUnwrap(try crossThePoort(nine))
        XCTAssertEqual(ten.floor, 10)
        XCTAssertEqual(ten.curses, [left(1)])
        XCTAssertNil(try crossThePoort(ten), "the last Poort raises no floor")
        let takenOnTen = try takeTheCurse(try boardRun(floor: 10))
        XCTAssertNil(try crossThePoort(takenOnTen))
        for (label, run) in [("taken on 9", ten), ("taken on 10", takenOnTen)] {
            XCTAssertTrue(try cursedFight(run), "\(label): on in the fights of floor 10")
            let (boss, events) = try toTheBoss(run)
            XCTAssertEqual(boss.curses, run.curses, "\(label): the last Poort counts nothing down")
            XCTAssertFalse(events.contains { if case .cursesCountedDown = $0 { return true }; return false }, label)
            XCTAssertEqual(curseModifiers(boss), [expectedCurseModifier], "\(label): on in the boss fight")
            try checkSave(boss, label)
        }
    }

    func left(_ floorsLeft: Int) -> RunCurse { RunCurse(modifier: "modifier.curse_slow", floorsLeft: floorsLeft) }

    // MARK: UT-EVT-29 Diefstal B starts the Thief fight (F5-85)

    /// Diefstal B takes 25 % of the gold (half away from zero; 0 without gold) and starts, in the same step, the Thief
    /// fight with that gold as `stolenGold`; the step draws nothing, so the fight's first roll is that of a Thief fight
    /// started directly. With a curse the Thief fight starts cursed.
    func test_UT_EVT_29_diefstalBStartsTheThiefFight() throws {
        for gold in [0, 1, 2, 7, 100, 201] {
            let label = "gold \(gold)"
            let run = try inEvent("event.thief", try boardRun(gold: gold))
            var m = try runManager(run)
            XCTAssertTrue(m.legalActions().contains(.resolveEvent(.option(1))), "\(label): Diefstal B is offered")
            let expected = EventGold(.resolveEvent(.option(1)), before: run, database: db)
            XCTAssertEqual(expected.stolen, Int((Double(gold) * 0.25).rounded(.toNearestOrAwayFromZero)), label)
            let events = try m.apply(.resolveEvent(.option(1)))
            XCTAssertEqual(events, [.eventChosen(event: "event.thief", choice: .option(1)), .combatStarted(enemy: "enemy.thief")], label)
            XCTAssertEqual(m.run.hero.gold, gold - expected.stolen, label)
            XCTAssertEqual(m.run.stats.goldEarned, run.stats.goldEarned, label)
            XCTAssertEqual(m.run.phase, .combat, label)
            XCTAssertNil(m.run.pendingEvent, label)
            XCTAssertEqual(m.run.combat?.encounter, .thief, label)
            XCTAssertEqual(m.run.combat?.enemy.id, "enemy.thief", label)
            XCTAssertEqual(m.run.combat?.stolenGold, expected.stolen, label)
            XCTAssertEqual(m.run.rng, run.rng, "\(label): Diefstal B draws nothing")
            XCTAssertEqual(curseModifiers(m.run), [], label)
            XCTAssertEqual(m.legalActions(), [.combatStep], label)
            XCTAssertEqual(violations(m.run), [], label)
            // The same fight as one started directly: the event choice changes no roll of the fight.
            var direct = run
            direct.pendingEvent = nil
            direct.phase = .awaitingRoll
            direct.hero.gold = m.run.hero.gold
            try EnemyFactory(database: db, balance: balance).start(&direct, enemy: nil, encounter: .thief)
            direct.combat!.stolenGold = expected.stolen
            var a = m, b = try runManager(direct)
            XCTAssertEqual(try a.apply(.combatStep), try b.apply(.combatStep), label)
            XCTAssertEqual(a.run.combat, b.run.combat, label)
        }
        let cursed = try thiefFight(gold: 40, curses: [Self.curse])
        XCTAssertEqual(curseModifiers(cursed.run), [expectedCurseModifier], "the curse holds in the Thief fight too")
    }

    // MARK: UT-EVT-30 The end of the Thief fight (F5-85)

    /// Thief fights played to the end draw only from `combat`; a victory counts in `combatsWon`. `finishCombat`: a victory
    /// pays back `stolenGold` + `winBonus` (20, from the record) and counts only the 20 as earned; fleeing pays nothing back;
    /// a defeat ends the run; never a reward, never a draw.
    func test_UT_EVT_30_theThiefFightEndsWithPaybackFleeOrDefeat() throws {
        var outcomes: [CombatOutcome: Int] = [:]
        for seed in UInt64(0x56_6301)...UInt64(0x56_6308) {
            for gold in [0, 80] {
                var m = try thiefFight(gold: gold, seed: seed)
                let start = m.run
                while m.run.phase == .combat, let action = m.legalActions().first, action != .finishCombat {
                    let before = m.run
                    _ = try m.apply(action)
                    for stream in RNGStream.allCases where stream != .combat {
                        XCTAssertEqual(m.run.rng.state(of: stream), before.rng.state(of: stream), "a Thief fight draws no \(stream)")
                    }
                }
                guard case .ended(let outcome) = m.run.combat?.cursor else { return XCTFail("seed \(seed): the fight ends") }
                outcomes[outcome, default: 0] += 1
                XCTAssertEqual(m.run.stats.combatsWon, start.stats.combatsWon + (outcome == .victory ? 1 : 0))
                try checkFinish(m, "seed \(seed) gold \(gold) \(outcome)")
            }
        }
        print("UT-EVT-30: played Thief fights \(outcomes.sorted { $0.key.rawValue < $1.key.rawValue })")
        XCTAssertGreaterThan(outcomes[.victory] ?? 0, 0, "a Thief fight was won")
        // Every outcome, set at the end of the same fight.
        for outcome in CombatOutcome.allCases {
            let m = try thiefFight(gold: 60)
            var r = m.run
            r.combat!.cursor = .ended(outcome)
            try checkFinish(try runManager(r), "forced \(outcome)")
        }
    }

    /// `finishCombat` of an ended Thief fight, checked against the fight's own `stolenGold` and the record's bonus.
    func checkFinish(_ m: RunManager, _ label: String) throws {
        guard case .ended(let outcome) = m.run.combat?.cursor, let stolen = m.run.combat?.stolenGold else { return XCTFail(label) }
        XCTAssertEqual(m.legalActions(), [.finishCombat], label)
        let before = m.run
        var f = m
        let events = try f.apply(.finishCombat)
        XCTAssertNil(f.run.combat, label)
        XCTAssertNil(f.run.pendingReward, "\(label): never a reward")
        XCTAssertEqual(f.run.rng, before.rng, "\(label): finishing draws nothing")
        XCTAssertEqual(f.run.stats.combatsWon, before.stats.combatsWon, label)
        switch outcome {
        case .victory:
            XCTAssertEqual(events, [.combatFinished(.victory), .thiefRepaid(stolenGold: stolen, winBonus: 20)], label)
            XCTAssertEqual(f.run.hero.gold, before.hero.gold + stolen + 20, label)
            XCTAssertEqual(f.run.stats.goldEarned, before.stats.goldEarned + 20, "\(label): only the bonus is earned")
            XCTAssertEqual(f.run.phase, .awaitingRoll, label)
        case .fled:
            XCTAssertEqual(events, [.combatFinished(.fled)], label)
            XCTAssertEqual(f.run.hero.gold, before.hero.gold, "\(label): the stolen gold stays away")
            XCTAssertEqual(f.run.stats.goldEarned, before.stats.goldEarned, label)
            XCTAssertEqual(f.run.phase, .awaitingRoll, label)
        case .defeat:
            // Step 5.9 (F5-124): a lost Thief fight ends the run; its settlement follows in the same step.
            XCTAssertEqual(events.first, .combatFinished(.defeat), label)
            XCTAssertEqual(events.count, 2, label)
            if case .runEnded(let ending)? = events.last { XCTAssertEqual(ending.outcome, .defeat, label) } else { XCTFail("\(label): \(events)") }
            XCTAssertEqual(f.run.hero.gold, before.hero.gold, label)
            XCTAssertEqual(f.run.phase, .defeat, label)
        }
        XCTAssertFalse(f.legalActions().contains(.finishCombat), label)
    }

    // MARK: UT-EVT-31 Never paid twice (F5-85)

    /// Saved and resumed after every step of the Thief fight (from the event to after `finishCombat`) gives the run
    /// played straight through, with one payback; a finished fight cannot be finished again, also not after loading;
    /// a crash at every write step of `finishCombat` leaves the ended fight or the paid run on disk, and resuming pays
    /// exactly once.
    func test_UT_EVT_31_theThiefIsNeverPaidTwice() throws {
        // Straight and saved after every step, with a resume from disk after every step.
        let event = try inEvent("event.thief", try boardRun(gold: 120))
        var straight = try runManager(event)
        var straightEvents: [RunEvent] = []
        while let action = straight.legalActions().first, straight.run.phase == .event || straight.run.phase == .combat {
            straightEvents += try straight.apply(action == .resolveEvent(.option(0)) ? .resolveEvent(.option(1)) : action)
        }
        let saves = manager("resume")
        var m = try runManager(event)
        try m.persist(to: saves)
        var resumedEvents: [RunEvent] = []
        while let action = m.legalActions().first, m.run.phase == .event || m.run.phase == .combat {
            resumedEvents += try m.apply(action == .resolveEvent(.option(0)) ? .resolveEvent(.option(1)) : action, savingTo: saves)
            m = try XCTUnwrap(try RunManager.resume(from: saves, database: db, balance: balance)).0
        }
        XCTAssertEqual(resumedEvents, straightEvents)
        XCTAssertEqual(try json(m.run), try json(straight.run))
        let paid = straightEvents.filter { if case .thiefRepaid = $0 { return true }; return false }
        XCTAssertLessThanOrEqual(paid.count, 1)
        XCTAssertNil(m.run.combat)
        XCTAssertThrowsError(try m.apply(.finishCombat)) {
            XCTAssertEqual($0 as? RunManager.Error, .illegalAction(.finishCombat, phase: m.run.phase))
        }

        // A crash at every write step of the payback.
        let fight = try thiefFight(gold: 90)
        var won = fight.run
        won.combat!.cursor = .ended(.victory)
        let stolen = try XCTUnwrap(won.combat?.stolenGold)
        XCTAssertGreaterThan(stolen, 0)
        for step in SaveManager.WriteStep.allCases {
            let sub = "crash-\(step)"
            var ended = try runManager(won)
            try ended.persist(to: manager(sub))
            var failing = manager(sub)
            failing.faultInjection = { if $0 == step { throw CocoaError(.fileWriteUnknown) } }
            var lost = ended
            XCTAssertThrowsError(try lost.apply(.finishCombat, savingTo: failing), "\(step)") { XCTAssertNotNil($0 as? RunManager.SaveFailed) }
            var (resumed, _) = try XCTUnwrap(try RunManager.resume(from: manager(sub), database: db, balance: balance))
            if resumed.run == ended.run {
                XCTAssertEqual(resumed.legalActions(), [.finishCombat], "\(step)")
                _ = try resumed.apply(.finishCombat, savingTo: manager(sub))
            } else {
                XCTAssertNil(resumed.run.combat, "\(step)")
            }
            XCTAssertEqual(resumed.run, lost.run, "\(step)")
            XCTAssertEqual(resumed.run.hero.gold, won.hero.gold + stolen + 20, "\(step): paid exactly once")
            XCTAssertEqual(resumed.run.stats.goldEarned, won.stats.goldEarned + 20, "\(step)")
            XCTAssertFalse(resumed.legalActions().contains(.finishCombat), "\(step)")
            let again = try XCTUnwrap(try RunManager.resume(from: manager(sub), database: db, balance: balance)).0
            XCTAssertEqual(again.run, resumed.run, "\(step): loading again pays nothing")
        }
    }
}
