import Foundation

// ShopPricing (Fase 5 step 5.5-1; BALANCING §8.2, DECISION_LOG F5-60, F5-61, F5-67): the pure price rules of the
// Peddler (Smous) and the Night Market (Nachtmarkt). Nothing here is wired into the run yet: the ShopGenerator (5.5-3)
// and the RunManager (5.5-6) use these rules.
//
// price = roundHalfAwayFromZero(base × market × (1 + inflation × k)), k = purchases in this visit (F5-61, additive).
// Every number comes from BalanceConfig (TR-7). The fractional balance values (market factor, inflation, engraving
// growth) are read once in thousandths (`Milli`, R-2); after that everything is exact integer arithmetic on reduced
// fractions with one rounding at the end, so Linux and macOS give the same price. Every step is checked: a price
// that does not fit in `Int` is unpayable (`nil`), never a silent wrap-around (F5-67).

/// The two kinds of shop (F5-59).
public enum ShopKind: String, Codable, Sendable, Equatable, CaseIterable {
    /// The Peddler (Smous): active on floor 3, 6 and 9 only (F5-02); market factor 1; reroll allowed.
    case peddler
    /// The Night Market (Nachtmarkt): active on every floor (F5-67); market factor `nightMarketMult`; no reroll.
    case nightMarket

    /// The board tile of the shop: the Smous on its side (`BoardGenerator.shopTile`, F5-01), the Night Market on the
    /// corner of `BoardGenerator.cornerTiles` that holds it (GAME_DESIGN §4.1).
    public var tile: ContentID {
        switch self {
        case .peddler: return BoardGenerator.shopTile
        case .nightMarket: return "tile.night_market"
        }
    }
}

/// The factors and base values a visit prices with (F5-63, W13). They are taken from the BalanceConfig when the shop
/// opens and are saved with the visit (`PendingShop.factors`, step 5.5-4); prices are always computed from these values, never from a newer BalanceConfig.
public struct ShopPriceFactors: Codable, Equatable, Sendable {
    /// Market factor in thousandths: 1000 for the Peddler, `nightMarketMult` for the Night Market.
    public var marketMilli: Int
    /// Inflation per purchase in thousandths (`inflationPerPurchase`).
    public var inflationMilli: Int
    /// The engraving price before growth (`engravingBase`).
    public var engravingBase: Int
    /// The engraving growth per existing engraving in thousandths (`engravingGrowth`).
    public var engravingGrowthMilli: Int
    /// The base price of one potion charge (`potionChargePrice`).
    public var potionPrice: Int
    /// The first reroll (`shopRerollBase`) and the step per earlier reroll in the visit (`shopRerollStep`).
    public var rerollBase: Int
    public var rerollStep: Int
}

/// An exact fraction with a positive denominator, always reduced. Every operation is
/// checked: `nil` means the result does not fit in `Int`.
struct ExactPrice: Equatable, Sendable {
    let numerator: Int
    let denominator: Int

    /// `nil` for a zero denominator or when the reduced fraction does not fit.
    init?(_ numerator: Int, _ denominator: Int = 1) {
        guard denominator != 0 else { return nil }
        let g = ExactPrice.gcd(numerator.magnitude, denominator.magnitude)
        let n = numerator.magnitude / g, d = denominator.magnitude / g
        guard n <= UInt(Int.max), d <= UInt(Int.max) else { return nil }
        self.numerator = (numerator < 0) != (denominator < 0) ? -Int(n) : Int(n)
        self.denominator = Int(d)
    }

    /// self × other with cross-reduction first, so only a result that really does not fit gives `nil`.
    func times(_ other: ExactPrice) -> ExactPrice? {
        let g1 = Int(ExactPrice.gcd(numerator.magnitude, other.denominator.magnitude))
        let g2 = Int(ExactPrice.gcd(other.numerator.magnitude, denominator.magnitude))
        let (n, nOverflow) = (numerator / g1).multipliedReportingOverflow(by: other.numerator / g2)
        let (d, dOverflow) = (denominator / g2).multipliedReportingOverflow(by: other.denominator / g1)
        guard !nOverflow, !dOverflow else { return nil }
        return ExactPrice(n, d)
    }

    /// Rounds half away from zero (BALANCING T6): 67,5 → 68, 74,25 → 74, −2,5 → −3. `nil` only when rounding
    /// away from zero passes the range of `Int`.
    var roundedHalfAwayFromZero: Int? {
        let q = numerator / denominator, r = (numerator % denominator).magnitude
        let d = UInt(denominator)
        guard r >= d - r else { return q }
        let (rounded, overflow) = numerator < 0 ? q.subtractingReportingOverflow(1) : q.addingReportingOverflow(1)
        return overflow ? nil : rounded
    }

    private static func gcd(_ a: UInt, _ b: UInt) -> UInt {
        var a = a, b = b
        while b != 0 { (a, b) = (b, a % b) }
        return a == 0 ? 1 : a
    }
}

enum ShopPricing {
    enum Error: Swift.Error, Equatable {
        /// A die without `balance.price` (CV-03 requires one for every hero die).
        case noDiePrice(ContentID)
        /// `economy.gearPrice` has no entry for this rarity.
        case noGearPrice(Rarity)
    }

