import Foundation

// Who listens and what they see (Fase 4 step 4, TECH §6, F4-53..F4-55).

/// One effect line of one source on one side, in firing order.
public struct EffectListener: Equatable, Sendable {
    public enum Kind: String, Sendable { case relic, gear, blessing, upgrade, pet, die, face, trait, boss }
    public var source: EffectSource
    public var kind: Kind
    public var owner: RollSide
    /// Index into the record's `allEffects` (also the budget key).
    public var effectIndex: Int
    public var path: String
    public var spec: EffectSpec
    /// Relic stars (`rarity.relicStarMult`); 1 for everything else (F4-54).
    public var scale: Double
    /// For dice and faces: the slot of the die in the hero's last roll (row order).
    public var slot: Int?
}

/// What happened: the trigger event, which side acted, and the strike or die it concerns.
public struct EffectContext: Sendable {
    public var event: TriggerEvent
    /// The acting side; nil for moments of both sides (round start/end, combat start/end).
    public var actor: RollSide?
    /// The value of the die that strikes or was rolled (`valueIs`, `perLastValue`, `addShield.valueMult`).
    public var value: Int?
    /// The stream for `chance` and `statUp` (F4-55): `combat` in a fight.
    public var stream: RNGStream

    /// False for a status tick: Laatste Wake does not answer status damage (F4-89).
    public var lastWakeAllowed = true

    /// Issue #54 (F5-136): the final values of the moving dice of the movement roll this board trigger belongs to;
    /// `rollIs` reads them instead of the fight's roll. Nil in a fight and for board triggers without a roll.
    public var movementRoll: [Int]?

    public init(_ event: TriggerEvent, actor: RollSide? = nil, value: Int? = nil, stream: RNGStream = .combat) {
        self.event = event; self.actor = actor; self.value = value; self.stream = stream
    }
}

public enum EffectError: Error, Equatable, CustomStringConvertible {
    /// The effect or condition belongs to a later phase; it is never guessed (acceptance of step 4).
    case notYet(String, phase: String)
    case badArgument(String)
    case unknownCondition(String)

    public var description: String {
        switch self {
        case .notYet(let n, let p): return "\(n) is built in \(p)"
        case .badArgument(let s): return "bad effect argument: \(s)"
        case .unknownCondition(let s): return "unknown condition: \(s)"
        }
    }
}

extension EffectResolver {
    // MARK: Listeners

    /// All listeners of both sides in TECH §5.3 order (F4-53). Hero: relics (loadout order) → gear (slot order: base,
    /// then piece) → blessings → Tekens → pet passives → dice of the row (slot order, each die then its rolled
    /// special face). Enemy: traits → boss record → effects of the current boss phase. Stubs and unknown IDs listen
    /// to nothing.
    public func listeners(_ run: RunState) -> [EffectListener] {
        var out: [EffectListener] = []
        func add(_ id: ContentID, _ kind: EffectListener.Kind, _ owner: RollSide, scale: Double = 1, iid: DieIID? = nil,
                 slot: Int? = nil, only paths: ((String) -> Bool)? = nil) {
            guard let def = database[id], def.isReady else { return }
            for (index, entry) in def.allEffects.enumerated() where paths?(entry.path) ?? (entry.path != "pet.ability") {
                out.append(EffectListener(source: EffectSource(id, iid: iid), kind: kind, owner: owner, effectIndex: index,
                                          path: entry.path, spec: entry.spec, scale: scale, slot: slot))
            }
        }
        let mults = balance.rarity.relicStarMult
        for relic in run.metaSnapshot.relics {
            add(relic.defID, .relic, .hero, scale: mults.isEmpty ? 1 : mults[min(max(relic.stars, 1), mults.count) - 1])
        }
        for slot in GearSlot.allCases {
            guard let piece = run.hero.gear[slot.rawValue] else { continue }
            if let base = stack.gearBase(of: piece.defID), base.id != piece.defID { add(base.id, .gear, .hero) }
            add(piece.defID, .gear, .hero)
        }
        for id in run.hero.blessings { add(id, .blessing, .hero) }
        for id in run.hero.upgrades { add(id, .upgrade, .hero) }
        if let pet = run.metaSnapshot.pet { add(pet.defID, .pet, .hero) }
        let lastRoll = run.combat?.lastRolls.hero?.roll
        for (slot, die) in DiceLoadout(database: database, balance: balance).combatDice(run).enumerated() {
            add(die.defID, .die, .hero, iid: die.iid, slot: slot)
            if let face = lastRoll?.dice.first(where: { $0.iid == die.iid })?.special {
                add(face, .face, .hero, iid: die.iid, slot: slot)
            }
        }
        if let combat = run.combat {
            for id in combat.enemy.traits { add(id, .trait, .enemy) }
            // The generic phase 3 (Asniveau ≥ 6) keeps the effects of the last content phase (F4-44).
            let phases = database[combat.enemy.id]?.bossData?.phases.count ?? 1
            let phase = BossRules.contentPhase(combat.enemy.phase, phases: phases)
            add(combat.enemy.id, .boss, .enemy) { path in
                path.hasPrefix("effects[") || path.hasPrefix("boss.phases[\(phase - 1)].")
            }
        }
        return out
    }

