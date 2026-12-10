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

/// The hero's equipment as the dice tray shows it during and after a fight (F5-118): the piece in each slot and the
/// hero's combat stats as the engine computes them (`StatModifierStack`, gear, blessings and all).
public struct EquipmentView: Equatable, Sendable {
    public struct Slot: Equatable, Sendable, Identifiable {
        public let slot: GearSlot
        /// The piece in the slot; nil when it is empty.
        public let gear: GearInstance?
        public var id: GearSlot { slot }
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
        slots = GearSlot.allCases.map { Slot(slot: $0, gear: run.hero.gear[$0.rawValue]) }
        let combat = StatModifierStack(database: database, balance: balance).hero(run).combatStats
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
