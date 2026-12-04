import Foundation
import XCTest
@testable import CinderCore

/// Fase 3 stap 8: the dice systems with the real packs, balance files and SaveManager.
/// SV-17 (modified dice survive a save), DT-08 (rolls continue identically after a save), INT-04 (the chain).
final class DiceIntegrationTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-dice-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    struct World {
        let db: ContentDatabase
        let balance: BalanceConfig
        var run: RunState
        var crucible: Crucible { Crucible(database: db, balance: balance) }
        var loadout: DiceLoadout { DiceLoadout(database: db, balance: balance) }
        var pipeline: RollPipeline { RollPipeline(database: db, balance: balance) }
        var detector: ComboDetector { ComboDetector(database: db, ruleset: run.ruleset, balance: balance) }
    }

    func world(_ ruleset: Ruleset) throws -> World {
        let db = try PackLoader.load(profile: ruleset.profile).database
        let balance = try BalanceConfig.load(profile: ruleset.profile)
        let run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: SaveSchemaTests.seed, ruleset: ruleset,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        return World(db: db, balance: balance, run: run)
    }

    /// Builds a run with every kind of die modification (expanded: all flags).
    func modifiedWorld() throws -> World {
        var w = try world(.expanded)
        let (c, l) = (w.crucible, w.loadout)
        w.run.floor = 8
        l.applySlotGrowth(in: &w.run)                                       // 5 slots
        let soul = try l.acquire("die.soul", in: &w.run)                    // row 3
        let ash = try l.acquire("die.ash", in: &w.run)                      // row 4
        let pilgrim = try l.acquire("die.pilgrim", in: &w.run)              // path 0
        let omen = try l.acquire("die.omen", in: &w.run)                    // path 1
        try l.move(omen, to: .omen, in: &w.run)
        let twin = try l.acquire("die.twin", in: &w.run)                    // reserve 0
        _ = try c.addCounter(soul, "soul", amount: 2, in: &w.run)
        _ = try c.addCounter(ash, "growth", amount: 2, face: 2, in: &w.run)
        try c.rearrange(ash, 2, 5, in: &w.run)
        try c.engrave(DieIID(1), face: 5, source: .free, in: &w.run)
        w.run.hero.engravingTokens = 1
        try c.engrave(DieIID(1), face: 5, source: .token, in: &w.run)
        try c.chisel(DieIID(2), face: 0, to: "face.crown", in: &w.run)
        try c.inlay(DieIID(3), face: 1, element: "face.frost", in: &w.run)
        XCTAssertTrue(try c.curse(pilgrim, face: 0, in: &w.run))
        try l.move(twin, to: .reserve(1), in: &w.run)
        XCTAssertEqual(l.violations(w.run), [])
        XCTAssertEqual(w.run.invariantViolations(), [])
        return w
    }

    // MARK: SV-17

    func test_SV_17_modifiedDiceSurviveSaveAndLoad() throws {
        let w = try modifiedWorld()
        let m = SaveManager(directory: dir, appVersion: "dice", clock: { PersistenceTests.fixedDate })
        try m.save(w.run, as: "active_run.json")
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json", database: w.db))
        XCTAssertEqual(loaded.notes, [])
        XCTAssertEqual(loaded.document, w.run)
        for die in w.run.hero.dice {
            let again = try XCTUnwrap(loaded.document.hero.dice.first { $0.iid == die.iid })
            for context in [DieContexts.combat, .path] {
                XCTAssertEqual(try ResolvedDie(again, database: w.db).faces(context: context, caps: w.balance.caps),
                               try ResolvedDie(die, database: w.db).faces(context: context, caps: w.balance.caps), "\(die.iid) \(context)")
            }
        }
        XCTAssertEqual(w.loadout.movementDice(loaded.document), w.loadout.movementDice(w.run))
        XCTAssertEqual(w.loadout.omenDie(loaded.document)?.iid, w.loadout.omenDie(w.run)?.iid)

        // The saved JSON stores deviations only (TECH §7.2).
        let text = try String(contentsOf: dir.appendingPathComponent("active_run.json"), encoding: .utf8)
        XCTAssertTrue(text.contains(#""growth.5":2"#), "per-face counter moved with its face")
        XCTAssertTrue(text.contains(#""element":"face.frost""#))

        // The dice part of the schema is unchanged since v1: the Fase 2 fixture (v1) only needs the migrations v1 → v2 → v3.
        let fixture = try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/saves/run_v1", withExtension: "json")))
        try fixture.write(to: dir.appendingPathComponent("old_run.json"))
        let old = try XCTUnwrap(try m.load(RunState.self, from: "old_run.json"))
        XCTAssertEqual(old.notes, [.migrated(from: 1, to: 3), .preservedOriginal(file: "old_run.json.v1")])
        XCTAssertEqual(RunState.currentSchemaVersion, 3)
        let v1Dice = try JSONValue.parse(fixture)["payload"]?["hero"]?["dice"]
        XCTAssertEqual(try JSONValue.encode(old.document.hero.dice), v1Dice, "dice migrate byte-identically")
    }

    // MARK: DT-08

    /// Same seed + same state ⇒ same rolls; saving and loading in between changes nothing.
    func test_DT_08_rollsContinueIdenticallyAfterSave() throws {
        let w = try modifiedWorld()
        let m = SaveManager(directory: dir, appVersion: "dice", clock: { PersistenceTests.fixedDate })
        try m.save(w.run, as: "active_run.json")
        var loaded = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json", database: w.db)).document
        var original = w.run

        func sequence(_ run: inout RunState) throws -> [FinalRoll] {
            var out: [FinalRoll] = []
            for round in 1...6 {
                let env = RollEnvironment(round: round)
                out.append(w.detector.finish(try w.pipeline.rollMovement(&run)))
                out.append(w.detector.finish(try w.pipeline.rollHeroCombat(&run, environment: env)))
                out.append(w.detector.finish(try w.pipeline.rollEnemy(["die.enemy.d6", "die.enemy.chain"], environment: env, rng: &run.rng)))
            }
            return out
        }
        let a = try sequence(&original), b = try sequence(&loaded)
        XCTAssertEqual(a, b)
        XCTAssertEqual(original.rng, loaded.rng)
        XCTAssertEqual(original, loaded)
    }

    /// Golden values: the first combat and movement rolls of the fixed run. Recorded on Linux x86_64; the same
    /// numbers on macOS arm64 extend DT-03 to the dice systems.
    func test_DT_08_goldenRolls() throws {
        var w = try world(.core)
        let combat = try w.pipeline.rollHeroCombat(&w.run, environment: .init())
        let movement = try w.pipeline.rollMovement(&w.run)
        let enemy = try w.pipeline.rollEnemy(["die.enemy.chain", "die.enemy.chain"], environment: .init(), rng: &w.run.rng)
        XCTAssertEqual(combat.dice.map(\.rolledFace) + movement.dice.map(\.rolledFace) + enemy.dice.map(\.rolledFace),
                       Self.goldenFaces, "\(combat.dice.map(\.rolledFace)) \(movement.dice.map(\.rolledFace)) \(enemy.dice.map(\.rolledFace))")
        XCTAssertEqual(w.detector.finish(combat).rite?.candidate.id, Self.goldenRite)
    }

    /// Combat (3 bones) · movement (2 default path dice) · enemy (2 chain dice), recorded 2026-12-03 on Linux.
    static let goldenFaces: [Int] = [3, 0, 2, 0, 4, 3, 1]
    static let goldenRite: ContentID? = "combo.loose"

    // MARK: INT-04

    /// Content → validate → run → Smeltkroes and Slagrij → pipeline (1–7) → rite and events → save → load, per profile.
    func test_INT_04_diceChainPerProfile() throws {
        for ruleset in [Ruleset.core, .expanded, Ruleset(profile: .lab)] {
            var w = try world(ruleset)
            XCTAssertEqual(ContentValidator(w.db, balance: w.balance).validate().errors, [], "\(ruleset.profile)")
            let iron = try w.loadout.acquire("die.iron", in: &w.run)
            try w.loadout.move(iron, to: .row(0), in: &w.run)
            try w.crucible.engrave(iron, face: 5, source: .free, in: &w.run)
            let roll = try w.pipeline.rollHeroCombat(&w.run, environment: .init())
            var budget = TriggerBudget()
            let mods = [DiceModifier(source: EffectSource("test.anvil"), effectIndex: 0, owner: .hero, operation: .set(2),
                                     target: .each, condition: .object(["valueIs": .int(1)]), budget: .init(scope: "perRound", max: 2))]
            let modified = try w.pipeline.applyModifiers(roll, mods, budget: &budget, rng: &w.run.rng)
            let final = w.detector.finish(modified)
            XCTAssertNotNil(final.rite)
            let events = w.pipeline.events(final)
            XCTAssertEqual(events.first?.trigger, "onCombatRoll")
            XCTAssertEqual(events.filter { $0.trigger == "onFaceRolled" }.count, roll.dice.count)
            XCTAssertEqual(events.last?.trigger, "onCombo")

            let movement = w.detector.finish(try w.pipeline.rollMovement(&w.run))
            XCTAssertEqual(movement.rite != nil && ruleset.profile == .core, false, "Wegrites only with X3")

            let m = SaveManager(directory: dir.appendingPathComponent(ruleset.profile.rawValue), appVersion: "int", clock: { PersistenceTests.fixedDate })
            try m.save(w.run, as: "active_run.json")
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json", database: w.db))
            XCTAssertEqual(loaded.document, w.run, "\(ruleset.profile)")
            XCTAssertEqual(loaded.notes, [])
        }
    }
}
