// CombatState, schema v2 (Fase 4 step 2; TECH §7.3, PHASE4_PLAN §4a, DECISION_LOG F4-34..F4-37).
//
// The persisted shape of a fight in progress. The CombatEngine (steps 2a–8) fills it; this step only defines it,
// saves it and loads it. Rules:
// - R-1: every value that influences how the fight continues is here (or in RunState, e.g. the RNG streams and the
//   TriggerBudget), or is a pure function of the saved state + content + BalanceConfig.
// - R-2: persisted numbers are whole numbers. Percentages, Speed and other fractional stats are stored in
//   thousandths (`…Milli`: 0.05 → 50, Speed 1.3 → 1300).
// - R-4: the derived stats of both sides are frozen at combat start (`CombatSide.stats`); changes during the fight
//   are stored as `TimedModifier`s.
// - F4-34: a fight is only saved at a save point (`cursor`). Everything before the cursor is applied, nothing after.
//
// v2 stays "in development" until the end of Fase 4 step 9 (F4-37); fields may still change until it is frozen.

/// Thousandths, the fixed-point unit of persisted fractional values (R-2).
public enum Milli {
    public static let scale = 1000
    /// Rounds half away from zero (the rounding of BALANCING T6).
    public static func from(_ value: Double) -> Int {
        let scaled = value * Double(scale)
        return Int(scaled < 0 ? (scaled - 0.5).rounded(.towardZero) : (scaled + 0.5).rounded(.towardZero))
    }
    public static func toDouble(_ milli: Int) -> Double { Double(milli) / Double(scale) }
}

/// Where a saved fight stands (F4-34). Encoded as `{"at":"roundStart","round":3}`, `{"at":"decision","decision":"potion"}`
/// or `{"at":"ended","outcome":"victory"}`.
public enum CombatCursor: Equatable, Sendable, Codable, CustomStringConvertible {
    /// Before the round start of round n: nothing of round n is applied.
    case roundStart(Int)
    /// A decision point with everything before it applied.
    case decision(DecisionKind)
    /// The fight is decided and closed (F4-32).
    case ended(CombatOutcome)

    private enum CodingKeys: String, CodingKey { case at, round, decision, outcome }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .at) {
        case "roundStart": self = .roundStart(try c.decode(Int.self, forKey: .round))
        case "decision": self = .decision(try c.decode(DecisionKind.self, forKey: .decision))
        case "ended": self = .ended(try c.decode(CombatOutcome.self, forKey: .outcome))
        case let other:
            throw DecodingError.dataCorruptedError(forKey: .at, in: c, debugDescription: "unknown combat cursor '\(other)'")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .roundStart(let n): try c.encode("roundStart", forKey: .at); try c.encode(n, forKey: .round)
        case .decision(let k): try c.encode("decision", forKey: .at); try c.encode(k, forKey: .decision)
        case .ended(let o): try c.encode("ended", forKey: .at); try c.encode(o, forKey: .outcome)
        }
    }

    public var description: String {
        switch self {
        case .roundStart(let n): return "roundStart(\(n))"
        case .decision(let k): return "decision(\(k.rawValue))"
        case .ended(let o): return "ended(\(o.rawValue))"
        }
    }
}

/// Decision points (F4-34). `afterRoll` is reserved for X2 (EXP, Fase 8).
public enum DecisionKind: String, Codable, Sendable, CaseIterable { case potion, afterRoll }

public enum CombatOutcome: String, Codable, Sendable, CaseIterable { case victory, defeat, fled }

/// A pending decision and its options (e.g. `drink`, `skip`).
public struct DecisionPoint: Codable, Equatable, Sendable {
    public var kind: DecisionKind
    public var options: [String]
    public init(kind: DecisionKind, options: [String]) { self.kind = kind; self.options = options }
}

/// Derived stats of one side, frozen at combat start (R-4). `maxHP` in HP; every other value in thousandths (R-2).
public struct CombatStats: Codable, Equatable, Sendable {
    public var maxHP: Int
    public var atkMilli: Int
    public var defMilli: Int
    public var accuracyMilli: Int
    public var speedMilli: Int
    public var critRateMilli: Int
    public var critDmgMilli: Int
    public var evasionMilli: Int
    public var lifestealMilli: Int
    public var regenMilli: Int
    public var counterMilli: Int
    public var killRecoveryMilli: Int
    /// Extra crit range (`critRangeAdd`, F4-8), in faces.
    public var critRange: Int

