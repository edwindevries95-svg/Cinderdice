import Foundation

// ItemRules (Fase 6, F6-2): passive `custom` rules of relics and gear that change a system outside the effect
// vocabulary. A rule is a passive effect `{"custom": {"rule": name, …numbers}}`; the system it belongs to asks for it at
// the moment it applies, like the boss rules (`BossRules`). Relic numbers scale with the stars (F4-54).
// - `potionCapacity {amount}`: + amount potion capacity at the run start (Diepe Kelk), within the caps.
// - `buildBeacons {amount}`: the Bouwveld places + amount beacons (Bouwmeestersoog), within the minigame and board caps.
// - `earlySlot`: the Slagrij growth of floor 4 is there from the start (Kettingschakel, D19): start + 1, floor 4 adds none.
// - `shieldFaceMult {mult}`: shield faces give × mult shield (Torenschild).
// - `counterHighestDie`: the hero's counters use the highest striking value instead of the lowest (Kliefschild).

public struct ItemRules: Sendable {
    /// Every rule an item may use (checked by the validator).
    public static let rules: Set<String> = ["potionCapacity", "buildBeacons", "earlySlot", "shieldFaceMult", "counterHighestDie"]

    let resolver: EffectResolver

    public init(database: ContentDatabase, balance: BalanceConfig) {
        resolver = EffectResolver(database: database, balance: balance)
    }

    init(resolver: EffectResolver) { self.resolver = resolver }

    /// The passive rules called `rule` of the hero's relics, gear (base and piece), blessings and pet, in listener order.
    func entries(_ rule: String, _ run: RunState) -> [(def: ContentDefinition, args: JSONValue, scale: Double)] {
        resolver.listeners(run).compactMap { l in
            guard l.owner == .hero, l.spec.trigger == "passive", l.spec.requires.isSubset(of: run.ruleset.flags),
                  let args = l.spec.effect["custom"], args["rule"]?.stringValue == rule,
                  let def = resolver.database[l.source.id] else { return nil }
            return (def, args, l.scale)
        }
    }

    func number(_ args: JSONValue, _ key: String, _ def: ContentDefinition, default fallback: Double) -> Double {
        guard let raw = args[key], let ref = try? raw.decode(NumberRef.self),
              let v = ref.resolve(record: def.balance, balance: resolver.balance) else { return fallback }
        return v
    }

    /// Σ amount × stars over the rule, rounded once (half away from zero).
    func total(_ rule: String, _ run: RunState) -> Int {
        let sum = entries(rule, run).reduce(0.0) { $0 + number($1.args, "amount", $1.def, default: 1) * $1.scale }
        return Int(sum.rounded(.toNearestOrAwayFromZero))
    }

    public func potionCapacityBonus(_ run: RunState) -> Int { total("potionCapacity", run) }
    public func extraBeacons(_ run: RunState) -> Int { total("buildBeacons", run) }
    public func hasEarlySlot(_ run: RunState) -> Bool { !entries("earlySlot", run).isEmpty }
    public func countersUseHighestDie(_ run: RunState) -> Bool { !entries("counterHighestDie", run).isEmpty }

    /// Π mult over the shield-face rules (1 without one).
    public func shieldFaceMult(_ run: RunState) -> Double {
        entries("shieldFaceMult", run).reduce(1.0) { $0 * (1 + (number($1.args, "mult", $1.def, default: 1) - 1) * $1.scale) }
    }
}
