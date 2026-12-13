import Foundation
import XCTest
@testable import CinderCore

/// Issue #54 (F5-136): the run and board triggers outside a fight (RunTriggers) and the seven records they made ready:
/// Poortzegen, Pelgrim, Raaf, Zeven, Tweelingen, Tweelingmunt and Zevenster. UT-RUN-10..18, EX-03, EX-04 (complete) and
/// SIM-RUN-06. The talismans come from the profile (`metaSnapshot`, Fase 7): the tests put them in the snapshot.
final class RunTriggerTests: XCTestCase {
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .core).database,
                                                                        try! BalanceConfig.load(profile: .core))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }

    static let goldBlessings: [ContentID] = ["bless.gate", "bless.pilgrim", "bless.raven", "bless.seven", "bless.twins"]

    func relic(_ id: ContentID, stars: Int = 1) -> RelicLoadoutEntry { RelicLoadoutEntry(defID: id, stars: stars) }

    func newRun(seed: UInt64, blessings: [ContentID] = [], relics: [RelicLoadoutEntry] = []) throws -> RunState {
        var meta = MetaLoadout.empty
        meta.relics = relics
        var run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .core,
                                        stage: "stage.gravefields", meta: meta, database: db, balance: balance)
        run.hero.blessings = blessings
        return run
    }

    func runManager(_ run: RunState) throws -> RunManager { try RunManager(run: run, database: db, balance: balance) }

    var triggers: RunTriggers { RunTriggers(database: db, balance: balance) }

    func maxHP(_ run: RunState) -> Int { StatModifierStack(database: db, balance: balance).hero(run).combatStats.maxHP }

    /// The moving values of the roll a run would make now (on a copy).
    func nextRoll(_ m: RunManager) throws -> [Int] {
        var copy = m
        _ = try copy.apply(.rollMovement)
        return copy.run.pendingMove!.roll.dice.filter(\.countsForMovement).map(\.final)
    }

    /// A run on the board (before its first roll) whose first movement roll matches `wanted`.
    func beforeRoll(blessings: [ContentID] = [], relics: [RelicLoadoutEntry] = [], from start: UInt64 = 0x54_0001,
                    prepare: (inout RunState) -> Void = { _ in }, where wanted: ([Int]) -> Bool) throws -> RunManager {
        for seed in start..<(start + 400) {
            var run = try newRun(seed: seed, blessings: blessings, relics: relics)
            prepare(&run)
            var m = try runManager(run)
            _ = try m.apply(.beginRun)
            if wanted(try nextRoll(m)) { return m }
        }
        throw XCTSkip("no seed with the wanted roll")
    }

    static func isDouble(_ v: [Int]) -> Bool { Set(v).count < v.count }
    static func sum(_ v: [Int]) -> Int { v.reduce(0, +) }

    static func effects(_ events: [RunEvent]) -> [EffectLog] {
        events.compactMap { if case .runEffect(let log) = $0 { return log }; return nil }
    }

    /// The streams that differ between two runs.
    static func moved(_ a: RunState, _ b: RunState) -> Set<RNGStream> {
        Set(RNGStream.allCases.filter { a.rng.state(of: $0) != b.rng.state(of: $0) })
    }

    /// A run in movement preview on `floor` whose roll passes de Poort and lands one tile after it (a Stille Weg).
    func crossingThePoort(floor: Int, blessings: [ContentID], prepare: (inout RunState) -> Void = { _ in }) throws -> RunManager {
        var m = try runManager(try newRun(seed: 0x54_0101, blessings: blessings))
        _ = try m.apply(.beginRun)
        _ = try m.apply(.rollMovement)
        var r = m.run
        r.floor = floor
        r.stats.floorsCleared = floor - 1
        r.hero.combatSlots = DiceLoadout(database: db, balance: balance).combatSlots(onFloor: floor)
        prepare(&r)
        let total = r.pendingMove!.roll.movementTotal
        r.board.position = balance.structure.boardSize - total + 1
        r.board.tiles[1] = TileRules.quietRoad
        return try runManager(r)
    }

    /// A fight on a Bloedpad played with the first legal action until it ended (not finished yet).
    func endedFight(seed: UInt64, blessings: [ContentID], prepare: (inout RunState) -> Void = { _ in }) throws -> RunManager {
        var m = try runManager(try newRun(seed: seed, blessings: blessings))
        _ = try m.apply(.beginRun)
        _ = try m.apply(.rollMovement)
        var r = m.run
        prepare(&r)
        let total = r.pendingMove!.roll.movementTotal
        let generator = try BoardGenerator(database: db, balance: balance, ruleset: r.ruleset)
        let target = try XCTUnwrap(generator.sideIndices.first { $0 >= total && $0 != r.board.shopIndex })
        r.board.position = target - total
        r.board.tiles[target] = TileRules.bloodPath
        m = try runManager(r)
        _ = try m.apply(.confirmMovement)
        while m.legalActions() != [.finishCombat], let a = m.legalActions().first { _ = try m.apply(a) }
        return m
    }

    // MARK: UT-RUN-10 — Zegen van Zeven (movement sum 7)

    func test_UT_RUN_10_aMovementSumOfSevenGivesOnePotionChargePerFloor() throws {
        var m = try beforeRoll(blessings: ["bless.seven"], prepare: { $0.hero.potionCharges = 0 }) { Self.sum($0) == 7 }
        let before = m.run
        let events = try m.apply(.rollMovement)
        let logs = Self.effects(events)
        XCTAssertEqual(logs.map(\.source), ["bless.seven"])
        XCTAssertEqual(logs.first?.trigger, "onMovementRoll")
        XCTAssertEqual(m.run.hero.potionCharges, 1)
        XCTAssertEqual(Self.moved(before, m.run), [.movement], "a potion charge draws nothing")
        if case .movementRolled = events.first {} else { XCTFail("the roll comes first: \(events)") }

        // The same floor again: the budget (1 per floor) is used up; a new floor allows it again.
        var run = m.run
        let roll = run.pendingMove!.roll
        let again = try triggers.movementRolled(roll, &run)
        XCTAssertEqual(Self.effects(again).map(\.detail), ["budget used up"])
        XCTAssertEqual(run.hero.potionCharges, 1)
        run.budget.end(.perFloor)
        _ = try triggers.movementRolled(roll, &run)
        XCTAssertEqual(run.hero.potionCharges, 2)

        // Any other sum gives nothing.
        var other = try beforeRoll(blessings: ["bless.seven"], prepare: { $0.hero.potionCharges = 0 }) { Self.sum($0) != 7 }
        XCTAssertEqual(Self.effects(try other.apply(.rollMovement)), [])
        XCTAssertEqual(other.run.hero.potionCharges, 0)
    }

    // MARK: UT-RUN-11 — Zegen der Tweelingen (movement double)

    func test_UT_RUN_11_aMovementDoubleHealsTenPercentThreeTimesPerFloor() throws {
        var m = try beforeRoll(blessings: ["bless.twins"], prepare: { $0.hero.hp = 10 }) { Self.isDouble($0) }
        let top = maxHP(m.run)
        let heal = Int((Double(top) * 0.1).rounded(.toNearestOrAwayFromZero))
        let before = m.run
        let events = try m.apply(.rollMovement)
        XCTAssertEqual(Self.effects(events).map(\.trigger), ["onDouble"])
        XCTAssertEqual(m.run.hero.hp, 10 + heal)
        XCTAssertEqual(Self.moved(before, m.run), [.movement])

        var run = m.run
        let roll = run.pendingMove!.roll
        for _ in 0..<2 { _ = try triggers.movementRolled(roll, &run) }
        XCTAssertEqual(run.hero.hp, 10 + 3 * heal, "three times per floor")
        XCTAssertEqual(Self.effects(try triggers.movementRolled(roll, &run)).map(\.detail), ["budget used up"])
        XCTAssertEqual(run.hero.hp, 10 + 3 * heal)

        // Never above max HP; no double, no heal.
        run.budget.end(.perFloor)
        run.hero.hp = top - 1
        _ = try triggers.movementRolled(roll, &run)
        XCTAssertEqual(run.hero.hp, top)
        var plain = try beforeRoll(blessings: ["bless.twins"], prepare: { $0.hero.hp = 10 }) { !Self.isDouble($0) }
        XCTAssertEqual(Self.effects(try plain.apply(.rollMovement)), [])
        XCTAssertEqual(plain.run.hero.hp, 10)
    }

    // MARK: UT-RUN-12 and EX-03 — Tweelingmunt

    func test_UT_RUN_12_theTwinCoinTakesAStatStepFromStreamBoard() throws {
        var m = try beforeRoll(relics: [relic("relic.twin_coin")]) { Self.isDouble($0) }
        let before = m.run
        let events = try m.apply(.rollMovement)
        XCTAssertEqual(Self.effects(events).map(\.source), ["relic.twin_coin"])
        XCTAssertEqual(Self.moved(before, m.run), [.movement, .board], "statUp draws from `board` only (F5-136)")
        let gains = m.run.hero.statGainsMilli.filter { $0.value != 0 }
        XCTAssertEqual(gains.count, 1)
        let (stat, milli) = try XCTUnwrap(gains.first)
        XCTAssertEqual(milli, Milli.from(try XCTUnwrap(balance.statStep.amounts[stat])), "one stat step of BALANCING §4.4")
        XCTAssertEqual(m.run.counters.resources.statStepsThisFloor["relic.twin_coin"], 1)

        // The same roll without the talisman: only `movement` moves.
        var bare = before
        bare.metaSnapshot.relics = []
        var plain = try runManager(bare)
        _ = try plain.apply(.rollMovement)
        XCTAssertEqual(Self.moved(bare, plain.run), [.movement])
        XCTAssertEqual(plain.run.pendingMove, m.run.pendingMove, "the talisman never changes the roll")
    }

    func test_EX_03_twinCoinAndDoublesGiveAtMostThreeStatStepsPerFloor() throws {
        var m = try beforeRoll(relics: [relic("relic.twin_coin")]) { Self.isDouble($0) }
        _ = try m.apply(.rollMovement)
        var run = m.run
        let roll = run.pendingMove!.roll
        for _ in 0..<9 { _ = try triggers.movementRolled(roll, &run) }
        func steps(_ r: RunState) -> Int {
            r.hero.statGainsMilli.reduce(0) { total, entry in
                let amount = Milli.from(balance.statStep.amounts[entry.key] ?? 0)
                return total + (amount == 0 ? 0 : entry.value / amount)
            }
        }
        XCTAssertEqual(steps(run), 3, "ten doubles on one floor: three stat steps")
        XCTAssertEqual(run.counters.resources.statStepsThisFloor["relic.twin_coin"], 3)

        // The next floor (de Poort ends the budget and the resource counter) allows three more.
        run.budget.end(.perFloor)
        ResourceBudget(balance).endFloor(&run)
        for _ in 0..<9 { _ = try triggers.movementRolled(roll, &run) }
        XCTAssertEqual(steps(run), 6)

        // The resource cap holds on its own too (two coins share nothing; one source never more than statGainPerFloor).
        XCTAssertEqual(balance.budgets.statGainPerFloor, 3)
    }

    // MARK: UT-RUN-13 — Poortzegen and Pelgrim at de Poort

    func test_UT_RUN_13_aPoortPassageAnswersTheGateBlessingAndThePilgrim() throws {
        var plain = try crossingThePoort(floor: 1, blessings: []) { $0.hero.hp = 50 }
        var m = try crossingThePoort(floor: 1, blessings: ["bless.gate", "bless.pilgrim"]) { $0.hero.hp = 50 }
        let before = m.run
        let plainEvents = try plain.apply(.confirmMovement)
        let events = try m.apply(.confirmMovement)
        XCTAssertEqual(m.run.floor, 2)
        let logs = Self.effects(events)
        XCTAssertEqual(logs.map(\.source), ["bless.gate", "bless.pilgrim"])
        XCTAssertEqual(logs.map(\.trigger), ["onLapComplete", "onFloorComplete"])
        XCTAssertEqual(events.filter { if case .runEffect = $0 { return false }; return true }, plainEvents,
                       "the other events are those of the same move without the blessings")
        let gate = try XCTUnwrap(events.firstIndex { if case .gatePassed = $0 { return true }; return false })
        let first = try XCTUnwrap(events.firstIndex { if case .runEffect = $0 { return true }; return false })
        XCTAssertGreaterThan(first, gate, "after the passage effects of de Poort")

        XCTAssertEqual(m.run.hero.engravingTokens, before.hero.engravingTokens + 1)
        XCTAssertEqual(m.run.hero.statGainsMilli["maxHP"], 4000, "+4 max HP, run-permanent (statGainsMilli)")
        XCTAssertEqual(maxHP(m.run), maxHP(plain.run) + 4)
        XCTAssertEqual(m.run.hero.hp, plain.run.hero.hp, "the Pelgrim raises max HP, it does not heal")
        XCTAssertEqual(Self.moved(plain.run, m.run), [], "neither draws anything")

        // Graveertekens at the cap: the token is lost, nothing else changes.
        var full = try crossingThePoort(floor: 3, blessings: ["bless.gate"]) { $0.hero.engravingTokens = self.balance.caps.engravingTokensMax }
        _ = try full.apply(.confirmMovement)
        XCTAssertEqual(full.run.hero.engravingTokens, balance.caps.engravingTokensMax)
    }

    func test_UT_RUN_14_theLastPoortAnswersNoBoardTrigger() throws {
        let last = balance.structure.floorsPerStage
        var m = try crossingThePoort(floor: last, blessings: ["bless.gate", "bless.pilgrim"])
        let before = m.run
        let events = try m.apply(.confirmMovement)
        XCTAssertTrue(events.contains { if case .finalGatePassed = $0 { return true }; return false })
        XCTAssertEqual(Self.effects(events), [], "the boss transition grants nothing (F5-07)")
        XCTAssertEqual(m.run.hero.engravingTokens, before.hero.engravingTokens)
        XCTAssertEqual(m.run.hero.statGainsMilli["maxHP"] ?? 0, 0)
    }

    // MARK: UT-RUN-15 — Zegen van de Raaf

    func test_UT_RUN_15_theRavenPaysAfterAWonFightBeforeTheReward() throws {
        var checked = 0, lost = 0
        for seed in UInt64(0x54_0201)..<UInt64(0x54_0201 + 80) where checked < 3 || lost == 0 {
            var m = try endedFight(seed: seed, blessings: ["bless.raven"])
            let before = m.run
            let events = try m.apply(.finishCombat)
            let logs = Self.effects(events)
            guard before.combat?.cursor == .ended(.victory) else {
                XCTAssertEqual(logs, [], "a lost or fled fight pays nothing")
                lost += 1
                continue
            }
            checked += 1
            XCTAssertEqual(logs.map(\.source), ["bless.raven"])
            XCTAssertEqual(logs.first?.trigger, "onCombatWon")
            XCTAssertEqual(events.first, .combatFinished(.victory))
            if case .runEffect = events[1] {} else { XCTFail("the raven comes right after the end of the fight: \(events)") }
            let combatGold = events.compactMap { if case .combatGold(let g) = $0 { return g }; return nil }.reduce(0, +)
            XCTAssertEqual(m.run.hero.gold, before.hero.gold + 8 + combatGold)
            XCTAssertEqual(m.run.counters.resources.goldFromTriggersThisFloor,
                           before.counters.resources.goldFromTriggersThisFloor + 8, "the raven's gold is trigger gold")
            XCTAssertEqual(m.run.stats.goldEarned, before.stats.goldEarned + 8 + combatGold)

            // With 55 of the 60 used, only 5 are left.
            var nearlyFull = try endedFight(seed: seed, blessings: ["bless.raven"]) {
                $0.counters.resources.goldFromTriggersThisFloor = self.balance.economy.goldFromTriggersPerFloor - 5
            }
            let goldBefore = nearlyFull.run.hero.gold
            let capped = try nearlyFull.apply(.finishCombat)
            let cappedCombat = capped.compactMap { if case .combatGold(let g) = $0 { return g }; return nil }.reduce(0, +)
            XCTAssertEqual(nearlyFull.run.hero.gold, goldBefore + 5 + cappedCombat)
            XCTAssertEqual(nearlyFull.run.counters.resources.goldFromTriggersThisFloor, balance.economy.goldFromTriggersPerFloor)
        }
        XCTAssertGreaterThan(checked, 0, "a won fight was found")
    }

    // MARK: UT-RUN-16 — Zevenster

    func test_UT_RUN_16_theSevenStarPaysFifteenGoldUnderTheTriggerBudget() throws {
        var m = try beforeRoll(relics: [relic("relic.seven_star")]) { Self.sum($0) == 7 }
        let before = m.run
        let events = try m.apply(.rollMovement)
        XCTAssertEqual(Self.effects(events).map(\.source), ["relic.seven_star"])
        XCTAssertEqual(m.run.hero.gold, before.hero.gold + 15)
        XCTAssertEqual(m.run.counters.resources.goldFromTriggersThisFloor, 15)
        XCTAssertEqual(m.run.stats.goldEarned, before.stats.goldEarned + 15)
        XCTAssertEqual(Self.moved(before, m.run), [.movement])

        // Two stars: the star multiplier of the talisman (F4-54).
        let mults = balance.rarity.relicStarMult
        var two = try beforeRoll(relics: [relic("relic.seven_star", stars: 2)]) { Self.sum($0) == 7 }
        let goldTwo = two.run.hero.gold
        _ = try two.apply(.rollMovement)
        XCTAssertEqual(two.run.hero.gold, goldTwo + Int((15 * mults[1]).rounded(.toNearestOrAwayFromZero)))

        // Under the budget: 50 of 60 used leaves 10.
        var capped = try beforeRoll(relics: [relic("relic.seven_star")], prepare: {
            $0.counters.resources.goldFromTriggersThisFloor = self.balance.economy.goldFromTriggersPerFloor - 10
        }) { Self.sum($0) == 7 }
        let goldCapped = capped.run.hero.gold
        _ = try capped.apply(.rollMovement)
        XCTAssertEqual(capped.run.hero.gold, goldCapped + 10)
        XCTAssertEqual(capped.run.counters.resources.goldFromTriggersThisFloor, balance.economy.goldFromTriggersPerFloor)
    }

    // MARK: UT-RUN-17 — `rollIs` on the board, `statAdd` and `statMul` outside a fight

    func test_UT_RUN_17_rollIsReadsTheMovementRollOnlyOnTheBoard() throws {
        let run0 = try newRun(seed: 0x54_0301, relics: [relic("relic.seven_star")])
        let resolver = EffectResolver(database: db, balance: balance)
        let listener = try XCTUnwrap(resolver.listeners(run0).first { $0.source.id == "relic.seven_star" })
        var run = run0
        func holds(_ condition: JSONValue, _ roll: [Int]?) throws -> Bool {
            var ctx = EffectContext(TriggerEvent("onMovementRoll"), stream: .board)
            ctx.movementRoll = roll
            return try resolver.holds(condition, listener, ctx, &run)
        }
        let seven: JSONValue = ["rollIs": ["sumEq": 7]]
        XCTAssertTrue(try holds(seven, [3, 4]))
        XCTAssertFalse(try holds(seven, [3, 3]))
        XCTAssertFalse(try holds(seven, nil), "no movement roll and no fight: nothing to read")
        XCTAssertTrue(try holds(["rollIs": "double"], [2, 2]))
        XCTAssertFalse(try holds(["rollIs": "double"], [2, 5]))
        XCTAssertEqual(run, run0, "a condition without chance draws nothing")
    }

    func test_UT_RUN_18_outsideAFightStatAddIsARunGainAndStatMulDoesNothing() throws {
        var run = try newRun(seed: 0x54_0401, blessings: ["bless.pilgrim", "bless.sun"])
        let resolver = EffectResolver(database: db, balance: balance)
        let listeners = resolver.listeners(run)
        let pilgrim = try XCTUnwrap(listeners.first { $0.source.id == "bless.pilgrim" })
        let sun = try XCTUnwrap(listeners.first { $0.source.id == "bless.sun" })
        let ctx = EffectContext(TriggerEvent("onFloorComplete"), stream: .board)
        let maxBefore = maxHP(run)
        let added = try resolver.execute("statAdd", pilgrim.spec.effect["statAdd"]!, pilgrim, db["bless.pilgrim"]!, ctx, &run)
        XCTAssertEqual(run.hero.statGainsMilli["maxHP"], 4000)
        XCTAssertEqual(maxHP(run), maxBefore + 4)
        XCTAssertEqual(added.fired.map(\.detail), ["maxHP +4000‰ for the run"])
        let gains = run.hero.statGainsMilli
        let mul = try resolver.execute("statMul", sun.spec.effect["statMul"]!, sun, db["bless.sun"]!, ctx, &run)
        XCTAssertEqual(run.hero.statGainsMilli, gains)
        XCTAssertEqual(mul.fired.map(\.detail), ["outside a fight: no effect"])
    }

    // MARK: EX-04 (complete) — Gouden Steen + Zevenster + Raaf in whole runs

    /// Whole runs of the bot `random` with every gold trigger at once: the Gouden Steen in the Slagrij (`onKill`), the
    /// Zevenster (☆1) and the Raaf, plus the other four records of this step. After every action: the trigger gold of the
    /// floor ≤ 60 and it resets at a new floor, stat steps per source ≤ 3 (EX-03), the Pelgrim answers exactly the Poort
    /// passages that raise the floor while it is owned, `onCombatWon` never in the step that ends the run, and the
    /// effects come only from the steps that fire them. Shop prices keep their inflation (UT-SHOP-09, INT-SHOP-01):
    /// trigger gold is spent in the same shops.
    func test_EX_04_everyGoldTriggerTogetherStaysUnderSixtyPerFloor() throws {
        let cap = balance.economy.goldFromTriggersPerFloor
        XCTAssertEqual(cap, 60)
        var fired: [String: Int] = [:]
        var fullFloors = 0
        for seed in RunSimulator.seeds(base: 0x0054_0000_0000_0001, count: 16) {
            var run = try newRun(seed: seed, blessings: Self.goldBlessings,
                                 relics: [relic("relic.twin_coin"), relic("relic.seven_star")])
            let row = try XCTUnwrap(run.hero.dice.firstIndex { $0.location.area == .row })
            run.hero.dice[row].defID = "die.gold"
            var m = try runManager(run)
            var bot = RandomBot(seed: seed)
            var steps = 0
            while !m.run.isEnded, steps < 20_000, let action = bot.pick(m.legalActions()) {
                let before = m.run
                let events = try m.apply(action)
                steps += 1
                let after = m.run
                let logs = Self.effects(events)
                for log in logs { fired["\(log.source) \(log.trigger)", default: 0] += 1 }
                let newFloor = events.contains { if case .newFloor = $0 { return true }; return false }

                XCTAssertLessThanOrEqual(after.counters.resources.goldFromTriggersThisFloor, cap, "seed \(seed) step \(steps)")
                if after.counters.resources.goldFromTriggersThisFloor == cap && before.counters.resources.goldFromTriggersThisFloor < cap {
                    fullFloors += 1
                }
                if newFloor { XCTAssertEqual(after.counters.resources.goldFromTriggersThisFloor, 0, "reset at de Poort") }
                for (source, n) in after.counters.resources.statStepsThisFloor {
                    XCTAssertLessThanOrEqual(n, balance.budgets.statGainPerFloor, "EX-03: \(source)")
                }
                let pilgrims = logs.filter { $0.source == "bless.pilgrim" }.count
                XCTAssertEqual(pilgrims, newFloor && before.hero.blessings.contains("bless.pilgrim") ? 1 : 0, "seed \(seed) step \(steps)")
                if events.contains(where: { if case .runEnded = $0 { return true }; return false }) {
                    XCTAssertFalse(logs.contains { $0.trigger == "onCombatWon" }, "no Raaf in the step that ends the run")
                }
                let allowed: Set<String>
                switch action {
                case .rollMovement: allowed = ["onMovementRoll", "onDouble"]
                case .confirmMovement: allowed = ["onLapComplete", "onFloorComplete"]
                case .finishCombat: allowed = ["onCombatWon"]
                default: allowed = []
                }
                XCTAssertTrue(Set(logs.map(\.trigger)).isSubset(of: allowed), "\(action): \(logs.map(\.trigger))")
            }
            XCTAssertTrue(m.run.isEnded, "seed \(seed): the run ends")
        }
        for key in ["bless.gate onLapComplete", "bless.pilgrim onFloorComplete", "bless.raven onCombatWon",
                    "bless.seven onMovementRoll", "bless.twins onDouble", "relic.twin_coin onDouble",
                    "relic.seven_star onMovementRoll"] {
            XCTAssertGreaterThan(fired[key, default: 0], 0, "\(key) fired in the runs")
        }
        print("EX-04: \(fired.sorted { $0.key < $1.key }), floors with a full trigger budget: \(fullFloors)")
    }

    // MARK: SIM-RUN-06 — whole runs with the talismans, saved and loaded after every action

    func test_SIM_RUN_06_wholeRunsWithBothTalismansKeepEveryRule() throws {
        var meta = MetaLoadout.empty
        meta.relics = [relic("relic.twin_coin"), relic("relic.seven_star")]
        let options = RunSimulator.Options(ruleset: .core, meta: meta)
        let seeds = RunSimulator.seeds(base: 0x0054_0000_0000_0101, count: 24)
        let results = RunSimulator.playAll(seeds: seeds, database: db, balance: balance, options: options)
        XCTAssertEqual(results.count, seeds.count)
        for r in results {
            XCTAssertEqual(r.violations, [], "seed \(RunSeed(r.seed).code)")
            XCTAssertNotNil(r.outcome, "seed \(RunSeed(r.seed).code) ends")
        }
        let again = RunSimulator.play(seed: seeds[0], database: db, balance: balance, options: options)
        XCTAssertEqual(again.finalSHA256, results[0].finalSHA256, "the same seed plays the same run")
    }
}
