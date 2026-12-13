import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.2: RunManager, `legalActions()`, savegame v3, the v2 → v3 migration and the kept v2 original.
/// UT-RUN-01/02, DT-01/04 on the board, SV-26..29 (F5-05, F5-08, F5-10, F5-14..16). Everything is written in temporary
/// directories only.
final class RunManagerTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-run-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves", migrations: MigrationRegistry = .production) -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", migrations: migrations,
                    clock: { SaveFixtures.savedAt })
    }

    func newRun(seed: UInt64 = 0x52_0001) throws -> RunState {
        try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded, stage: "stage.gravefields",
                              meta: .empty, database: db, balance: balance)
    }

    func runManager(_ run: RunState) throws -> RunManager { try RunManager(run: run, database: db, balance: balance) }

    func json(_ run: RunState) throws -> String { try JSONValue.encode(run).canonicalString() }

    func bundled(_ path: String) throws -> Data {
        try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/\(path)", withExtension: nil), path))
    }

    /// A save file of `run` in schema v2 (a run from before step 5.2: no v3 field is set).
    func v2Bytes(_ run: RunState) throws -> Data {
        XCTAssertNil(run.board.shopIndex)
        XCTAssertNil(run.pendingMove)
        var payload = try JSONValue.encode(run)
        payload["schemaVersion"] = 2
        return SaveEnvelope(kind: .run, schemaVersion: 2, appVersion: "0.2.0", contentHash: run.contentHash,
                            savedAt: SaveManager.timestamp(SaveFixtures.savedAt), payload: payload).data
    }

    /// Plays `count` legal actions, always the first legal one.
    @discardableResult
    func play(_ m: inout RunManager, _ count: Int, saving: SaveManager? = nil) throws -> [GameAction] {
        var done: [GameAction] = []
        for _ in 0..<count {
            guard let action = m.legalActions().first else { break }
            if let saving { _ = try m.apply(action, savingTo: saving) } else { _ = try m.apply(action) }
            done.append(action)
        }
        return done
    }

    // MARK: UT-RUN-01 — the state machine of the board

    func test_UT_RUN_01_stateMachine() throws {
        var m = try runManager(try newRun())
        XCTAssertEqual(m.run.phase, .awaitingRoll)
        XCTAssertFalse(m.run.board.isGenerated)
        XCTAssertEqual(m.legalActions(), [.beginRun])

        let begin = try m.apply(.beginRun)
        let shop = try XCTUnwrap(m.run.board.shopIndex)
        XCTAssertEqual(begin, [.boardGenerated(shopIndex: shop)])
        XCTAssertEqual(m.run.board.tiles.count, balance.structure.boardSize)
        XCTAssertEqual(m.run.board.position, 0)
        XCTAssertEqual(m.legalActions(), [.rollMovement])

        let rolled = try m.apply(.rollMovement)
        XCTAssertEqual(m.run.phase, .movementPreview)
        let total = try XCTUnwrap(m.run.pendingMove).roll.movementTotal
        XCTAssertEqual(rolled, [.movementRolled(total: total)])
        XCTAssertEqual(m.legalActions(), [.confirmMovement])

        let moved = try m.apply(.confirmMovement)
        XCTAssertNil(m.run.pendingMove)
        XCTAssertEqual(m.run.board.position, total)
        XCTAssertEqual(m.run.turn, 1)
        XCTAssertTrue(moved.contains(.tileReached(index: total, tile: m.run.board.tiles[total])), "\(moved)")
        // The landing tile decides the next phase (step 5.3): a fight, a choice, or back to the roll.
        switch m.run.board.tiles[total] {
        case TileRules.bloodPath: XCTAssertEqual(m.run.phase, .combat); XCTAssertEqual(m.legalActions(), [.combatStep])
        case TileRules.crucible: XCTAssertEqual(m.run.phase, .choice); XCTAssertEqual(m.legalActions().last, .skipChoice)
        case TileRules.blessingShrine: XCTAssertEqual(m.run.phase, .choice); XCTAssertEqual(m.legalActions().last, .skipChoice)
        case ShadowDuelRules.duelRing: XCTAssertEqual(m.run.phase, .combat); XCTAssertEqual(m.legalActions(), [.combatStep])
        default: XCTAssertEqual(m.run.phase, .awaitingRoll); XCTAssertEqual(m.legalActions(), [.rollMovement])
        }

        // Phases the board does not play yet (fights run through CombatSession until step 5.3).
        for phase in [RunPhase.victory, .defeat] {
            var r = m.run
            r.phase = phase
            r.combat = nil   // a landing fight (Bloedpad, Duelkring) is not part of these phases
            XCTAssertEqual(try runManager(r).legalActions(), [], "\(phase)")
        }
    }

    /// De Poort below the last floor: floor completed, per-floor budgets ended, board refreshed, the Smous stays.
    func test_UT_RUN_01_aFloorIsCompletedAtThePoort() throws {
        var m = try runManager(try newRun())
        try play(&m, 1)
        var r = m.run
        r.floor = 3
        r.board.position = 23
        r.stats.floorsCleared = 2
        r.counters.resources.goldFromTriggersThisFloor = 12
        r.counters.resources.statStepsThisFloor = ["bless.ember": 1]
        m = try runManager(r)
        let tilesBefore = m.run.board.tiles
        _ = try m.apply(.rollMovement)
        let total = m.run.pendingMove!.roll.movementTotal
        let events = try m.apply(.confirmMovement)
        XCTAssertEqual(m.run.floor, 4)
        XCTAssertEqual(m.run.stats.floorsCleared, 3)
        XCTAssertEqual(m.run.counters.resources.goldFromTriggersThisFloor, 0)
        XCTAssertEqual(m.run.counters.resources.statStepsThisFloor, [:])
        XCTAssertEqual(m.run.board.position, total - 1)
        XCTAssertEqual(m.run.board.shopIndex, r.board.shopIndex)
        guard let i = events.firstIndex(of: .movement(.completedFloor(3))), case .newFloor(4, let redrawn) = events[i + 1] else {
            return XCTFail("\(events)")
        }
        for index in 0..<24 where !redrawn.contains(index) { XCTAssertEqual(m.run.board.tiles[index], tilesBefore[index]) }
        XCTAssertTrue(events.contains(.tileReached(index: total - 1, tile: m.run.board.tiles[total - 1])), "\(events)")
    }

    /// Since step 5.9 the last floor's Poort is a legal move: it leads to the boss fight (details in `RunEndTests`).
    func test_UT_RUN_01_theLastPoortLeadsToTheBoss() throws {
        var m = try runManager(try newRun())
        try play(&m, 1)
        var r = m.run
        r.floor = balance.structure.floorsPerStage
        r.stats.floorsCleared = balance.structure.floorsPerStage - 1
        r.board.position = 23
        m = try runManager(r)
        _ = try m.apply(.rollMovement)
        XCTAssertEqual(m.legalActions(), [.confirmMovement])
        _ = try m.apply(.confirmMovement)
        XCTAssertEqual(m.run.phase, .combat)
        XCTAssertEqual(m.run.combat?.encounter, .boss)
        XCTAssertEqual(m.run.board.position, 0)
        XCTAssertEqual(m.run.floor, balance.structure.floorsPerStage)
        XCTAssertEqual(m.run.stats.floorsCleared, balance.structure.floorsPerStage)
    }

    // MARK: UT-RUN-02 — every legal action succeeds, every other one throws and changes nothing

    func test_UT_RUN_02_legalActionsSucceedAndOthersThrow() throws {
        var reachedTheLastPoort = 0
        // Seeds 1...12, extended to ...22 after F5-134 and F5-136 changed the runs (HP 48/54, a larger blessing pool):
        // 22 is the first seed again whose run reaches the boss with the first legal action (F5-138). No seed replaced.
        for seed in UInt64(1)...UInt64(22) {
            var m = try runManager(try newRun(seed: seed))
            var steps = 0
            while steps < 3000 {
                let legal = m.legalActions()
                let die = m.run.hero.dice.first?.iid ?? DieIID(1)
                let all: [GameAction] = [.beginRun, .rollMovement, .confirmMovement, .choose(index: 0), .choose(index: 3), .skipChoice,
                                         .engrave(die: die, face: 0), .rearrange(die: die, faceA: 0, faceB: 5), .melt(die: die),
                                         .combatStep, .combatDecide(option: "drink"), .combatDecide(option: "skip"), .finishCombat,
                                         .equipGear, .discardGear, .takeDie(index: 0), .takeDie(index: 1), .takeDie(index: 2),
                                         .skipDie, .buyDie(index: 0), .buyDie(index: 2), .buyGear(index: 0), .buyGear(index: 2),
                                         .buyPotion, .buyEngraving(die: die, face: 0), .rerollShop, .leaveShop]
                for action in all where !legal.contains(action) {
                    var copy = m
                    let before = copy.run
                    XCTAssertThrowsError(try copy.apply(action), "\(action) in \(m.run.phase)") {
                        XCTAssertEqual($0 as? RunManager.Error, .illegalAction(action, phase: m.run.phase))
                    }
                    XCTAssertEqual(copy.run, before)
                }
                guard let action = legal.first else { break }
                XCTAssertNoThrow(try m.apply(action), "\(action), seed \(seed)")
                steps += 1
            }
            // Step 5.9: every run ends, in the boss fight (victory or defeat) or with an earlier lost fight; the reward
            // phases on the way are passed with their legal actions (5.4-6).
            XCTAssertEqual(m.legalActions(), [], "seed \(seed)")
            XCTAssertTrue(m.run.isEnded, "seed \(seed): \(m.run.phase)")
            XCTAssertLessThanOrEqual(m.run.floor, balance.structure.floorsPerStage)
            if m.run.stats.floorsCleared == balance.structure.floorsPerStage {
                XCTAssertEqual(m.run.floor, balance.structure.floorsPerStage, "seed \(seed)")
                reachedTheLastPoort += 1
            } else {
                XCTAssertEqual(m.run.phase, .defeat, "seed \(seed): a victory only over the boss")
            }
        }
        XCTAssertGreaterThan(reachedTheLastPoort, 0, "a run walks floors 1 to 10 to the boss")
    }

    // MARK: DT-01, DT-04 on the board

    /// Same seed + same actions ⇒ byte-identical RunState and events.
    func test_DT_01_sameSeedSameActionsSameRun() throws {
        func run() throws -> (String, [RunEvent]) {
            var m = try runManager(try newRun(seed: 77))
            var events: [RunEvent] = []
            while let a = m.legalActions().first { events += try m.apply(a) }
            return (try json(m.run), events)
        }
        let (a, ea) = try run(), (b, eb) = try run()
        XCTAssertEqual(a, b)
        XCTAssertEqual(ea, eb)
    }

    /// Save → load (fresh SaveManager, content and balance) → continue, after every action, equals the run without saving.
    func test_DT_04_saveAndLoadAfterEveryActionContinuesIdentically() throws {
        var straight = try runManager(try newRun(seed: 91))
        var straightEvents: [RunEvent] = []
        while let a = straight.legalActions().first { straightEvents += try straight.apply(a) }

        var m = try runManager(try newRun(seed: 91))
        var events: [RunEvent] = []
        var restarts = 0
        while let a = m.legalActions().first {
            events += try m.apply(a, savingTo: manager())
            let fresh = SaveManager(directory: dir.appendingPathComponent("saves"), appVersion: "test")
            let (resumed, notes) = try XCTUnwrap(try RunManager.resume(
                from: fresh, database: try PackLoader.load(profile: .expanded).database, balance: try BalanceConfig.load(profile: .expanded)))
            XCTAssertEqual(notes, [])
            XCTAssertEqual(try json(resumed.run), try json(m.run))
            m = resumed
            restarts += 1
        }
        XCTAssertGreaterThan(restarts, 40)
        XCTAssertEqual(events, straightEvents)
        XCTAssertEqual(try json(m.run), try json(straight.run))
    }

    // MARK: SV-26 — the migration v2 → v3

    func migratedV2() throws -> JSONValue {
        let v2 = try SaveEnvelope.parse(try bundled("saves/run_v2.json")).payload
        return try MigrationRegistry.production.migrate(v2, kind: .run, from: 2, to: 3)
    }

    func test_SV_26_goldenMigrationV2ToV3() throws {
        let migrated = try migratedV2()
        let goldenURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/saves/run_v2_migrated_v3.json")
        if ProcessInfo.processInfo.environment["CINDER_WRITE_GOLDEN"] == "1" {
            try Data((migrated.canonicalString() + "\n").utf8).write(to: goldenURL)
        }
        let golden = try JSONValue.parse(try bundled("saves/run_v2_migrated_v3.json"))
        XCTAssertEqual(migrated.canonicalString(), golden.canonicalString())
        XCTAssertEqual(try migratedV2(), migrated, "pure")

        // A valid v3 run: the fight goes on, the v2 board is kept as it was and is not a generated board (F5-16).
        let run = try migrated.decode(RunState.self)
        XCTAssertEqual(run.schemaVersion, 3)
        XCTAssertEqual(run.invariantViolations() + run.contentViolations(database: db, balance: balance), [])
        XCTAssertEqual(run.phase, .combat)
        XCTAssertNil(run.board.shopIndex)
        let v2 = try SaveEnvelope.parse(try bundled("saves/run_v2.json")).payload
        XCTAssertEqual(migrated["board"], v2["board"])
        XCTAssertEqual(migrated["rng"], v2["rng"], "the migration draws nothing (F5-10)")

        // Nothing but the version changes; every v3 addition is listed.
        var withoutVersion = migrated, v2WithoutVersion = v2
        withoutVersion["schemaVersion"] = nil; v2WithoutVersion["schemaVersion"] = nil
        XCTAssertEqual(withoutVersion, v2WithoutVersion)
        XCTAssertEqual(Set(RunMigrations.v2ToV3Changes.map(\.path)), ["board.shopIndex", "pendingMove", "pendingChoice", "pendingReward", "pendingShop",
                                                                         "pendingEvent", "eventCycles", "curses", "combat.stolenGold", "pendingMinigame", "phase",
                                                                         "duelStreak", "combat.group"])   // combat.group: F6-6

        // The whole chain v1 → v3 works too.
        let v1 = try SaveEnvelope.parse(try bundled("saves/run_v1.json")).payload
        let fromV1 = try MigrationRegistry.production.migrate(v1, kind: .run, from: 1, to: 3).decode(RunState.self)
        XCTAssertEqual(fromV1.invariantViolations(), [])
    }

    func test_SV_26_aPayloadThatIsNotAV2RunIsRejected() throws {
        let v2 = try SaveEnvelope.parse(try bundled("saves/run_v2.json")).payload
        for (path, mutate) in [("phase", { (p: inout JSONValue) in p["phase"] = "movementPreview" }),
                               ("pendingMove", { (p: inout JSONValue) in p["pendingMove"] = ["roll": 1] }),
                               ("pendingChoice", { (p: inout JSONValue) in p["pendingChoice"] = ["kind": "crucible"] }),
                               ("choice", { (p: inout JSONValue) in p["phase"] = "choice" }),
                               ("pendingReward", { (p: inout JSONValue) in p["pendingReward"] = ["dieOptions": ["die.bone"]] }),
                               ("reward", { (p: inout JSONValue) in p["phase"] = "reward" }),
                               ("pendingShop", { (p: inout JSONValue) in p["pendingShop"] = ["kind": "peddler"] }),
                               ("shop", { (p: inout JSONValue) in p["phase"] = "shop" }),
                               ("shopIndex", { (p: inout JSONValue) in p["board"]?["shopIndex"] = 3 }),
                               ("pendingEvent", { (p: inout JSONValue) in p["pendingEvent"] = ["event": "event.ash_rain"] }),
                               ("event", { (p: inout JSONValue) in p["phase"] = "event" }),
                               ("eventCycles", { (p: inout JSONValue) in p["eventCycles"] = ["bad": ["used": ["event.ash_rain"]]] }),
                               ("curses", { (p: inout JSONValue) in p["curses"] = [["modifier": "modifier.curse_slow", "floorsLeft": 2]] }),
                               ("stolenGold", { (p: inout JSONValue) in p["combat"] = ["encounter": "normal", "stolenGold": 3] }),
                               ("thief", { (p: inout JSONValue) in p["combat"] = ["encounter": "thief"] }),
                               ("pendingMinigame", { (p: inout JSONValue) in p["pendingMinigame"] = ["tile": 7, "stage": "betting", "draws": []] }),
                               ("minigame", { (p: inout JSONValue) in p["phase"] = "minigame" }),
                               ("board", { (p: inout JSONValue) in p["board"] = "x" })] {
            var bad = v2
            mutate(&bad)
            XCTAssertThrowsError(try MigrationRegistry.production.migrate(bad, kind: .run, from: 2, to: 3), path)
        }
    }

    // MARK: SV-27 — loading and migrating draw nothing; the board comes from the first step (F5-10, F5-15, F5-16)

    func test_SV_27_loadingAndMigratingDrawNothing() throws {
        let data = try bundled("saves/run_v2.json")
        let v2 = try SaveEnvelope.parse(data).payload
        let m = manager()
        try FileManager.default.createDirectory(at: m.directory, withIntermediateDirectories: true)
        try data.write(to: m.url("active_run.json"))
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json", database: db, balance: balance))
        XCTAssertEqual(try JSONValue.encode(loaded.document.rng), v2["rng"])
        XCTAssertEqual(try JSONValue.encode(loaded.document.board), v2["board"])
        // Taking the run into a RunManager draws nothing either.
        let rm = try runManager(loaded.document)
        XCTAssertEqual(rm.run, loaded.document)
    }

    /// A new run and the same run saved as v2 and migrated get the same board from `beginRun`; the step is one save.
    func test_SV_27_aNewAndAMigratedRunGetTheSameBoardInTheFirstStep() throws {
        let fresh = try newRun(seed: 4242)
        var a = try runManager(fresh)
        _ = try a.apply(.beginRun)

        let m = manager()
        try FileManager.default.createDirectory(at: m.directory, withIntermediateDirectories: true)
        try v2Bytes(fresh).write(to: m.url("active_run.json"))
        let (bm, notes) = try XCTUnwrap(try RunManager.resume(from: m, database: db, balance: balance))
        XCTAssertTrue(notes.contains(.migrated(from: 2, to: 3)))
        var b = bm
        XCTAssertEqual(b.legalActions(), [.beginRun])
        _ = try b.apply(.beginRun, savingTo: m)
        XCTAssertEqual(b.run.board, a.run.board)
        XCTAssertEqual(b.run.rng, a.run.rng)
        // On disk after the one step: the board, in schema v3.
        let reloaded = try XCTUnwrap(try manager().load(RunState.self, from: "active_run.json", database: db, balance: balance))
        XCTAssertEqual(reloaded.envelope.schemaVersion, 3)
        XCTAssertEqual(reloaded.document.board, a.run.board)
    }

    /// The migrated v2 boss run keeps its v2 board and fight; once it is back on the board, `beginRun` generates a v3
    /// board and keeps position, beacons and shadows (F5-16).
    func test_SV_27_aMigratedV2BoardIsReplacedByTheFirstStep() throws {
        var run = try migratedV2().decode(RunState.self)
        XCTAssertEqual(try runManager(run).legalActions(), [.combatDecide(option: "drink"), .combatDecide(option: "skip")],
                       "a fight in progress: only its decision, no board action")
        run.combat = nil
        run.phase = .awaitingRoll
        var m = try runManager(run)
        XCTAssertEqual(m.legalActions(), [.beginRun])
        _ = try m.apply(.beginRun)
        XCTAssertTrue(m.run.board.isGenerated)
        XCTAssertEqual(m.run.board.position, run.board.position)
        XCTAssertEqual(m.run.board.beacons, run.board.beacons)
        XCTAssertEqual(m.run.board.shadows, run.board.shadows)
        XCTAssertEqual(m.run.contentViolations(database: db, balance: balance), [])
    }

    /// Failure scenario 5: a crash at every write step of the first step leaves the run without a board or with it;
    /// repeating the step from "without" gives exactly the same board.
    func test_SV_27_aCrashDuringTheFirstStepRepeatsToTheSameBoard() throws {
        let fresh = try newRun(seed: 31)
        var reference = try runManager(fresh)
        _ = try reference.apply(.beginRun)
        for step in SaveManager.WriteStep.allCases {
            let sub = "crash-\(step)"
            let m = manager(sub)
            var rm = try runManager(fresh)
            try rm.persist(to: m)
            var failing = m
            failing.faultInjection = { if $0 == step { throw CocoaError(.fileWriteUnknown) } }
            XCTAssertThrowsError(try rm.apply(.beginRun, savingTo: failing)) { XCTAssertTrue($0 is RunManager.SaveFailed, "\($0)") }
            XCTAssertTrue(rm.hasUnsavedState)
            let (loaded, _) = try XCTUnwrap(try RunManager.resume(from: manager(sub), database: db, balance: balance))
            var again = loaded
            if !again.run.board.isGenerated {
                XCTAssertEqual(again.run, fresh, "\(step): before the step")
                _ = try again.apply(.beginRun)
            }
            XCTAssertEqual(again.run, reference.run, "\(step)")
        }
    }

    // MARK: SV-28 — the kept v2 original (F5-08)

    /// A v2 file in `sub` as the primary save; returns the manager and the bytes.
    func v2Primary(_ sub: String, migrations: MigrationRegistry = .production) throws -> (SaveManager, Data) {
        let m = manager(sub, migrations: migrations)
        try FileManager.default.createDirectory(at: m.directory, withIntermediateDirectories: true)
        let data = try bundled("saves/run_v2.json")
        try data.write(to: m.url("active_run.json"))
        return (m, data)
    }

    func files(_ m: SaveManager) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: m.directory.path).sorted()
    }

    func test_SV_28_aMigratedLoadKeepsTheOriginalBytes() throws {
        let (m, original) = try v2Primary("keep")
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json", database: db, balance: balance))
        XCTAssertEqual(loaded.notes.withoutContentChanges, [.migrated(from: 2, to: 3), .preservedOriginal(file: "active_run.json.v2")])
        let copy = m.preservedOriginalURL("active_run.json", version: 2)
        XCTAssertEqual(try Data(contentsOf: copy), original)
        XCTAssertEqual(try files(m), ["active_run.json", "active_run.json.v2"])

        // Many saves later the copy is still the same bytes; it is in neither the save nor the load order.
        var run = loaded.document
        for k in 0..<5 {
            run.turn += 1
            try m.save(run, as: "active_run.json")
            XCTAssertEqual(SHA256.hex(try Data(contentsOf: copy)), SHA256.hex(original), "save \(k)")
        }
        let again = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json", database: db, balance: balance))
        XCTAssertEqual(again.notes.withoutContentChanges, [], "a v3 file needs no migration and no copy")
        XCTAssertEqual(try files(m), ["active_run.json", "active_run.json.bak", "active_run.json.v2"])
    }

    func test_SV_28_anExistingCopyIsNeverOverwritten() throws {
        let (m, _) = try v2Primary("exists")
        let earlier = Data("an earlier original".utf8)
        try earlier.write(to: m.preservedOriginalURL("active_run.json", version: 2))
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json", database: db, balance: balance))
        XCTAssertTrue(loaded.notes.contains(.originalAlreadyPreserved(file: "active_run.json.v2")))
        XCTAssertEqual(try Data(contentsOf: m.preservedOriginalURL("active_run.json", version: 2)), earlier)
    }

    /// Failure scenarios 2 and 3: the copy cannot be written (a fault after each step) → the load fails clearly, the
    /// original is unchanged, no partial copy or temporary file stays; a stale temporary file from a crash is cleaned
    /// up; the next load succeeds.
    func test_SV_28_aFailedCopyFailsTheLoadAndLeavesNoPartialCopy() throws {
        for step in SaveManager.PreserveStep.allCases {
            var (m, original) = try v2Primary("fault-\(step)")
            m.preservationFault = { if $0 == step { throw CocoaError(.fileWriteUnknown) } }
            XCTAssertThrowsError(try m.load(RunState.self, from: "active_run.json", database: db, balance: balance)) {
                guard case .preservationFailed(let file, _)? = $0 as? SaveManager.Error else { return XCTFail("\(step): \($0)") }
                XCTAssertEqual(file, "active_run.json")
            }
            XCTAssertEqual(try Data(contentsOf: m.url("active_run.json")), original, "\(step)")
            let left = try files(m)
            XCTAssertFalse(left.contains("active_run.json.v2.tmp"), "\(step): \(left)")
            // Before the link there is no copy; after it the complete copy is there (link is atomic).
            if step == .wroteTemporary { XCTAssertEqual(left, ["active_run.json"]) }
            else { XCTAssertEqual(try Data(contentsOf: m.preservedOriginalURL("active_run.json", version: 2)), original) }

            m.preservationFault = nil
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json", database: db, balance: balance))
            XCTAssertEqual(loaded.document.schemaVersion, 3)
            XCTAssertEqual(try Data(contentsOf: m.preservedOriginalURL("active_run.json", version: 2)), original)
        }

        // A crash left a stale temporary file: it is replaced, the copy is complete, the temporary file is gone.
        let (m, original) = try v2Primary("stale")
        try Data("half".utf8).write(to: m.preservedOriginalURL("active_run.json", version: 2).appendingPathExtension("tmp"))
        XCTAssertNotNil(try m.load(RunState.self, from: "active_run.json", database: db, balance: balance))
        XCTAssertEqual(try Data(contentsOf: m.preservedOriginalURL("active_run.json", version: 2)), original)
        XCTAssertEqual(try files(m), ["active_run.json", "active_run.json.v2"])
    }

    /// Failure scenario 4: a failed save at every write step after the migration never touches the copy, and afterwards
    /// either the old (migrated) or the new state loads (as SV-20).
    func test_SV_28_aFailedSaveNeverTouchesTheCopy() throws {
        for step in SaveManager.WriteStep.allCases {
            var (m, original) = try v2Primary("save-\(step)")
            let old = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json", database: db, balance: balance)).document
            var new = old
            new.turn += 1
            m.faultInjection = { if $0 == step { throw CocoaError(.fileWriteUnknown) } }
            XCTAssertThrowsError(try m.save(new, as: "active_run.json"))
            XCTAssertEqual(try Data(contentsOf: m.preservedOriginalURL("active_run.json", version: 2)), original, "\(step)")
            m.faultInjection = nil
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json", database: db, balance: balance)).document
            XCTAssertTrue(loaded == old || loaded == new, "\(step)")
            XCTAssertEqual(try Data(contentsOf: m.preservedOriginalURL("active_run.json", version: 2)), original, "\(step)")
        }
    }

    /// Failure scenario 1: a broken migration step keeps the original in place (P-1), makes no copy, draws nothing.
    func test_SV_28_aBrokenMigrationMakesNoCopy() throws {
        struct Boom: Error {}
        let broken = MigrationRegistry([SaveMigration(kind: .run, from: 2) { _ in throw Boom() }])
        let (m, original) = try v2Primary("broken", migrations: broken)
        XCTAssertThrowsError(try m.load(RunState.self, from: "active_run.json", database: db, balance: balance)) {
            guard case .incompatible? = $0 as? SaveManager.Error else { return XCTFail("\($0)") }
        }
        XCTAssertEqual(try Data(contentsOf: m.url("active_run.json")), original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: m.preservedOriginalURL("active_run.json", version: 2).path))
        // P-1: a copy with its reason in corrupt/.
        let corrupt = try FileManager.default.contentsOfDirectory(atPath: m.directory.appendingPathComponent("corrupt").path)
        XCTAssertEqual(corrupt.count, 2, "\(corrupt)")
        XCTAssertTrue(corrupt.contains { $0.hasSuffix(".reason.txt") })
    }

    /// Failure scenario 7: unusable saves next to a kept original: the original is never loaded automatically, and the
    /// existing error stays. Failure scenario 6: a newer schema is neither loaded nor overwritten (SV-05).
    func test_SV_28_theCopyIsNotALoadSourceAndNewerSchemasStay() throws {
        let (m, original) = try v2Primary("unusable")
        _ = try m.load(RunState.self, from: "active_run.json", database: db, balance: balance)
        try Data("garbage".utf8).write(to: m.url("active_run.json"))
        XCTAssertThrowsError(try m.load(RunState.self, from: "active_run.json", database: db, balance: balance)) {
            guard case .unreadable? = $0 as? SaveManager.Error else { return XCTFail("\($0)") }
        }
        XCTAssertEqual(try Data(contentsOf: m.preservedOriginalURL("active_run.json", version: 2)), original)

        let n = manager("v4")
        try FileManager.default.createDirectory(at: n.directory, withIntermediateDirectories: true)
        var payload = try SaveEnvelope.parse(original).payload
        payload["schemaVersion"] = 4
        let v4 = SaveEnvelope(kind: .run, schemaVersion: 4, appVersion: "9.9", contentHash: nil, savedAt: "2027-01-01T00:00:00Z", payload: payload).data
        try v4.write(to: n.url("active_run.json"))
        XCTAssertThrowsError(try n.load(RunState.self, from: "active_run.json")) {
            XCTAssertEqual($0 as? SaveManager.Error, .newerSchema(file: "active_run.json", found: 4, supported: 3))
        }
        XCTAssertThrowsError(try n.save(try newRun(), as: "active_run.json"))
        XCTAssertEqual(try Data(contentsOf: n.url("active_run.json")), v4)
        XCTAssertEqual(try files(n), ["active_run.json"])
    }

    // MARK: SV-29 — v3 invariants

    func test_SV_29_v3InvariantsAndContentChecks() throws {
        var m = try runManager(try newRun())
        try play(&m, 2)   // a generated board, a pending move
        let ok = m.run
        XCTAssertEqual(ok.invariantViolations() + ok.contentViolations(database: db, balance: balance), [])

        var noMove = ok; noMove.pendingMove = nil
        XCTAssertFalse(noMove.invariantViolations().isEmpty)
        var moveOutsidePreview = ok; moveOutsidePreview.phase = .awaitingRoll
        XCTAssertFalse(moveOutsidePreview.invariantViolations().isEmpty)
        var wrongShop = ok; wrongShop.board.shopIndex = 0
        XCTAssertFalse(wrongShop.invariantViolations().isEmpty)
        var outside = ok; outside.board.position = 24
        XCTAssertFalse(outside.invariantViolations().isEmpty)
        var noBoard = try newRun(); noBoard.board.position = 3
        XCTAssertFalse(noBoard.invariantViolations().isEmpty)
        var movedCorner = ok; movedCorner.board.tiles.swapAt(0, ok.board.shopIndex == 1 ? 2 : 1)
        XCTAssertEqual(movedCorner.invariantViolations(), [])
        XCTAssertFalse(movedCorner.contentViolations(database: db, balance: balance).isEmpty)
        var notATile = ok; notATile.board.tiles[ok.board.shopIndex == 1 ? 2 : 1] = "enemy.ash_wraith"
        XCTAssertFalse(notATile.contentViolations(database: db, balance: balance).isEmpty)
        XCTAssertThrowsError(try runManager(movedCorner)) { guard case .invalidRun? = $0 as? RunManager.Error else { return XCTFail("\($0)") } }
    }

    /// A failed save keeps the committed step in memory; persisting again saves exactly that state.
    func test_SV_29_aFailedSaveIsRetriedWithoutRepeatingTheStep() throws {
        var m = try runManager(try newRun())
        var failing = manager("retry")
        failing.faultInjection = { if $0 == .wroteTemporary { throw CocoaError(.fileWriteUnknown) } }
        XCTAssertThrowsError(try m.apply(.beginRun, savingTo: failing)) {
            XCTAssertEqual(($0 as? RunManager.SaveFailed)?.events.count, 1)
        }
        XCTAssertTrue(m.run.board.isGenerated)
        XCTAssertEqual(m.legalActions(), [.rollMovement], "the step is committed, not repeated")
        try m.persist(to: manager("retry"))
        XCTAssertFalse(m.hasUnsavedState)
        let loaded = try XCTUnwrap(try manager("retry").load(RunState.self, from: "active_run.json", database: db, balance: balance))
        XCTAssertEqual(loaded.document, m.run)
    }
}

extension Array where Element == SaveManager.Note {
    /// The notes without the content- and balance-hash warnings: the frozen v2 fixture keeps the hashes it was made
    /// with, so every content step (e.g. tiles becoming ready in step 5.3) and the balance change of step 5.6-4
    /// (`scaling.thief`, F5-82, F5-87) add those warnings on load (R-6, warnings only). Every other note stays.
    var withoutContentChanges: [SaveManager.Note] {
        filter {
            switch $0 {
            case .contentHashChanged, .balanceHashChanged: return false
            default: return true
            }
        }
    }
}
