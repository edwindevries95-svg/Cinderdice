import Foundation

/// The combat stats in a fixed order (R-5: never iterate a dictionary or set of stats).
public enum StatKey: String, CaseIterable, Codable, Sendable {
    case maxHP, atk, def, accuracy, speed, critRate, critDmg, evasion, lifesteal, regen, counter, killRecovery
}

/// The layers of the stack in their fixed order (TECH §5.3, F4-50). The order of the numbers in the formula does not
/// matter (sums and products); the order of the layers is the order of the explanation.
public enum StatLayer: String, CaseIterable, Codable, Sendable, Comparable {
    case base, archetype, meta, relics, gear, blessings, runGains, upgrades, pet, extensions, enemyTraits, modifiers

    public static func < (a: Self, b: Self) -> Bool { allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)! }
}

/// One contribution: a flat amount (Σplat), a relative amount (Σpct) or a factor (Πmul).
public struct StatContribution: Equatable, Sendable, Codable {
    public enum Kind: String, Codable, Sendable { case flat, pct, mul }
    public var layer: StatLayer
    /// Content ID, `training`, `runGains`, or `<gear ID> line` for a rolled gear line.
    public var source: String
    public var kind: Kind
    /// In the stat's own unit: +3 ATK = 3, +3 % crit = 0.03; pct +8 % = 0.08; mul ×1.2 = 1.2.
    public var amount: Double
}

/// How one stat was built: `(base + Σplat) × (1 + Σpct) × Πmul`, then the floor and the cap.
public struct StatLine: Equatable, Sendable {
    public var stat: StatKey
    public var base: Double
    public var contributions: [StatContribution]

    public var flat: Double { contributions.filter { $0.kind == .flat }.map(\.amount).reduce(0, +) }
    public var pct: Double { contributions.filter { $0.kind == .pct }.map(\.amount).reduce(0, +) }
    public var mul: Double { contributions.filter { $0.kind == .mul }.map(\.amount).reduce(1, *) }
    /// Before floor and cap.
    public var raw: Double { (base + flat) * (1 + pct) * mul }
    /// After CapPolicy.
    public var value: Double = 0
    /// Which bound applied, if any.
    public var bound: CapPolicy.Bound?
}

/// Every stat of one side with its explanation (TECH P9), and the result as frozen `CombatStats` (R-4).
public struct StatBreakdown: Equatable, Sendable {
    public var lines: [StatLine]
    /// Extra crit range (`critRangeAdd`, F4-8): whole faces, no cap.
    public var critRange: [StatContribution]
    /// Effects that were looked at but do not feed the frozen stats, with the reason (conditional, per pip, stub, …).
    public var skipped: [String]

    public func line(_ stat: StatKey) -> StatLine { lines.first { $0.stat == stat }! }
    public func value(_ stat: StatKey) -> Double { line(stat).value }

    /// Whole numbers for the save (R-2): max HP rounded half away from zero, the rest in thousandths.
    public var combatStats: CombatStats {
        CombatStats(maxHP: Int(value(.maxHP).rounded(.toNearestOrAwayFromZero)),
                    atkMilli: Milli.from(value(.atk)), defMilli: Milli.from(value(.def)),
                    accuracyMilli: Milli.from(value(.accuracy)), speedMilli: Milli.from(value(.speed)),
                    critRateMilli: Milli.from(value(.critRate)), critDmgMilli: Milli.from(value(.critDmg)),
                    evasionMilli: Milli.from(value(.evasion)), lifestealMilli: Milli.from(value(.lifesteal)),
                    regenMilli: Milli.from(value(.regen)), counterMilli: Milli.from(value(.counter)),
                    killRecoveryMilli: Milli.from(value(.killRecovery)),
                    critRange: Int(critRange.map(\.amount).reduce(0, +)))
    }
}
