import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.5-1: the pure price rules of the shop (BALANCING §8.2, F5-60, F5-61, F5-67). UT-SHOP-01..03; the
/// ShopGenerator (5.5-3) and the RunManager (5.5-6) add the other UT-SHOP IDs.
final class ShopTests: XCTestCase {
    static let profiles: [(profile: RulesetProfile, ruleset: Ruleset, db: ContentDatabase, balance: BalanceConfig)] =
        [(RulesetProfile.core, Ruleset.core), (.expanded, .expanded), (.lab, Ruleset(profile: .lab))].map {
            ($0.0, $0.1, try! PackLoader.load(profile: $0.0).database, try! BalanceConfig.load(profile: $0.0))
        }

    /// The price for a whole base price and k = 0..5, computed independently (Python `fractions`, half away from
    /// zero): round(base × (10 + k) / 10) at the Peddler, round(base × 3/2 × (10 + k) / 10) at the Night Market.
    /// The bases are every catalog price of a hero die, every gear price and the potion charge.
    static let wholeTable: [Int: (peddler: [Int], nightMarket: [Int])] = [
        0: ([0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]),
        25: ([25, 28, 30, 33, 35, 38], [38, 41, 45, 49, 53, 56]),
        30: ([30, 33, 36, 39, 42, 45], [45, 50, 54, 59, 63, 68]),
        35: ([35, 39, 42, 46, 49, 53], [53, 58, 63, 68, 74, 79]),
        40: ([40, 44, 48, 52, 56, 60], [60, 66, 72, 78, 84, 90]),
        50: ([50, 55, 60, 65, 70, 75], [75, 83, 90, 98, 105, 113]),
        60: ([60, 66, 72, 78, 84, 90], [90, 99, 108, 117, 126, 135]),
        65: ([65, 72, 78, 85, 91, 98], [98, 107, 117, 127, 137, 146]),
        70: ([70, 77, 84, 91, 98, 105], [105, 116, 126, 137, 147, 158]),
        75: ([75, 83, 90, 98, 105, 113], [113, 124, 135, 146, 158, 169]),
        80: ([80, 88, 96, 104, 112, 120], [120, 132, 144, 156, 168, 180]),
        90: ([90, 99, 108, 117, 126, 135], [135, 149, 162, 176, 189, 203]),
        100: ([100, 110, 120, 130, 140, 150], [150, 165, 180, 195, 210, 225]),
        110: ([110, 121, 132, 143, 154, 165], [165, 182, 198, 215, 231, 248]),
        120: ([120, 132, 144, 156, 168, 180], [180, 198, 216, 234, 252, 270]),
        130: ([130, 143, 156, 169, 182, 195], [195, 215, 234, 254, 273, 293]),
        140: ([140, 154, 168, 182, 196, 210], [210, 231, 252, 273, 294, 315]),
        160: ([160, 176, 192, 208, 224, 240], [240, 264, 288, 312, 336, 360]),
    ]
    static let engravingTable: [(peddler: [Int], nightMarket: [Int])] = [
        ([30, 33, 36, 39, 42, 45], [45, 50, 54, 59, 63, 68]),  // n = 0, base 30.0
        ([45, 50, 54, 59, 63, 68], [68, 74, 81, 88, 95, 101]),  // n = 1, base 45.0
        ([68, 74, 81, 88, 95, 101], [101, 111, 122, 132, 142, 152]),  // n = 2, base 67.5
    ]

    func factors(_ kind: ShopKind, _ balance: BalanceConfig) -> ShopPriceFactors { ShopPricing.factors(for: kind, balance: balance) }

    func table(_ base: Int, _ kind: ShopKind, file: StaticString = #filePath, line: UInt = #line) -> [Int] {
        guard let row = Self.wholeTable[base] else { XCTFail("no table row for base \(base)", file: file, line: line); return [] }
        return kind == .peddler ? row.peddler : row.nightMarket
    }

    // MARK: UT-SHOP-01 — factors, base prices and the fixed price table

