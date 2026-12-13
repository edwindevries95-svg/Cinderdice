import Foundation

// What goes into a strike and what came out (Fase 4 step 5, TECH §5.5, BALANCING §3.2–3.4).

public enum StrikeKind: String, Codable, Sendable {
    /// A die of the row.
    case normal
    /// The Echo strike (highest die, rite mult 1, no natural crit; D29).
    case echo
    /// A counter (lowest striking die, rite mult 1, no natural crit, never countered; F4-9).
    case counter
    /// Damage outside a strike (`dealDamage`, pet): no hit, no crit, no counter (F4-20, F4-41).
    case direct
}

/// Everything about one strike that is not a stat of either side. The engine builds it from the roll and the
/// `onStrike` effects (`apply(_:atk:)`).
public struct StrikeInput: Equatable, Sendable {
    public enum CritOverride: String, Codable, Sendable {
        /// Guaranteed crit; can miss (`modifyStrike.crit: "force"`).
        case force
        /// Hits and crits like a natural maximum, without `onNaturalMax` (`bless.ember`, F4-39).
        case natural
    }

    public var kind: StrikeKind
    public var attacker: RollSide
    /// Definitive value of the die (0–9); for `direct` unused.
    public var value: Int
    /// Factor on the value (`die.echo`: `combat.echoMultiplierEchoDie`, F4-58).
    public var valueMult: Double
    /// The die rolled its natural maximum (D20); ignored for Echo and Counter (D29).
    public var isNaturalMax: Bool
    /// The die's natural maximum, for the crit range (F4-8); nil = no range (Echo, Counter, Spiegel, ★).
    public var naturalMax: Int?
    /// Rite mult of a scoring die, 1 otherwise.
    public var riteMult: Double
    /// Σ additive mult (`comboMultAdd`, crown faces: scoring dice only, F4-10, F4-58).
    public var multAdd: Double
    /// Π multiplicative effects (`modifyStrike.mult`: Goud ×0,75, Prisma ×0,5, Tolkroon ×2 …).
    public var multMul: Double
    /// Flat bonuses after the crit factor (`bonusDamage`, `modifyStrike.add`).
    public var flat: Double
    public var critRangeAdd: Int
    public var critOverride: CritOverride?
    /// Doornsteen: the die does not strike (no draws, no strike count; F4-40).
    public var noStrike: Bool
    /// Sudden death (F4-11): factor on the damage before Def, after multCap. 1 until step 7.
    public var damageFactor: Double
    /// `direct` only: ATK multiplier.
    public var atkMult: Double
    /// Fase 6 (F6-2): the strike ignores Def (Klokhamer).
    public var ignoreDef = false
    /// Fase 6 (F6-2): lifesteal factor on a natural-maximum crit (Zuigersgreep); 1 otherwise.
    public var naturalCritLifestealMult = 1.0

    public init(kind: StrikeKind = .normal, attacker: RollSide, value: Int, valueMult: Double = 1, isNaturalMax: Bool = false,
                naturalMax: Int? = nil, riteMult: Double = 1, multAdd: Double = 0, multMul: Double = 1, flat: Double = 0,
                critRangeAdd: Int = 0, critOverride: CritOverride? = nil, noStrike: Bool = false, damageFactor: Double = 1,
                atkMult: Double = 0) {
        self.kind = kind; self.attacker = attacker; self.value = value; self.valueMult = valueMult
        self.isNaturalMax = isNaturalMax; self.naturalMax = naturalMax; self.riteMult = riteMult; self.multAdd = multAdd
        self.multMul = multMul; self.flat = flat; self.critRangeAdd = critRangeAdd; self.critOverride = critOverride
        self.noStrike = noStrike; self.damageFactor = damageFactor; self.atkMult = atkMult
    }

    /// A strike of a die in the roll: value, natural maximum and rite mult from the roll.
    public static func die(_ die: DieRoll, attacker: RollSide, riteMult: Double = 1) -> StrikeInput {
        StrikeInput(attacker: attacker, value: die.final, isNaturalMax: die.isNaturalMax, naturalMax: die.naturalMax, riteMult: riteMult)
    }

    /// Damage outside a strike (`dealDamage`).
    public static func direct(attacker: RollSide, atkMult: Double) -> StrikeInput {
        StrikeInput(kind: .direct, attacker: attacker, value: 0, atkMult: atkMult)
    }

