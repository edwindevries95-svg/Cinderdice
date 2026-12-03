import Foundation
import XCTest
@testable import CinderCore

/// Fase 3 stap 6: ComboDetector, Slagrites, Wegrites, ★ (step 6) and the Prismasteen.
/// UT-COMBO-01..09, UT-PIPE-07, UT-PIPE-11.
final class ComboDetectorTests: XCTestCase {
    struct Setup {
        let db: ContentDatabase
        let balance: BalanceConfig
        let detector: ComboDetector
        var pipeline: RollPipeline { RollPipeline(database: db, balance: balance) }
    }

    func setup(_ ruleset: Ruleset) throws -> Setup {
        let db = try PackLoader.load(profile: ruleset.profile).database
        let balance = try BalanceConfig.load(profile: ruleset.profile)
        return Setup(db: db, balance: balance, detector: ComboDetector(database: db, ruleset: ruleset, balance: balance))
    }

    func best(_ s: Setup, _ values: [Int]) -> ContentID? { s.detector.bestSlagrite(values, evaluator: SumEvaluator())?.candidate.id }

    /// A combat roll with chosen faces (steps 2–3 run, step 1 bypassed).
    func roll(_ s: Setup, _ dice: [ContentID], faces: [Int], context: RollContext = .combat) throws -> RollResult {
        let rollDice = dice.enumerated().map { i, id in
            RollDie.hero(DieInstance(iid: DieIID(i + 1), defID: id, origin: .run, location: .row(i)))
        }
        let resolved = try rollDice.map { try s.pipeline.resolve($0, context: context) }
        return s.pipeline.evaluate(rollDice, resolved, faces: faces, context: context, side: .hero, environment: .init())
    }

    // MARK: UT-COMBO-01 every Slagrite

    func test_UT_COMBO_01_everySlagriteIsReachable() throws {
        let core = try setup(.core)
        let cases: [([Int], ContentID)] = [
            ([1], "combo.loose"), ([3, 3], "combo.pair"), ([1, 2, 3], "combo.small_straight"), ([2, 2, 5, 5], "combo.two_pair"),
            ([4, 4, 4], "combo.triple"), ([1, 2, 3, 4], "combo.large_straight"), ([2, 2, 2, 5, 5], "combo.full_house"),
            ([6, 6, 6, 6], "combo.four"), ([2, 3, 4, 5, 6], "combo.crown_straight"), ([5, 5, 5, 5, 5], "combo.five"),
        ]
        for (values, id) in cases { XCTAssertEqual(best(core, values), id, "\(values)") }
        XCTAssertEqual(Set(cases.map(\.1)), Set(core.detector.combat.map(\.id)), "every core Slagrite covered")

        let exp = try setup(.expanded)
        XCTAssertEqual(best(exp, [0, 2, 4, 6]), "combo.even_row")
        XCTAssertEqual(best(exp, [1, 3, 5, 7]), "combo.odd_row")
        XCTAssertEqual(best(exp, [3, 3, 3, 3, 3, 3]), "combo.ashflood")
        XCTAssertEqual(best(core, [3, 3, 3, 3, 3, 3]), "combo.five", "Asvloed is expansion content")
    }

    // MARK: UT-COMBO-02 zero and wrap-around

    func test_UT_COMBO_02_zeroCountsNoWrapAround() throws {
        let core = try setup(.core)
        XCTAssertEqual(best(core, [0, 1, 2]), "combo.small_straight", "0 counts in a straight")
        XCTAssertEqual(best(core, [0, 0, 5]), "combo.pair", "0 counts for equal values")
        XCTAssertEqual(best(core, [8, 9, 0]), "combo.loose", "no wrap-around 9-0")
        XCTAssertEqual(best(core, [5, 6, 0]), "combo.loose", "6-0 is no sequence")
    }

    // MARK: UT-COMBO-03 best rite: damage, then rank

    func test_UT_COMBO_03_equalDamageHigherRankWins() throws {
        let core = try setup(.core)
        let c = core.detector.candidates([1, 1, 2, 2, 3], context: .combat)
        let e = SumEvaluator()
        let twoPair = try XCTUnwrap(c.first { $0.id == "combo.two_pair" }), straight = try XCTUnwrap(c.first { $0.id == "combo.small_straight" })
        XCTAssertEqual(e.damage(values: [1, 1, 2, 2, 3], candidate: twoPair), e.damage(values: [1, 1, 2, 2, 3], candidate: straight))
        XCTAssertEqual(best(core, [1, 1, 2, 2, 3]), "combo.two_pair", "12 = 12: rank 3 beats rank 2")
        XCTAssertEqual(best(core, [6, 6, 1, 2, 3]), "combo.pair", "a pair of 6 (21.6) beats the straight 1-2-3 (21)")
    }

    // MARK: UT-COMBO-04 mult only on scoring dice

