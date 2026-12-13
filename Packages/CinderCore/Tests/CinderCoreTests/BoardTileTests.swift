import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.3: the simple tiles and the fights on the board (CATALOG §2, F5-18..F5-25). UT-TILE-01..06, SV-09/10
/// on the board, and the failure scenarios of PHASE5_PLAN 5.3. Everything is written in temporary directories only.
final class BoardTileTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-tiles-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func newRun(seed: UInt64) throws -> RunState {
        try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded, stage: "stage.gravefields",
                              meta: .empty, database: db, balance: balance)
    }

    func runManager(_ run: RunState) throws -> RunManager { try RunManager(run: run, database: db, balance: balance) }

    func maxHP(_ run: RunState) -> Int { StatModifierStack(database: db, balance: balance).hero(run).combatStats.maxHP }

    /// A run in movement preview whose roll lands on `tile` (a side tile, not the Smous), without passing de Poort.
    /// `prepare` may change the run before the preview (hero, floor).
    func landingOn(_ tile: ContentID, seed: UInt64 = 0x53_0001, prepare: (inout RunState) -> Void = { _ in }) throws -> RunManager {
        var m = try runManager(try newRun(seed: seed))
        _ = try m.apply(.beginRun)
        _ = try m.apply(.rollMovement)
        var r = m.run
        prepare(&r)
        let total = r.pendingMove!.roll.movementTotal
        let generator = try BoardGenerator(database: db, balance: balance, ruleset: r.ruleset)
        let target = try XCTUnwrap(generator.sideIndices.first { $0 >= total && $0 != r.board.shopIndex })
        r.board.position = target - total
        r.board.tiles[target] = tile
        return try runManager(r)
    }

    /// A run in movement preview on `floor` whose roll passes de Poort and lands `beyond` tiles after it (0 = on de Poort).
    func crossingThePoort(floor: Int, beyond: Int, seed: UInt64 = 0x53_0002, prepare: (inout RunState) -> Void = { _ in }) throws -> RunManager {
        var m = try runManager(try newRun(seed: seed))
        _ = try m.apply(.beginRun)
        _ = try m.apply(.rollMovement)
        var r = m.run
        r.floor = floor
        r.stats.floorsCleared = floor - 1
        r.hero.combatSlots = DiceLoadout(database: db, balance: balance).combatSlots(onFloor: floor)   // as after the earlier floors
        prepare(&r)
        let total = r.pendingMove!.roll.movementTotal
        XCTAssertGreaterThan(total, beyond)
        r.board.position = balance.structure.boardSize - total + beyond
        if beyond > 0 { r.board.tiles[beyond] = TileRules.quietRoad }
        return try runManager(r)
    }

    /// Plays the fight with the first legal action until it ends, then finishes it.
    @discardableResult
    func playFight(_ m: inout RunManager, saving: SaveManager? = nil) throws -> [RunEvent] {
        var events: [RunEvent] = []
        while m.run.phase == .combat, let action = m.legalActions().first {
            if let saving { events += try m.apply(action, savingTo: saving) } else { events += try m.apply(action) }
        }
        return events
    }

    // MARK: UT-TILE-01 — De Poort

    func test_UT_TILE_01_passingThePoortHealsAndAddsACharge() throws {
        var m = try crossingThePoort(floor: 2, beyond: 1) { r in
            r.hero.hp = 50
            r.hero.potionCharges = r.hero.potionCapacity - 1
        }
        let before = m.run
        let events = try m.apply(.confirmMovement)
        let full = maxHP(m.run)
        let heal = min(full - before.hero.hp, Int((Double(full) * balance.combat.gateHealPct).rounded(.toNearestOrAwayFromZero)))
        XCTAssertEqual(m.run.floor, 3)
        XCTAssertEqual(m.run.stats.floorsCleared, 2)
        XCTAssertEqual(m.run.hero.potionCharges, before.hero.potionCapacity)
        XCTAssertEqual(m.run.hero.hp, before.hero.hp + heal)
        XCTAssertEqual(m.run.hero.gold, before.hero.gold, "no gold for passing")
        XCTAssertEqual(m.run.hero.combatSlots, before.hero.combatSlots, "the Slagrij grows only on floors 4 and 8")
        XCTAssertTrue(events.contains(.gatePassed(combatSlots: 0, potionCharges: 1, healed: heal)), "\(events)")
        XCTAssertFalse(events.contains { if case .gateGold = $0 { return true }; return false })
        // The new floor's board decides the landing tile; since step 5.8 (F5-121 S-5) a Duelkring starts a duel.
        let landed = m.run.board.tiles[m.run.board.position]
        XCTAssertEqual(m.run.phase, landed == ShadowDuelRules.duelRing ? .combat : .awaitingRoll, "\(landed)")
    }

    func test_UT_TILE_01_landingOnThePoortAddsGoldButNoMore() throws {
        var m = try crossingThePoort(floor: 5, beyond: 0) { r in r.hero.potionCharges = r.hero.potionCapacity }
        let before = m.run
        let events = try m.apply(.confirmMovement)
        XCTAssertEqual(m.run.board.position, 0)
        XCTAssertEqual(m.run.floor, 6)
        XCTAssertEqual(m.run.hero.gold, before.hero.gold + balance.economy.gateLandGold)
        XCTAssertEqual(m.run.stats.goldEarned, before.stats.goldEarned + balance.economy.gateLandGold)
        XCTAssertEqual(m.run.hero.potionCharges, before.hero.potionCapacity, "never above the capacity")
        XCTAssertEqual(m.run.hero.hp, before.hero.hp, "already at max HP: no heal above it")
        XCTAssertEqual(m.run.counters.resources.goldFromTriggersThisFloor, 0, "gate gold is no trigger gold (F5-23)")
        let gold = try XCTUnwrap(events.firstIndex(of: .gateGold(balance.economy.gateLandGold)))
        let passed = try XCTUnwrap(events.firstIndex { if case .gatePassed = $0 { return true }; return false })
        XCTAssertLessThan(passed, gold, "the passage first, the landing gold last")
    }

    func test_UT_TILE_01_theSlagrijGrowsOnFloors4And8() throws {
        for (from, grows) in [(3, true), (4, false), (7, true), (8, false)] {
            var m = try crossingThePoort(floor: from, beyond: 1)
            let before = m.run.hero.combatSlots
            let events = try m.apply(.confirmMovement)
            XCTAssertEqual(m.run.hero.combatSlots, before + (grows ? 1 : 0), "floor \(from) → \(from + 1)")
            XCTAssertTrue(events.contains { if case .gatePassed(let s, _, _) = $0 { return s == (grows ? 1 : 0) }; return false })
        }
    }

    // MARK: UT-TILE-02 — Stille Weg

    func test_UT_TILE_02_theQuietRoadDoesNothing() throws {
        var m = try landingOn(TileRules.quietRoad)
        var before = m.run
        let events = try m.apply(.confirmMovement)
        XCTAssertEqual(events.last, .tileReached(index: m.run.board.position, tile: TileRules.quietRoad))
        before.board.position = m.run.board.position
        before.pendingMove = nil
        before.phase = .awaitingRoll
        before.turn += 1
        XCTAssertEqual(m.run, before, "only the move itself")
        XCTAssertEqual(m.legalActions(), [.rollMovement])
    }

    /// F5-24: a tile that is not built yet does nothing. Since step 5.8 the Vervloekt Schrijn plays this part: the
    /// Fortuinrad is ready (F5-99 M-1) and the Duelkring starts a duel (F5-121 S-5).
    func test_UT_TILE_02_aTileThatIsNotBuiltYetDoesNothing() throws {
        var m = try landingOn("tile.cursed_shrine")
        XCTAssertFalse(try XCTUnwrap(db["tile.cursed_shrine"]).isReady)
        _ = try m.apply(.confirmMovement)
        XCTAssertEqual(m.run.phase, .awaitingRoll)
        XCTAssertEqual(m.legalActions(), [.rollMovement])
    }

    // MARK: UT-TILE-03 — Zegenschrijn

    func test_UT_TILE_03_theShrineOffersThreeUnownedReadyBlessings() throws {
        var m = try landingOn(TileRules.blessingShrine) { r in r.hero.blessings = ["bless.sun"] }
        let events = try m.apply(.confirmMovement)
        let choice = try XCTUnwrap(m.run.pendingChoice)
        XCTAssertEqual(m.run.phase, .choice)
        XCTAssertEqual(choice.kind, .blessing)
        XCTAssertEqual(choice.options.count, balance.structure.blessingChoiceCount)
        XCTAssertEqual(Set(choice.options).count, choice.options.count)
        for id in choice.options {
            XCTAssertTrue(try XCTUnwrap(db[id]).isReady, "\(id)")
            XCTAssertNotEqual(id, "bless.sun", "an owned blessing is not offered")
        }
        XCTAssertTrue(events.contains(.choiceOffered(choice)))
        XCTAssertEqual(m.legalActions(), [.choose(index: 0), .choose(index: 1), .choose(index: 2), .skipChoice])
        XCTAssertThrowsError(try m.apply(.rollMovement))

        var taken = m
        XCTAssertEqual(try taken.apply(.choose(index: 1)), [.blessingChosen(choice.options[1])])
        XCTAssertEqual(taken.run.hero.blessings, ["bless.sun", choice.options[1]])
        XCTAssertNil(taken.run.pendingChoice)
        XCTAssertEqual(taken.legalActions(), [.rollMovement])

        var skipped = m
        XCTAssertEqual(try skipped.apply(.skipChoice), [.choiceSkipped])
        XCTAssertEqual(skipped.run.hero.blessings, ["bless.sun"])
        XCTAssertEqual(skipped.run.phase, .awaitingRoll)
    }

    /// Failure scenario: fewer ready blessings than the choice count → fewer options, never a stub; none → nothing.
    func test_UT_TILE_03_fewerReadyBlessingsGiveFewerOptionsNeverAStub() throws {
        let ready = db.all(.bless).filter { $0.isReady && $0.requires.isSubset(of: Ruleset.expanded.flags) }.map(\.id)
        XCTAssertGreaterThanOrEqual(ready.count, 2)
        var one = try landingOn(TileRules.blessingShrine) { r in r.hero.blessings = Array(ready.dropLast()) }
        _ = try one.apply(.confirmMovement)
        XCTAssertEqual(one.run.pendingChoice?.options, [ready.last!])

        var none = try landingOn(TileRules.blessingShrine) { r in r.hero.blessings = ready }
        let rng = none.run.rng
        let events = try none.apply(.confirmMovement)
        XCTAssertEqual(none.run.phase, .awaitingRoll)
        XCTAssertNil(none.run.pendingChoice)
        XCTAssertFalse(events.contains { if case .choiceOffered = $0 { return true }; return false })
        var a = none.run.rng, b = rng
        XCTAssertEqual(a.with(.rewards) { $0.next() }, b.with(.rewards) { $0.next() }, "nothing drawn")

        // Every offer over many seeds holds only ready blessings.
        for seed in UInt64(1)...UInt64(40) {
            var m = try landingOn(TileRules.blessingShrine, seed: seed)
            _ = try m.apply(.confirmMovement)
            for id in m.run.pendingChoice?.options ?? [] { XCTAssertTrue(ready.contains(id), "\(id), seed \(seed)") }
        }
    }

    // MARK: UT-TILE-04 — Smeltkroes

    func test_UT_TILE_04_theCrucibleOffersEveryValidOperation() throws {
        var m = try landingOn(TileRules.crucible)
        _ = try m.apply(.confirmMovement)
        XCTAssertEqual(m.run.pendingChoice, PendingChoice(kind: .crucible, tile: m.run.board.position))
        let legal = m.legalActions()
        let die = try XCTUnwrap(m.run.hero.dice.first).iid
        XCTAssertTrue(legal.contains(.engrave(die: die, face: 0)))
        XCTAssertTrue(legal.contains(.rearrange(die: die, faceA: 0, faceB: 5)))
        XCTAssertFalse(legal.contains(.rearrange(die: die, faceA: 5, faceB: 0)), "each pair once")
        XCTAssertTrue(legal.contains(.melt(die: die)))
        XCTAssertEqual(legal.last, .skipChoice)
        XCTAssertFalse(legal.contains(.engrave(die: DieIID(999), face: 0)))

        var engraved = m
        _ = try engraved.apply(.engrave(die: die, face: 2))
        XCTAssertEqual(engraved.run.hero.dice.first { $0.iid == die }!.engravings[2], 1)
        XCTAssertEqual(engraved.run.hero.engravingTokens, m.run.hero.engravingTokens, "free: no Graveerteken")
        XCTAssertEqual(engraved.run.phase, .awaitingRoll)

        var rearranged = m
        _ = try rearranged.apply(.rearrange(die: die, faceA: 0, faceB: 5))
        let faces = try ResolvedDie(rearranged.run.hero.dice.first { $0.iid == die }!, database: db)
        XCTAssertEqual(faces.rawValue(0), 6)
        XCTAssertEqual(faces.rawValue(5), 1)

        var melted = m
        XCTAssertEqual(try melted.apply(.melt(die: die)), [.dieMelted(die: die, gold: balance.economy.meltGold)])
        XCTAssertNil(melted.run.hero.dice.first { $0.iid == die })
        XCTAssertEqual(melted.run.hero.gold, m.run.hero.gold + balance.economy.meltGold)
        XCTAssertEqual(melted.run.stats.goldEarned, m.run.stats.goldEarned + balance.economy.meltGold)

        var skipped = m
        _ = try skipped.apply(.skipChoice)
        XCTAssertEqual(skipped.run.hero.dice, m.run.hero.dice)
    }

    /// F5-21: any die may be melted, also the last one in the Slagrij (the hero then strikes with the Vuist); an
    /// engraving at a cap is not offered.
    func test_UT_TILE_04_limitsAndTheLastDie() throws {
        var m = try landingOn(TileRules.crucible) { r in
            r.hero.dice = [r.hero.dice.first { $0.location == .row(0) }!]
            r.hero.dice[0].engravings = [0, 0, 0, 0, 0, self.balance.caps.engravingsPerDie]
        }
        _ = try m.apply(.confirmMovement)
        let die = m.run.hero.dice[0].iid
        XCTAssertFalse(m.legalActions().contains { if case .engrave = $0 { return true }; return false }, "engraving cap reached")
        _ = try m.apply(.melt(die: die))
        XCTAssertTrue(m.run.hero.dice.isEmpty)
        XCTAssertTrue(DiceLoadout(database: db, balance: balance).usesFist(m.run))
        XCTAssertEqual(m.legalActions(), [.rollMovement])
    }

    // MARK: UT-TILE-05 — Bloedpad

    func test_UT_TILE_05_theBloodPathStartsAFightWithAStageEnemy() throws {
        var m = try landingOn(TileRules.bloodPath)
        let events = try m.apply(.confirmMovement)
        let combat = try XCTUnwrap(m.run.combat)
        let pool = db.enemyPool(of: "stage.gravefields").filter(\.isReady).map(\.id)
        XCTAssertTrue(pool.contains(combat.enemy.id))
        XCTAssertEqual(combat.encounter, .normal)
        XCTAssertEqual(combat.cursor, .roundStart(1))
        XCTAssertEqual(events.last, .combatStarted(enemy: combat.enemy.id))
        XCTAssertEqual(m.run.phase, .combat)
        XCTAssertEqual(m.legalActions(), [.combatStep])

        // Board actions during a fight are illegal and change nothing.
        for action in [GameAction.rollMovement, .confirmMovement, .skipChoice, .finishCombat, .beginRun] {
            var copy = m
            XCTAssertThrowsError(try copy.apply(action)) {
                XCTAssertEqual($0 as? RunManager.Error, .illegalAction(action, phase: .combat))
            }
            XCTAssertEqual(copy.run, m.run)
        }

        let wonBefore = m.run.stats.combatsWon
        let fight = try playFight(&m)
        // 5.4-6: after `combatFinished` a won normal fight adds its gold and, with a drop, the offered choice (F5-32).
        let finished = try XCTUnwrap(fight.lastIndex { if case .combatFinished = $0 { return true }; return false })
        let outcome = try XCTUnwrap({ if case .combatFinished(let o) = fight[finished] { return o }; return nil }())
        XCTAssertNil(m.run.combat)
        switch outcome {
        case .victory:
            let after = Array(fight[(finished + 1)...])
            XCTAssertEqual(after.first.flatMap { if case .combatGold(let g) = $0 { return g }; return nil },
                           try RewardRules.normalCombatGold(floor: m.run.floor, stage: 1, balance: balance))
            if m.run.phase == .reward {
                XCTAssertEqual(after.count, 2)
                XCTAssertEqual(after.last, .rewardOffered(try XCTUnwrap(m.run.pendingReward)))
            } else {
                XCTAssertEqual(after.count, 1)
                XCTAssertEqual(m.run.phase, .awaitingRoll)
                XCTAssertEqual(m.legalActions(), [.rollMovement])
            }
            XCTAssertEqual(m.run.stats.combatsWon, wonBefore + 1)
        case .defeat:
            // Step 5.9 (F5-124): no reward; the run ends and is settled in the same step (`runEnded` last).
            XCTAssertEqual(finished, fight.count - 2, "a defeat gives no reward")
            if case .runEnded(let ending)? = fight.last { XCTAssertEqual(ending.outcome, .defeat) } else { XCTFail("\(fight.suffix(2))") }
            XCTAssertEqual(m.run.phase, .defeat)
            XCTAssertEqual(m.legalActions(), [])
        case .fled:
            XCTAssertEqual(finished, fight.count - 1, "fleeing gives no reward")
            XCTAssertEqual(m.run.phase, .awaitingRoll)
        }
    }

    /// F5-22: the enemy is drawn uniformly from the ready Stage pool, from stream `board` only.
    func test_UT_TILE_05_theEnemyIsDrawnFromStreamBoard() throws {
        var seen: [ContentID: Int] = [:]
        for seed in UInt64(1)...UInt64(200) {
            var m = try landingOn(TileRules.bloodPath, seed: seed)
            let before = m.run.rng
            _ = try m.apply(.confirmMovement)
            seen[m.run.combat!.enemy.id, default: 0] += 1
            for stream in RNGStream.allCases where stream != .board {
                var a = before, b = m.run.rng
                XCTAssertEqual(a.with(stream) { $0.next() }, b.with(stream) { $0.next() }, "\(stream) untouched, seed \(seed)")
            }
        }
        XCTAssertEqual(Set(seen.keys), Set(db.enemyPool(of: "stage.gravefields").filter(\.isReady).map(\.id)))
        for (id, n) in seen { XCTAssertGreaterThan(n, 25, "\(id): \(n) of 200") }
    }

    // MARK: SV-09/SV-10 — a fight on the board, saved and loaded after every action

    func test_SV_09_10_aFightOnTheBoardResumesIdentically() throws {
        var straight = try landingOn(TileRules.bloodPath, seed: 0x5310)
        var straightEvents = try straight.apply(.confirmMovement)
        straightEvents += try playFight(&straight)
        for _ in 0..<6 { if let a = straight.legalActions().first { straightEvents += try straight.apply(a) } }

        var m = try landingOn(TileRules.bloodPath, seed: 0x5310)
        var events: [RunEvent] = []
        var saves = 0
        while events.count < straightEvents.count, let a = m.legalActions().first {
            events += try m.apply(a, savingTo: manager())
            let (resumed, notes) = try XCTUnwrap(try RunManager.resume(
                from: SaveManager(directory: dir.appendingPathComponent("saves"), appVersion: "test"),
                database: try PackLoader.load(profile: .expanded).database, balance: try BalanceConfig.load(profile: .expanded)))
            XCTAssertEqual(notes, [])
            XCTAssertEqual(try JSONValue.encode(resumed.run).canonicalString(), try JSONValue.encode(m.run).canonicalString())
            m = resumed
            saves += 1
        }
        XCTAssertEqual(events, straightEvents)
        XCTAssertEqual(m.run, straight.run)
        XCTAssertGreaterThan(saves, 4, "every round of the fight was a save point")
    }

    // MARK: Failure scenarios

    /// `SaveFailed` while finishing a fight: the step stays committed in memory, retrying the save gives the same run,
    /// and the step is not repeated (F4-75, F4-76).
    func test_finishingAFightWithAFailedSaveIsRetriedWithoutRepeating() throws {
        var m = try landingOn(TileRules.bloodPath, seed: 0x5311)
        _ = try m.apply(.confirmMovement, savingTo: manager())
        while m.legalActions() != [.finishCombat], let a = m.legalActions().first { _ = try m.apply(a, savingTo: manager()) }
        for step in SaveManager.WriteStep.allCases {
            var copy = m
            var failing = manager()
            failing.faultInjection = { if $0 == step { throw CocoaError(.fileWriteUnknown) } }
            // The step's events: `combatFinished`, then for this won normal fight its gold and the offered reward (5.4-6).
            var reference = m
            let expected = try reference.apply(.finishCombat)
            XCTAssertEqual(expected.count, 3, "combatFinished, combatGold, rewardOffered")
            XCTAssertThrowsError(try copy.apply(.finishCombat, savingTo: failing)) {
                XCTAssertEqual(($0 as? RunManager.SaveFailed)?.events, expected, "\(step)")
            }
            XCTAssertEqual(copy.run, reference.run, "\(step): the same reward, drawn once")
            XCTAssertNil(copy.run.combat, "\(step): committed in memory")
            XCTAssertTrue(copy.hasUnsavedState)
            XCTAssertFalse(copy.legalActions().contains(.finishCombat), "\(step): not repeated")
            // On disk: the ended fight or the finished run; finishing the former gives the latter.
            var (loaded, _) = try XCTUnwrap(try RunManager.resume(from: manager(), database: db, balance: balance))
            if loaded.run.combat != nil { _ = try loaded.apply(.finishCombat) }
            XCTAssertEqual(loaded.run, copy.run, "\(step)")
            try copy.persist(to: manager())
            XCTAssertFalse(copy.hasUnsavedState)
            let again = try XCTUnwrap(try manager().load(RunState.self, from: "active_run.json", database: db, balance: balance))
            XCTAssertEqual(again.document, copy.run, "\(step)")
            try m.persist(to: manager())   // back to the ended fight for the next write step
        }
    }

    /// A crash at every write step of the landing on a Bloedpad: the save holds the preview or the started fight;
    /// confirming again from the preview starts exactly the same fight.
    func test_aCrashWhileLandingOnABloodPathRepeatsToTheSameFight() throws {
        let start = try landingOn(TileRules.bloodPath, seed: 0x5312)
        var reference = start
        _ = try reference.apply(.confirmMovement)
        for step in SaveManager.WriteStep.allCases {
            let sub = "crash-\(step)"
            var m = start
            try m.persist(to: manager(sub))
            var failing = manager(sub)
            failing.faultInjection = { if $0 == step { throw CocoaError(.fileWriteUnknown) } }
            XCTAssertThrowsError(try m.apply(.confirmMovement, savingTo: failing))
            var (loaded, _) = try XCTUnwrap(try RunManager.resume(from: manager(sub), database: db, balance: balance))
            if loaded.run.phase == .movementPreview {
                XCTAssertEqual(loaded.run, start.run, "\(step)")
                _ = try loaded.apply(.confirmMovement)
            }
            XCTAssertEqual(loaded.run, reference.run, "\(step)")
        }
    }

    // MARK: SV-29 (step 5.3) — choice invariants

    func test_choiceInvariantsAndContentChecks() throws {
        var m = try landingOn(TileRules.blessingShrine)
        _ = try m.apply(.confirmMovement)
        let ok = m.run
        XCTAssertEqual(ok.invariantViolations() + ok.contentViolations(database: db, balance: balance), [])
        var noChoice = ok; noChoice.pendingChoice = nil
        XCTAssertFalse(noChoice.invariantViolations().isEmpty)
        var outside = ok; outside.phase = .awaitingRoll
        XCTAssertFalse(outside.invariantViolations().isEmpty)
        var empty = ok; empty.pendingChoice!.options = []
        XCTAssertFalse(empty.invariantViolations().isEmpty)
        var twice = ok; twice.pendingChoice!.options = ["bless.sun", "bless.sun"]
        XCTAssertFalse(twice.invariantViolations().isEmpty)
        var stub = ok; stub.pendingChoice!.options = ["bless.balance"]   // a stub blessing (bless.gate is ready since F5-136)
        XCTAssertFalse(stub.contentViolations(database: db, balance: balance).isEmpty, "a stub is never an option")
        var owned = ok; owned.hero.blessings = [ok.pendingChoice!.options[0]]
        XCTAssertFalse(owned.contentViolations(database: db, balance: balance).isEmpty)
        var wrongTile = ok; wrongTile.pendingChoice!.kind = .crucible; wrongTile.pendingChoice!.options = []
        XCTAssertFalse(wrongTile.contentViolations(database: db, balance: balance).isEmpty)
        XCTAssertThrowsError(try runManager(stub))
    }

    /// Issue #28 (step 5.5-4a, F5-72): a saved blessing choice is never refused because the current BalanceConfig has a
    /// lower `blessingChoiceCount`: loading recomputes nothing (as F5-34, F5-63). The limit still holds when a choice is
    /// drawn, and every check that does not depend on the balance still refuses.
    func test_SV_29_aBalanceChangeNeverRefusesASavedBlessingChoice() throws {
        var m = try landingOn(TileRules.blessingShrine)
        _ = try m.apply(.confirmMovement)
        let ok = m.run
        XCTAssertEqual(ok.pendingChoice?.options.count, 3)
        let save = manager()
        try save.save(ok, as: "active_run.json")
        for count in [2, 1] {
            let lower = try balance.with { $0.structure.blessingChoiceCount = count }
            XCTAssertEqual(ok.invariantViolations() + ok.contentViolations(database: db, balance: lower), [], "\(count)")
            let loaded = try XCTUnwrap(try save.load(RunState.self, from: "active_run.json", database: db, balance: lower), "\(count)")
            XCTAssertEqual(loaded.document, ok, "\(count): the choice is kept as saved")
            XCTAssertEqual(loaded.source, .primary, "\(count)")
            XCTAssertEqual(loaded.notes, [.balanceHashChanged(saved: balance.hash, current: lower.hash)], "\(count)")
            let (resumed, _) = try XCTUnwrap(try RunManager.resume(from: save, database: db, balance: lower))
            XCTAssertEqual(resumed.legalActions(), m.legalActions(), "\(count): the same three options can be chosen")

            // The checks that do not depend on the balance still refuse.
            var empty = ok; empty.pendingChoice!.options = []
            var twice = ok; twice.pendingChoice!.options = ["bless.sun", "bless.sun"]
            var stub = ok; stub.pendingChoice!.options = ["bless.balance"]   // a stub blessing (bless.gate is ready since F5-136)
            var owned = ok; owned.hero.blessings = [ok.pendingChoice!.options[0]]
            var wrongTile = ok; wrongTile.pendingChoice!.kind = .crucible; wrongTile.pendingChoice!.options = []
            var outside = ok; outside.phase = .awaitingRoll
            for (label, bad) in [("empty", empty), ("twice", twice), ("stub", stub), ("owned", owned), ("wrong tile", wrongTile), ("outside", outside)] {
                XCTAssertFalse((bad.invariantViolations() + bad.contentViolations(database: db, balance: lower)).isEmpty, "\(count) \(label)")
            }

            // A new choice is still drawn with the limit of the BalanceConfig.
            var landing = try landingOn(TileRules.blessingShrine)
            landing = try RunManager(run: landing.run, database: db, balance: lower)
            _ = try landing.apply(.confirmMovement)
            XCTAssertEqual(landing.run.pendingChoice?.options.count, count, "\(count)")
        }
        // A save with more options than the BalanceConfig would ever draw, but otherwise valid, loads as saved too.
        var four = ok
        let extra = try XCTUnwrap(db.all(.bless).filter { $0.isReady && $0.requires.isSubset(of: ok.ruleset.flags) }
            .map(\.id).sorted { $0.rawValue < $1.rawValue }.first { !ok.pendingChoice!.options.contains($0) && !ok.hero.blessings.contains($0) })
        four.pendingChoice!.options.append(extra)
        XCTAssertEqual(four.invariantViolations() + four.contentViolations(database: db, balance: balance), [])
    }
}
