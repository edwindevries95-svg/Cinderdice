import Foundation
import XCTest
@testable import CinderCore

/// Fase 3 stap 8: property tests over seeded random inputs (TEST_STRATEGY §5.1, PT-01..03).
/// The generator is the game's own SeededRNG, so a failure is reproducible from the printed seed.
final class DicePropertyTests: XCTestCase {
    var db: ContentDatabase!
    var balance: BalanceConfig!

    override func setUpWithError() throws {
        db = try PackLoader.load(profile: .lab).database
        balance = try BalanceConfig.load(profile: .lab)
    }

    /// Ready hero dice that can stand in the Slagrij.
    var combatDice: [ContentID] {
        db.ready(.die).filter { $0.isHeroDie && ($0.dieData?.contexts.allowsCombat ?? false) }.map(\.id).sorted()
    }

    /// A random legal Slagrij: dice, slot costs ≤ slots, random engravings and counters within their caps.
    func randomRow(_ g: inout SeededRNG, slots: Int) -> [RollDie] {
        var out: [RollDie] = []
        var used = 0
        let pool = combatDice
        for i in 0..<slots {
            let id = pool[g.nextInt(upperBound: pool.count)]
            let data = db[id]!.dieData!
            guard used + data.slotCost <= slots else { continue }
            used += data.slotCost
            var engravings = [0, 0, 0, 0, 0, 0]
            if data.isEngravable { for _ in 0..<g.nextInt(upperBound: balance.caps.engravingsPerDie + 1) { engravings[g.nextInt(upperBound: 6)] += 1 } }
            var counters: [String: Int] = [:]
            for (name, spec) in data.counters ?? [:] {
                let cap = Int(spec.max.resolve(record: db[id]!.balance, balance: balance)!)
                if spec.scope == .perFace { counters["\(name).\(g.nextInt(upperBound: 6))"] = g.nextInt(upperBound: cap + 1) }
                else { counters[name] = g.nextInt(upperBound: cap + 1) }
            }
            out.append(.hero(DieInstance(iid: DieIID(i + 1), defID: id, origin: .run, location: .row(i), engravings: engravings, counters: counters)))
        }
        return out
    }

    /// PT-01: every final value is in [faceValueMin, faceValueMax] and the number of combination values equals
    /// the slots the row uses (a Tweeling 2), through steps 1–7 with random modifiers.
    func test_PT_01_finalValuesInRangeAndOnePerSlot() throws {
        let pipeline = RollPipeline(database: db, balance: balance)
        let detector = ComboDetector(database: db, ruleset: Ruleset(profile: .lab), balance: balance)
        var g = SeededRNG(seed: 0xD1CE_0001)
        var rng = RNGStreams(seed: 0xD1CE_0002)
        for iteration in 0..<1_500 {
            let slots = 1 + g.nextInt(upperBound: 6)
            let row = randomRow(&g, slots: slots)
            guard !row.isEmpty else { continue }
            let mods = (0..<g.nextInt(upperBound: 4)).map { k in
                DiceModifier(source: EffectSource(ContentID("test.mod\(k)")), effectIndex: 0, owner: g.nextInt(upperBound: 2) == 0 ? .hero : .enemy,
                             operation: g.nextInt(upperBound: 2) == 0 ? .add(g.nextInt(in: -12...12)) : .set(g.nextInt(in: -5...15)),
                             target: DiceModifier.Target.allCases[g.nextInt(upperBound: 3)], condition: nil, budget: nil)
            }
            var budget = TriggerBudget()
            let rolled = try pipeline.roll(row, context: .combat, side: .hero, environment: RollEnvironment(round: 1 + g.nextInt(upperBound: 12)), rng: &rng)
            let modified = try pipeline.applyModifiers(rolled, mods, budget: &budget, rng: &rng)
            let final = detector.finish(modified)
            let used = row.reduce(0) { $0 + db[$1.defID]!.dieData!.slotCost }
            XCTAssertEqual(final.roll.comboValues.count, used, "iteration \(iteration)")
            for d in final.roll.dice {
                XCTAssertTrue((balance.caps.faceValueMin...balance.caps.faceValueMax).contains(d.final), "iteration \(iteration): \(d)")
                XCTAssertTrue((balance.caps.faceValueMin...balance.caps.faceValueMax).contains(d.base))
            }
            XCTAssertNotNil(final.rite, "a non-empty row always has at least the loose strike")
        }
    }