    // MARK: Factors (F5-61, F5-63)

    /// The factors of a visit to `kind`, read once from `balance`. The Night Market factor holds for everything,
    /// the engraving service included; the reroll prices are never multiplied (the Night Market has no reroll).
    static func factors(for kind: ShopKind, balance: BalanceConfig) -> ShopPriceFactors {
        let economy = balance.economy
        return ShopPriceFactors(
            marketMilli: kind == .nightMarket ? Milli.from(economy.nightMarketMult) : Milli.scale,
            inflationMilli: Milli.from(economy.inflationPerPurchase),
            engravingBase: economy.engravingBase,
            engravingGrowthMilli: Milli.from(economy.engravingGrowth),
            potionPrice: economy.potionChargePrice,
            rerollBase: economy.shopRerollBase,
            rerollStep: economy.shopRerollStep)
    }

    // MARK: Base prices (F5-61, W4)

    /// The base price of a die: its catalog price `balance.price` (CONTENT_CATALOG §5), not `economy.diePrice`
    /// (F5-61: Bone 25 and Iron 40 differ from 30 on purpose).
    static func dieBasePrice(_ die: ContentDefinition) throws -> Int {
        guard let price = die.balance["price"]?.intValue else { throw Error.noDiePrice(die.id) }
        return price
    }

    /// The base price of a gear piece of `rarity`: `economy.gearPrice` in the order of `RewardRules.rarityOrder`.
    static func gearBasePrice(_ rarity: Rarity, balance: BalanceConfig) throws -> Int {
        guard let index = RewardRules.rarityOrder.firstIndex(of: rarity), index < balance.economy.gearPrice.count else {
            throw Error.noGearPrice(rarity)
        }
        return balance.economy.gearPrice[index]
    }

    /// The exact engraving base for a die that already has `existing` engravings: engravingBase × growth^n
    /// (30, 45, 67,5 for n = 0, 1, 2). `nil` when it does not fit.
    static func engravingBasePrice(existing n: Int, factors: ShopPriceFactors) -> ExactPrice? {
        precondition(n >= 0, "negative engraving count")
        guard var price = ExactPrice(factors.engravingBase), let growth = ExactPrice(factors.engravingGrowthMilli, Milli.scale) else {
            return nil
        }
        for _ in 0..<n {
            guard let next = price.times(growth) else { return nil }
            price = next
        }
        return price
    }

    // MARK: Prices (F5-61, F5-67)

    /// The price after `k` purchases in this visit: round(base × market × (1 + inflation × k)), one rounding at the
    /// end. The formula is fixed: numerator = base.numerator × marketMilli × (1000 + inflationMilli × k), denominator =
    /// base.denominator × 1000 × 1000, every product and sum checked, no cross-reduction. So the limit is monotone:
    /// with positive factors a price that is unpayable at k stays unpayable at every larger k. `nil` means unpayable:
    /// some step does not fit in `Int` (F5-67); the action is then not legal.
    static func price(base: ExactPrice, purchases k: Int, factors: ShopPriceFactors) -> Int? {
        precondition(k >= 0, "negative purchase count")
        guard let inflation = checked(factors.inflationMilli.multipliedReportingOverflow(by: k)),
              let growth = checked(Milli.scale.addingReportingOverflow(inflation)),
              let marked = checked(base.numerator.multipliedReportingOverflow(by: factors.marketMilli)),
              let numerator = checked(marked.multipliedReportingOverflow(by: growth)),
              let scaled = checked(base.denominator.multipliedReportingOverflow(by: Milli.scale)),
              let denominator = checked(scaled.multipliedReportingOverflow(by: Milli.scale)),
              let exact = ExactPrice(numerator, denominator) else { return nil }
        return exact.roundedHalfAwayFromZero
    }

    /// The price of an item with a whole base price (a die, a gear piece, the potion charge) after `k` purchases.
    static func price(base: Int, purchases k: Int, factors: ShopPriceFactors) -> Int? {
        guard let exact = ExactPrice(base) else { return nil }
        return price(base: exact, purchases: k, factors: factors)
    }

    /// The price of one engraving on a die with `existing` engravings after `k` purchases (F5-60, F5-61).
    static func engravingPrice(existing n: Int, purchases k: Int, factors: ShopPriceFactors) -> Int? {
        guard let base = engravingBasePrice(existing: n, factors: factors) else { return nil }
        return price(base: base, purchases: k, factors: factors)
    }

    /// The price of the next reroll after `r` rerolls in this visit: shopRerollBase + shopRerollStep × r (F5-61,
    /// W11). No market factor, no inflation. `nil` means unpayable (F5-67).
    static func rerollPrice(rerolls r: Int, factors: ShopPriceFactors) -> Int? {
        precondition(r >= 0, "negative reroll count")
        guard let step = checked(factors.rerollStep.multipliedReportingOverflow(by: r)) else { return nil }
        return checked(factors.rerollBase.addingReportingOverflow(step))
    }

    /// The value of a checked operation, or `nil` when it overflowed.
    private static func checked(_ result: (partialValue: Int, overflow: Bool)) -> Int? {
        result.overflow ? nil : result.partialValue
    }
}