    public init(maxHP: Int, atkMilli: Int, defMilli: Int = 0, accuracyMilli: Int = 0, speedMilli: Int = 1000,
                critRateMilli: Int = 0, critDmgMilli: Int = 1500, evasionMilli: Int = 0, lifestealMilli: Int = 0,
                regenMilli: Int = 0, counterMilli: Int = 0, killRecoveryMilli: Int = 0, critRange: Int = 0) {
        self.maxHP = maxHP; self.atkMilli = atkMilli; self.defMilli = defMilli; self.accuracyMilli = accuracyMilli
        self.speedMilli = speedMilli; self.critRateMilli = critRateMilli; self.critDmgMilli = critDmgMilli
        self.evasionMilli = evasionMilli; self.lifestealMilli = lifestealMilli; self.regenMilli = regenMilli
        self.counterMilli = counterMilli; self.killRecoveryMilli = killRecoveryMilli; self.critRange = critRange
    }
}

/// A stat change with a duration (Ketenvloek, Woest, Bloedzegen …), counted down at round end (F4-30).
public struct TimedModifier: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, Sendable { case flat, pct, mul }
    public var source: EffectSource
    public var stat: String
    public var mode: Mode
    /// Thousandths: flat +1 ATK = 1000, pct +8 % = 80, mul ×1.2 = 1200.
    public var amountMilli: Int
    /// Rounds left including the current one; nil = until the end of the fight.
    public var roundsLeft: Int?
    public init(source: EffectSource, stat: String, mode: Mode, amountMilli: Int, roundsLeft: Int?) {
        self.source = source; self.stat = stat; self.mode = mode; self.amountMilli = amountMilli; self.roundsLeft = roundsLeft
    }
}

/// Per-fight counters of one side.
public struct SideCounters: Codable, Equatable, Sendable {
    /// Own strikes this fight, Echo included, Counter not (F4-40, Kroonzwaard).
    public var strikes: Int
    /// HP + shield damage taken this round (Waakschild).
    public var damageTakenThisRound: Int
    /// Potions drunk this round (max 1, BALANCING §3.5).
    public var potionsThisRound: Int
    public static let zero = SideCounters(strikes: 0, damageTakenThisRound: 0, potionsThisRound: 0)
}

/// One side of the fight (hero or enemy). HP lives in `HeroState.hp` for the hero and `EnemyCombatant.hp` for the enemy.
public struct CombatSide: Codable, Equatable, Sendable {
    public var stats: CombatStats
    public var shield: Int
    /// Shield kept over round end by `relic.ward_seal` (max `caps.relicShieldCarryPct` of max HP).
    public var heldShield: Int
    /// Passive heal this round, for the heal cap (D28, F4-4).
    public var healedThisRound: Int
    /// Echo accumulator in thousandths (F4-27).
    public var echoAccMilli: Int
    public var statuses: [StatusInstance]
    public var modifiers: [TimedModifier]
    public var counters: SideCounters

    public init(stats: CombatStats, shield: Int = 0, heldShield: Int = 0, healedThisRound: Int = 0, echoAccMilli: Int = 0,
                statuses: [StatusInstance] = [], modifiers: [TimedModifier] = [], counters: SideCounters = .zero) {
        self.stats = stats; self.shield = shield; self.heldShield = heldShield; self.healedThisRound = healedThisRound
        self.echoAccMilli = echoAccMilli; self.statuses = statuses; self.modifiers = modifiers; self.counters = counters
    }
}

/// An enemy die with a temporary instance number (only valid within this fight).
public struct EnemyDie: Codable, Equatable, Sendable {
    public var iid: Int
    public var defID: ContentID
    public init(iid: Int, defID: ContentID) { self.iid = iid; self.defID = defID }
}

/// The opponent: identity, HP, dice, traits and (bosses) the phase.
public struct EnemyCombatant: Codable, Equatable, Sendable {
    public var id: ContentID
    public var hp: Int
    public var dice: [EnemyDie]
    public var traits: [ContentID]
    /// Boss phase, 1-based (1 for normal enemies).
    public var phase: Int
    /// A phase reached during this round; it starts at the next round start (F4-22).
    public var pendingPhase: Int?

    public init(id: ContentID, hp: Int, dice: [EnemyDie], traits: [ContentID], phase: Int = 1, pendingPhase: Int? = nil) {
        self.id = id; self.hp = hp; self.dice = dice; self.traits = traits; self.phase = phase; self.pendingPhase = pendingPhase
    }
}