    /// PT-02: the chosen Slagrite (ID, rank, damage) and the Wegrite do not depend on the order of the dice.
    func test_PT_02_comboDetectorIsOrderIndependent() throws {
        let detector = ComboDetector(database: db, ruleset: Ruleset(profile: .lab), balance: balance)
        var g = SeededRNG(seed: 0xD1CE_0003)
        for iteration in 0..<3_000 {
            let n = 1 + g.nextInt(upperBound: 6)
            let values = (0..<n).map { _ in g.nextInt(in: 0...9) }
            var shuffled = values
            for i in stride(from: n - 1, to: 0, by: -1) { shuffled.swapAt(i, g.nextInt(upperBound: i + 1)) }
            for gaps in [0, 1] {
                let a = detector.bestSlagrite(values, straightGaps: gaps, evaluator: SumEvaluator())
                let b = detector.bestSlagrite(shuffled, straightGaps: gaps, evaluator: SumEvaluator())
                XCTAssertEqual(a?.candidate.id, b?.candidate.id, "iteration \(iteration): \(values) vs \(shuffled)")
                XCTAssertEqual(a?.damage, b?.damage)
                XCTAssertEqual(a.map { $0.candidate.scoring.map { values[$0] }.sorted() },
                               b.map { $0.candidate.scoring.map { shuffled[$0] }.sorted() }, "the same values score")
            }
            XCTAssertEqual(detector.bestWegrite(values)?.candidate.id, detector.bestWegrite(shuffled)?.candidate.id)
        }
    }

    /// PT-03: an engraving never raises a face above caps.faceValueMax and never lowers any face; a refused
    /// engraving changes nothing.
    func test_PT_03_engravingNeverExceedsTheCapOrLowers() throws {
        var g = SeededRNG(seed: 0xD1CE_0004)
        let crucible = Crucible(database: db, balance: balance)
        var run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: SaveSchemaTests.seed, ruleset: Ruleset(profile: .lab),
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        let pool = db.ready(.die).filter(\.isHeroDie).map(\.id).sorted()
        for iteration in 0..<400 {
            run.hero.dice = []
            run.nextDieIID = 1
            let loadout = DiceLoadout(database: db, balance: balance)
            guard let iid = try? loadout.acquire(pool[g.nextInt(upperBound: pool.count)], in: &run) else { continue }
            let die0 = try ResolvedDie(run.hero.dice[0], database: db)
            for (name, spec) in die0.data.counters ?? [:] where g.nextInt(upperBound: 2) == 0 {
                _ = try crucible.addCounter(iid, name, amount: 1 + g.nextInt(upperBound: 3), face: spec.scope == .perFace ? g.nextInt(upperBound: 6) : nil, in: &run)
            }
            for _ in 0..<8 {
                let before = try ResolvedDie(run.hero.dice[0], database: db).faces(caps: balance.caps).map(\.value)
                let snapshot = run
                do {
                    try crucible.engrave(iid, face: g.nextInt(upperBound: 6), source: .free, in: &run)
                } catch {
                    XCTAssertEqual(run, snapshot, "iteration \(iteration): a refused engraving changes nothing")
                }
                let after = try ResolvedDie(run.hero.dice[0], database: db).faces(caps: balance.caps)
                for (b, a) in zip(before, after) {
                    XCTAssertGreaterThanOrEqual(a.value, b, "iteration \(iteration): never lower")
                    XCTAssertLessThanOrEqual(a.value, balance.caps.faceValueMax)
                }
                XCTAssertLessThanOrEqual(after.reduce(0) { $0 + $1.engraving }, balance.caps.engravingsPerDie)
            }
        }
    }
}