    // MARK: Matching

    /// Whether a listener hears this event: trigger and parameter, the side (F4-21), and for dice and faces the slot.
    func hears(_ l: EffectListener, _ ctx: EffectContext) -> Bool {
        guard l.spec.trigger == ctx.event.trigger else { return false }
        if let param = l.spec.triggerParam {
            if TriggerEvent.param(param) != ctx.event.param { return false }
        }
        if let actor = ctx.actor {
            let listensTo = l.spec.subject == .opponent ? l.owner.opponent : l.owner
            if actor != listensTo { return false }
        }
        if l.kind == .die || l.kind == .face {
            if let slot = ctx.event.slot, slot != l.slot { return false }
            // F4-88 (O-6(g)): `onKill` of a die or face belongs to its own strike. A kill without a slot (counter,
            // companion, direct or effect damage) fires no die; an Echo carries the slot of the die it took its value from.
            if ctx.event.slot == nil, ctx.event.trigger == "onKill" { return false }
        }
        return true
    }

    // MARK: Conditions

    /// TECH §6.2 against the run, the event and the listener (F4-55). Conditions of a later phase throw.
    func holds(_ condition: JSONValue?, _ l: EffectListener, _ ctx: EffectContext, _ run: inout RunState) throws -> Bool {
        guard let condition else { return true }
        guard let o = condition.objectValue, o.count == 1, let (name, arg) = o.first else {
            throw EffectError.unknownCondition("\(condition)")
        }
        let combat = run.combat
        let die = dieRoll(for: l, ctx, run)
        switch name {
        case "and":
            for c in arg.arrayValue ?? [] where !(try holds(c, l, ctx, &run)) { return false }
            return true
        case "or":
            for c in arg.arrayValue ?? [] where try holds(c, l, ctx, &run) { return true }
            return false
        case "not":
            return !(try holds(arg, l, ctx, &run))
        case "valueIs":
            guard let v = ctx.value ?? die?.final else { return false }
            if let list = arg.arrayValue { return list.compactMap(\.intValue).contains(v) }
            return arg.intValue == v
        case "faceIs":
            guard let f = arg.stringValue, let die else { return false }
            let role = die.special.flatMap { database[$0]?.faceData?.role }
            return die.special?.rawValue == f || role?.rawValue == f || (f == "plain" && die.special == nil)
        case "dieIs":
            return die.map { arg.stringValue == $0.defID.rawValue } ?? false
        case "dieTag":
            guard let t = arg.stringValue, let die else { return false }
            return database[die.defID]?.tags.contains(t) ?? false
        case "rollIs":
            // F5-136: a board trigger of a movement roll reads that roll; otherwise the side's last fight roll.
            return rollIs(arg, values: ctx.movementRoll ?? roll(of: l.owner, run)?.roll.dice.map(\.final) ?? [])
        case "comboAtLeast":
            guard let wanted = arg.stringValue.flatMap({ database[ContentID($0)]?.comboData?.rank }),
                  let rite = roll(of: l.owner, run)?.rite, let rank = database[rite.id]?.comboData?.rank else { return false }
            return rank >= wanted
        case "hpBelowPct", "hpAbovePct":
            guard let p = arg.doubleValue, let (hp, maxHP) = health(of: l.owner, run) else { return false }
            let ratioMilli = hp * Milli.scale, limitMilli = Milli.from(p) * maxHP
            return name == "hpBelowPct" ? ratioMilli < limitMilli : ratioMilli > limitMilli
        case "floorGte":
            return run.floor >= (arg.intValue ?? Int.max)
        case "stageIs":
            return arg.stringValue == run.stageID.rawValue
        case "goldGte":
            return run.hero.gold >= (arg.intValue ?? Int.max)
        case "tagCount":
            guard let t = arg["tag"]?.stringValue ?? arg.arrayValue?.first?.stringValue,
                  let n = arg["n"]?.intValue ?? arg.arrayValue?.dropFirst().first?.intValue else {
                throw EffectError.badArgument("tagCount needs a tag and a count")
            }
            return tagCount(t, run) >= n
        case "chance":
            guard let p = arg.doubleValue else { return false }
            return run.rng.with(ctx.stream) { $0.chance(p) }
        case "roundGte":
            return (combat?.round ?? 0) >= (arg.intValue ?? Int.max)
        case "roundEvery":
            guard let n = arg["n"]?.intValue, n > 0, let round = combat?.round else { return false }
            let offset = arg["offset"]?.intValue ?? 0
            return round >= offset && (round - offset) % n == 0
        case "strikeEvery":
            guard let n = arg["n"]?.intValue, n > 0, let combat else { return false }
            let strikes = (l.owner == .hero ? combat.hero : combat.enemySide).counters.strikes
            return strikes > 0 && strikes % n == 0
        case "isBoss":
            return (combat?.encounter == .boss) == (arg.boolValue ?? true)
        case "tookNoDamage":
            // Fase 6 (F6-2): no HP or shield damage to the own side this round (`counters.damageTakenThisRound`).
            guard let combat else { return false }
            return (l.owner == .hero ? combat.hero : combat.enemySide).counters.damageTakenThisRound == 0
        case "isElite":
            return (combat?.encounter == .elite) == (arg.boolValue ?? true)
        case "riteIs":
            throw EffectError.notYet("condition riteIs", phase: "Fase 5 (bord, Wegrites)")
        case "elementOn", "emberGte":
            throw EffectError.notYet("condition \(name)", phase: "Fase 8")
        default:
            throw EffectError.unknownCondition(name)
        }
    }