    func test_UT_SHOP_01_factorsComeFromTheBalance() {
        for p in Self.profiles {
            let peddler = factors(.peddler, p.balance), night = factors(.nightMarket, p.balance)
            XCTAssertEqual(peddler, ShopPriceFactors(marketMilli: 1000, inflationMilli: 100, engravingBase: 30,
                                                     engravingGrowthMilli: 1500, potionPrice: 35, rerollBase: 10, rerollStep: 5),
                           "\(p.profile)")
            var expected = peddler
            expected.marketMilli = 1500
            XCTAssertEqual(night, expected, "\(p.profile): only the market factor differs")
        }
    }

    func test_UT_SHOP_01_basePrices() throws {
        for p in Self.profiles {
            // Dice: the catalog price `balance.price`, not `economy.diePrice` (F5-61, W4).
            let heroDice = p.db.ready(.die).filter(\.isHeroDie)
            XCTAssertFalse(heroDice.isEmpty)
            for die in heroDice {
                XCTAssertEqual(try ShopPricing.dieBasePrice(die), die.balance["price"]?.intValue, "\(die.id)")
            }
            let bone = try XCTUnwrap(p.db[ContentID("die.bone")]), iron = try XCTUnwrap(p.db[ContentID("die.iron")])
            XCTAssertEqual(try ShopPricing.dieBasePrice(bone), 25, "Bone differs from 30 on purpose")
            XCTAssertEqual(try ShopPricing.dieBasePrice(iron), 40, "Iron differs from 30 on purpose")
            let gate = try XCTUnwrap(p.db[ContentID("tile.gate")])
            XCTAssertThrowsError(try ShopPricing.dieBasePrice(gate)) {
                XCTAssertEqual($0 as? ShopPricing.Error, .noDiePrice(ContentID("tile.gate")))
            }
            // Gear: `economy.gearPrice` in the order common, uncommon, rare, legendary.
            XCTAssertEqual(try [Rarity.common, .uncommon, .rare, .legendary].map { try ShopPricing.gearBasePrice($0, balance: p.balance) },
                           [30, 50, 90, 160])
            XCTAssertThrowsError(try ShopPricing.gearBasePrice(.mythic, balance: p.balance)) {
                XCTAssertEqual($0 as? ShopPricing.Error, .noGearPrice(.mythic))
            }
            XCTAssertEqual(factors(.peddler, p.balance).potionPrice, 35)
        }
    }

    /// Every whole base price × k = 0..5 × Peddler and Night Market against the fixed table.
    func test_UT_SHOP_01_priceTable() {
        for p in Self.profiles {
            for kind in ShopKind.allCases {
                let f = factors(kind, p.balance)
                for base in Self.wholeTable.keys.sorted() {
                    let got = (0...5).map { ShopPricing.price(base: base, purchases: $0, factors: f) }
                    XCTAssertEqual(got, table(base, kind), "\(p.profile) \(kind) base \(base)")
                }
            }
        }
    }

    /// Every price the shop can ask in these profiles is in the table: each die of the drop pool, each gear rarity
    /// and the potion charge (so the table covers the real content, not only chosen numbers).
    func test_UT_SHOP_01_tableCoversEveryOfferableItem() throws {
        for p in Self.profiles {
            var bases = try DieDropFactory(database: p.db, balance: p.balance).pool(p.ruleset).map { try ShopPricing.dieBasePrice(XCTUnwrap(p.db[$0.id])) }
            bases += try RewardRules.rarityOrder.map { try ShopPricing.gearBasePrice($0, balance: p.balance) }
            bases.append(factors(.peddler, p.balance).potionPrice)
            for base in bases { XCTAssertNotNil(Self.wholeTable[base], "\(p.profile): base \(base) missing from the table") }
        }
    }

    // MARK: UT-SHOP-02 — the engraving service, rounding and overflow

