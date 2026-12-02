import Foundation
import XCTest
@testable import CinderCore

/// Fase 3 stap 5: RollPipeline steps 1–3, natural maximum, traces, rerolls and the roll sources.
/// UT-PIPE-01..04, 06, 08..10, 12, 13.
final class RollPipelineTests: XCTestCase {
    var db: ContentDatabase!
    var balance: BalanceConfig!
    var pipeline: RollPipeline { RollPipeline(database: db, balance: balance) }

    override func setUpWithError() throws {
        db = try PackLoader.load(profile: .lab).database
        balance = try BalanceConfig.load(profile: .lab)
    }

    func newRun(_ ruleset: Ruleset = Ruleset(profile: .lab)) throws -> RunState {
        let db = try PackLoader.load(profile: ruleset.profile).database
        return try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: SaveSchemaTests.seed, ruleset: ruleset,
                                     stage: "stage.gravefields", meta: .empty, database: db, balance: try BalanceConfig.load(profile: ruleset.profile))
    }

    func hero(_ id: ContentID, _ iid: Int = 1, engravings: [Int] = [0, 0, 0, 0, 0, 0], counters: [String: Int] = [:]) -> RollDie {
        .hero(DieInstance(iid: DieIID(iid), defID: id, origin: .run, location: .row(iid - 1), engravings: engravings, counters: counters))
    }

    /// Steps 2+ for chosen faces (step 1 bypassed), to test the rules without depending on the RNG.
    func evaluate(_ dice: [RollDie], faces: [Int], context: RollContext = .combat, round: Int = 1) throws -> RollResult {
        let resolved = try dice.map { try pipeline.resolve($0, context: context) }
        return pipeline.evaluate(dice, resolved, faces: faces, context: context, side: .hero, environment: RollEnvironment(round: round))
    }

    // MARK: UT-PIPE-01 determinism and streams

    func test_UT_PIPE_01_sameSeedSameStateSameResult() throws {
        let dice = [hero("die.bone", 1), hero("die.iron", 2), hero("die.blood", 3), hero("die.mirror", 4)]
        var a = RNGStreams(seed: 42), b = RNGStreams(seed: 42), c = RNGStreams(seed: 43)
        let ra = try pipeline.roll(dice, context: .combat, side: .hero, rng: &a)
        XCTAssertEqual(ra, try pipeline.roll(dice, context: .combat, side: .hero, rng: &b))
        XCTAssertEqual(a, b, "the RNG state after the roll is identical too")
        var differs = false
        for _ in 0..<5 where !differs { differs = try pipeline.roll(dice, context: .combat, side: .hero, rng: &c) != ra }
        XCTAssertTrue(differs, "another seed gives other rolls")
    }

    func test_UT_PIPE_01_oneDrawPerDieFromTheContextStream() throws {
        let dice = [hero("die.bone", 1), hero("die.bone", 2), hero("die.mirror", 3)]
        var rng = RNGStreams(seed: 7)
        var expected = rng
        let r = try pipeline.roll(dice, context: .combat, side: .hero, rng: &rng)
        let faces = expected.with(.combat) { s in (0..<3).map { _ in s.nextInt(upperBound: 6) } }
        XCTAssertEqual(r.dice.map(\.rolledFace), faces, "slot order, one nextInt(6) per die (the mirror draws too)")
        XCTAssertEqual(rng, expected)
        for stream in RNGStream.allCases where stream != .combat {
            XCTAssertEqual(rng.state(of: stream), RNGStreams(seed: 7).state(of: stream), "\(stream) untouched")
        }
        var mv = RNGStreams(seed: 7)
        _ = try pipeline.roll(dice.prefix(2).map { $0 }, context: .movement, side: .hero, rng: &mv)
        XCTAssertEqual(mv.state(of: .combat), RNGStreams(seed: 7).state(of: .combat), "movement uses its own stream")
        XCTAssertNotEqual(mv.state(of: .movement), RNGStreams(seed: 7).state(of: .movement))
    }

    func test_UT_PIPE_01_facesAreUniform() throws {
        var rng = RNGStreams(seed: 2026)
        var counts = [Int](repeating: 0, count: 6)
        let n = 60_000
        for _ in 0..<n / 3 {
            for d in try pipeline.roll([hero("die.bone", 1), hero("die.bone", 2), hero("die.bone", 3)], context: .combat, side: .hero, rng: &rng).dice {
                counts[d.rolledFace] += 1
            }
        }
        for c in counts { XCTAssertEqual(Double(c) / Double(n), 1.0 / 6.0, accuracy: 0.01) }
    }

    // MARK: UT-PIPE-02 Spiegel

    func test_UT_PIPE_02_mirror() throws {
        // bone face 3 (4), iron face 5 (5), mirror face 0 (1): mirror → 5 (highest other base).
        var r = try evaluate([hero("die.bone", 1), hero("die.iron", 2), hero("die.mirror", 3)], faces: [3, 5, 0])
        XCTAssertEqual(r.dice.map(\.final), [4, 5, 5])
        XCTAssertNil(r.dice[2].naturalMax, "D29: a mirror has no natural maximum")
        XCTAssertFalse(r.dice[2].isNaturalMax)
        XCTAssertEqual(r.dice[2].trace.last, RollTraceEntry(step: 3, source: "mirror of slot 1", from: 1, to: 5))

        // F3-3: twins and rolled ★ are no source; engraved bases are.
        r = try evaluate([hero("die.twin", 1), hero("die.star", 2), hero("die.bone", 3, engravings: [0, 2, 0, 0, 0, 0]), hero("die.mirror", 4)],
                         faces: [5, 5, 1, 0])
        XCTAssertEqual(r.dice.map(\.final), [6, 1, 4, 4], "twin 6 and ★ ignored; bone 2+2 = 4")

        // Only mirrors: each rolls its own face.
        r = try evaluate([hero("die.mirror", 1), hero("die.mirror", 2)], faces: [1, 4])
        XCTAssertEqual(r.dice.map(\.final), [2, 5])
        // Outside combat the rule does nothing (CV-15 keeps rules on combat dice; checked anyway).
        XCTAssertThrowsError(try evaluate([hero("die.mirror", 1)], faces: [0], context: .movement)) {
            XCTAssertEqual($0 as? RollError, .wrongContext("die.mirror", .movement))
        }
    }

    // MARK: UT-PIPE-03 Tweeling

    func test_UT_PIPE_03_twinCountsAsTwo() throws {
        let r = try evaluate([hero("die.twin", 1), hero("die.bone", 2)], faces: [5, 2])
        XCTAssertEqual(r.dice.map(\.countsAs), [2, 1])
        XCTAssertEqual(r.comboValues, [6, 6, 3], "one roll, two dice for combinations")
        XCTAssertTrue(r.dice[0].isNaturalMax)
    }

    // MARK: UT-PIPE-04 Zandloper

    func test_UT_PIPE_04_hourglassRoundCorrection() throws {
        let pivot = try XCTUnwrap(db["die.hourglass"]?.balance["roundPivot"]?.intValue)
        XCTAssertEqual(pivot, 3)
        let face4 = [hero("die.hourglass", 1)]
        XCTAssertEqual(try [1, 2, 3, 4, 7].map { try evaluate(face4, faces: [3], round: $0).dice[0].final }, [2, 3, 4, 5, 8])
        XCTAssertEqual(try evaluate([hero("die.hourglass", 1)], faces: [5], round: 9).dice[0].final, balance.caps.faceValueMax, "6 + 6 clamps to 9")
        XCTAssertEqual(try evaluate([hero("die.hourglass", 1)], faces: [0], round: 1).dice[0].final, balance.caps.faceValueMin, "1 − 2 clamps to 0")
        let r = try evaluate(face4, faces: [5], round: 1)
        XCTAssertTrue(r.dice[0].isNaturalMax, "natural max is measured before the round correction")
        XCTAssertEqual(r.dice[0].final, 4)
    }

    // MARK: UT-PIPE-06 clamp

    func test_UT_PIPE_06_clampToFaceCaps() throws {
        let soul = hero("die.soul", 1, engravings: [0, 0, 0, 0, 0, 3], counters: ["soul": 2])
        let r = try evaluate([soul], faces: [5])
        XCTAssertEqual(r.dice[0].base, balance.caps.faceValueMax)
        XCTAssertEqual(r.dice[0].trace.map(\.source), ["face 5", "engraving", "counters", "clamp"])
        XCTAssertEqual(r.dice[0].trace.last, RollTraceEntry(step: 2, source: "clamp", from: 10, to: 9))
    }

    // MARK: UT-PIPE-08 natural maximum

    func test_UT_PIPE_08_naturalMaxAfterEngraving() throws {
        let broken = hero("die.broken", 1, engravings: [0, 0, 0, 3, 0, 0])   // 0 0 1 9 6 6
        XCTAssertEqual(try evaluate([broken], faces: [3]).dice[0].isNaturalMax, true)
        XCTAssertEqual(try evaluate([broken], faces: [4]).dice[0].isNaturalMax, false, "6 is no longer the maximum")
        XCTAssertEqual(try evaluate([hero("die.iron", 1)], faces: [4]).dice[0].naturalMax, 5)
        let star = try evaluate([hero("die.star", 1)], faces: [5]).dice[0]
        XCTAssertTrue(star.isWild)
        XCTAssertNil(star.naturalMax, "D29: ★ has no natural maximum")
        XCTAssertEqual(star.final, 1, "F3-1: until step 6 a ★ keeps its content value")
    }

    // MARK: UT-PIPE-09 movement roll

    func test_UT_PIPE_09_movementRoll() throws {
        var core = try newRun(.core)
        let r = try pipeline.rollMovement(&core)
        XCTAssertEqual(r.dice.map(\.defID), ["die.bone", "die.bone"], "F3-4")
        XCTAssertNil(r.dice[0].iid)
        XCTAssertEqual(r.movementTotal, r.dice.map(\.final).reduce(0, +))

        var lab = try newRun()
        let loadout = DiceLoadout(database: db, balance: balance)
        let blood = try loadout.acquire("die.blood", in: &lab)
        try loadout.move(blood, to: .path(0), in: &lab)
        let omen = try loadout.acquire("die.omen", in: &lab)
        try loadout.move(omen, to: .omen, in: &lab)
        let dice = pipeline.movementDice(lab)
        XCTAssertEqual(dice.map(\.defID), ["die.blood", "die.bone", "die.omen"])
        let m = try evaluate(dice, faces: [5, 0, 5], context: .movement)
        XCTAssertEqual(m.dice.map(\.final), [6, 1, 6], "Bloedsteen rolls its path faces 1–6")
        XCTAssertEqual(m.movementTotal, 7, "the omen die does not count for the steps")
        XCTAssertEqual(m.dice.map(\.countsAs), [1, 1, 1])
    }

    // MARK: UT-PIPE-10 rerolls

    func test_UT_PIPE_10_reroll() throws {
        let dice = [hero("die.bone", 1), hero("die.mirror", 2), hero("die.cursed", 3)]
        var rng = RNGStreams(seed: 99)
        let first = try pipeline.roll(dice, context: .combat, side: .hero, rng: &rng)
        var expected = rng
        let newFace = expected.with(.combat) { $0.nextInt(upperBound: 6) }
        let second = try pipeline.reroll(first, slot: 0, dice: dice, rng: &rng)
        XCTAssertEqual(rng, expected, "exactly one draw")
        XCTAssertEqual(second.dice[0].rolledFace, newFace)
        XCTAssertEqual(second.dice[0].trace.first, RollTraceEntry(step: 1, source: "reroll", from: first.dice[0].rolledFace, to: newFace))
        XCTAssertEqual(second.dice[2].rolledFace, first.dice[2].rolledFace, "other dice keep their faces")
        let otherMax = max(second.dice[0].base, second.dice[2].base)
        XCTAssertEqual(second.dice[1].final, otherMax, "the mirror follows the new value")

        let before = rng
        XCTAssertThrowsError(try pipeline.reroll(first, slot: 2, dice: dice, rng: &rng)) {
            XCTAssertEqual($0 as? RollError, .notRerollable("die.cursed"))
        }
        XCTAssertThrowsError(try pipeline.reroll(first, slot: 3, dice: dice, rng: &rng)) { XCTAssertEqual($0 as? RollError, .invalidSlot(3)) }
        XCTAssertEqual(rng, before, "a refused reroll draws nothing")
    }

    // MARK: UT-PIPE-12 enemy dice and Lotstenen

    func test_UT_PIPE_12_enemyAndFateDice() throws {
        let enemy = try XCTUnwrap(db["enemy.chain_knight"]?.enemyData?.dice)
        var rng = RNGStreams(seed: 5)
        let r = try pipeline.rollEnemy(enemy, environment: .init(), rng: &rng)
        XCTAssertEqual(r.side, .enemy)
        XCTAssertEqual(r.dice.map(\.defID), enemy)
        XCTAssertTrue(r.dice.allSatisfy { $0.iid == nil && $0.naturalMax != nil })
        XCTAssertNotEqual(rng.state(of: .combat), RNGStreams(seed: 5).state(of: .combat))
        XCTAssertThrowsError(try pipeline.reroll(r, slot: 0, dice: enemy.map(RollDie.definition), rng: &rng)) {
            XCTAssertEqual($0 as? RollError, .notRerollable(enemy[0]), "enemy dice are not rerollable")
        }

        var mg = RNGStreams(seed: 5)
        let fate = try pipeline.roll([.definition("die.system.fate")], context: .minigame, side: .system, rng: &mg)
        XCTAssertTrue((1...6).contains(fate.dice[0].final))
        XCTAssertNotEqual(mg.state(of: .minigame), RNGStreams(seed: 5).state(of: .minigame))
        XCTAssertEqual(mg.state(of: .combat), RNGStreams(seed: 5).state(of: .combat))

        XCTAssertThrowsError(try pipeline.roll([.definition("die.pilgrim")], context: .combat, side: .hero, rng: &mg)) {
            XCTAssertEqual($0 as? RollError, .wrongContext("die.pilgrim", .combat))
        }
        XCTAssertThrowsError(try pipeline.roll([.definition("enemy.chain_knight")], context: .combat, side: .enemy, rng: &mg)) {
            XCTAssertEqual($0 as? RollError, .unknownDie("enemy.chain_knight"))
        }
    }

    // MARK: UT-PIPE-13 Vuist

    func test_UT_PIPE_13_fistWithoutDice() throws {
        var state = try newRun(.core)
        let loadout = DiceLoadout(database: try PackLoader.load(profile: .core).database, balance: try BalanceConfig.load(profile: .core))
        for (i, die) in loadout.combatDice(state).enumerated() { try loadout.move(die.iid, to: .reserve(i), in: &state) }
        let rng = state.rng
        let r = try RollPipeline(database: loadout.database, balance: loadout.balance).rollHeroCombat(&state, environment: .init())
        XCTAssertEqual(r.fist, loadout.balance.combat.fistValue)
        XCTAssertEqual(r.dice, [])
        XCTAssertEqual(state.rng, rng, "the Vuist does not roll")

        var full = try newRun(.core)
        let rolled = try RollPipeline(database: loadout.database, balance: loadout.balance).rollHeroCombat(&full, environment: .init())
        XCTAssertNil(rolled.fist)
        XCTAssertEqual(rolled.dice.map(\.iid), [DieIID(1), DieIID(2), DieIID(3)], "row order")
    }
}