/// An effect that fires later ("next round": Grafhond, Bevroren, Waakschild). Points at the effect line in content.
public struct ScheduledEffect: Codable, Equatable, Sendable {
    public var source: EffectSource
    /// Location of the line in the record (`ContentDefinition.allEffects` path, e.g. `pet.ability`).
    public var path: String
    /// Side that owns the effect.
    public var owner: RollSide
    /// Round in which it applies.
    public var round: Int
    public init(source: EffectSource, path: String, owner: RollSide, round: Int) {
        self.source = source; self.path = path; self.owner = owner; self.round = round
    }
}

/// The pet during a fight (F4-28: every fight starts with the ability ready).
public struct PetCombatState: Codable, Equatable, Sendable {
    public var defID: ContentID
    public var cooldownLeft: Int
    public var flags: SortedSet<String>
    public init(defID: ContentID, cooldownLeft: Int = 0, flags: SortedSet<String> = []) {
        self.defID = defID; self.cooldownLeft = cooldownLeft; self.flags = flags
    }
}

/// The chosen rite of a saved roll; `mult` and damage are derived from content again.
public struct SavedRite: Codable, Equatable, Sendable {
    public var id: ContentID
    public var scoring: [Int]
    public var filledGap: Int?
    public init(id: ContentID, scoring: [Int], filledGap: Int?) { self.id = id; self.scoring = scoring; self.filledGap = filledGap }
}

/// A finished roll as saved: the dice with their trace, the Vuist and the chosen rite (whole numbers only).
public struct SavedRoll: Codable, Equatable, Sendable {
    public var roll: RollResult
    public var rite: SavedRite?
    public var valueSlots: [Int]

    public init(roll: RollResult, rite: SavedRite?, valueSlots: [Int]) { self.roll = roll; self.rite = rite; self.valueSlots = valueSlots }

    public init(_ final: FinalRoll) {
        roll = final.roll
        rite = final.rite.map { SavedRite(id: $0.candidate.id, scoring: $0.candidate.scoring, filledGap: $0.candidate.filledGap) }
        valueSlots = final.valueSlots
    }
}

public struct CombatRolls: Codable, Equatable, Sendable {
    public var hero: SavedRoll?
    public var enemy: SavedRoll?
    public static let none = CombatRolls(hero: nil, enemy: nil)
}

/// An enemy of a group fight that waits behind the front (F6-8): its own state, as the front's `enemy` and `enemySide`.
public struct GroupMember: Codable, Equatable, Sendable {
    public var enemy: EnemyCombatant
    public var side: CombatSide
    public init(enemy: EnemyCombatant, side: CombatSide) { self.enemy = enemy; self.side = side }
}

/// A group fight (F6-8; user 2026-12-13): `size` enemies (2 or 3) stand together. The hero strikes the front
/// (`CombatState.enemy`); the others wait in `waiting`, in order, and strike the hero every round (flank strikes).
/// When the front falls the next one steps forward; the fight is won when the last one falls. Absent in a 1-on-1 fight,
/// so a fight without a group saves exactly as before.
public struct GroupFight: Codable, Equatable, Sendable {
    public var size: Int
    public var waiting: [GroupMember]
    /// The enemies that fell, in order.
    public var fallen: [ContentID]
    public init(size: Int, waiting: [GroupMember], fallen: [ContentID] = []) {
        self.size = size; self.waiting = waiting; self.fallen = fallen
    }
}

/// Combat in progress (TECH §7.3), schema v2.
public struct CombatState: Codable, Equatable, Sendable {
    /// `thief` (step 5.6-3, F5-85): the fight of De Dief, option B; built and played since step 5.6-6 (F5-96).
    public enum Encounter: String, Codable, Sendable { case normal, shadow, champion, elite, boss, thief, duel }

    public var encounter: Encounter
    public var cursor: CombatCursor
    /// The round being played (1-based). At `roundStart(n)` it is n − 1: the last round that is fully applied.
    public var round: Int
    public var enemy: EnemyCombatant
    public var hero: CombatSide
    public var enemySide: CombatSide
    public var scheduled: [ScheduledEffect]
    public var pet: PetCombatState?
    public var lastRolls: CombatRolls
    /// Set exactly when the cursor is a decision point (same kind).
    public var pendingDecision: DecisionPoint?
    /// Step 5.6-3 (F5-85): the gold De Dief took before the fight; set exactly at encounter `thief`, absent otherwise.
    public var stolenGold: Int?
    /// F6-8: the group of a group fight; absent in every other fight.
    public var group: GroupFight?

