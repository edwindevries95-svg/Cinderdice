// RollPipeline steps 4–5 (value modifiers) and step 7 (trigger events), GAME_DESIGN §5.3, TECH §5.3–§6.
//
// Content effects `dieValueAdd {amount, target?}` and `setDieValue {value, target?}` change dice values:
// - A roll of side X listens to its own roll trigger (`onCombatRoll` for the hero, `onEnemyRoll` for an
//   enemy). Modifiers owned by X run in step 4, modifiers of the opponent in step 5 (Zesloze Koning: the
//   hero's 6s count as 0). The caller passes them in TECH §5.3 order; they apply in that order.
// - The condition is checked per die (valueIs, faceIs, dieIs, dieTag, chance, roundGte, and/or/not);
//   `target` picks every matching die (`each`, default) or the lowest/highest (ties: lowest slot).
// - F3-15: a ★ has no value before step 6 and is skipped. Values are clamped to the face caps after every
//   modifier. The natural maximum is measured before step 4 and does not change.
// - F3-16: a budget counts one firing per die changed (TriggerBudget, per source instance).
// - Run-level conditions (HP, floor, boss …) need the combat state: Fase 4. They throw here instead of
//   being guessed.

public struct DiceModifier: Equatable, Sendable {
    public enum Operation: Equatable, Sendable { case add(Int), set(Int) }
    public enum Target: String, Sendable, CaseIterable { case each, lowest, highest }

    public var source: EffectSource
    public var effectIndex: Int
    public var owner: RollSide
    public var operation: Operation
    public var target: Target
    public var condition: JSONValue?
    public var budget: EffectSpec.Budget?

    public static let effectNames: Set<String> = ["dieValueAdd", "setDieValue"]

    /// The dice modifiers of a record for one trigger. Effects whose flags the ruleset lacks use their
    /// `fallback` (if that is a dice modifier) or are skipped.
    public static func from(_ def: ContentDefinition, iid: DieIID? = nil, owner: RollSide, trigger: String,
                            ruleset: Ruleset, balance: BalanceConfig) throws -> [DiceModifier] {
        try from(def, effects: Array(def.effects.enumerated()), iid: iid, owner: owner, trigger: trigger, ruleset: ruleset, balance: balance)
    }

    /// The same for chosen effects of a record, with their index in `allEffects` (a boss phase's effects, F4-53).
    public static func from(_ def: ContentDefinition, effects: [(offset: Int, element: EffectSpec)], iid: DieIID? = nil,
                            owner: RollSide, trigger: String, ruleset: Ruleset, balance: BalanceConfig) throws -> [DiceModifier] {
        var out: [DiceModifier] = []
        for (i, spec) in effects where spec.trigger == trigger {
            var effect = spec.effect
            if !spec.requires.isSubset(of: ruleset.flags) {
                guard let fb = spec.fallback, fb != .null else { continue }
                effect = fb
            }
            guard let obj = effect.objectValue, obj.count == 1, let name = obj.keys.first, effectNames.contains(name) else { continue }
            let args = obj[name]!
            func number(_ key: String) throws -> Int {
                guard let raw = args[key], let ref = try? raw.decode(NumberRef.self),
                      let v = ref.resolve(record: def.balance, balance: balance) else {
                    throw RollError.badModifier("\(def.id) effects[\(i)].\(name): '\(key)' is missing or does not resolve")
                }
                return Int(v.rounded())
            }
            let op: Operation = name == "dieValueAdd" ? .add(try number("amount")) : .set(try number("value"))
            let targetName = args["target"]?.stringValue ?? "each"
            guard let target = Target(rawValue: targetName) else { throw RollError.badModifier("\(def.id): unknown target '\(targetName)'") }
            out.append(DiceModifier(source: EffectSource(def.id, iid: iid), effectIndex: i, owner: owner, operation: op,
                                    target: target, condition: spec.condition, budget: spec.budget))
        }
        return out
    }
}

extension RollPipeline {
    /// The roll trigger of a side (TECH §6.1).
    public static func rollTrigger(for side: RollSide, context: RollContext) -> String? {
        switch (context, side) {
        case (.combat, .hero): return "onCombatRoll"
        case (.combat, .enemy): return "onEnemyRoll"
        case (.movement, _): return "onMovementRoll"
        default: return nil
        }
    }