    func test_UT_COMBO_04_multOnScoringDiceOnly() throws {
        let core = try setup(.core)
        let choice = try XCTUnwrap(core.detector.bestSlagrite([6, 6, 1], evaluator: SumEvaluator()))
        XCTAssertEqual(choice.candidate.scoring, [0, 1])
        XCTAssertEqual(choice.damage!, 13 + 12 * 0.3, accuracy: 1e-9)
        let exp = try setup(.expanded)
        XCTAssertEqual(exp.detector.bestSlagrite([0, 2, 4, 6], evaluator: SumEvaluator())?.candidate.scoring, [0, 1, 2, 3], "Even Rij: all score")
    }

    // MARK: UT-COMBO-05 exact distribution = combo_odds.py

    func test_UT_COMBO_05_exhaustiveDistributionMatchesComboOdds() throws {
        let core = try setup(.core)
        let url = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/combo_odds", withExtension: "json"))
        let fixture = try JSONValue.parse(String(decoding: try Data(contentsOf: url), as: UTF8.self))
        for n in 1...5 {
            var counts: [String: Int] = [:]
            var total = 0.0
            var values = [Int](repeating: 1, count: n)
            for _ in 0..<Int(pow(6.0, Double(n))) {
                let choice = try XCTUnwrap(core.detector.bestSlagrite(values, evaluator: SumEvaluator()))
                counts[choice.candidate.id.rawValue, default: 0] += 1
                total += choice.damage!
                for i in (0..<n).reversed() { if values[i] < 6 { values[i] += 1; break } else { values[i] = 1 } }
            }
            let table = try XCTUnwrap(fixture[String(n)])
            let expected = try XCTUnwrap(table["counts"]?.objectValue).mapValues { $0.intValue! }
            XCTAssertEqual(counts, expected, "\(n) dice")
            XCTAssertEqual(total / pow(6.0, Double(n)), table["expectedDamage"]!.doubleValue!, accuracy: 1e-6)
        }
    }

    // MARK: UT-COMBO-06 Monte Carlo through the pipeline

    func test_UT_COMBO_06_monteCarloThroughThePipeline() throws {
        let core = try setup(.core)
        let url = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/combo_odds", withExtension: "json"))
        let table = try XCTUnwrap(try JSONValue.parse(String(decoding: try Data(contentsOf: url), as: UTF8.self))["5"])
        let dice = (1...5).map { RollDie.hero(DieInstance(iid: DieIID($0), defID: "die.bone", origin: .run, location: .row($0 - 1))) }
        var rng = RNGStreams(seed: 0xC1DE)
        let n = 100_000
        var counts: [String: Int] = [:]
        for _ in 0..<n {
            let r = core.detector.finish(try core.pipeline.roll(dice, context: .combat, side: .hero, rng: &rng))
            counts[r.rite!.candidate.id.rawValue, default: 0] += 1
        }
        for (id, exact) in try XCTUnwrap(table["counts"]?.objectValue) {
            let p = Double(exact.intValue!) / 7776, q = Double(counts[id] ?? 0) / Double(n)
            XCTAssertEqual(q, p, accuracy: 0.005, "\(id): pipeline \(q) vs exact \(p)")
        }
    }

    // MARK: UT-COMBO-07 Tweeling counts as two

    func test_UT_COMBO_07_twinCountsAsTwo() throws {
        let lab = try setup(Ruleset(profile: .lab))
        let r = lab.detector.finish(try roll(lab, ["die.twin", "die.bone"], faces: [3, 1]))
        XCTAssertEqual(r.roll.comboValues, [4, 4, 2])
        XCTAssertEqual(r.rite?.candidate.id, "combo.pair")
        XCTAssertEqual(r.rite?.candidate.scoring.map { r.valueSlots[$0] }, [0, 0], "both scoring values are the twin")
        let three = lab.detector.finish(try roll(lab, ["die.twin", "die.bone"], faces: [3, 3]))
        XCTAssertEqual(three.rite?.candidate.id, "combo.triple", "twin 4-4 + bone 4")
    }

    // MARK: UT-COMBO-08 minimum dice

    func test_UT_COMBO_08_minimumDice() throws {
        let exp = try setup(.expanded)
        XCTAssertFalse(exp.detector.candidates([2, 4, 6], context: .combat).contains { $0.id == "combo.even_row" }, "Even Rij needs 4")
        XCTAssertFalse(exp.detector.candidates([4, 4, 4, 4, 4], context: .combat).contains { $0.id == "combo.ashflood" })
        XCTAssertEqual(exp.detector.candidates([], context: .combat), [], "no dice: no rite at all (the Vuist strikes instead)")
    }

    // MARK: UT-COMBO-09 Wegrites