    func test_UT_SHOP_02_engravingPrices() {
        for p in Self.profiles {
            for kind in ShopKind.allCases {
                let f = factors(kind, p.balance)
                XCTAssertEqual((0...2).map { ShopPricing.engravingBasePrice(existing: $0, factors: f) },
                               [ExactPrice(30), ExactPrice(45), ExactPrice(135, 2)], "30 × 1,5^n")
                for n in 0...2 {
                    let row = Self.engravingTable[n]
                    let got = (0...5).map { ShopPricing.engravingPrice(existing: n, purchases: $0, factors: f) }
                    XCTAssertEqual(got, kind == .peddler ? row.peddler : row.nightMarket, "\(p.profile) \(kind) n = \(n)")
                }
            }
            // n = 0, 1, 2 at k = 0: 30, 45, 68 at the Peddler; 45, 68, 101 at the Night Market (F5-61).
            XCTAssertEqual((0...2).map { ShopPricing.engravingPrice(existing: $0, purchases: 0, factors: factors(.peddler, p.balance)) },
                           [30, 45, 68])
            XCTAssertEqual((0...2).map { ShopPricing.engravingPrice(existing: $0, purchases: 0, factors: factors(.nightMarket, p.balance)) },
                           [45, 68, 101])
        }
    }

    func test_UT_SHOP_02_exactFractionsAndRounding() {
        XCTAssertEqual(ExactPrice(1500, 1000), ExactPrice(3, 2), "always reduced")
        XCTAssertEqual(ExactPrice(0, 7), ExactPrice(0))
        XCTAssertEqual(ExactPrice(3, -2), ExactPrice(-3, 2), "positive denominator")
        XCTAssertNil(ExactPrice(1, 0))
        XCTAssertNil(ExactPrice(Int.min), "|Int.min| does not fit")
        // Half away from zero, one rounding at the end: 67,5 · 74,25 · 101,25 · 111,375 · 121,5 · 0,5 · −2,5 · −7/3.
        let cases: [(Int, Int, Int)] = [(135, 2, 68), (297, 4, 74), (405, 4, 101), (891, 8, 111), (243, 2, 122),
                                         (1, 2, 1), (49, 100, 0), (-5, 2, -3), (-7, 3, -2), (Int.max, 1, Int.max)]
        for (n, d, expected) in cases {
            XCTAssertEqual(ExactPrice(n, d)?.roundedHalfAwayFromZero, expected, "\(n)/\(d)")
        }
        // Cross-reduction: only a result that does not fit is nil.
        XCTAssertEqual(ExactPrice(Int.max, 3)?.times(ExactPrice(3, Int.max)!), ExactPrice(1))
        XCTAssertNil(ExactPrice(Int.max)?.times(ExactPrice(2)!))
    }

