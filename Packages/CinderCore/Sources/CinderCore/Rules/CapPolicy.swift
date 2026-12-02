/// The only place where caps are applied (TECH §8, P7). Fase 2 provides the clamp functions; the combat systems
/// that call them follow in Fase 3–4.
public struct CapPolicy: Sendable {
    public let caps: BalanceConfig.Caps

    public init(_ config: BalanceConfig) { caps = config.caps }

    public enum CappedStat: String, CaseIterable, Sendable {
        case critRate, critDmg, evasion, lifesteal, counter, killRecovery, speed
    }

    /// Clamps a derived stat to its cap (and floor). Unknown stats are returned unchanged.
    public func clamp(_ stat: CappedStat, _ value: Double) -> Double {
        switch stat {
        case .critRate: return min(max(value, 0), caps.critRate)
        case .critDmg: return min(max(value, 1), caps.critDmg)
        case .evasion: return min(max(value, 0), caps.evasion)
        case .lifesteal: return min(max(value, 0), caps.lifesteal)
        case .counter: return min(max(value, 0), caps.counter)
        case .killRecovery: return min(max(value, 0), caps.killRecovery)
        case .speed: return min(max(value, caps.speedMin), caps.speedMax)
        }
    }

    /// Strike multiplier cap (×6 core, ×8 expanded). Crit is applied separately and is not part of this cap.
    public func capMult(_ mult: Double) -> Double { min(max(mult, 0), caps.multCap) }

    /// Passive healing this round: returns how much of `amount` may still be healed, given what was already healed
    /// this round (Lifesteal + Regen + triggered heals ≤ healPerRoundPct × maxHP; D28). Potions and Kill Recovery
    /// do not go through this function.
    public func allowedPassiveHeal(_ amount: Int, alreadyHealed: Int, maxHP: Int) -> Int {
        let limit = Int((Double(maxHP) * caps.healPerRoundPct).rounded(.toNearestOrAwayFromZero))
        return max(0, min(amount, limit - alreadyHealed))
    }

    public func clampCombatSlots(_ slots: Int) -> Int { min(max(slots, 0), caps.combatSlotsMax) }
    public func clampFaceValue(_ v: Int) -> Int { min(max(v, caps.faceValueMin), caps.faceValueMax) }
    public func clampEngravingTokens(_ n: Int) -> Int { min(max(n, 0), caps.engravingTokensMax) }
    public func clampPotionCapacity(_ n: Int) -> Int { min(max(n, caps.potionCapacityMin), caps.potionCapacityMax) }
}