    /// Folds the strike effects of the EffectResolver in (F4-58) and returns the ones the engine handles
    /// (`addEcho`, `dealDamage`). `comboMultAdd` is added as given: the engine passes it only for scoring dice.
    @discardableResult
    public mutating func apply(_ effects: [StrikeEffect], atk: Double) -> [StrikeEffect] {
        var rest: [StrikeEffect] = []
        for effect in effects {
            switch effect {
            case .modifyStrike(let mult, let add, let crit, let no, let echoMult):
                if let mult { multMul *= mult }
                if let add { flat += add }
                if let crit, let c = CritOverride(rawValue: crit) {
                    // `natural` wins over `force`: it also cannot miss.
                    if critOverride != .natural { critOverride = c }
                }
                if no { noStrike = true }
                if let echoMult, kind == .echo { valueMult = max(valueMult, echoMult) }   // highestOnly (die.echo)
            case .bonusDamage(let amount, let m):
                flat += (amount ?? 0) + (m ?? 0) * atk
            case .comboMultAdd(let a):
                multAdd += a
            case .critRangeAdd(let n):
                critRangeAdd += n
            case .ignoreDef:
                ignoreDef = true
            case .naturalCritLifesteal(let m):
                naturalCritLifestealMult *= m
            case .addEcho, .dealDamage:
                rest.append(effect)
            }
        }
        return rest
    }
}

/// The state a strike changes: HP and shield of the defender, heal of the attacker this round.
public struct StrikeState: Equatable, Sendable {
    public var defenderHP: Int
    public var defenderShield: Int
    public var attackerHP: Int
    public var attackerMaxHP: Int
    public var attackerHealedThisRound: Int

    public init(defenderHP: Int, defenderShield: Int = 0, attackerHP: Int, attackerMaxHP: Int, attackerHealedThisRound: Int = 0) {
        self.defenderHP = defenderHP; self.defenderShield = defenderShield; self.attackerHP = attackerHP
        self.attackerMaxHP = attackerMaxHP; self.attackerHealedThisRound = attackerHealedThisRound
    }
}

/// The uniform draws of one strike, in the fixed order of F4-16: hit, crit, counter chance of the defender.
public struct StrikeDraws: Codable, Equatable, Sendable {
    public var hit: Double
    public var crit: Double
    /// Nil for a Counter (never countered) and for `direct`.
    public var counter: Double?

    public init(hit: Double, crit: Double, counter: Double?) { self.hit = hit; self.crit = crit; self.counter = counter }
}

/// Every intermediate value of a strike (TECH §5.5), for the explanation and the golden tests (UT-STR).
public struct StrikeTrace: Codable, Equatable, Sendable {
    public enum HitReason: String, Codable, Sendable { case roll, natural, noStrike, direct }
    public enum CritReason: String, Codable, Sendable { case none, natural, override, range, roll }

    public var kind: StrikeKind
    public var attacker: RollSide
    public var value: Int
    public var draws: StrikeDraws?
    // 1 hit
    public var hitChance: Double
    public var hit: Bool
    public var hitReason: HitReason
    // 2 crit
    public var critChance: Double
    public var crit: Bool
    public var critReason: CritReason
    /// The die rolled its natural maximum (fires `onNaturalMax`; not for overrides or the range).
    public var naturalMax: Bool
    // 3–5
    public var base: Double
    public var multRaw: Double
    public var mult: Double
    public var critFactor: Double
    public var flat: Double
    public var damageFactor: Double
    public var beforeDef: Double
    // 6
    public var def: Double
    public var afterDef: Double
    // 7–8 (rounded once, then the shield absorbs whole points; F4-58)
    public var rounded: Int
    public var absorbed: Int
    public var shieldLeft: Int
    // 9
    /// Damage to HP (never more than the HP left: no overkill).
    public var hpDamage: Int
    public var defenderHPLeft: Int
    public var lifestealHeal: Int
    public var attackerHPLeft: Int
    // 10–11
    /// Trigger names in firing order, for the engine (step 7).
    public var events: [String]
    public var counterChance: Double
    public var counter: Bool

    public var killed: Bool { defenderHPLeft == 0 && hpDamage > 0 }
}