    /// F5-67: a price that does not fit is unpayable (`nil`); never a silent wrap-around, in no step.
    func test_UT_SHOP_02_overflowIsUnpayable() {
        let peddler = factors(.peddler, Self.profiles[0].balance), night = factors(.nightMarket, Self.profiles[0].balance)
        // The base at the edge: base × 1000 × 1000 must fit (the fixed formula, F5-61).
        let maxBase = Int.max / 1_000_000
        XCTAssertEqual(ShopPricing.price(base: maxBase, purchases: 0, factors: peddler), maxBase)
        XCTAssertNil(ShopPricing.price(base: maxBase + 1, purchases: 0, factors: peddler))
        XCTAssertNil(ShopPricing.price(base: maxBase, purchases: 1, factors: peddler), "× 1100 does not fit")
        XCTAssertNil(ShopPricing.price(base: maxBase, purchases: 0, factors: night), "× 1500 does not fit")
        XCTAssertNil(ShopPricing.price(base: Int.max, purchases: 0, factors: peddler))
        // The inflation term: 100 × k, 1000 + 100 × k, and the product with base × market.
        XCTAssertNil(ShopPricing.price(base: 30, purchases: Int.max, factors: peddler))
        XCTAssertNil(ShopPricing.price(base: 30, purchases: Int.max / 100 + 1, factors: peddler), "100 × k overflows")
        XCTAssertNil(ShopPricing.price(base: 30, purchases: Int.max / 100, factors: peddler), "1000 + 100 × k overflows")
        let maxK = (Int.max / 30_000 - 1000) / 100
        XCTAssertEqual(ShopPricing.price(base: 30, purchases: maxK, factors: peddler), 30 + 3 * maxK, "30 × (1000 + 100k) / 1000")
        XCTAssertNil(ShopPricing.price(base: 30, purchases: maxK + 1, factors: peddler), "30 × 1000 × (1000 + 100k) overflows")
        // A large but fitting k still has an exact price: 30 × (10 + k) / 10 = 3 × (10 + k).
        XCTAssertEqual(ShopPricing.price(base: 30, purchases: 1_000_000, factors: peddler), 3_000_030)
        // Engraving growth: 30 × 1,5^n stops fitting at some n and stays unpayable after that.
        var last = 0, firstNil: Int?
        for n in 0..<80 {
            let price = ShopPricing.engravingPrice(existing: n, purchases: 0, factors: peddler)
            if let price {
                XCTAssertNil(firstNil, "n = \(n): a price after an overflow")
                XCTAssertGreaterThanOrEqual(price, last, "n = \(n): never smaller (no wrap-around)")
                last = price
            } else if firstNil == nil { firstNil = n }
        }
        XCTAssertNotNil(firstNil)
        XCTAssertNil(ShopPricing.engravingBasePrice(existing: 200, factors: peddler))
        // Over k with a large base: non-decreasing until unpayable, then unpayable.
        for kind in ShopKind.allCases {
            var previous = 0, sawNil = false
            for k in stride(from: 0, through: 200_000, by: 997) {
                let price = ShopPricing.price(base: 1 << 30, purchases: k, factors: factors(kind, Self.profiles[0].balance))
                if let price {
                    XCTAssertFalse(sawNil, "\(kind) k = \(k)")
                    XCTAssertGreaterThanOrEqual(price, previous, "\(kind) k = \(k)")
                    previous = price
                } else { sawNil = true }
            }
            XCTAssertTrue(sawNil, "\(kind)")
        }
        // Absurd factors overflow too, and are unpayable.
        var absurd = peddler
        absurd.marketMilli = Int.max
        XCTAssertNil(ShopPricing.price(base: 30, purchases: 0, factors: absurd))
        absurd = peddler
        absurd.inflationMilli = Int.max
        XCTAssertNil(ShopPricing.price(base: 30, purchases: 2, factors: absurd))
    }

    // MARK: UT-SHOP-03 — reroll

    func test_UT_SHOP_03_rerollPrice() {
        for p in Self.profiles {
            for kind in ShopKind.allCases {
                // 10 + 5 × r; no market factor and no inflation (F5-61, W11).
                XCTAssertEqual((0...5).map { ShopPricing.rerollPrice(rerolls: $0, factors: factors(kind, p.balance)) },
                               [10, 15, 20, 25, 30, 35], "\(p.profile) \(kind)")
            }
        }
        let f = factors(.peddler, Self.profiles[0].balance)
        let lastFitting = (Int.max - 10) / 5
        XCTAssertEqual(ShopPricing.rerollPrice(rerolls: lastFitting, factors: f), 10 + 5 * lastFitting)
        XCTAssertNil(ShopPricing.rerollPrice(rerolls: lastFitting + 1, factors: f), "10 + 5 × r overflows")
        XCTAssertNil(ShopPricing.rerollPrice(rerolls: Int.max, factors: f), "5 × r overflows")
        var absurd = f
        absurd.rerollBase = Int.max
        XCTAssertEqual(ShopPricing.rerollPrice(rerolls: 0, factors: absurd), Int.max)
        XCTAssertNil(ShopPricing.rerollPrice(rerolls: 1, factors: absurd))
    }

    // MARK: Exact arithmetic (F5-61): no floating point after reading the balance

    /// The shop code never computes with `Double` or rounds floating point values: the fractional balance values are
    /// read once through `Milli.from` (thousandths), everything after that is integer arithmetic, so the price is the
    /// same on Linux and macOS.
    func test_UT_SHOP_01_noFloatingPointInShopCode() throws {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CinderCore/Shop")
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".swift") }.sorted()
        XCTAssertFalse(files.isEmpty)
        for file in files {
            let code = try String(contentsOf: dir.appendingPathComponent(file), encoding: .utf8)
                .components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            for (i, line) in code.enumerated() {
                for token in ["Double", "Float", ".rounded(", "sqrt", "pow("] {
                    XCTAssertFalse(line.contains(token), "\(file): '\(token)' in \(line) (\(i))")
                }
            }
        }
    }
}
