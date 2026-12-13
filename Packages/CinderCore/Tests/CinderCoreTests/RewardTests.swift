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
        XCTAssertEqual([g, d], [0.45, 0.1], "BALANCING §8.1 (gear 0,45 since F5-149)")
        let expected = [(1 - g) * (1 - d), g * (1 - d), (1 - g) * d, g * d].map { $0 * Double(n) }
        let chi = chiSquare(cells, expected)
        XCTAssertLessThan(chi, 16.27, "χ² \(chi) (df 3, p = 0.001) against independent 45 % / 10 %; cells \(cells)")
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

    // MARK: UT-RWD-07 — gear generation (F5-39, F5-47)

    var gear: GearFactory { GearFactory(database: db, balance: balance) }

    /// Replays the draws of `GearFactory.make` on a copy of the stream (F5-39 c): rarity, slot, base, bonus lines.
    func expectedGear(floor: Int, stage: Int, _ rng: inout SeededRNG, ruleset: Ruleset,
                      database: ContentDatabase? = nil) throws -> GearInstance {
        let row = try RewardRules.rarityRow(floor: floor, balance: balance)
        var rarity = RewardRules.rarityOrder[rng.weightedIndex([row.common, row.uncommon, row.rare, row.legendary])]
        if rarity == .legendary { rarity = .rare }
        let slot = GearSlot.allCases[rng.nextInt(upperBound: GearSlot.allCases.count)]
        let bases = (database ?? db).ready(.gearBase).filter { $0.gearBaseData?.slot == slot && $0.requires.isSubset(of: ruleset.flags) }
        let base = bases[rng.nextInt(upperBound: bases.count)]
        let primary = base.gearBaseData?.primary
        var lines: [GearLine] = []
        if let primary { lines.append(GearLine(stat: primary, amountMilli: try gear.amountMilli(primary, rarity: rarity, floor: floor, stage: stage))) }
        var pool = StatKey.allCases.map(\.rawValue).filter { balance.gear.base[$0] != nil && $0 != primary }
        let count = balance.rarity.bonusLines[rarity.rawValue]!
        for i in 0..<count { pool.swapAt(i, i + rng.nextInt(upperBound: pool.count - i)) }
        for stat in pool.prefix(count) {
            lines.append(GearLine(stat: stat, amountMilli: try gear.amountMilli(stat, rarity: rarity, floor: floor, stage: stage)))
        }
        return GearInstance(defID: base.id, rarity: rarity, lines: lines)
    }

    func test_UT_RWD_07_gearDrawOrderAndOnlyRewards() throws {
        var run = try newRun(seed: 0x54_0007)
        var slotsSeen = Set<String>()
        for i in 0..<400 {
            let floor = i % 10 + 1, stage = i % 4 + 1
            var copy = run.rng.state(of: .rewards)
            let expected = try expectedGear(floor: floor, stage: stage, &copy, ruleset: run.ruleset)
            let before = others(run.rng, except: .rewards)
            let item = try gear.make(floor: floor, stage: stage, &run)
            XCTAssertEqual(item, expected, "draw \(i)")
            XCTAssertEqual(run.rng.state(of: .rewards), copy, "same number of draws, draw \(i)")
            XCTAssertEqual(others(run.rng, except: .rewards), before, "only stream rewards draws")
            slotsSeen.insert(db[item.defID]!.gearBaseData!.slot.rawValue)
        }
        // The shield slot has three ready bases since F6-2 (Beukelaar, Kliefschild, Torenschild).
        XCTAssertEqual(slotsSeen, ["boots", "gloves", "shield", "weapon"])
        XCTAssertEqual(db.ready(.gearBase).filter { $0.gearBaseData?.slot == .shield }.map(\.id),
                       ["gearBase.buckler", "gearBase.cleaver_shield", "gearBase.tower"])
    }

    func test_UT_RWD_07_slotThenBaseIsUniform() throws {
        var run = try newRun(seed: 0x54_0070)
        let n = 40_000
        var slots: [GearSlot: Int] = [:]
        var bases: [ContentID: Int] = [:]
        for _ in 0..<n {
            let item = try gear.make(floor: 1, stage: 1, &run)
            let def = try XCTUnwrap(db[item.defID])
            XCTAssertTrue(def.isReady && def.kind == .gearBase, "\(item.defID)")
            slots[def.gearBaseData!.slot, default: 0] += 1
            bases[item.defID, default: 0] += 1
        }
        // Torenschild and Kliefschild are ready since F6-2 and drop like every other shield base (checked below).
        XCTAssertGreaterThan(bases["gearBase.tower"] ?? 0, 0); XCTAssertGreaterThan(bases["gearBase.cleaver_shield"] ?? 0, 0)
        let slotCounts = GearSlot.allCases.map { slots[$0] ?? 0 }
        let chi = chiSquare(slotCounts, Array(repeating: Double(n) / 4, count: 4))
        XCTAssertLessThan(chi, 16.27, "slots each 25 %: χ² \(chi) (df 3, p = 0.001), \(slotCounts)")
        for slot in GearSlot.allCases {
            let ids = db.ready(.gearBase).filter { $0.gearBaseData?.slot == slot }.map(\.id)
            let counts = ids.map { bases[$0] ?? 0 }
            let total = counts.reduce(0, +)
            guard ids.count > 1 else { XCTAssertEqual(total, slots[slot]); continue }
            let chi = chiSquare(counts, Array(repeating: Double(total) / Double(ids.count), count: ids.count))
            let limit = [2: 10.83, 3: 13.82, 4: 16.27, 5: 18.47][ids.count]!   // df 1…4, p = 0.001
            XCTAssertLessThan(chi, limit, "bases of \(slot) uniform: χ² \(chi), \(zip(ids, counts).map { "\($0)=\($1)" })")
        }
        XCTAssertEqual(db.ready(.gearBase).count, 14, "4 weapons from Fase 4 + 8 bases of step 5.4-2 (F5-39) + Torenschild and Kliefschild (F6-2)")
    }

    // MARK: UT-RWD-08 — gear lines (F5-40)

    /// Expected thousandths per stat, computed independently (decimal, 60 digits, half away from zero), in the order
    /// rarity (common, uncommon, rare, legendary) → Stage 1–4 → floor 1, 5, 9, 10.
    static let lineTable: [String: [Int]] = [
        "atk": [3000, 4440, 5880, 6240, 4409, 6526, 8642, 9171, 6252, 9253, 12254, 13004, 7495, 11093, 14690, 15590, 4050, 5994, 7938, 8424, 5953, 8810, 11667, 12381, 8440, 12491, 16542, 17555, 10118, 14975, 19832, 21046, 5400, 7992, 10584, 11232, 7937, 11746, 15556, 16509, 11253, 16655, 22057, 23407, 13491, 19967, 26443, 28062, 7200, 10656, 14112, 14976, 10582, 15662, 20742, 22011, 15004, 22207, 29409, 31209, 17988, 26623, 35257, 37415],
        "def": [1000, 1480, 1960, 2080, 1470, 2175, 2881, 3057, 2084, 3084, 4085, 4335, 2498, 3698, 4897, 5197, 1350, 1998, 2646, 2808, 1984, 2937, 3889, 4127, 2813, 4164, 5514, 5852, 3373, 4992, 6611, 7015, 1800, 2664, 3528, 3744, 2646, 3915, 5185, 5503, 3751, 5552, 7352, 7802, 4497, 6656, 8814, 9354, 2400, 3552, 4704, 4992, 3527, 5221, 6914, 7337, 5001, 7402, 9803, 10403, 5996, 8874, 11752, 12472],
        "speed": [100, 148, 196, 208, 147, 218, 288, 306, 208, 308, 408, 433, 250, 370, 490, 520, 135, 200, 265, 281, 198, 294, 389, 413, 281, 416, 551, 585, 337, 499, 661, 702, 180, 266, 353, 374, 265, 392, 519, 550, 375, 555, 735, 780, 450, 666, 881, 935, 240, 355, 470, 499, 353, 522, 691, 734, 500, 740, 980, 1040, 600, 887, 1175, 1247],
        "critRate": [30, 44, 59, 62, 44, 65, 86, 92, 63, 93, 123, 130, 75, 111, 147, 156, 41, 60, 79, 84, 60, 88, 117, 124, 84, 125, 165, 176, 101, 150, 198, 210, 54, 80, 106, 112, 79, 117, 156, 165, 113, 167, 221, 234, 135, 200, 264, 281, 72, 107, 141, 150, 106, 157, 207, 220, 150, 222, 294, 312, 180, 266, 353, 374],
        "evasion": [30, 44, 59, 62, 44, 65, 86, 92, 63, 93, 123, 130, 75, 111, 147, 156, 41, 60, 79, 84, 60, 88, 117, 124, 84, 125, 165, 176, 101, 150, 198, 210, 54, 80, 106, 112, 79, 117, 156, 165, 113, 167, 221, 234, 135, 200, 264, 281, 72, 107, 141, 150, 106, 157, 207, 220, 150, 222, 294, 312, 180, 266, 353, 374],
        "lifesteal": [20, 30, 39, 42, 29, 44, 58, 61, 42, 62, 82, 87, 50, 74, 98, 104, 27, 40, 53, 56, 40, 59, 78, 83, 56, 83, 110, 117, 67, 100, 132, 140, 36, 53, 71, 75, 53, 78, 104, 110, 75, 111, 147, 156, 90, 133, 176, 187, 48, 71, 94, 100, 71, 104, 138, 147, 100, 148, 196, 208, 120, 177, 235, 249],
        "regen": [2000, 2960, 3920, 4160, 2940, 4351, 5762, 6114, 4168, 6168, 8169, 8669, 4997, 7395, 9794, 10393, 2700, 3996, 5292, 5616, 3968, 5873, 7778, 8254, 5627, 8327, 11028, 11703, 6746, 9983, 13221, 14031, 3600, 5328, 7056, 7488, 5291, 7831, 10371, 11006, 7502, 11103, 14704, 15605, 8994, 13311, 17628, 18708, 4800, 7104, 9408, 9984, 7055, 10441, 13828, 14674, 10003, 14804, 19606, 20806, 11992, 17748, 23505, 24944],
        "counter": [50, 74, 98, 104, 73, 109, 144, 153, 104, 154, 204, 217, 125, 185, 245, 260, 68, 100, 132, 140, 99, 147, 194, 206, 141, 208, 276, 293, 169, 250, 331, 351, 90, 133, 176, 187, 132, 196, 259, 275, 188, 278, 368, 390, 225, 333, 441, 468, 120, 178, 235, 250, 176, 261, 346, 367, 250, 370, 490, 520, 300, 444, 588, 624],
        "killRecovery": [30, 44, 59, 62, 44, 65, 86, 92, 63, 93, 123, 130, 75, 111, 147, 156, 41, 60, 79, 84, 60, 88, 117, 124, 84, 125, 165, 176, 101, 150, 198, 210, 54, 80, 106, 112, 79, 117, 156, 165, 113, 167, 221, 234, 135, 200, 264, 281, 72, 107, 141, 150, 106, 157, 207, 220, 150, 222, 294, 312, 180, 266, 353, 374],
    ]

    func test_UT_RWD_08_lineValues() throws {
        let rarities: [Rarity] = [.common, .uncommon, .rare, .legendary]
        for (stat, expected) in Self.lineTable.sorted(by: { $0.key < $1.key }) {
            var got: [Int] = []
            for rarity in rarities { for stage in 1...4 { for floor in [1, 5, 9, 10] {
                got.append(try gear.amountMilli(stat, rarity: rarity, floor: floor, stage: stage))
            } } }
            XCTAssertEqual(got, expected, stat)
        }
        XCTAssertEqual(Self.lineTable.count, 9, "the nine stats of gear.base")
        // Exact half thousandths round away from zero: 0,03 × 1,35 = 0,0405 → 41; 0,05 × 1,35 = 0,0675 → 68.
        for stat in ["critRate", "evasion", "killRecovery"] {
            XCTAssertEqual(try gear.amountMilli(stat, rarity: .uncommon, floor: 1, stage: 1), 41, stat)
        }
        XCTAssertEqual(try gear.amountMilli("counter", rarity: .uncommon, floor: 1, stage: 1), 68)
        XCTAssertThrowsError(try gear.amountMilli("maxHP", rarity: .common, floor: 1, stage: 1), "not a gear stat")
        XCTAssertThrowsError(try gear.amountMilli("atk", rarity: .common, floor: 0, stage: 1))
        XCTAssertThrowsError(try gear.amountMilli("atk", rarity: .mythic, floor: 1, stage: 1))
    }

    func test_UT_RWD_08_primaryAndBonusLines() throws {
        var run = try newRun(seed: 0x54_0008)
        let nine = StatKey.allCases.map(\.rawValue).filter { balance.gear.base[$0] != nil }
        XCTAssertEqual(nine.count, 9)
        var bonusCounts: [Rarity: Set<Int>] = [:]
        for i in 0..<3000 {
            let item = try gear.make(floor: i % 10 + 1, stage: i % 4 + 1, &run)
            let primary = db[item.defID]!.gearBaseData!.primary
            let stats = item.lines.map(\.stat)
            XCTAssertEqual(Set(stats).count, stats.count, "no stat twice: \(stats)")
            for stat in stats { XCTAssertTrue(nine.contains(stat), stat) }
            if let primary {
                XCTAssertEqual(stats.first, primary, "the primary line comes first")
                XCTAssertFalse(stats.dropFirst().contains(primary), "the primary stat is never a bonus line")
            }
            bonusCounts[item.rarity, default: []].insert(stats.count - (primary == nil ? 0 : 1))
            for line in item.lines {
                XCTAssertEqual(line.amountMilli, try gear.amountMilli(line.stat, rarity: item.rarity, floor: i % 10 + 1, stage: i % 4 + 1))
            }
        }
        XCTAssertEqual(bonusCounts, [.common: [0], .uncommon: [1], .rare: [2]], "rarity.bonusLines; legendary never (F5-41)")

        // The Dolk has no primary line; all nine stats can be a bonus line.
        var seen = Set<String>()
        for _ in 0..<400 {
            let lines = try gear.lines(primary: nil, rarity: .rare, floor: 1, stage: 1, &run)
            XCTAssertEqual(lines.count, 2)
            seen.formUnion(lines.map(\.stat))
        }
        XCTAssertEqual(seen, Set(nine))
        XCTAssertNil(db["gearBase.dagger"]?.gearBaseData?.primary)
    }

    /// The archetype factor is not in the line and the stack applies it exactly once (F5-40 iv, F4-50).
    func test_UT_RWD_08_archetypeOnlyInTheStack() throws {
        var run = try newRun()
        let line = try gear.amountMilli("speed", rarity: .rare, floor: 5, stage: 1)
        XCTAssertEqual(line, Self.lineTable["speed"]![32 + 1], "rare, Stage 1, floor 5: no ×1,2 in the line")
        run.hero.gear = ["weapon": GearInstance(defID: "gearBase.spear", rarity: .rare, lines: [GearLine(stat: "speed", amountMilli: line)])]
        let stack = StatModifierStack(database: db, balance: balance).hero(run)
        let speed = stack.line(.speed)
        XCTAssertEqual(speed.contributions.filter { $0.layer == .archetype }.map(\.amount), [balance.gear.archetypeStrong])
        XCTAssertEqual(speed.contributions.filter { $0.layer == .gear && $0.kind == .flat }.map(\.amount), [Milli.toDouble(line)])
        XCTAssertEqual(stack.line(.atk).contributions.filter { $0.layer == .archetype }.map(\.amount), [balance.gear.archetypeWeak])
        XCTAssertEqual(speed.raw, (speed.base + Milli.toDouble(line)) * (1 + speed.pct) * balance.gear.archetypeStrong, accuracy: 1e-12)

        run.hero.gear = ["shield": GearInstance(defID: "gearBase.buckler", rarity: .common,
                                                lines: [GearLine(stat: "evasion", amountMilli: try gear.amountMilli("evasion", rarity: .common, floor: 1, stage: 1))])]
        let buckler = StatModifierStack(database: db, balance: balance).hero(run)
        XCTAssertEqual(buckler.line(.evasion).contributions.filter { $0.layer == .archetype }.map(\.amount), [balance.gear.archetypeHPEvaStrong])
        XCTAssertEqual(buckler.line(.def).contributions.filter { $0.layer == .archetype }.map(\.amount), [balance.gear.archetypeWeak])
    }

    // MARK: UT-RWD-09 — legendary becomes rare until Fase 7 (F5-41)

    func test_UT_RWD_09_legendaryBecomesRare() throws {
        var run = try newRun(seed: 0x54_0009)
        XCTAssertEqual(gear.availableUniques(run), [])
        XCTAssertEqual(db["gear.weapon.toll_crown_sword"]?.isReady, true, "the only ready unique, locked behind ach.first_boss")
        let n = 30_000
        var counts: [Rarity: Int] = [:]
        for _ in 0..<n {
            let item = try gear.make(floor: 10, stage: 1, &run)
            XCTAssertEqual(db[item.defID]?.kind, .gearBase, "never a unique item")
            counts[item.rarity, default: 0] += 1
        }
        XCTAssertNil(counts[.legendary])
        let row = try RewardRules.rarityRow(floor: 10, balance: balance)
        let expected = [row.common, row.uncommon, row.rare + row.legendary].map { $0 * Double(n) }   // 10 / 35 / 55 %
        let observed = [counts[.common] ?? 0, counts[.uncommon] ?? 0, counts[.rare] ?? 0]
        let chi = chiSquare(observed, expected)
        XCTAssertLessThan(chi, 13.82, "effective distribution 10/35/55: χ² \(chi) (df 2, p = 0.001), \(observed)")
    }

    // MARK: UT-RWD-05 — reproducible gear

    func test_UT_RWD_05_sameStateSameGear() throws {
        func items(_ seed: UInt64) throws -> [GearInstance] {
            var run = try newRun(seed: seed)
            return try (0..<200).map { try gear.make(floor: $0 % 10 + 1, stage: $0 % 4 + 1, &run) }
        }
        XCTAssertEqual(try items(0x54_0050), try items(0x54_0050))
        XCTAssertNotEqual(try items(0x54_0050), try items(0x54_0051))
    }

    // MARK: UT-RWD-10 — die drops (F5-42, F5-47, F5-50)

    var dice: DieDropFactory { DieDropFactory(database: db, balance: balance) }

    func test_UT_RWD_10_poolIsDefaultUnlockReadyHeroDice() throws {
        XCTAssertEqual(dice.pool(.core).map(\.id), ["die.blessed", "die.blood", "die.bone", "die.broken", "die.gold", "die.iron", "die.mirror"])
        XCTAssertEqual(dice.pool(.core).map(\.rarity), [.uncommon, .uncommon, .common, .common, .uncommon, .common, .rare])
        let expanded = try PackLoader.load(profile: .expanded).database
        let pool = DieDropFactory(database: expanded, balance: balance).pool(.expanded)
        // F5-56 (issue #31): Sintel, Vorst and Storm stay out until Fase 8 builds `elements`; 15 → 12 stones.
        XCTAssertEqual(pool.map(\.id), ["die.ash", "die.blessed", "die.blood", "die.bone", "die.broken", "die.gold", "die.iron",
                                        "die.lead", "die.mirror", "die.pilgrim", "die.thorn", "die.windrunner"])
        for c in pool {
            let def = try XCTUnwrap(expanded[c.id])
            XCTAssertTrue(def.isReady && def.isHeroDie, "\(c.id)")
            XCTAssertEqual(def.unlock?.type, .default, "\(c.id)")
        }
        // Other unlocks never enter: Kroon (winStage), Kompas, Ster, Ziel (ascension), …
        for id: ContentID in ["die.crown", "die.compass", "die.star", "die.soul", "die.twin", "die.echo"] {
            XCTAssertFalse(pool.contains { $0.id == id }, "\(id)")
        }
        // Path dice are allowed (F5-42 d).
        XCTAssertTrue(pool.contains { $0.id == "die.pilgrim" } && pool.contains { $0.id == "die.windrunner" })
        // The ruleset still decides for the rest: without `elements` the pool is the same 12 (F5-56).
        var noElements = Ruleset.expanded
        noElements.flags.remove(.elements)
        XCTAssertTrue(Ruleset.expanded.flags.contains(.elements), "the test runs with the real expanded ruleset")
        XCTAssertEqual(DieDropFactory(database: expanded, balance: balance).pool(noElements), pool)
    }

    /// F5-56 (issue #31): no stone of the drop pool, in either profile with its real ruleset, needs an element system
    /// that is not built yet (Fase 8). Checked on the content itself, not only on the flag: no effect line of the stone
    /// or of its special faces has a Fase 8 handling, an `applyStatus` with a status that is not built, or an
    /// `elementOn`/`emberGte` condition; and no stone or face requires a flag of `systemsNotBuilt`. The element stones
    /// themselves are ready and allowed by `expanded`, so they would be offered without the rule. Board effects of
    /// a later Fase 5 step (Bloedsteen's `teleport` on `onMovementRoll`) are not part of this check: that trigger has
    /// no step yet and never fires (F5-44), so it cannot stop a fight.
    func test_UT_RWD_10_noOfferedStoneNeedsAnUnbuiltSystem() throws {
        XCTAssertEqual(DieDropFactory.systemsNotBuilt, [.elements])
        func unbuilt(_ spec: EffectSpec) -> String? {
            for value in [spec.effect, spec.fallback ?? .null] {
                guard let (name, args) = value.objectValue?.first else { continue }
                guard let handling = EffectResolver.handling[name] else { return "unknown effect \(name)" }
                if case .later(let phase) = handling, phase.hasPrefix("Fase 8") { return "\(name) (\(phase))" }
                if name == "applyStatus" {
                    let status = args.stringValue ?? args["status"]?.stringValue ?? ""
                    if !Vocabulary.coreStatuses.contains(status) { return "status \(status)" }
                }
            }
            if let names = spec.condition?.objectValue?.keys,
               let bad = names.first(where: { ["elementOn", "emberGte"].contains($0) }) { return "condition \(bad)" }
            return nil
        }
        for (profile, ruleset) in [(RulesetProfile.core, Ruleset.core), (.expanded, .expanded)] {
            let database = try PackLoader.load(profile: profile).database
            let pool = DieDropFactory(database: database, balance: balance).pool(ruleset)
            XCTAssertFalse(pool.isEmpty)
            for candidate in pool {
                let def = try XCTUnwrap(database[candidate.id])
                var records = [def]
                for face in def.dieData?.faces ?? [] {
                    if let special = face.special { records.append(try XCTUnwrap(database[special], "\(special)")) }
                }
                for record in records {
                    XCTAssertTrue(record.requires.isDisjoint(with: DieDropFactory.systemsNotBuilt), "\(candidate.id): \(record.id)")
                    for (path, spec) in record.allEffects {
                        XCTAssertNil(unbuilt(spec), "\(profile) \(candidate.id): \(record.id) \(path)")
                    }
                }
            }
            // Without the rule they would be offered: ready, default unlock, allowed by the ruleset.
            if profile == .expanded {
                for id: ContentID in ["die.ember", "die.frost", "die.storm"] {
                    let def = try XCTUnwrap(database[id])
                    XCTAssertTrue(def.isReady && def.isHeroDie && def.unlock?.type == .default
                                  && def.requires.isSubset(of: ruleset.flags), "\(id)")
                    XCTAssertFalse(pool.contains { $0.id == id }, "\(id)")
                }
            }
        }
    }

    func test_UT_RWD_10_searchOrder() {
        XCTAssertEqual(DieDropFactory.searchOrder(from: .common), [.common, .uncommon, .rare, .legendary])
        XCTAssertEqual(DieDropFactory.searchOrder(from: .uncommon), [.uncommon, .common, .rare, .legendary])
        XCTAssertEqual(DieDropFactory.searchOrder(from: .rare), [.rare, .uncommon, .common, .legendary])
        XCTAssertEqual(DieDropFactory.searchOrder(from: .legendary), [.legendary, .rare, .uncommon, .common])
    }

    /// Replays `options` on a copy of the stream: per option one rarity draw (legendary → rare), the search without
    /// draws, one index draw when a stone is found.
    func expectedOptions(floor: Int, pool: [DieDropFactory.Candidate], _ rng: inout SeededRNG) throws -> [ContentID] {
        let row = try RewardRules.rarityRow(floor: floor, balance: balance)
        var out: [ContentID] = []
        for _ in 0..<2 {
            var rarity = RewardRules.rarityOrder[rng.weightedIndex([row.common, row.uncommon, row.rare, row.legendary])]
            if rarity == .legendary { rarity = .rare }
            for r in DieDropFactory.searchOrder(from: rarity) {
                let stones = pool.filter { $0.rarity == r && !out.contains($0.id) }
                if stones.isEmpty { continue }
                out.append(stones[rng.nextInt(upperBound: stones.count)].id)
                break
            }
        }
        return out
    }

    func test_UT_RWD_10_drawOrderTwoDifferentOptionsOnlyRewards() throws {
        let expanded = try PackLoader.load(profile: .expanded).database
        let factory = DieDropFactory(database: expanded, balance: balance)
        var run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(0x54_0010), ruleset: .expanded,
                                        stage: "stage.gravefields", meta: .empty, database: expanded, balance: balance)
        let pool = factory.pool(run.ruleset)
        var pathSeen = Set<ContentID>()
        for i in 0..<2000 {
            let floor = i % 10 + 1
            var copy = run.rng.state(of: .rewards)
            let expected = try expectedOptions(floor: floor, pool: pool, &copy)
            let before = others(run.rng, except: .rewards)
            let options = try factory.options(floor: floor, &run)
            XCTAssertEqual(options, expected, "draw \(i)")
            XCTAssertEqual(options.count, 2)
            XCTAssertNotEqual(options[0], options[1], "two different options")
            XCTAssertEqual(run.rng.state(of: .rewards), copy, "same number of draws")
            XCTAssertEqual(others(run.rng, except: .rewards), before, "only stream rewards draws")
            pathSeen.formUnion(options.filter { $0 == "die.pilgrim" || $0 == "die.windrunner" })
        }
        XCTAssertEqual(pathSeen, ["die.pilgrim", "die.windrunner"], "path dice are offered")
    }

    /// The first option follows `rarityByFloor` (legendary counted as rare); its pools are never empty in core.
    func test_UT_RWD_10_rarityFollowsTheFloor() throws {
        var run = try newRun(seed: 0x54_0101)
        let rarityOf = Dictionary(uniqueKeysWithValues: dice.pool(.core).map { ($0.id, $0.rarity) })
        let n = 30_000
        for floor in [1, 10] {
            let row = try RewardRules.rarityRow(floor: floor, balance: balance)
            var counts: [Rarity: Int] = [:]
            for _ in 0..<n { counts[rarityOf[try dice.options(floor: floor, &run)[0]]!, default: 0] += 1 }
            XCTAssertNil(counts[.legendary])
            let observed = [counts[.common] ?? 0, counts[.uncommon] ?? 0, counts[.rare] ?? 0]
            let expected = [row.common, row.uncommon, row.rare + row.legendary].map { $0 * Double(n) }
            let chi = chiSquare(observed, expected)
            XCTAssertLessThan(chi, 13.82, "floor \(floor): χ² \(chi) (df 2, p = 0.001), \(observed)")
        }
    }

    /// Empty rarities: first lower, then higher; a lapsed option draws nothing more (F5-50).
    func test_UT_RWD_10_emptyPoolsAndLapsedOptions() throws {
        typealias C = DieDropFactory.Candidate
        let floor = 7   // 25/40/28/7: every rarity can be drawn
        func check(_ pool: [C], seed: UInt64, _ verify: ([ContentID], Int, Int) -> Void) throws {
            var run = try newRun(seed: seed)
            for _ in 0..<300 {
                var copy = run.rng.state(of: .rewards)
                let expected = try expectedOptions(floor: floor, pool: pool, &copy)
                let options = try dice.options(floor: floor, pool: pool, &run)
                XCTAssertEqual(options, expected)
                XCTAssertEqual(run.rng.state(of: .rewards), copy)
                verify(options, Set(options).count, options.count)
            }
        }
        // Only rare stones: every drawn rarity ends on rare (common/uncommon search upward).
        try check([C(id: "die.r1", rarity: .rare), C(id: "die.r2", rarity: .rare)], seed: 1) { options, unique, count in
            XCTAssertEqual(count, 2); XCTAssertEqual(unique, 2)
        }
        // Only common stones: rare and uncommon search downward.
        try check([C(id: "die.c1", rarity: .common), C(id: "die.c2", rarity: .common), C(id: "die.c3", rarity: .common)], seed: 2) { options, unique, count in
            XCTAssertEqual(count, 2); XCTAssertEqual(unique, 2)
        }
        // One stone: the second option lapses.
        try check([C(id: "die.only", rarity: .uncommon)], seed: 3) { options, _, _ in XCTAssertEqual(options, ["die.only"]) }
        // An empty pool: no options at all.
        try check([], seed: 4) { options, _, _ in XCTAssertEqual(options, []) }

        // Exact draw counts on an empty pool: two rarity draws, nothing else.
        var run = try newRun(seed: 5)
        var rng = run.rng.state(of: .rewards)
        _ = rng.nextDouble(); _ = rng.nextDouble()
        XCTAssertEqual(try dice.options(floor: floor, pool: [], &run), [])
        XCTAssertEqual(run.rng.state(of: .rewards), rng, "a lapsed option causes no extra draw")
        // One stone: two rarity draws and one index draw (also with a single candidate, F5-47).
        rng = run.rng.state(of: .rewards)
        _ = rng.nextDouble(); _ = rng.nextInt(upperBound: 1); _ = rng.nextDouble()
        XCTAssertEqual(try dice.options(floor: floor, pool: [C(id: "die.only", rarity: .common)], &run), ["die.only"])
        XCTAssertEqual(run.rng.state(of: .rewards), rng)
    }

    /// The order of the search for a drawn uncommon, step by step (F5-50 example).
    func test_UT_RWD_10_searchFromUncommonGoesDownThenUp() throws {
        typealias C = DieDropFactory.Candidate
        // A seed whose first rarity draw at floor 1 is uncommon.
        var seed: UInt64 = 0
        var run = try newRun()
        repeat {
            seed += 1
            run = try newRun(seed: seed)
            var probe = run
            if try RewardRules.drawRarity(floor: 1, &probe, balance: balance) == .uncommon { break }
        } while seed < 1000
        func first(_ pool: [C]) throws -> ContentID? { var r = run; return try dice.options(floor: 1, pool: pool, &r).first }
        XCTAssertEqual(try first([C(id: "die.u", rarity: .uncommon), C(id: "die.c", rarity: .common), C(id: "die.r", rarity: .rare)]), "die.u")
        XCTAssertEqual(try first([C(id: "die.c", rarity: .common), C(id: "die.r", rarity: .rare)]), "die.c", "lower first")
        XCTAssertEqual(try first([C(id: "die.r", rarity: .rare), C(id: "die.l", rarity: .legendary)]), "die.r", "then higher")
        XCTAssertEqual(try first([C(id: "die.l", rarity: .legendary)]), "die.l", "up to legendary")
        XCTAssertNil(try first([C(id: "die.m", rarity: .mythic)]), "outside the four rarities of rarityByFloor")
    }

    // MARK: UT-RWD-05 — reproducible die options

    func test_UT_RWD_05_sameStateSameDieOptions() throws {
        func options(_ seed: UInt64) throws -> [[ContentID]] {
            var run = try newRun(seed: seed)
            return try (0..<300).map { try dice.options(floor: $0 % 10 + 1, &run) }
        }
        XCTAssertEqual(try options(0x54_0105), try options(0x54_0105))
        XCTAssertNotEqual(try options(0x54_0105), try options(0x54_0106))
    }

    // MARK: 5.4-4 — the RewardGenerator: the combined draw order (F5-37, F5-38)

    var generator: RewardGenerator { RewardGenerator(database: db, balance: balance) }

    /// Replays `RewardGenerator.generate` for `normal` on a copy of the stream: gear chance, die chance, gear details
    /// only after a gear drop, die options only after a die drop (F5-38).
    func expectedReward(floor: Int, stage: Int, pool: [DieDropFactory.Candidate], gearDB: ContentDatabase? = nil,
                        _ rng: inout SeededRNG, ruleset: Ruleset) throws -> RewardGenerator.CombatReward {
        let gearDrop = rng.chance(balance.drops.normalGearChance)
        let dieDrop = rng.chance(balance.drops.normalDieChance)
        let item = gearDrop ? try expectedGear(floor: floor, stage: stage, &rng, ruleset: ruleset, database: gearDB ?? db) : nil
        let options = dieDrop ? try expectedOptions(floor: floor, pool: pool, &rng) : []
        return RewardGenerator.CombatReward(gold: Self.goldTable[stage - 1][floor - 1], gear: item, dieOptions: options)
    }

    /// The whole run apart from the stream `rewards`.
    func everythingBut(_ run: RunState, rewards: SeededRNG) -> RunState {
        var copy = run
        copy.rng.with(.rewards) { $0 = rewards }
        return copy
    }

    /// The full draw order of a normal reward, replayed on a copy of the stream, for both profiles: gold from the
    /// table, then the two chances, then the details only after a drop; only `rewards` changes and nothing else in
    /// the run (no gold granted, F5-32).
    func test_UT_RWD_04_combinedDrawOrderOfTheGenerator() throws {
        for profile in [RulesetProfile.core, .expanded] {
            let database = try PackLoader.load(profile: profile).database
            let gen = RewardGenerator(database: database, balance: balance)
            let pool = DieDropFactory(database: database, balance: balance).pool(profile == .core ? .core : .expanded)
            var run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(0x54_0041),
                                            ruleset: profile == .core ? .core : .expanded, stage: "stage.gravefields",
                                            meta: .empty, database: database, balance: balance)
            var combos = Set<[Bool]>()
            for i in 0..<3000 {
                run.floor = i % 10 + 1
                let before = run
                var copy = run.rng.state(of: .rewards)
                let expected = try expectedReward(floor: run.floor, stage: 1, pool: pool, gearDB: database, &copy,
                                                  ruleset: run.ruleset)
                let reward = try XCTUnwrap(try gen.generate(encounter: .normal, &run))
                XCTAssertEqual(reward, expected, "\(profile) draw \(i)")
                XCTAssertEqual(run.rng.state(of: .rewards), copy, "\(profile): same number of draws, draw \(i)")
                XCTAssertEqual(others(run.rng, except: .rewards), others(before.rng, except: .rewards),
                               "only stream rewards draws")
                XCTAssertEqual(everythingBut(run, rewards: before.rng.state(of: .rewards)), before,
                               "nothing but the stream rewards changes (gold is not granted here)")
                XCTAssertEqual(reward.gold, Self.goldTable[0][run.floor - 1])
                if !reward.dieOptions.isEmpty { XCTAssertEqual(reward.dieOptions.count, 2) }
                combos.insert([reward.gear != nil, !reward.dieOptions.isEmpty])
            }
            XCTAssertEqual(combos.count, 4, "\(profile): nothing, only gear, only die, both")
        }
    }

    // MARK: UT-RWD-06 — only `normal` and, since step 5.8, `shadow` give a reward (F5-37, F5-121 S-4)

    func test_UT_RWD_06_encounterTypes() throws {
        for seed: UInt64 in [1, 2, 3] {
            let run = try newRun(seed: seed)
            // A won shadow fight is rewarded with the shadow gold (× drops.shadowGoldMult); details in ShadowDuelTests.
            var shadow = run
            let shadowReward = try XCTUnwrap(try generator.generate(encounter: .shadow, &shadow))
            XCTAssertGreaterThanOrEqual(shadowReward.gold, Self.goldTable[0][run.floor - 1])
            for encounter in [CombatState.Encounter.champion, .elite, .boss, .duel] {
                var copy = run
                XCTAssertNil(try generator.generate(encounter: encounter, &copy), "\(encounter)")
                XCTAssertEqual(copy, run, "\(encounter): no reward and no draw from any stream")
                // Also without a valid Stage: a type without a reward does not look at the run at all.
                var bad = run
                bad.stageID = "stage.ashrose_garden"
                let badBefore = bad
                XCTAssertNil(try generator.generate(encounter: encounter, &bad))
                XCTAssertEqual(bad, badBefore)
            }
            var normal = run
            let reward = try XCTUnwrap(try generator.generate(encounter: .normal, &normal))
            XCTAssertEqual(reward.gold, Self.goldTable[0][run.floor - 1])
            XCTAssertNotEqual(normal.rng.state(of: .rewards), run.rng.state(of: .rewards), "normal draws the chances")
        }
        // Every case of the enum is covered: four without a reward, plus normal.
        XCTAssertEqual(Set([CombatState.Encounter.shadow, .champion, .elite, .boss, .normal].map(\.rawValue)),
                       Set(["normal", "shadow", "champion", "elite", "boss"]))
    }

    /// A Stage that is not ready (or unknown) is an error before any draw; the run is unchanged. Stage 2–3 are ready
    /// since step 5.10 (F5-127): the not-ready example is the expansion stage, which the core profile does not load.
    func test_UT_RWD_06_unknownStageIsAnErrorWithoutDraws() throws {
        for id: ContentID in ["stage.ashrose_garden", "stage.nowhere"] {
            var run = try newRun()
            run.stageID = id
            let before = run
            XCTAssertThrowsError(try generator.generate(encounter: .normal, &run)) {
                XCTAssertEqual($0 as? RewardGenerator.Error, .unknownStage(id))
            }
            XCTAssertEqual(run, before)
        }
    }

    // MARK: UT-RWD-03 — gear and die drops are independent (F5-38)

    func test_UT_RWD_03_gearAndDieDropsAreIndependentInTheGenerator() throws {
        var run = try newRun(seed: 0x54_0043)
        let n = 40_000
        var cells = [0, 0, 0, 0]   // (no gear, no die), (gear only), (die only), (both)
        for _ in 0..<n {
            let reward = try XCTUnwrap(try generator.generate(encounter: .normal, &run))
            cells[(reward.gear != nil ? 1 : 0) + (reward.dieOptions.isEmpty ? 0 : 2)] += 1
        }
        let g = balance.drops.normalGearChance, d = balance.drops.normalDieChance
        let expected = [(1 - g) * (1 - d), g * (1 - d), (1 - g) * d, g * d].map { $0 * Double(n) }
        let chi = chiSquare(cells, expected)
        XCTAssertLessThan(chi, 16.27, "χ² \(chi) (df 3, p = 0.001), \(cells)")
        XCTAssertGreaterThan(cells[3], 0, "both drops can fall in the same fight")
    }

    // MARK: UT-RWD-05 — the same state gives the same reward

    func test_UT_RWD_05_sameStateSameReward() throws {
        func rewards(_ seed: UInt64) throws -> ([RewardGenerator.CombatReward], RNGStreams) {
            var run = try newRun(seed: seed)
            let list = try (0..<500).map { i -> RewardGenerator.CombatReward in
                run.floor = i % 10 + 1
                return try XCTUnwrap(try generator.generate(encounter: .normal, &run))
            }
            return (list, run.rng)
        }
        let (a, rngA) = try rewards(0x54_0045)
        let (b, rngB) = try rewards(0x54_0045)
        XCTAssertEqual(a, b)
        XCTAssertEqual(rngA, rngB)
        XCTAssertNotEqual(a, try rewards(0x54_0046).0)
        // A copy of the state gives the same reward as the original.
        var original = try newRun(seed: 0x54_0047)
        for _ in 0..<50 { _ = try generator.generate(encounter: .normal, &original) }
        var copy = original
        XCTAssertEqual(try generator.generate(encounter: .normal, &original), try generator.generate(encounter: .normal, &copy))
        XCTAssertEqual(original, copy)
    }

    // MARK: UT-RWD-10 — empty pools and lapsed options through the whole order (F5-42 c, F5-50)

    func test_UT_RWD_10_emptyPoolsAndLapsedOptionsInTheGenerator() throws {
        typealias C = DieDropFactory.Candidate
        let pools: [[C]] = [[], [C(id: "die.only", rarity: .uncommon)], [C(id: "die.r", rarity: .rare)]]
        for (k, pool) in pools.enumerated() {
            var run = try newRun(seed: 0x54_0048 + UInt64(k))
            var dieDrops = 0
            for i in 0..<400 {
                run.floor = i % 10 + 1
                var copy = run.rng.state(of: .rewards)
                let expected = try expectedReward(floor: run.floor, stage: 1, pool: pool, &copy, ruleset: run.ruleset)
                // The die chance on its own, to know whether this fight had a die drop.
                var probe = run.rng.state(of: .rewards)
                _ = probe.chance(balance.drops.normalGearChance)
                let dieDrop = probe.chance(balance.drops.normalDieChance)
                let reward = try XCTUnwrap(try generator.generate(encounter: .normal, diePool: pool, &run))
                XCTAssertEqual(reward, expected, "pool \(k), draw \(i)")
                XCTAssertEqual(run.rng.state(of: .rewards), copy, "pool \(k): every option draws its rarity, only the index draw lapses")
                XCTAssertEqual(reward.dieOptions, dieDrop ? pool.map(\.id) : [], "a smaller pool gives fewer options")
                if dieDrop { dieDrops += 1 }
            }
            XCTAssertGreaterThan(dieDrops, 0)
        }
        // Exact count: a die drop on an empty pool draws two rarities and nothing else after the chances (and the
        // gear details when gear dropped too).
        var seed: UInt64 = 0
        var run = try newRun()
        repeat {
            seed += 1
            run = try newRun(seed: seed)
            var probe = run.rng.state(of: .rewards)
            let g = probe.chance(balance.drops.normalGearChance)
            if !g && probe.chance(balance.drops.normalDieChance) { break }
        } while seed < 10_000
        var rng = run.rng.state(of: .rewards)
        _ = rng.chance(balance.drops.normalGearChance); _ = rng.chance(balance.drops.normalDieChance)
        _ = rng.nextDouble(); _ = rng.nextDouble()
        let reward = try XCTUnwrap(try generator.generate(encounter: .normal, diePool: [], &run))
        XCTAssertEqual(reward, RewardGenerator.CombatReward(gold: Self.goldTable[0][run.floor - 1], gear: nil, dieOptions: []))
        XCTAssertEqual(run.rng.state(of: .rewards), rng, "two rarity draws, no index draw")
    }
}