    /// Steps 4 and 5. `modifiers` in TECH §5.3 order; those owned by `result.side` run first (step 4).
    public func applyModifiers(_ result: RollResult, _ modifiers: [DiceModifier], environment: RollEnvironment = .init(),
                               budget: inout TriggerBudget, rng: inout RNGStreams) throws -> RollResult {
        var r = result
        let ordered = [(4, modifiers.filter { $0.owner == result.side }), (5, modifiers.filter { $0.owner != result.side })]
        for (step, mods) in ordered {
            for m in mods {
                var eligible: [Int] = []
                for i in r.dice.indices where !r.dice[i].isWild {
                    if try conditionHolds(m.condition, r.dice[i], context: r.context, environment: environment, rng: &rng) { eligible.append(i) }
                }
                let targets: [Int]
                switch m.target {
                case .each: targets = eligible
                case .lowest: targets = eligible.min { (r.dice[$0].final, $0) < (r.dice[$1].final, $1) }.map { [$0] } ?? []
                case .highest: targets = eligible.min { (-r.dice[$0].final, $0) < (-r.dice[$1].final, $1) }.map { [$0] } ?? []
                }
                for i in targets where budget.consume(m.source, effectIndex: m.effectIndex, budget: m.budget) {
                    let from = r.dice[i].final
                    let to: Int
                    switch m.operation {
                    case .add(let n): to = clamp(from + n)
                    case .set(let v): to = clamp(v)
                    }
                    r.dice[i].final = to
                    r.dice[i].trace.append(RollTraceEntry(step: step, source: m.source.description, from: from, to: to))
                }
            }
        }
        return r
    }

    func conditionHolds(_ condition: JSONValue?, _ die: DieRoll, context: RollContext, environment: RollEnvironment,
                        rng: inout RNGStreams) throws -> Bool {
        guard let condition else { return true }
        guard let o = condition.objectValue, o.count == 1, let (name, arg) = o.first else {
            throw RollError.unsupportedCondition("\(condition)")
        }
        switch name {
        case "valueIs":
            if let list = arg.arrayValue { return list.compactMap(\.intValue).contains(die.final) }
            return arg.intValue == die.final
        case "faceIs":
            guard let f = arg.stringValue else { return false }
            let role = die.special.flatMap { database[$0]?.faceData?.role }
            return die.special?.rawValue == f || role?.rawValue == f || (f == "plain" && die.special == nil)
        case "dieIs":
            return arg.stringValue == die.defID.rawValue
        case "dieTag":
            guard let t = arg.stringValue else { return false }
            return database[die.defID]?.tags.contains(t) ?? false
        case "chance":
            guard let p = arg.doubleValue else { return false }
            return rng.with(context.stream) { $0.chance(p) }
        case "roundGte":
            return environment.round >= (arg.intValue ?? Int.max)
        case "and":
            for c in arg.arrayValue ?? [] where !(try conditionHolds(c, die, context: context, environment: environment, rng: &rng)) { return false }
            return true
        case "or":
            for c in arg.arrayValue ?? [] where try conditionHolds(c, die, context: context, environment: environment, rng: &rng) { return true }
            return false
        case "not":
            return !(try conditionHolds(arg, die, context: context, environment: environment, rng: &rng))
        default:
            throw RollError.unsupportedCondition(name)
        }
    }

    /// Step 7 (event part): what happened in this roll, at depth 0. Reported only; Fase 4 runs the listeners.
    public func events(_ final: FinalRoll) -> [TriggerEvent] {
        let roll = final.roll
        var out: [TriggerEvent] = []
        if roll.fist != nil { return out }
        if let t = Self.rollTrigger(for: roll.side, context: roll.context) { out.append(TriggerEvent(t)) }
        if roll.context == .movement {
            let moving = roll.dice.filter(\.countsForMovement).map(\.final)
            if Set(moving).count < moving.count { out.append(TriggerEvent("onDouble")) }
        }
        if roll.context == .combat {
            for d in roll.dice {
                out.append(TriggerEvent("onFaceRolled", param: String(d.final), slot: d.slot))
                if d.isNaturalMax { out.append(TriggerEvent("onNaturalMax", slot: d.slot)) }
            }
        }
        if let rite = final.rite {
            out.append(TriggerEvent(roll.context == .movement ? "onRite" : "onCombo", param: rite.candidate.id.rawValue))
        }
        return out
    }
}
