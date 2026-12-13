import Foundation
import CinderCore

/// A combat stat of the hero as the screen names and formats it (F5-118). The raw values are those of the engine's
/// `CombatStats` and of the gear lines, in thousandths (R-2): ATK +3 = 3000, Crit +3 % = 30, Speed ×1,0 = 1000.
public enum HeroStat: String, CaseIterable, Sendable {
    case maxHP, atk, def, speed, critRate, critDmg, evasion, accuracy, lifesteal, regen, counter, killRecovery

    public enum Unit: Sendable { case flat, percent, multiplier }

    /// How the stat reads: points (HP, ATK, DEF, Regen), a percentage (chances and shares) or a multiplier.
    public var unit: Unit {
        switch self {
        case .maxHP, .atk, .def, .regen: return .flat
        case .critRate, .evasion, .accuracy, .lifesteal, .counter, .killRecovery: return .percent
        case .speed, .critDmg: return .multiplier
        }
    }

    /// The stats the bar always shows; the others only when they are not zero.
    public var isMain: Bool {
        switch self {
        case .maxHP, .atk, .def, .speed, .critRate, .critDmg, .evasion: return true
        case .accuracy, .lifesteal, .regen, .counter, .killRecovery: return false
        }
    }

    public var label: UIKey {
        switch self {
        case .maxHP: return .statMaxHP
        case .atk: return .statAtk
        case .def: return .statDef
        case .speed: return .statSpeed
        case .critRate: return .statCritRate
        case .critDmg: return .statCritDmg
        case .evasion: return .statEvasion
        case .accuracy: return .statAccuracy
        case .lifesteal: return .statLifesteal
        case .regen: return .statRegen
        case .counter: return .statCounter
        case .killRecovery: return .statKillRecovery
        }
    }

    /// The value of this stat in `stats`, in thousandths (max HP too).
    public func milli(in stats: CombatStats) -> Int {
        switch self {
        case .maxHP: return stats.maxHP * 1000
        case .atk: return stats.atkMilli
        case .def: return stats.defMilli
        case .speed: return stats.speedMilli
        case .critRate: return stats.critRateMilli
        case .critDmg: return stats.critDmgMilli
        case .evasion: return stats.evasionMilli
        case .accuracy: return stats.accuracyMilli
        case .lifesteal: return stats.lifestealMilli
        case .regen: return stats.regenMilli
        case .counter: return stats.counterMilli
        case .killRecovery: return stats.killRecoveryMilli
        }
    }

    /// The value as text: a total ("12", "5%", "×1.5") or, `signed`, a gear line ("+3", "+3%", "+0.2×").
    public func format(_ milli: Int, signed: Bool) -> String {
        let sign = signed && milli >= 0 ? "+" : ""
        switch unit {
        case .flat: return sign + Self.number(Double(milli) / 1000, decimals: 2)
        case .percent: return sign + Self.number(Double(milli) / 10, decimals: 1) + "%"
        case .multiplier:
            let value = Self.number(Double(milli) / 1000, decimals: 2)
            return signed ? sign + value + "×" : "×" + value
        }
    }

    /// A number with at most `decimals` decimals and no trailing zeros, with a point.
    static func number(_ value: Double, decimals: Int) -> String {
        let scale = pow(10, Double(decimals))
        let rounded = (value * scale).rounded() / scale
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        var text = String(format: "%.\(decimals)f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        return text
    }
}

/// The hero's equipment as the dice tray shows it during and after a fight (F5-118): the piece in each slot with what it
/// adds itself (F5-148), and the hero's total combat stats as the engine computes them (`StatModifierStack`, gear,
/// blessings and all).
public struct EquipmentView: Equatable, Sendable {
    public struct Slot: Equatable, Sendable, Identifiable {
        public let slot: GearSlot
        /// The piece in the slot; nil when it is empty.
        public let gear: GearInstance?
        /// What the piece adds to the hero's stats (F5-148): one entry per stat and kind, in the order of `HeroStat`;
        /// empty for an empty slot.
        public let stats: [PieceStat]
        public var id: GearSlot { slot }
    }