    public init(encounter: Encounter, cursor: CombatCursor, round: Int, enemy: EnemyCombatant, hero: CombatSide,
                enemySide: CombatSide, scheduled: [ScheduledEffect] = [], pet: PetCombatState? = nil,
                lastRolls: CombatRolls = .none, pendingDecision: DecisionPoint? = nil, stolenGold: Int? = nil,
                group: GroupFight? = nil) {
        self.encounter = encounter; self.cursor = cursor; self.round = round; self.enemy = enemy; self.hero = hero
        self.enemySide = enemySide; self.scheduled = scheduled; self.pet = pet; self.lastRolls = lastRolls
        self.pendingDecision = pendingDecision; self.stolenGold = stolenGold; self.group = group
    }

    /// The number of enemies of this fight (1 without a group).
    public var enemyCount: Int { group?.size ?? 1 }

    /// Domain invariants (SV-22). `heroHP` comes from `HeroState`.
    public func invariantViolations(heroHP: Int) -> [String] {
        var v: [String] = []
        if round < 0 { v.append("combat.round < 0") }
        // Step 5.6-3 (F5-85): `stolenGold` belongs to the Thief fight, and that fight always holds it (0 without gold).
        if (encounter == .thief) != (stolenGold != nil) {
            v.append(encounter == .thief ? "a thief fight without stolenGold" : "stolenGold in a \(encounter.rawValue) fight")
        }
        if let gold = stolenGold, gold < 0 { v.append("stolenGold \(gold) < 0") }
        if let group {
            if encounter != .normal { v.append("a group in a \(encounter.rawValue) fight") }
            if !(2...3).contains(group.size) { v.append("group size \(group.size) outside 2…3") }
            if group.waiting.count + group.fallen.count + 1 != group.size {
                v.append("group: \(group.waiting.count) waiting + \(group.fallen.count) fallen + 1 ≠ size \(group.size)")
            }
            for m in group.waiting where m.enemy.hp < 1 || m.enemy.hp > m.side.stats.maxHP || m.enemy.dice.isEmpty {
                v.append("waiting \(m.enemy.id): HP \(m.enemy.hp) outside 1…\(m.side.stats.maxHP) or no dice")
            }
        }
        switch cursor {
        case .roundStart(let n):
            if n < 1 { v.append("cursor roundStart(\(n)) < 1") }
            if n != round + 1 { v.append("cursor \(cursor) does not follow round \(round) (round = n − 1)") }
            if pendingDecision != nil { v.append("pendingDecision without a decision cursor") }
        case .decision(let kind):
            if pendingDecision?.kind != kind { v.append("cursor \(cursor) without a matching pendingDecision") }
        case .ended:
            if pendingDecision != nil { v.append("pendingDecision on an ended fight") }
        }
        for (name, side, hp) in [("hero", hero, heroHP), ("enemy", enemySide, enemy.hp)] {
            if side.stats.maxHP < 1 { v.append("\(name) maxHP < 1") }
            if hp < 0 || hp > side.stats.maxHP { v.append("\(name) HP \(hp) outside 0…\(side.stats.maxHP)") }
            if side.shield < 0 || side.heldShield < 0 { v.append("\(name) shield < 0") }
            if side.healedThisRound < 0 { v.append("\(name) healedThisRound < 0") }
            if side.echoAccMilli < 0 { v.append("\(name) echo accumulator < 0") }
            if side.statuses.contains(where: { $0.stacks < 1 || $0.roundsLeft < 0 }) { v.append("\(name) status with stacks < 1 or rounds < 0") }
            if side.modifiers.contains(where: { ($0.roundsLeft ?? 1) < 1 }) { v.append("\(name) modifier with roundsLeft < 1") }
            let c = side.counters
            if c.strikes < 0 || c.damageTakenThisRound < 0 || c.potionsThisRound < 0 { v.append("\(name) counters < 0") }
        }
        if enemy.dice.isEmpty { v.append("enemy without dice") }
        let iids = enemy.dice.map(\.iid)
        if Set(iids).count != iids.count { v.append("duplicate enemy die iids") }
        if enemy.phase < 1 { v.append("enemy phase < 1") }
        if let p = enemy.pendingPhase, p <= enemy.phase { v.append("pendingPhase \(p) ≤ phase \(enemy.phase)") }
        if let pet, pet.cooldownLeft < 0 { v.append("pet cooldown < 0") }
        if scheduled.contains(where: { $0.round < round }) { v.append("scheduled effect in a past round") }
        return v
    }
}
