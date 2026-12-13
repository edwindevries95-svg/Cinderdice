import Foundation

// Issue #18 (F5-137): the bot `greedy`, a simple strategic player next to `random` (F5-125), for balance measurements
// with "real builds" (O-16, the user's decision (c) of 2026-12-04). Nothing here changes a rule, a stream or a balance
// value: the bot only chooses from `legalActions()`, like the random bot.
//
// No peeking: the bot decides on what a player sees (the run, the content, the balance). It never applies an action
// whose outcome depends on a draw to find out what it would get. Where it compares two states (gear, a shop die) it
// applies the action on a copy of the RunManager; those actions draw nothing that the score reads (the hero's stats
// with the gear on, where a bought die is placed).
//
// The rules, per phase (first match wins):
// - combat: always drink when the fight asks (the fight only asks below `combat.decisionHPThreshold`, F4-33);
// - reward: equip the gear when it raises the power score (below), else discard; take the die option of the highest
//   rarity (the first of equal ones), never skip a takeable die;
// - Zegenschrijn: one of the offered blessings, uniform with the bot's own RNG; never skip;
// - Smeltkroes: engrave the lowest face of a die in the Slagrij (lowest value, then lowest IID and face); else skip;
//   never melt or rearrange;
// - shop: in this order the potion (when a charge is missing), the gear that raises the power score most, a die that
//   lands in the Slagrij (highest rarity), an engraving on the lowest face of a Slagrij die; never reroll; then leave;
// - events: a fixed choice per event (`eventPreference`), with the HP fraction as the only input; a voluntary fight
//   (Diefstal B) only at `safeHPFraction` or more;
// - Eenentwintig: leave (no gamble); in a game that runs anyway: stand, then the consolation gold;
// - anything else (rolling, confirming the move, a combat step, finishing a fight): the one legal action.
// The bot cannot avoid a shadow fight: the move is a roll, and landing on a shadow starts the fight (S-3).
//
// Power score: the product of offence (ATK × hit chance against a defender without stats × crit factor × Speed) and
// effective HP (max HP, raised by DEF against a typical strike, by evasion and by lifesteal and kill recovery). It is a
// heuristic for comparing two gear pieces, not a balance model.

/// The bot `greedy` (issue #18): simple strategic choices from the legal actions, with its own RNG.
public struct GreedyBot: Sendable {
    /// Keeps the bot's stream apart from the run's streams and from the random bot's.
    public static let salt: UInt64 = 0x6EE_D700_5EED_0518
    /// Below this HP fraction the bot heals at an event and avoids a voluntary fight.
    public static let safeHPFraction = 0.5
    /// A typical enemy strike before DEF, for the power score (BALANCING §3: Stage 1 strikes are about 10–20).
    static let typicalStrike = 15.0
    /// DEF never counts for more than this share of a typical strike in the power score.
    static let defShareMax = 0.75

    public private(set) var rng: SeededRNG

    public init(seed: UInt64) {
        var mix = SplitMix64(seed: seed ^ Self.salt)
        rng = SeededRNG(seed: mix.next())
    }

    public mutating func pick(_ legal: [GameAction], _ m: RunManager) -> GameAction? {
        guard let first = legal.first else { return nil }
        if legal.count == 1 { return first }
        switch m.run.phase {
        case .combat:
            return legal.contains(.combatDecide(option: "drink")) ? .combatDecide(option: "drink") : first
        case .reward:
            return reward(legal, m)
        case .choice:
            return choice(legal, m)
        case .shop:
            return shop(legal, m)
        case .event:
            return event(legal, m)
        case .minigame:
            for preferred: GameAction in [.twentyOne(.leave), .twentyOne(.stand), .twentyOne(.takeGold)]
            where legal.contains(preferred) { return preferred }
            return first
        default:
            return first
        }
    }

    // MARK: Phases

    func reward(_ legal: [GameAction], _ m: RunManager) -> GameAction {
        if legal.contains(.equipGear) {
            return gain(.equipGear, m) > 0 ? .equipGear : .discardGear
        }
        let options = m.run.pendingReward?.dieOptions ?? []
        let takes = legal.compactMap { a -> (GameAction, Int)? in
            guard case .takeDie(let i) = a, options.indices.contains(i) else { return nil }
            return (a, Self.rank(m.database[options[i]]?.rarity))
        }
        return takes.max(by: { $0.1 < $1.1 })?.0 ?? .skipDie
    }

    mutating func choice(_ legal: [GameAction], _ m: RunManager) -> GameAction {
        let picks = legal.filter { if case .choose = $0 { return true }; return false }
        if !picks.isEmpty { return picks[rng.nextInt(upperBound: picks.count)] }
        return lowestEngraving(legal, m) ?? .skipChoice
    }

    func shop(_ legal: [GameAction], _ m: RunManager) -> GameAction {
        let hero = m.run.hero
        if legal.contains(.buyPotion), hero.potionCharges < hero.potionCapacity { return .buyPotion }
        let gear = legal.filter { if case .buyGear = $0 { return true }; return false }
            .map { ($0, gain($0, m)) }.filter { $0.1 > 0 }
        if let best = gear.max(by: { $0.1 < $1.1 }) { return best.0 }
        let dice = legal.compactMap { a -> (GameAction, Int)? in
            guard case .buyDie(let i) = a, let shop = m.run.pendingShop, let id = shop.dice[i].die,
                  landsInRow(a, m) else { return nil }
            return (a, Self.rank(m.database[id]?.rarity))
        }
        if let best = dice.max(by: { $0.1 < $1.1 }) { return best.0 }
        return lowestEngraving(legal, m) ?? .leaveShop
    }