    /// One stat of a gear piece (F5-148): a flat amount ("+3 ATK", "+2% Evasion"), a relative amount ("+10% ATK") or a
    /// factor ("ATK ×1.2", an archetype), summed (flat, relative) or multiplied (factor) over the piece's lines and
    /// effects. In thousandths, as `HeroStat`.
    public struct PieceStat: Equatable, Sendable, Identifiable {
        public enum Kind: String, Sendable, CaseIterable { case flat, relative, factor }
        public let stat: HeroStat
        public let kind: Kind
        public let milli: Int
        public var id: String { "\(stat.rawValue).\(kind.rawValue)" }

        public init(stat: HeroStat, kind: Kind, milli: Int) {
            self.stat = stat; self.kind = kind; self.milli = milli
        }

        /// The amount as text: "+3", "+2%" (flat, in the stat's own unit), "+10%" (relative), "×1.2" (factor).
        public var valueText: String {
            switch kind {
            case .flat: return stat.format(milli, signed: true)
            case .relative: return (milli >= 0 ? "+" : "") + HeroStat.number(Double(milli) / 10, decimals: 1) + "%"
            case .factor: return "×" + HeroStat.number(Double(milli) / 1000, decimals: 2)
            }
        }

        /// The stats of `piece`, from the engine's own contributions (`StatModifierStack.gearContributions`).
        public static func of(_ piece: GearInstance, ruleset: Ruleset, stack: StatModifierStack) -> [PieceStat] {
            let parts = stack.gearContributions(of: piece, ruleset: ruleset)
            return HeroStat.allCases.flatMap { stat -> [PieceStat] in
                let mine = parts.filter { $0.stat.rawValue == stat.rawValue }.map(\.contribution)
                return Kind.allCases.compactMap { kind -> PieceStat? in
                    let value: Double
                    switch kind {
                    case .flat: value = mine.filter { $0.kind == .flat }.map(\.amount).reduce(0, +)
                    case .relative: value = mine.filter { $0.kind == .pct }.map(\.amount).reduce(0, +)
                    case .factor:
                        let factors = mine.filter { $0.kind == .mul }
                        guard !factors.isEmpty else { return nil }
                        value = factors.map(\.amount).reduce(1, *)
                    }
                    let milli = Int((value * 1000).rounded(.toNearestOrAwayFromZero))
                    let neutral = kind == .factor ? 1000 : 0
                    return milli == neutral ? nil : PieceStat(stat: stat, kind: kind, milli: milli)
                }
            }
        }
    }

    public struct Stat: Equatable, Sendable, Identifiable {
        public let stat: HeroStat
        public let milli: Int
        public var id: HeroStat { stat }
    }

    /// The four slots, in the order of `GearSlot`.
    public let slots: [Slot]
    /// The main stats always, the others when they are not zero; in the order of `HeroStat`.
    public let stats: [Stat]

    public init(run: RunState, database: ContentDatabase, balance: BalanceConfig) {
        let stack = StatModifierStack(database: database, balance: balance)
        slots = GearSlot.allCases.map { slot in
            let gear = run.hero.gear[slot.rawValue]
            return Slot(slot: slot, gear: gear, stats: gear.map { PieceStat.of($0, ruleset: run.ruleset, stack: stack) } ?? [])
        }
        let combat = stack.hero(run).combatStats
        stats = HeroStat.allCases.compactMap { stat in
            let milli = stat.milli(in: combat)
            return Self.shows(stat, milli: milli) ? Stat(stat: stat, milli: milli) : nil
        }
    }

    /// Whether the bar shows `stat` with this value: a main stat always, another only when it is not zero.
    public static func shows(_ stat: HeroStat, milli: Int) -> Bool { stat.isMain || milli != 0 }

    /// The equipment is shown in the phases of a fight and of its reward.
    public static func isShown(in phase: RunPhase) -> Bool { phase == .combat || phase == .reward }
}