    func test_UT_COMBO_09_wegritesByRank() throws {
        let exp = try setup(.expanded)
        func rite(_ v: [Int]) -> ContentID? { exp.detector.bestWegrite(v)?.candidate.id }
        XCTAssertEqual(rite([6, 6]), "rite.double_six", "rank 8 beats Dubbel (6) and Hoge Worp (3)")
        XCTAssertEqual(rite([1, 1]), "rite.snake_eyes")
        XCTAssertEqual(rite([5, 5]), "rite.double")
        XCTAssertEqual(rite([3, 4]), "rite.holy_seven", "Heilige Zeven (5) beats Opgang (4)")
        XCTAssertEqual(rite([2, 3]), "rite.ascent")
        XCTAssertEqual(rite([6, 4]), "rite.high_throw", "Hoge Worp (3) beats Even Pad (2)")
        XCTAssertEqual(rite([1, 3]), "rite.low_throw")
        XCTAssertEqual(rite([6, 5]), "rite.ascent", "sum 11, but consecutive: Opgang (4) beats Hoge Worp (3)")
        XCTAssertEqual(rite([2, 6]), "rite.even_path", "sum 8: no Hoge Worp")
        XCTAssertEqual(rite([4, 2]), "rite.even_path")
        XCTAssertEqual(rite([1, 5]), "rite.odd_path")
        XCTAssertEqual(rite([3, 3, 3]), "rite.triple", "with the Voortekensteen: three dice")
        XCTAssertEqual(rite([2, 3, 4]), "rite.straight")
        XCTAssertEqual(exp.detector.combat.filter { $0.data.context != .combat }.count, 0)

        let noRites = try setup(Ruleset(profile: .expanded, flags: Set(RulesetFlag.allCases).subtracting([.wayRites, .omenDie])))
        XCTAssertNil(noRites.detector.bestWegrite([6, 6]), "without X3 no Wegrites")
        XCTAssertNil(try setup(.core).detector.bestWegrite([6, 6]))
        let move = exp.detector.finish(try roll(exp, ["die.pilgrim", "die.pilgrim"], faces: [5, 4], context: .movement))
        XCTAssertEqual(move.roll.comboValues, [3, 3], "Pelgrimssteen faces 1 1 2 2 3 3")
        XCTAssertEqual(move.rite?.candidate.id, "rite.double")
    }

    // MARK: UT-PIPE-07 ★

    func test_UT_PIPE_07_wildcardMaximisesDamage() throws {
        let lab = try setup(Ruleset(profile: .lab))
        var r = lab.detector.finish(try roll(lab, ["die.bone", "die.bone", "die.star"], faces: [4, 4, 5]))
        XCTAssertEqual(r.roll.dice[2].final, 5, "★ joins the two 5s: triple")
        XCTAssertEqual(r.rite?.candidate.id, "combo.triple")
        XCTAssertEqual(r.roll.dice[2].trace.last, RollTraceEntry(step: 6, source: "wildcard", from: 1, to: 5))

        r = lab.detector.finish(try roll(lab, ["die.bone", "die.bone", "die.star"], faces: [0, 1, 5]))
        XCTAssertEqual(r.roll.dice[2].final, 3, "1-2-★: ★=3 (straight, 9) ties ★=6 (loose, 9): the lowest wins")
        XCTAssertFalse(r.roll.dice[2].isNaturalMax)

        r = lab.detector.finish(try roll(lab, ["die.bone", "die.star"], faces: [3, 0]))
        XCTAssertEqual(r.roll.dice[1].final, 1, "not rolled as ★: the face keeps its value")
    }

    // MARK: UT-PIPE-11 ★ cap and Prismasteen

    func test_UT_PIPE_11_wildcardCapAndPrism() throws {
        let lab = try setup(Ruleset(profile: .lab))
        XCTAssertEqual(lab.detector.wildcardsEvaluatedMax, lab.balance.caps.wildcardsEvaluatedMax)
        let r = lab.detector.finish(try roll(lab, ["die.star", "die.star", "die.star"], faces: [5, 5, 5]))
        XCTAssertEqual(r.roll.dice.map(\.final), [6, 6, 1], "two ★ evaluated, the third keeps its content value (F3-1)")
        XCTAssertEqual(r.rite?.candidate.id, "combo.pair")

        // F3-13: a prism lets a straight miss one value; the present dice score.
        let withPrism = lab.detector.finish(try roll(lab, ["die.bone", "die.bone", "die.bone", "die.prism"], faces: [0, 1, 3, 5]))
        XCTAssertEqual(withPrism.roll.comboValues, [1, 2, 4, 6])
        XCTAssertEqual(withPrism.rite?.candidate.id, "combo.large_straight")
        XCTAssertEqual(withPrism.rite?.candidate.filledGap, 3)
        XCTAssertEqual(withPrism.rite?.candidate.scoring, [0, 1, 2])
        let noPrism = lab.detector.finish(try roll(lab, ["die.bone", "die.bone", "die.bone", "die.bone"], faces: [0, 1, 3, 5]))
        XCTAssertEqual(noPrism.rite?.candidate.id, "combo.loose")
        // Two prisms still fill only one gap: 1 _ _ 4 stays no straight.
        let two = lab.detector.finish(try roll(lab, ["die.bone", "die.bone", "die.prism", "die.prism"], faces: [0, 3, 5, 5]))
        XCTAssertEqual(two.roll.comboValues, [1, 4, 6, 6])
        XCTAssertEqual(two.rite?.candidate.id, "combo.small_straight", "4-(5)-6: 17 + 10 × 0.5 = 22 beats the pair of 6 (20.6)")
        XCTAssertEqual(two.rite?.candidate.filledGap, 5)
        XCTAssertFalse(lab.detector.candidates([1, 4, 6, 6], context: .combat, straightGaps: 1).contains { $0.id == "combo.large_straight" })
    }
}