    func event(_ legal: [GameAction], _ m: RunManager) -> GameAction {
        guard let pending = m.run.pendingEvent else { return legal[0] }
        // Oude Smid: the upgrade first; the free engraving on the lowest face.
        if let upgrade = legal.first(where: { if case .resolveEvent(.upgradeGear) = $0 { return true }; return false }) {
            return upgrade
        }
        if let engrave = lowestEngraving(legal, m) { return engrave }
        guard let spec = EventRules.contentSpec(pending.event, in: m.database) else { return legal[0] }
        for key in Self.eventPreference(pending.event, hpFraction: hpFraction(m), hero: m.run.hero) {
            guard let index = spec.options.firstIndex(where: { $0.key == key }) else { continue }
            if legal.contains(.resolveEvent(.option(index))) { return .resolveEvent(.option(index)) }
        }
        return legal[0]
    }

    /// The option keys of an event, best first (the first legal one is taken). Only the HP fraction and what the hero
    /// visibly has are read.
    static func eventPreference(_ event: ContentID, hpFraction: Double, hero: HeroState) -> [String] {
        let safe = hpFraction >= safeHPFraction
        switch event.rawValue {
        case "event.lost_pilgrim": return safe ? ["b", "a"] : ["a", "b"]              // gold, or the heal when low
        case "event.singing_well": return hero.potionCharges < hero.potionCapacity ? ["a", "b"] : ["b", "a"]
        case "event.toll_gate": return ["a", "b"]                                       // A only costs gold, B HP
        case "event.chain_curse", "event.crooked_dice": return ["b", "a"]              // B only costs gold, A curses
        case "event.thief": return safe ? ["b", "a"] : ["a", "b"]                      // the fight only when safe
        case "event.withered_blessing": return safe ? ["b", "a"] : ["a", "b"]          // HP when safe, else the blessing
        default: return ["a", "b"]
        }
    }

    // MARK: Helpers

    func hpFraction(_ m: RunManager) -> Double {
        let maxHP = StatModifierStack(database: m.database, balance: m.balance).hero(m.run).combatStats.maxHP
        return maxHP > 0 ? Double(m.run.hero.hp) / Double(maxHP) : 0
    }

    /// The power score after `action` minus the score now (applied on a copy; 0 when it fails).
    func gain(_ action: GameAction, _ m: RunManager) -> Double {
        var copy = m
        guard (try? copy.apply(action)) != nil else { return 0 }
        return Self.power(copy.run, m) - Self.power(m.run, m)
    }

    /// True when buying puts the die in the Slagrij (applied on a copy).
    func landsInRow(_ action: GameAction, _ m: RunManager) -> Bool {
        var copy = m
        guard (try? copy.apply(action)) != nil else { return false }
        let rowBefore = m.run.hero.dice.filter { $0.location.area == .row }.count
        return copy.run.hero.dice.filter { $0.location.area == .row }.count > rowBefore
    }

    /// The engraving (Smeltkroes, shop or Oude Smid) on the lowest face of a Slagrij die, or nil.
    func lowestEngraving(_ legal: [GameAction], _ m: RunManager) -> GameAction? {
        var best: (action: GameAction, value: Int, iid: DieIID, face: Int)?
        for action in legal {
            let target: (DieIID, Int)?
            switch action {
            case .engrave(let die, let face), .buyEngraving(let die, let face), .resolveEvent(.engrave(let die, let face)):
                target = (die, face)
            default: target = nil
            }
            guard let (iid, face) = target,
                  let instance = m.run.hero.dice.first(where: { $0.iid == iid }), instance.location.area == .row,
                  let die = try? ResolvedDie(instance, database: m.database) else { continue }
            let value = die.rawValue(face)
            if best.map({ (value, iid, face) < ($0.value, $0.iid, $0.face) }) ?? true { best = (action, value, iid, face) }
        }
        return best?.action
    }

    static func rank(_ rarity: Rarity?) -> Int {
        rarity.flatMap { RewardRules.rarityOrder.firstIndex(of: $0) } ?? 0
    }

    /// The power score of the hero (see the header).
    static func power(_ run: RunState, _ m: RunManager) -> Double {
        let s = StatModifierStack(database: m.database, balance: m.balance).hero(run).combatStats
        let caps = CapPolicy(m.balance)
        let hit = StrikeResolver(balance: m.balance).hitChance(attacker: s, defender: CombatStats(maxHP: 1, atkMilli: 0))
        let critRate = caps.clamp(CapPolicy.CappedStat.critRate, Milli.toDouble(s.critRateMilli))
        let offence = Milli.toDouble(s.atkMilli) * hit * (1 + critRate * (Milli.toDouble(s.critDmgMilli) - 1))
            * Milli.toDouble(s.speedMilli)
        let defShare = min(defShareMax, max(0, Milli.toDouble(s.defMilli) / typicalStrike))
        let evasion = caps.clamp(CapPolicy.CappedStat.evasion, Milli.toDouble(s.evasionMilli))
        let sustain = 1 + Milli.toDouble(s.lifestealMilli) + Milli.toDouble(s.killRecoveryMilli)
        let effectiveHP = Double(s.maxHP) / (1 - defShare) / max(1 - evasion, 1 - defShareMax) * sustain
        return offence * effectiveHP
    }
}