    func rollIs(_ arg: JSONValue, values: [Int]) -> Bool {
        if arg.stringValue == "double" { return Set(values).count < values.count }
        let sum = values.reduce(0, +)
        if let n = arg["sumEq"]?.intValue { return sum == n }
        if let n = arg["sumGte"]?.intValue { return sum >= n }
        if let n = arg["sumLte"]?.intValue { return sum <= n }
        if let v = arg["contains"]?.intValue { return values.contains(v) }
        return false
    }

    /// The die a condition or amount refers to: the die of the event's slot, else the listener's own die.
    func dieRoll(for l: EffectListener, _ ctx: EffectContext, _ run: RunState) -> DieRoll? {
        guard let roll = run.combat?.lastRolls.hero?.roll else { return nil }
        if let slot = ctx.event.slot, ctx.actor != .enemy { return roll.dice.first { $0.slot == slot } }
        if let iid = l.source.iid { return roll.dice.first { $0.iid == iid } }
        return nil
    }

    func roll(of side: RollSide, _ run: RunState) -> SavedRoll? {
        side == .hero ? run.combat?.lastRolls.hero : run.combat?.lastRolls.enemy
    }

    /// HP and (frozen) max HP of a side; outside a fight the hero's max HP comes from the stack.
    func health(of side: RollSide, _ run: RunState) -> (Int, Int)? {
        if let c = run.combat { return side == .hero ? (run.hero.hp, c.hero.stats.maxHP) : (c.enemy.hp, c.enemySide.stats.maxHP) }
        return side == .hero ? (run.hero.hp, stack.hero(run).combatStats.maxHP) : nil
    }

    /// Owned items with a tag: relics, gear, blessings, Tekens and dice.
    func tagCount(_ tag: String, _ run: RunState) -> Int {
        let ids = run.metaSnapshot.relics.map(\.defID) + GearSlot.allCases.compactMap { run.hero.gear[$0.rawValue]?.defID }
            + run.hero.blessings + run.hero.upgrades + run.hero.dice.map(\.defID)
        return ids.filter { database[$0]?.tags.contains(tag) ?? false }.count
    }
}

extension RollSide {
    public var opponent: RollSide { self == .hero ? .enemy : .hero }
}
