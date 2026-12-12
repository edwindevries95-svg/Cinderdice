import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.9: the end of a run (F5-03, F5-07, F5-08, F5-12, F5-124). UT-RUN-03..08: the last Poort and the boss
/// transition (effects and order, exact landing = passage), its edge cases, victory and defeat with the settlement,
/// the run score, giving up, the v2 copy, crashes during the transition and the new invariants. Everything is written
/// in temporary directories only.
final class RunEndTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }
    var last: Int { balance.structure.floorsPerStage }
    let saveName = "active_run.json"

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-end-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func runManager(_ run: RunState) throws -> RunManager { try RunManager(run: run, database: db, balance: balance) }

    func violations(_ run: RunState) -> [String] { run.invariantViolations() + run.contentViolations(database: db, balance: balance) }

    func maxHP(_ run: RunState) -> Int { StatModifierStack(database: db, balance: balance).hero(run).combatStats.maxHP }

    var boss: ContentID { db["stage.gravefields"]!.stageData!.boss }

    /// A run with a generated board in phase `awaitingRoll` on `floor`, as after the earlier floors, without beacons
    /// (so passing tiles gives no gold).
    func boardRun(floor: Int, seed: UInt64 = 0x59_0001) throws -> RunState {
        var m = try runManager(try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                                     stage: "stage.gravefields", meta: .empty, database: db, balance: balance))
        _ = try m.apply(.beginRun)
        var run = m.run
        run.floor = floor
        run.stats.floorsCleared = floor - 1
        run.hero.combatSlots = DiceLoadout(database: db, balance: balance).combatSlots(onFloor: floor)
        run.board.beacons = []
        XCTAssertEqual(violations(run), [])
        return run
    }

    /// `run` after its movement roll, placed so that the walk reaches de Poort with `left` steps to spare (0: exactly).
    func previewing(_ run: RunState, left: Int) throws -> RunManager {
        var m = try runManager(run)
        _ = try m.apply(.rollMovement)
        var r = m.run
        let total = r.pendingMove!.roll.movementTotal
        precondition(left < total, "the roll must be longer than the steps left")
        r.board.position = balance.structure.boardSize - total + left
        return try runManager(r)
    }

    /// The first ready enemy of Stage 1 (in ID order) that cannot flee.
    func stageEnemy() throws -> ContentID {
        try XCTUnwrap(db.definitions.keys.sorted().first { id in
            guard let def = db[id], def.isReady, let data = def.enemyData else { return false }
            return data.stages.contains("stage.gravefields") && !data.traits.contains("trait.flee")
        })
    }

    /// A hero who loses every fight: ATK at its floor, 1 HP, no potion.
    func weak(_ run: inout RunState) {
        run.hero.statGainsMilli["atk"] = -1_000_000
        run.hero.hp = 1
        run.hero.potionCharges = 0
    }

    /// Plays the fight to its end (combat steps; at a decision `skip` when offered, else the first option).
    func playFight(_ m: inout RunManager) throws {
        var steps = 0
        while m.legalActions() != [.finishCombat] {
            let legal = m.legalActions()
            let action = legal.contains(.combatStep) ? .combatStep
                : legal.first { $0 == .combatDecide(option: "skip") } ?? legal[0]
            _ = try m.apply(action)
            steps += 1
            if steps > 600 { return XCTFail("the fight does not end") }
        }
    }

    // MARK: UT-RUN-03 — the last Poort and the boss transition (F5-07, F5-12)

    /// The move to the last Poort, with steps left: position 0, the steps lapse, floor stays, floorsCleared = 10; then the
    /// potion charge, the heal, the boss fight on `roundStart(1)` with the shadow bonus; no gold; nothing drawn; the
    /// exact event order; an exact landing gives the same state and order, without gold either.
    func test_UT_RUN_03_theLastPoortStartsTheBossFight() throws {
        var base = try boardRun(floor: last)
        base.hero.potionCharges = 0
        base.hero.hp = maxHP(base) / 2
        base.hero.gold = 77
        let rolled = try previewing(base, left: 0)
        let total = rolled.run.pendingMove!.roll.movementTotal
        var results: [(RunState, [RunEvent])] = []
        for left in [0, 1, total - 1] {
            var m = try previewing(base, left: left)
            XCTAssertEqual(m.legalActions(), [.confirmMovement], "left \(left)")
            let before = m.run
            let events = try m.apply(.confirmMovement)
            let run = m.run
            XCTAssertEqual(run.board.position, 0, "left \(left)")
            XCTAssertEqual(run.floor, last)
            XCTAssertEqual(run.stats.floorsCleared, last)
            XCTAssertEqual(run.hero.gold, 77, "the last Poort gives no gold (F5-07, F5-12)")
            XCTAssertEqual(run.stats.goldEarned, before.stats.goldEarned)
            XCTAssertEqual(run.hero.potionCharges, 1)
            let heal = Int((Double(maxHP(before)) * balance.combat.gateHealPct).rounded(.toNearestOrAwayFromZero))
            XCTAssertEqual(run.hero.hp, before.hero.hp + heal)
            XCTAssertEqual(run.phase, .combat)
            XCTAssertEqual(run.combat?.encounter, .boss)
            XCTAssertEqual(run.combat?.enemy.id, boss)
            XCTAssertEqual(run.combat?.cursor, .roundStart(1))
            XCTAssertEqual(run.rng, before.rng, "the transition draws nothing")
            XCTAssertEqual(run.board.tiles, before.board.tiles, "no new board")
            XCTAssertEqual(run.hero.combatSlots, before.hero.combatSlots, "no slot growth")
            XCTAssertNil(run.pendingMove)
            XCTAssertEqual(run.turn, before.turn + 1)
            // The exact order: movement stopped → potion charge → heal → boss fight started.
            XCTAssertEqual(Array(events.suffix(4)), [
                .movement(.completedFloor(last)), .movement(.stoppedAtFinalGate(droppedSteps: left)),
                .finalGatePassed(potionCharges: 1, healed: heal), .combatStarted(enemy: boss),
            ], "left \(left)")
            XCTAssertEqual(events.count, 4 + (total - left - 1), "only the passed tiles before")
            XCTAssertEqual(violations(run), [])
            results.append((run, events))
        }
        // Exact landing (F5-12) and a passage give the same state.
        XCTAssertEqual(results[0].0, results[1].0)
        XCTAssertEqual(results[0].0, results[2].0)
    }

    /// The boss is built with the shadows still on the board (EnemyFactory, D21); without shadows it is weaker.
    func test_UT_RUN_03_theShadowsOnTheBoardStrengthenTheBoss() throws {
        var base = try boardRun(floor: last)
        let bloodPaths = base.board.tiles.indices.filter { base.board.tiles[$0] == TileRules.bloodPath }
        XCTAssertGreaterThanOrEqual(bloodPaths.count, 2)
        var hp: [Int] = []
        for shadows in [0, 2] {
            base.board.shadows = Array(bloodPaths.prefix(shadows))
            var m = try previewing(base, left: 0)
            _ = try m.apply(.confirmMovement)
            let expected = try EnemyFactory(database: db, balance: balance)
                .make(boss, encounter: .boss, floor: last, stage: "stage.gravefields", shadows: shadows, ruleset: base.ruleset)
            XCTAssertEqual(m.run.combat?.enemySide.stats, expected.stats, "\(shadows) shadows")
            hp.append(try XCTUnwrap(m.run.combat?.enemy.hp))
        }
        XCTAssertGreaterThan(hp[1], hp[0])
    }

    // MARK: UT-RUN-04 — edge cases of the transition

    /// A full potion capacity gets no charge; full HP gets no heal; HP so low that the heal is the whole 10 %.
    func test_UT_RUN_04_edgeCasesOfTheTransition() throws {
        var base = try boardRun(floor: last)
        let full = maxHP(base)
        let heal = Int((Double(full) * balance.combat.gateHealPct).rounded(.toNearestOrAwayFromZero))
        for (charges, hp, expectedCharge, expectedHeal) in [(base.hero.potionCapacity, full, 0, 0), (0, 1, 1, heal),
                                                           (base.hero.potionCapacity, full - 1, 0, 1)] {
            base.hero.potionCharges = charges
            base.hero.hp = hp
            var m = try previewing(base, left: 1)
            let events = try m.apply(.confirmMovement)
            XCTAssertTrue(events.contains(.finalGatePassed(potionCharges: expectedCharge, healed: expectedHeal)),
                          "charges \(charges), hp \(hp): \(events)")
            XCTAssertEqual(m.run.hero.potionCharges, min(charges + 1, base.hero.potionCapacity))
            XCTAssertEqual(m.run.hero.hp, hp + expectedHeal)
            XCTAssertLessThanOrEqual(m.run.hero.hp, full)
        }
    }

    // MARK: UT-RUN-05 — victory, defeat and the settlement (BALANCING §9.2)

    /// A won boss fight ends the run: phase `victory`, no reward and no draw, the settlement in the same step (Stage 1:
    /// 10 floors × 5 + boss 100 Sintels, 5 scherven, on top of what was pending); nothing is legal any more.
    func test_UT_RUN_05_aWonBossFightWinsTheRun() throws {
        var base = try boardRun(floor: last)
        base.hero.statGainsMilli["atk"] = 400_000
        base.hero.statGainsMilli["maxHP"] = 2_000_000
        base.hero.hp = maxHP(base)
        base.counters.pendingEmbers = 10
        base.counters.pendingShards = 2
        var m = try previewing(base, left: 0)
        _ = try m.apply(.confirmMovement)
        try playFight(&m)
        XCTAssertEqual(m.run.combat?.cursor, .ended(.victory))
        let before = m.run
        let events = try m.apply(.finishCombat)
        XCTAssertEqual(m.run.phase, .victory)
        XCTAssertTrue(m.run.isEnded)
        XCTAssertNil(m.run.combat)
        XCTAssertNil(m.run.pendingReward, "no drops at the end of a run")
        XCTAssertEqual(m.run.rng, before.rng, "the end draws nothing")
        XCTAssertEqual(m.run.hero.gold, before.hero.gold)
        XCTAssertEqual(m.legalActions(), [])
        let settlement = RunSettlement(floorsReached: last, bossDefeated: true, embers: 150, shards: 5,
                                       pendingEmbers: 160, pendingShards: 7)
        let score = RunScore.score(m.run, outcome: .victory, database: db, balance: balance)
        XCTAssertEqual(events, [.combatFinished(.victory), .runEnded(RunEnding(outcome: .victory, settlement: settlement, score: score))])
        XCTAssertEqual(m.run.counters.pendingEmbers, 160)
        XCTAssertEqual(m.run.counters.pendingShards, 7)
        XCTAssertEqual(violations(m.run), [])
        XCTAssertGreaterThanOrEqual(score, 1000 + last * 100, "the boss and the floors count")
    }

    /// A lost fight on floor 6 ends the run with 6 × 5 Sintels; a lost boss fight with 10 × 5 and no boss part.
    func test_UT_RUN_05_aDefeatEndsAndSettlesTheRun() throws {
        for floor in [6, last] {
            var base = try boardRun(floor: floor)
            weak(&base)
            var m: RunManager
            if floor == last {
                m = try previewing(base, left: 0)
                _ = try m.apply(.confirmMovement)
                m = try { var r = m.run; weak(&r); return try runManager(r) }()
            } else {
                let enemy = try stageEnemy()
                try EnemyFactory(database: db, balance: balance).start(&base, enemy: enemy, encounter: .normal)
                m = try runManager(base)
            }
            try playFight(&m)
            guard m.run.combat?.cursor == .ended(.defeat) else { return XCTFail("floor \(floor): the hero should lose") }
            let events = try m.apply(.finishCombat)
            XCTAssertEqual(m.run.phase, .defeat, "floor \(floor)")
            XCTAssertEqual(m.legalActions(), [])
            guard case .runEnded(let ending)? = events.last else { return XCTFail("floor \(floor): \(events)") }
            XCTAssertEqual(ending.outcome, .defeat)
            XCTAssertEqual(ending.settlement, RunSettlement(floorsReached: floor, bossDefeated: false, embers: floor * 5,
                                                            shards: 0, pendingEmbers: floor * 5, pendingShards: 0))
            XCTAssertEqual(m.run.counters.pendingEmbers, floor * 5)
        }
    }

    /// The settlement's formula on its own: the Stage factor, the boss part, the ascension bonus on all pending Sintels,
    /// rounded once (half away from zero); scherven without bonus.
    func test_UT_RUN_05_theSettlementFormula() throws {
        var run = try boardRun(floor: 7)
        run.counters.pendingEmbers = 10
        run.counters.pendingShards = 1
        func settle(_ outcome: RunOutcome, ascension: Int = 0) throws -> RunSettlement {
            var r = run
            r.ruleset.ascension = ascension
            return try RunSettlementRules.settle(r, outcome: outcome, database: db, balance: balance)
        }
        XCTAssertEqual(try settle(.defeat), RunSettlement(floorsReached: 7, bossDefeated: false, embers: 35, shards: 0,
                                                          pendingEmbers: 45, pendingShards: 1))
        XCTAssertEqual(try settle(.abandoned), try settle(.defeat), "giving up settles like a defeat")
        XCTAssertEqual(try settle(.victory), RunSettlement(floorsReached: 7, bossDefeated: true, embers: 135, shards: 5,
                                                           pendingEmbers: 145, pendingShards: 6))
        // Ascension 3: (10 + 35) × 1,3 = 58,5 → 59; scherven get no bonus.
        XCTAssertEqual(try settle(.defeat, ascension: 3), RunSettlement(floorsReached: 7, bossDefeated: false, embers: 49,
                                                                        shards: 0, pendingEmbers: 59, pendingShards: 1))
    }

    // MARK: UT-RUN-06 — the run score (GAME_DESIGN §9.3)

    func test_UT_RUN_06_theRunScore() throws {
        var run = try boardRun(floor: 8)
        run.stats.floorsCleared = 7
        run.stats.combatsWon = 12
        run.stats.highestStrike = 34
        run.board.beacons = [2, 5, 9]
        run.hero.hp = maxHP(run)
        let parts = RunScore.parts(run, outcome: .defeat, database: db, balance: balance)
        XCTAssertEqual(parts, RunScore.Parts(floors: 700, kills: 120, beacons: 75, boss: 0, hp: 200, strike: 3))
        XCTAssertEqual(RunScore.score(run, outcome: .defeat, database: db, balance: balance), 1098)
        XCTAssertEqual(RunScore.score(run, outcome: .victory, database: db, balance: balance), 2098)
        run.stats.highestStrike = 35
        run.hero.hp = 0
        XCTAssertEqual(RunScore.parts(run, outcome: .defeat, database: db, balance: balance).strike, 4, "÷ 10 rounded")
        XCTAssertEqual(RunScore.parts(run, outcome: .defeat, database: db, balance: balance).hp, 0)
        run.hero.hp = maxHP(run) / 3
        XCTAssertEqual(RunScore.parts(run, outcome: .defeat, database: db, balance: balance).hp, run.hero.hp * 200 / maxHP(run),
                       "⌊HP% × 2⌋")
        // × (1 + 0,1 × ascension), rounded: 899 + … at ascension 3.
        var ascended = run
        ascended.ruleset.ascension = 3
        let plain = RunScore.parts(run, outcome: .defeat, database: db, balance: balance).subtotal
        XCTAssertEqual(RunScore.score(ascended, outcome: .defeat, database: db, balance: balance), (plain * 1300 + 500) / 1000)
    }

    // MARK: UT-RUN-07 — giving up (F5-124 B-5)

    /// Giving up in every kind of phase: phase `defeat`, nothing pending, the settlement of a defeat (outcome
    /// `abandoned`), nothing drawn; not in `legalActions()`; a second time is refused and changes nothing.
    func test_UT_RUN_07_givingUpEndsTheRun() throws {
        let base = try boardRun(floor: 4)
        var inFight = base
        let enemy = try stageEnemy()
        try EnemyFactory(database: db, balance: balance).start(&inFight, enemy: enemy, encounter: .normal)
        let previewed = try previewing(base, left: 0).run
        for (label, run) in [("awaitingRoll", base), ("combat", inFight), ("movementPreview", previewed)] {
            var m = try runManager(run)
            XCTAssertFalse(m.legalActions().isEmpty, label)
            let events = try m.abandon()
            XCTAssertEqual(m.run.phase, .defeat, label)
            XCTAssertNil(m.run.combat, label)
            XCTAssertNil(m.run.pendingMove, label)
            XCTAssertEqual(m.run.rng, run.rng, "\(label): nothing drawn")
            XCTAssertEqual(m.legalActions(), [], label)
            guard case .runEnded(let ending)? = events.first, events.count == 1 else { return XCTFail("\(label): \(events)") }
            XCTAssertEqual(ending.outcome, .abandoned)
            XCTAssertEqual(ending.settlement.embers, 4 * 5)
            XCTAssertEqual(violations(m.run), [], label)
            let ended = m.run
            XCTAssertThrowsError(try m.abandon(), label) {
                XCTAssertEqual($0 as? RunManager.Error, .runHasEnded(phase: .defeat))
            }
            XCTAssertEqual(m.run, ended, label)
        }
    }

    /// Giving up with a save: the ended run is on disk and loads as it was.
    func test_UT_RUN_07_givingUpIsSaved() throws {
        var m = try runManager(try boardRun(floor: 3))
        let saves = manager("abandon")
        _ = try m.abandon(savingTo: saves, as: saveName)
        XCTAssertFalse(m.hasUnsavedState)
        let loaded = try XCTUnwrap(try saves.load(RunState.self, from: saveName, database: db, balance: balance))
        XCTAssertEqual(loaded.document, m.run)
        XCTAssertEqual(m.lastCopyRemoval, SaveManager.PreservedOriginalRemoval.none, "no copy to remove")
    }

    // MARK: UT-RUN-08 — the v2 copy (F5-08), crashes in the transition, invariants

    /// A v2 file as the primary save; loading migrates it and keeps the copy.
    func migratedV2(_ sub: String) throws -> (SaveManager, RunManager) {
        let m = manager(sub)
        try FileManager.default.createDirectory(at: m.directory, withIntermediateDirectories: true)
        let data = try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/saves/run_v2.json", withExtension: nil)))
        try data.write(to: m.url(saveName))
        let (resumed, _) = try XCTUnwrap(try RunManager.resume(from: m, name: saveName, database: db, balance: balance))
        XCTAssertTrue(FileManager.default.fileExists(atPath: m.preservedOriginalURL(saveName, version: 2).path))
        return (m, resumed)
    }

    /// After the end state was saved, the copy of the same run goes; a step that does not end the run keeps it.
    func test_UT_RUN_08_theEndRemovesTheV2Copy() throws {
        var (saves, resumed) = try migratedV2("remove")
        let copy = saves.preservedOriginalURL(saveName, version: 2)
        if let action = resumed.legalActions().first, action != .finishCombat {
            _ = try resumed.apply(action, savingTo: saves, as: saveName)
            XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path), "the run goes on: the copy stays")
            XCTAssertNil(resumed.lastCopyRemoval)
        }
        _ = try resumed.abandon(savingTo: saves, as: saveName)
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertEqual(resumed.lastCopyRemoval, .removed(file: "\(saveName).v2"))
    }

    /// A copy of another run stays; a failed save of the end state keeps the copy.
    func test_UT_RUN_08_theCopyStaysForAnotherRunOrAFailedSave() throws {
        var (saves, resumed) = try migratedV2("other")
        let copy = saves.preservedOriginalURL(saveName, version: 2)
        var payload = try SaveEnvelope.parse(try Data(contentsOf: copy)).payload
        payload["runID"] = .string(UUID().uuidString)
        let other = SaveEnvelope(kind: .run, schemaVersion: 2, appVersion: "0.2.0", contentHash: nil,
                                 savedAt: SaveManager.timestamp(SaveFixtures.savedAt), payload: payload).data
        try other.write(to: copy)
        _ = try resumed.abandon(savingTo: saves, as: saveName)
        XCTAssertEqual(try Data(contentsOf: copy), other)
        XCTAssertEqual(resumed.lastCopyRemoval, .kept(file: "\(saveName).v2", reason: "the copy belongs to another run"))

        var (failing, again) = try migratedV2("failed")
        failing.faultInjection = { if $0 == .wroteTemporary { throw CocoaError(.fileWriteUnknown) } }
        XCTAssertThrowsError(try again.abandon(savingTo: failing, as: saveName)) { XCTAssertTrue($0 is RunManager.SaveFailed) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: failing.preservedOriginalURL(saveName, version: 2).path))
        XCTAssertTrue(again.hasUnsavedState)
    }

    /// A crash at every write step of the transition: the run loads either before the move or at the start of the boss
    /// fight, never in between; going on gives the uninterrupted run. Saving and loading at the transition changes nothing.
    func test_UT_RUN_08_aCrashDuringTheTransition() throws {
        let start = try previewing(try boardRun(floor: last), left: 1)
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
        let saves = manager("transition")
        try reference.persist(to: saves)
        let (resumed, _) = try XCTUnwrap(try RunManager.resume(from: saves, database: db, balance: balance))
        XCTAssertEqual(resumed.run, reference.run)
        XCTAssertEqual(resumed.legalActions(), reference.legalActions())
    }

    /// The invariants of F5-07: floorsCleared ≤ floor; all floors cleared only in the boss fight or an end state.
    func test_UT_RUN_08_theInvariantsOfTheEnd() throws {
        var run = try boardRun(floor: 4)
        run.stats.floorsCleared = 5
        XCTAssertTrue(run.invariantViolations().contains("floorsCleared 5 > floor 4"))
        var tenth = try boardRun(floor: last)
        tenth.stats.floorsCleared = last
        XCTAssertTrue(violations(tenth).contains { $0.contains("outside the boss fight") }, "\(violations(tenth))")
        var m = try previewing(try boardRun(floor: last), left: 0)
        _ = try m.apply(.confirmMovement)
        XCTAssertEqual(violations(m.run), [], "in the boss fight")
        _ = try m.abandon()
        XCTAssertEqual(violations(m.run), [], "in an end state")
    }
}
