import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.4-1: the pure reward rules (BALANCING §8.1, F5-35, F5-36, F5-38). UT-RWD-01..05 on the level of the
/// rules; the RewardGenerator (5.4-4) and the RunManager (5.4-6) add their own cases to the same IDs.
final class RewardTests: XCTestCase {
    static let core: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .core).database,
                                                                       try! BalanceConfig.load(profile: .core))
    var db: ContentDatabase { Self.core.db }
    var balance: BalanceConfig { Self.core.balance }

    func newRun(seed: UInt64 = 0x54_0001) throws -> RunState {
        try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .core, stage: "stage.gravefields",
                              meta: .empty, database: db, balance: balance)
    }

    /// The states of every stream except `stream`.
    func others(_ rng: RNGStreams, except stream: RNGStream) -> [SeededRNG] {
        RNGStream.allCases.filter { $0 != stream }.map { rng.state(of: $0) }
    }

    /// χ² of observed counts against expected counts.
    func chiSquare(_ observed: [Int], _ expected: [Double]) -> Double {
        zip(observed, expected).reduce(0) { $0 + pow(Double($1.0) - $1.1, 2) / $1.1 }
    }

    // MARK: UT-RWD-01 — the gold formula

    /// BALANCING §8.1 (F5-36): the fixed table for Stage 1–4 and floor 1–10, computed independently (decimal, 50
    /// digits, half away from zero). Stage 3, f = 4 is the near-half case: 16 × √3,4 = 29,5025… → 30.
    static let goldTable: [[Int]] = [
        [10, 12, 14, 16, 18, 20, 22, 24, 26, 28],
        [14, 17, 19, 22, 25, 28, 30, 33, 36, 39],
        [18, 22, 26, 30, 33, 37, 41, 44, 48, 52],
        [21, 26, 30, 34, 39, 43, 47, 51, 56, 60],
    ]

    func test_UT_RWD_01_goldTable() throws {
        for profile in [RulesetProfile.core, .expanded] {
            let b = try BalanceConfig.load(profile: profile)
            for (s, row) in Self.goldTable.enumerated() {
                let got = try (1...10).map { try RewardRules.normalCombatGold(floor: $0, stage: s + 1, balance: b) }
                XCTAssertEqual(got, row, "\(profile) Stage \(s + 1)")
            }
        }
        XCTAssertEqual(try RewardRules.normalCombatGold(floor: 4, stage: 3, balance: balance), 30, "29,5025 → 30")
        XCTAssertThrowsError(try RewardRules.normalCombatGold(floor: 0, stage: 1, balance: balance))
        XCTAssertThrowsError(try RewardRules.normalCombatGold(floor: 1, stage: 5, balance: balance))
        XCTAssertThrowsError(try RewardRules.normalCombatGold(floor: 1, stage: 0, balance: balance))
    }

    // MARK: UT-RWD-02 — combat gold is outside the trigger budget (regression, F5-35)

    func test_UT_RWD_02_combatGoldIsOutsideTheTriggerBudget() throws {
        let budget = ResourceBudget(balance)
        for used in [0, 37, budget.goldPerFloor] {
            var run = try newRun()
            run.counters.resources.goldFromTriggersThisFloor = used
            let (gold, earned, rng) = (run.hero.gold, run.stats.goldEarned, run.rng)
            let reward = try RewardRules.normalCombatGold(floor: 10, stage: 4, balance: balance)
            RewardRules.grantCombatGold(reward, to: &run)
            XCTAssertEqual(run.hero.gold, gold + reward, "the full reward, trigger gold used \(used)")
            XCTAssertEqual(run.stats.goldEarned, earned + reward, "counted in the statistics")
            XCTAssertEqual(run.counters.resources.goldFromTriggersThisFloor, used, "the trigger budget is untouched")
            XCTAssertEqual(run.rng, rng, "granting gold draws nothing")
            // What the triggers may still take is what it was before the reward.
            XCTAssertEqual(budget.takeGold(budget.goldPerFloor, &run), budget.goldPerFloor - used)
        }
    }

    // MARK: UT-RWD-03 — the drop chances are separate and independent (F5-38)

    func test_UT_RWD_03_dropChancesAreSeparateAndIndependent() throws {
        var run = try newRun()
        let before = others(run.rng, except: .rewards)
        let n = 100_000
        var cells = [0, 0, 0, 0]   // (no gear, no die), (gear, no die), (no gear, die), (gear, die)
        for _ in 0..<n {
            let drop = RewardRules.normalDropChances(&run, balance: balance)
            cells[(drop.gear ? 1 : 0) + (drop.die ? 2 : 0)] += 1
        }
        let g = balance.drops.normalGearChance, d = balance.drops.normalDieChance
        XCTAssertEqual([g, d], [0.3, 0.1], "BALANCING §8.1")
        let expected = [(1 - g) * (1 - d), g * (1 - d), (1 - g) * d, g * d].map { $0 * Double(n) }
        let chi = chiSquare(cells, expected)
        XCTAssertLessThan(chi, 16.27, "χ² \(chi) (df 3, p = 0.001) against independent 30 % / 10 %; cells \(cells)")
        XCTAssertGreaterThan(cells[3], 0, "gear and a die can drop in the same fight")
        XCTAssertEqual(others(run.rng, except: .rewards), before, "only stream rewards draws")
    }

    // MARK: UT-RWD-04 — fixed draw order

    /// The chances are two draws in a fixed order (gear, then die); a rarity is one weightedIndex. Both from `rewards`.
    func test_UT_RWD_04_fixedDrawOrderFromRewards() throws {
        var run = try newRun(seed: 0x54_0004)
        for _ in 0..<200 {
            var expected = run.rng.state(of: .rewards)
            let gear = expected.chance(balance.drops.normalGearChance)
            let die = expected.chance(balance.drops.normalDieChance)
            let drop = RewardRules.normalDropChances(&run, balance: balance)
            XCTAssertEqual(drop.gear, gear)
            XCTAssertEqual(drop.die, die)
            XCTAssertEqual(run.rng.state(of: .rewards), expected, "exactly two draws")

            let floor = Int(expected.nextInt(upperBound: 10)) + 1
            run.rng.with(.rewards) { $0 = expected }
            var copy = expected
            let row = try RewardRules.rarityRow(floor: floor, balance: balance)
            let index = copy.weightedIndex([row.common, row.uncommon, row.rare, row.legendary])
            XCTAssertEqual(try RewardRules.drawRarity(floor: floor, &run, balance: balance), RewardRules.rarityOrder[index])
            XCTAssertEqual(run.rng.state(of: .rewards), copy, "exactly one draw")
        }
    }

    /// The row of a floor, and the distribution of each row (BALANCING §8.1).
    func test_UT_RWD_04_rarityByFloor() throws {
        XCTAssertEqual(RewardRules.rarityOrder, [.common, .uncommon, .rare, .legendary])
        for (floors, from) in [(1...3, 1), (4...6, 4), (7...9, 7), (10...10, 10)] {
            for f in floors { XCTAssertEqual(try RewardRules.rarityRow(floor: f, balance: balance).fromFloor, from, "floor \(f)") }
        }
        XCTAssertThrowsError(try RewardRules.rarityRow(floor: 0, balance: balance))

        var run = try newRun(seed: 0x54_0044)
        let before = others(run.rng, except: .rewards)
        let n = 40_000
        for floor in [1, 4, 7, 10] {
            let row = try RewardRules.rarityRow(floor: floor, balance: balance)
            var counts: [Rarity: Int] = [:]
            for _ in 0..<n { counts[try RewardRules.drawRarity(floor: floor, &run, balance: balance), default: 0] += 1 }
            let weights = [row.common, row.uncommon, row.rare, row.legendary]
            let observed = RewardRules.rarityOrder.map { counts[$0] ?? 0 }
            XCTAssertEqual(counts[.mythic], nil)
            let kept = weights.indices.filter { weights[$0] > 0 }
            for i in weights.indices where weights[i] == 0 { XCTAssertEqual(observed[i], 0, "weight 0 never drawn, floor \(floor)") }
            let chi = chiSquare(kept.map { observed[$0] }, kept.map { weights[$0] * Double(n) })
            let limit = kept.count == 4 ? 16.27 : 13.82   // df 3 / df 2, p = 0.001
            XCTAssertLessThan(chi, limit, "χ² \(chi), floor \(floor), counts \(observed)")
        }
        XCTAssertEqual(others(run.rng, except: .rewards), before, "only stream rewards draws")
    }

    // MARK: UT-RWD-05 — reproducible

    func test_UT_RWD_05_sameStateSameRewards() throws {
        func sequence(_ seed: UInt64) throws -> [String] {
            var run = try newRun(seed: seed)
            var out: [String] = []
            for i in 0..<300 {
                let drop = RewardRules.normalDropChances(&run, balance: balance)
                let rarity = try RewardRules.drawRarity(floor: i % 10 + 1, &run, balance: balance)
                out.append("\(drop.gear)\(drop.die)\(rarity.rawValue)")
            }
            return out
        }
        XCTAssertEqual(try sequence(0x54_0005), try sequence(0x54_0005))
        XCTAssertNotEqual(try sequence(0x54_0005), try sequence(0x54_0006))
    }
}
