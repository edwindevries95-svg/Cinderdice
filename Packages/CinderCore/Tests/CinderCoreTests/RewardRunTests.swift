import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.4-6: the combat reward in the run (F5-31..F5-35, F5-37, F5-38, F5-43, F5-44, F5-56). The step
/// `finishCombat` rewards only a won `normal` fight; phase `reward` offers the gear first, then the die; every choice is
/// its own saved step. UT-RWD-11, UT-RWD-12, UT-LINT-03, EX-04 (partly). Everything is written in temporary
/// directories only.
final class RewardRunTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-reward-run-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func runManager(_ run: RunState) throws -> RunManager { try RunManager(run: run, database: db, balance: balance) }

    /// A run on a Bloedpad whose fight is played (first legal action) up to the step `finishCombat`.
    func endedFight(seed: UInt64, prepare: (inout RunState) -> Void = { _ in }) throws -> RunManager {
        var m = try runManager(try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                                     stage: "stage.gravefields", meta: .empty, database: db, balance: balance))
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

    /// The first seed from `start` whose fight is won.
    func wonFight(from start: UInt64 = 0x54_0601) throws -> RunManager {
        for seed in start..<(start + 200) {
            let m = try endedFight(seed: seed)
            if m.run.combat?.cursor == .ended(.victory) { return m }
        }
        throw XCTSkip("no won fight found")
    }

    /// `m` with its `rewards` stream advanced by `k` draws, so the same ended fight gives other drops.
    func shifted(_ m: RunManager, _ k: Int) throws -> RunManager {
        var r = m.run
        r.rng.with(.rewards) { rng in for _ in 0..<k { _ = rng.next() } }
        return try runManager(r)
    }

    /// The expected result of `finishCombat` for a won normal fight: the base function, then the generator on the
    /// same run, then the gold; a choice goes to phase `reward`.
    func expectedFinish(_ m: RunManager) throws -> (run: RunState, events: [RunEvent]) {
        var run = m.run
        let outcome = try XCTUnwrap(try run.finishCombat())
        let reward = try XCTUnwrap(try RewardGenerator(database: db, balance: balance).generate(encounter: .normal, &run))
        run.hero.gold += reward.gold
        run.stats.goldEarned += reward.gold
        var events: [RunEvent] = [.combatFinished(outcome), .combatGold(reward.gold)]
        if reward.gear != nil || !reward.dieOptions.isEmpty {
            let pending = PendingReward(gear: reward.gear, dieOptions: reward.dieOptions.isEmpty ? nil : reward.dieOptions)
            run.pendingReward = pending
            run.phase = .reward
            events.append(.rewardOffered(pending))
        }
        return (run, events)
    }

    func others(_ a: RNGStreams, _ b: RNGStreams, except: RNGStream) -> Bool {
        RNGStream.allCases.filter { $0 != except }.allSatisfy { a.state(of: $0) == b.state(of: $0) }
    }

    /// A RunManager in phase `reward` (after a won fight) with the given drops: gear, die options or both.
    func rewarded(gear: Bool, die: Bool) throws -> RunManager {
        let won = try wonFight()
        for k in 0..<400 {
            var m = try shifted(won, k)
            _ = try m.apply(.finishCombat)
            if (m.run.pendingReward?.gear != nil) == gear && (m.run.pendingReward?.dieOptions != nil) == die,
               m.run.phase == .reward || (!gear && !die) { return m }
        }
        throw XCTSkip("no reward with gear \(gear), die \(die)")
    }

    // MARK: finishCombat (F5-32, F5-35, F5-37, F5-38)

    /// A won normal fight: the step `finishCombat` ends the fight, grants the gold (outside the trigger budget, in
    /// `goldEarned`), draws the drops in stream `rewards` only, and offers a choice in phase `reward`, or goes back to
    /// the board without one. All four drop combinations occur.
    func test_UT_RWD_11_aWonNormalFightIsRewardedInTheStepFinishCombat() throws {
        let won = try wonFight()
        XCTAssertEqual(won.run.combat?.encounter, .normal)
        var combos = Set<[Bool]>()
        for k in 0..<300 {
            var m = try shifted(won, k)
            let before = m.run
            let expected = try expectedFinish(m)
            let events = try m.apply(.finishCombat)
            XCTAssertEqual(events, expected.events, "k \(k)")
            XCTAssertEqual(m.run, expected.run, "k \(k)")
            XCTAssertTrue(others(m.run.rng, before.rng, except: .rewards), "only stream rewards draws")
            XCTAssertEqual(m.run.counters.resources.goldFromTriggersThisFloor, before.counters.resources.goldFromTriggersThisFloor,
                           "combat gold is outside the trigger budget (F5-35)")
            let gold = try RewardRules.normalCombatGold(floor: before.floor, stage: 1, balance: balance)
            XCTAssertEqual(m.run.hero.gold, before.hero.gold + gold)
            XCTAssertEqual(m.run.stats.goldEarned, before.stats.goldEarned + gold)
            XCTAssertNil(m.run.combat)
            let pending = m.run.pendingReward
            combos.insert([pending?.gear != nil, pending?.dieOptions != nil])
            if pending == nil {
                XCTAssertEqual(m.run.phase, .awaitingRoll)
                XCTAssertEqual(m.legalActions(), [.rollMovement])
            } else {
                XCTAssertEqual(m.run.phase, .reward)
            }
            XCTAssertFalse(m.legalActions().contains(.finishCombat), "the step is not repeated")
        }
        XCTAssertEqual(combos, [[false, false], [true, false], [false, true], [true, true]])
    }

    /// Strict guard (F5-32, F5-37, F5-53 point 3): only a won `normal` fight reaches the generator. A defeat, a fled
    /// fight and a won fight of every other encounter type end with only `combatFinished`: no gold, no reward, no draw.
    /// Since step 5.8 a won shadow fight is rewarded too (F5-121 S-4, `ShadowDuelTests` UT-ENC-10) and a duel has its
    /// own streak reward (S-6, UT-ENC-12); a fled duel changes nothing. Since step 5.9 a defeat ends the run and adds its
    /// settlement (`runEnded`, F5-124) after `combatFinished`, still without gold, reward or draw.
    func test_UT_RWD_06_onlyAWonNormalFightIsRewardedInTheRun() throws {
        let won = try wonFight()
        // A boss fight needs a boss (invariant A9), so it is not set up here; since step 5.9 a won boss fight ends the
        // run without a reward (F5-124 B-1, `RunEndTests` UT-RUN-05).
        let cases: [(CombatState.Encounter, CombatOutcome)] = [
            (.normal, .defeat), (.normal, .fled),
            (.champion, .victory), (.elite, .victory),
            (.shadow, .defeat), (.champion, .fled), (.elite, .defeat), (.elite, .fled), (.duel, .fled),
        ]
        for (encounter, outcome) in cases {
            var r = won.run
            r.combat!.encounter = encounter
            r.combat!.cursor = .ended(outcome)
            var m = try runManager(r)
            let events = try m.apply(.finishCombat)
            XCTAssertEqual(events.first, .combatFinished(outcome), "\(encounter) \(outcome)")
            if outcome == .defeat {
                XCTAssertEqual(events.count, 2, "\(encounter) \(outcome)")
                guard case .runEnded(let ending)? = events.last else { return XCTFail("\(encounter) \(outcome): \(events)") }
                XCTAssertEqual(ending.outcome, .defeat)
            } else {
                XCTAssertEqual(events, [.combatFinished(outcome)], "\(encounter) \(outcome)")
            }
            XCTAssertEqual(m.run.rng, r.rng, "\(encounter) \(outcome): no stream draws")
            XCTAssertEqual(m.run.hero.gold, r.hero.gold, "\(encounter) \(outcome): no gold")
            XCTAssertEqual(m.run.stats.goldEarned, r.stats.goldEarned)
            XCTAssertNil(m.run.pendingReward)
            XCTAssertNotEqual(m.run.phase, .reward)
            XCTAssertEqual(m.run.phase, try RunState.phase(after: outcome, encounter: encounter))
        }
    }

    // MARK: UT-RWD-11 — the actions in phase `reward` (F5-43)

    /// The gear comes first: only equip and discard are legal; die actions and every board action are illegal and
    /// change nothing.
    func test_UT_RWD_11_theGearComesFirst() throws {
        let m = try rewarded(gear: true, die: true)
        XCTAssertEqual(m.legalActions(), [.equipGear, .discardGear])
        for action in [GameAction.takeDie(index: 0), .takeDie(index: 1), .skipDie, .rollMovement, .finishCombat, .skipChoice] {
            var copy = m
            XCTAssertThrowsError(try copy.apply(action)) {
                XCTAssertEqual($0 as? RunManager.Error, .illegalAction(action, phase: .reward))
            }
            XCTAssertEqual(copy.run, m.run)
        }
    }

    /// Equipping in an empty slot and in an occupied slot (the old item is gone for good); discarding leaves the gear
    /// as it was. No choice draws from any stream; the die options stay waiting.
    func test_UT_RWD_11_equipOrDiscardTheGear() throws {
        let start = try rewarded(gear: true, die: true)
        let gear = try XCTUnwrap(start.run.pendingReward?.gear)
        let slot = try XCTUnwrap(db[gear.defID]?.gearBaseData?.slot)
        let options = try XCTUnwrap(start.run.pendingReward?.dieOptions)

        // Empty slot.
        var empty = start.run
        empty.hero.gear[slot.rawValue] = nil
        var m = try runManager(empty)
        XCTAssertEqual(try m.apply(.equipGear), [.gearEquipped(slot: slot, gear: gear, replaced: nil)])
        XCTAssertEqual(m.run.hero.gear[slot.rawValue], gear)
        XCTAssertEqual(m.run.pendingReward, PendingReward(gear: nil, dieOptions: options))
        XCTAssertEqual(m.run.phase, .reward)
        XCTAssertEqual(m.run.rng, empty.rng, "a choice draws nothing")
        XCTAssertFalse(m.legalActions().contains(.equipGear), "the gear choice is not offered again")
        XCTAssertEqual(m.legalActions().last, .skipDie)

        // Occupied slot: the old item is replaced and gone.
        var occupied = start.run
        var old = GearInstance(defID: gear.defID, rarity: .common, affixes: [], lines: Array(gear.lines.prefix(1)))
        old.lines[0].amountMilli += 1   // differs from the offered gear
        XCTAssertNotEqual(old, gear)
        occupied.hero.gear[slot.rawValue] = old
        m = try runManager(occupied)
        XCTAssertEqual(try m.apply(.equipGear), [.gearEquipped(slot: slot, gear: gear, replaced: old)])
        XCTAssertEqual(m.run.hero.gear[slot.rawValue], gear)
        XCTAssertFalse(m.run.hero.gear.values.contains(old), "the replaced item is gone")
        XCTAssertEqual(m.run.hero.gear.count, occupied.hero.gear.count)

        // Discard.
        m = try runManager(occupied)
        XCTAssertEqual(try m.apply(.discardGear), [.gearDiscarded(gear.defID)])
        XCTAssertEqual(m.run.hero.gear, occupied.hero.gear)
        XCTAssertEqual(m.run.pendingReward, PendingReward(gear: nil, dieOptions: options))
        XCTAssertEqual(m.run.rng, occupied.rng)
    }

    /// Taking a die places it with `DiceLoadout.acquire` (origin `run`), skipping takes nothing; both end the phase.
    /// Neither draws.
    func test_UT_RWD_11_takeOrSkipTheDie() throws {
        let start = try rewarded(gear: false, die: true)
        let options = try XCTUnwrap(start.run.pendingReward?.dieOptions)
        XCTAssertEqual(start.legalActions(), options.indices.map { .takeDie(index: $0) } + [.skipDie])
        for index in options.indices {
            var m = start
            var expected = start.run
            let iid = try DiceLoadout(database: db, balance: balance).acquire(options[index], in: &expected)
            expected.pendingReward = nil
            expected.phase = .awaitingRoll
            XCTAssertEqual(try m.apply(.takeDie(index: index)), [.dieTaken(options[index], iid: iid)])
            XCTAssertEqual(m.run, expected)
            XCTAssertEqual(m.run.hero.dice.last?.origin, .run)
            XCTAssertEqual(m.legalActions(), [.rollMovement])
        }
        var m = start
        XCTAssertEqual(try m.apply(.skipDie), [.dieSkipped])
        XCTAssertEqual(m.run.hero.dice, start.run.hero.dice)
        XCTAssertEqual(m.run.rng, start.run.rng)
        XCTAssertNil(m.run.pendingReward)
        XCTAssertEqual(m.run.phase, .awaitingRoll)
        // An index outside the options is illegal.
        var copy = start
        XCTAssertThrowsError(try copy.apply(.takeDie(index: options.count)))
        XCTAssertEqual(copy.run, start.run)
    }

    /// Only gear: the gear choice ends the phase.
    func test_UT_RWD_11_onlyGearEndsAfterTheGearChoice() throws {
        let start = try rewarded(gear: true, die: false)
        for action in [GameAction.equipGear, .discardGear] {
            var m = start
            _ = try m.apply(action)
            XCTAssertNil(m.run.pendingReward)
            XCTAssertEqual(m.run.phase, .awaitingRoll)
            XCTAssertEqual(m.legalActions(), [.rollMovement])
        }
    }

    /// `noRoom` (F5-43): when `DiceLoadout.acquire` cannot place a die anywhere, only skipping is legal.
    func test_UT_RWD_11_withoutRoomOnlySkippingIsLegal() throws {
        let start = try rewarded(gear: false, die: true)
        var full = start.run
        let loadout = DiceLoadout(database: db, balance: balance)
        var guardCount = 0
        // Fill every Slagrij slot, Padslot and reserve place (a combat die, a die for both contexts, a path die).
        for filler: ContentID in ["die.iron", "die.blood", "die.pilgrim"] {
            while (try? loadout.acquire(filler, in: &full)) != nil { guardCount += 1; XCTAssertLessThan(guardCount, 100) }
        }
        for id in try XCTUnwrap(full.pendingReward?.dieOptions) {
            var probe = full
            XCTAssertThrowsError(try loadout.acquire(id, in: &probe)) { XCTAssertEqual($0 as? LoadoutError, .noRoom(id)) }
        }
        var m = try runManager(full)
        XCTAssertEqual(m.legalActions(), [.skipDie])
        XCTAssertThrowsError(try m.apply(.takeDie(index: 0)))
        XCTAssertEqual(try m.apply(.skipDie), [.dieSkipped])
        XCTAssertEqual(m.run.phase, .awaitingRoll)
    }

    // MARK: UT-RWD-12 — every choice is its own saved step (F5-43)

    /// Fight, reward and both choices, saved and resumed after every step: the same events and the same run as
    /// without saving; loading draws nothing (F5-34).
    func test_UT_RWD_12_everyStepResumesIdentically() throws {
        let start = try rewarded(gear: true, die: true)
        var straight = start
        var straightEvents: [RunEvent] = []
        for action in [GameAction.equipGear, .takeDie(index: 1)] { straightEvents += try straight.apply(action) }

        var m = start
        try m.persist(to: manager())
        var events: [RunEvent] = []
        for action in [GameAction.equipGear, .takeDie(index: 1)] {
            events += try m.apply(action, savingTo: manager())
            let (resumed, notes) = try XCTUnwrap(try RunManager.resume(from: manager(), database: db, balance: balance))
            XCTAssertEqual(notes, [])
            XCTAssertEqual(resumed.run, m.run)
            XCTAssertEqual(resumed.legalActions(), m.legalActions())
            m = resumed
        }
        XCTAssertEqual(events, straightEvents)
        XCTAssertEqual(m.run, straight.run)
    }

    /// A crash at every write step of `finishCombat` and of each choice: the save holds the step before or after it,
    /// never a half step. Resuming from the step before repeats it to exactly the same result (the reward is drawn
    /// once, from the same stream state); resuming from the step after never offers the choice again.
    func test_UT_RWD_12_aCrashAtEveryWriteStepNeverRepeatsAChoice() throws {
        let won = try wonFight()
        var combined: RunManager?
        for k in 0..<400 {
            var probe = try shifted(won, k)
            _ = try probe.apply(.finishCombat)
            if probe.run.pendingReward?.gear != nil && probe.run.pendingReward?.dieOptions != nil { combined = try shifted(won, k); break }
        }
        var steps = [try XCTUnwrap(combined)]
        for action in [GameAction.finishCombat, .discardGear, .takeDie(index: 0)] {
            var next = steps.last!
            _ = try next.apply(action)
            steps.append(next)
        }
        let actions: [GameAction] = [.finishCombat, .discardGear, .takeDie(index: 0)]
        for (i, action) in actions.enumerated() {
            for step in SaveManager.WriteStep.allCases {
                let sub = "crash-\(i)-\(step)"
                var m = steps[i]
                try m.persist(to: manager(sub))
                var failing = manager(sub)
                failing.faultInjection = { if $0 == step { throw CocoaError(.fileWriteUnknown) } }
                XCTAssertThrowsError(try m.apply(action, savingTo: failing), "\(action) \(step)") {
                    XCTAssertNotNil($0 as? RunManager.SaveFailed)
                }
                XCTAssertEqual(m.run, steps[i + 1].run, "\(action) \(step): committed in memory")
                XCTAssertFalse(m.legalActions().contains(action), "\(action) \(step): not offered again in memory")
                // After the "crash": what is on disk is the step before or after, never in between.
                var (loaded, _) = try XCTUnwrap(try RunManager.resume(from: manager(sub), database: db, balance: balance))
                if loaded.run == steps[i].run {
                    _ = try loaded.apply(action)   // repeating the unsaved step gives exactly the same result
                }
                XCTAssertEqual(loaded.run, steps[i + 1].run, "\(action) \(step)")
            }
        }
        // After the last choice nothing of the reward is left to choose.
        XCTAssertNil(steps.last!.run.pendingReward)
        XCTAssertEqual(steps.last!.legalActions(), [.rollMovement])
    }

    /// The same seed gives the same fight, reward and choices (events and run), twice.
    func test_UT_RWD_05_theRewardInTheRunIsReproducible() throws {
        func play() throws -> ([RunEvent], RunState) {
            var m = try wonFight()
            var events = try m.apply(.finishCombat)
            while m.run.phase == .reward, let a = m.legalActions().first { events += try m.apply(a) }
            return (events, m.run)
        }
        let (a, ra) = try play()
        let (b, rb) = try play()
        XCTAssertEqual(a, b)
        XCTAssertEqual(ra, rb)
    }

    // MARK: issue #31 (F5-56)

    /// A run in `expanded` (with `elements`) that takes every die it is offered keeps fighting: no element stone is
    /// ever offered, so no fight stops with `notYet`.
    func test_F5_56_takenDiceNeverStopAFight() throws {
        XCTAssertTrue(Ruleset.expanded.flags.contains(.elements))
        var taken: [ContentID] = []
        for seed in UInt64(0x54_0700)..<UInt64(0x54_0700 + 40) {
            var m = try endedFight(seed: seed)
            _ = try m.apply(.finishCombat)
            while m.run.phase == .reward {
                let actions = m.legalActions()
                let action = actions.first { if case .takeDie = $0 { return true }; return false } ?? actions[0]
                for e in try m.apply(action) { if case .dieTaken(let id, _) = e { taken.append(id) } }
            }
            // Play on: rolls and fights until the run is back on the board after the next fight, or ended.
            var steps = 0
            while steps < 400, let a = m.legalActions().first, m.run.phase != .victory, m.run.phase != .defeat {
                _ = try m.apply(a)
                steps += 1
            }
        }
        XCTAssertFalse(taken.isEmpty, "the test took dice")
        XCTAssertTrue(taken.allSatisfy { !["die.ember", "die.frost", "die.storm"].contains($0) }, "\(taken)")
    }

    // MARK: EX-04 (partly, F5-44) — trigger gold and combat gold

    /// With the onKill gold die (Gouden Steen) in the Slagrij: trigger gold stays ≤ 60 per floor, combat gold is not
    /// in that budget but is in `stats.goldEarned`; a new floor resets the budget.
    func test_EX_04_triggerGoldIsCappedPerFloorAndCombatGoldIsNot() throws {
        let cap = balance.economy.goldFromTriggersPerFloor
        XCTAssertEqual(cap, 60)
        var checked = 0
        for seed in UInt64(0x54_0800)..<UInt64(0x54_0800 + 120) where checked < 3 {
            var m = try endedFight(seed: seed) { r in
                let iron = r.hero.dice.firstIndex { $0.location.area == .row }!
                r.hero.dice[iron].defID = "die.gold"
                r.counters.resources.goldFromTriggersThisFloor = cap - 5
            }
            let before = m.run
            guard before.combat?.cursor == .ended(.victory) else { continue }
            let triggerGold = before.counters.resources.goldFromTriggersThisFloor - (cap - 5)
            guard triggerGold > 0 else { continue }   // the Gouden Steen did not make the kill
            checked += 1
            XCTAssertLessThanOrEqual(before.counters.resources.goldFromTriggersThisFloor, cap)
            XCTAssertLessThanOrEqual(triggerGold, 5, "only what is left of the budget")
            _ = try m.apply(.finishCombat)
            let combatGold = try RewardRules.normalCombatGold(floor: before.floor, stage: 1, balance: balance)
            XCTAssertEqual(m.run.counters.resources.goldFromTriggersThisFloor, before.counters.resources.goldFromTriggersThisFloor,
                           "combat gold does not use the budget")
            XCTAssertEqual(m.run.stats.goldEarned, before.stats.goldEarned + combatGold, "but it is counted as earned")
            XCTAssertEqual(m.run.hero.gold, before.hero.gold + combatGold)
        }
        XCTAssertGreaterThan(checked, 0, "a kill by the Gouden Steen was found")

        // A new floor resets the budget (de Poort, F5-13).
        var r = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(0x54_0899), ruleset: .expanded,
                                      stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        var m = try runManager(r)
        _ = try m.apply(.beginRun)
        _ = try m.apply(.rollMovement)
        r = m.run
        r.counters.resources.goldFromTriggersThisFloor = cap
        r.board.position = balance.structure.boardSize - r.pendingMove!.roll.movementTotal + 1
        r.board.tiles[1] = TileRules.quietRoad
        m = try runManager(r)
        _ = try m.apply(.confirmMovement)
        XCTAssertEqual(m.run.floor, 2)
        XCTAssertEqual(m.run.counters.resources.goldFromTriggersThisFloor, 0)
    }

    // MARK: UT-LINT-03 (F5-33)

    static let finishAllowed: Set<String> = ["CinderCore/Combat/CombatFinish.swift", "CinderCore/Run/RunManager.swift",
                                             "CinderCore/Persistence/GoldenRecords.swift"]

    /// The calls of the base functions in `text`, without comments.
    static func finishCalls(_ text: String) -> [Int] {
        let pattern = try! NSRegularExpression(pattern: #"\bfinishCombat\(\)|\bfinish\(savingTo:"#)
        return text.components(separatedBy: "\n").enumerated().compactMap { i, line in
            let code = line.components(separatedBy: "//").first ?? ""
            return pattern.firstMatch(in: code, range: NSRange(code.startIndex..., in: code)) == nil ? nil : i + 1
        }
    }

    /// One closing route for run fights: `finishCombat()` and `finish(savingTo:)` are called only in CombatFinish,
    /// RunManager and GoldenRecords, anywhere in `Sources/` (CinderCore, CinderTool, CinderExpansion).
    func test_UT_LINT_03_onlyTheRunManagerEndsARunFight() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources")
        let files = try XCTUnwrap(FileManager.default.subpaths(atPath: sources.path)).filter { $0.hasSuffix(".swift") }.sorted()
        XCTAssertGreaterThan(files.count, 50)
        var found: Set<String> = []
        for file in files {
            let calls = Self.finishCalls(try String(contentsOf: sources.appendingPathComponent(file), encoding: .utf8))
            guard !calls.isEmpty else { continue }
            found.insert(file)
            XCTAssertTrue(Self.finishAllowed.contains(file), "\(file): lines \(calls)")
        }
        XCTAssertEqual(found, Self.finishAllowed)
        // The check has teeth.
        XCTAssertEqual(Self.finishCalls("x\n  try run.finishCombat()\n  // run.finishCombat()\n  s.finish(savingTo: m)"), [2, 4])
        XCTAssertEqual(Self.finishCalls("case .finishCombat: break"), [])
    }
}
