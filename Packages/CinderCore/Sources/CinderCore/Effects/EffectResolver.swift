import Foundation

// EffectResolver (Fase 4 step 4, TECH §6, F4-53..F4-56). For one trigger event it finds every listener (EffectContext),
// checks side, condition, flags and budget, and then:
// - applies state effects to the run (heal, shield, gold, statuses, stat steps, Laatste Wake …),
// - returns strike effects for the StrikeResolver (step 5) and engine effects (`custom`) for the CombatEngine (7–8),
// - leaves dice value effects to the RollPipeline (Fase 3) and passive stats to the StatModifierStack (step 3),
// - throws `notYet` for effects of a later phase instead of guessing.
// Events caused by an effect carry depth + 1; at the recursion limit they are logged but fire nothing (BALANCING §12).

/// Where an effect is handled. Every vocabulary effect has exactly one entry (acceptance of step 4).
public enum EffectHandling: Equatable, Sendable {
    case state, strike, engine, dice
    case later(String)
}

/// A strike effect for the StrikeResolver, already resolved to numbers (star scale applied, F4-54).
public enum StrikeEffect: Equatable, Sendable {
    case modifyStrike(mult: Double?, add: Double?, crit: String?, noStrike: Bool, echoValueMult: Double?)
    case bonusDamage(amount: Double?, atkMult: Double?)
    case comboMultAdd(Double)
    case critRangeAdd(Int)
    case addEcho
    /// Damage outside a strike (F4-41), against the opponent of the owner.
    case dealDamage(atkMult: Double)
    /// Fase 6 (F6-2): the strike ignores the defender's Def (`modifyStrike.ignoreDef`, Klokhamer).
    case ignoreDef
    /// Fase 6 (F6-2): lifesteal × mult when the strike crits on a natural maximum (`modifyStrike`, Zuigersgreep).
    case naturalCritLifesteal(mult: Double)
}

/// One effect that fired, for the log and the explanation (TECH P9).
public struct FiredEffect: Equatable, Sendable, CustomStringConvertible {
    public var source: EffectSource
    public var path: String
    public var owner: RollSide
    public var effect: String
    public var detail: String
    public var description: String { "\(source) \(path) \(effect): \(detail)" }
}

public struct EffectResult: Equatable, Sendable {
    public var fired: [FiredEffect] = []
    public var strike: [(owner: RollSide, effect: StrikeEffect)] = []
    public var engine: [(owner: RollSide, id: ContentID, args: JSONValue)] = []
    /// Events caused by effects (depth + 1), for the caller to fire.
    public var followUps: [(event: TriggerEvent, actor: RollSide?)] = []
    /// Events that reached the recursion limit: logged, never fired.
    public var suppressed: [TriggerEvent] = []
    /// A die was "removed" from a boss: the boss dice are −1 (min 1) in this round's boss roll (F4-19, F4-72).
    public var bossDicePenalty = false

    public static func == (a: Self, b: Self) -> Bool {
        a.fired == b.fired && a.strike.map(\.owner) == b.strike.map(\.owner) && a.strike.map(\.effect) == b.strike.map(\.effect)
            && a.engine.map(\.id) == b.engine.map(\.id) && a.engine.map(\.args) == b.engine.map(\.args)
            && a.followUps.map(\.event) == b.followUps.map(\.event) && a.suppressed == b.suppressed
            && a.bossDicePenalty == b.bossDicePenalty
    }

    mutating func merge(_ other: EffectResult) {
        fired += other.fired; strike += other.strike; engine += other.engine
        followUps += other.followUps; suppressed += other.suppressed
        bossDicePenalty = bossDicePenalty || other.bossDicePenalty
    }
}

public struct EffectResolver: Sendable {
    public let database: ContentDatabase
    public let balance: BalanceConfig
    public let stack: StatModifierStack
    public let resources: ResourceBudget
    let caps: CapPolicy

    public init(database: ContentDatabase, balance: BalanceConfig) {
        self.database = database; self.balance = balance
        stack = StatModifierStack(database: database, balance: balance)
        resources = ResourceBudget(balance)
        caps = CapPolicy(balance)
    }

    /// Every effect of the vocabulary and where it is handled (F4-56).
    public static let handling: [String: EffectHandling] = [
        "statAdd": .state, "statMul": .state, "statUp": .state,
        "heal": .state, "healPct": .state, "addShield": .state, "gainPotionCharge": .state, "selfDamage": .state,
        "gainGold": .state, "gainEngravingToken": .state, "dieCounterAdd": .state, "removeEnemyDie": .state,
        "applyStatus": .state, "surviveLethal": .state,
        "bonusDamage": .strike, "modifyStrike": .strike, "addEcho": .strike, "critRangeAdd": .strike,
        "comboMultAdd": .strike, "dealDamage": .strike,
        "custom": .engine,
        "dieValueAdd": .dice, "setDieValue": .dice,
        "modifyPrice": .later("Fase 5 (winkel)"), "modifyFace": .later("Fase 5 (events en bord)"),
        "engrave": .later("Fase 5 (events en bord)"), "modifyTileWeights": .later("Fase 5 (bord)"),
        "placeBeacon": .later("Fase 5 (bord)"), "teleport": .later("Fase 5 (bord)"),
        "resonanceBonus": .later("Fase 8"), "gainEmber": .later("Fase 8"), "gainReroll": .later("Fase 8"),
        "applyElement": .later("Fase 8"), "riteCharge": .later("Fase 8"), "setPathValue": .later("Fase 8"),
    ]

    // MARK: Firing

    /// Fires one event for every listener that hears it, in listener order.
    public func fire(_ ctx: EffectContext, _ run: inout RunState) throws -> EffectResult {
        try fire(ctx, &run, among: listeners(run))
    }

    /// The pet's ability (F4-43): one effect line outside the normal listeners. The engine calls this only when the
    /// ability is ready and keeps the cooldown itself (step 7); there is no budget.
    public func fireAbility(_ ctx: EffectContext, _ run: inout RunState) throws -> EffectResult {
        try fire(ctx, &run, among: abilityListener(run).map { [$0] } ?? [])
    }

    /// Laatste Wake asked by the death check (F4-89): only the `surviveLethal` listeners, at depth 0, so the recursion
    /// limit of the damage that brought the hero to 0 does not keep it out.
    public func fireLastWake(_ ctx: EffectContext, _ run: inout RunState) throws -> EffectResult {
        try fire(ctx, &run, among: listeners(run).filter { $0.spec.effect.objectValue?["surviveLethal"] != nil })
    }

    public func abilityListener(_ run: RunState) -> EffectListener? {
        guard let pet = run.metaSnapshot.pet, let def = database[pet.defID], def.isReady,
              let (index, entry) = def.allEffects.enumerated().first(where: { $0.element.path == "pet.ability" }) else { return nil }
        return EffectListener(source: EffectSource(def.id), kind: .pet, owner: .hero, effectIndex: index, path: entry.path,
                              spec: entry.spec, scale: 1, slot: nil)
    }

    func fire(_ ctx: EffectContext, _ run: inout RunState, among candidates: [EffectListener]) throws -> EffectResult {
        var result = EffectResult()
        guard ctx.event.mayFire(recursionDepth: balance.budgets.recursionDepth) else {
            result.suppressed.append(ctx.event)
            return result
        }
        for l in candidates where hears(l, ctx) {
            guard let def = database[l.source.id] else { continue }
            if !def.requires.isSubset(of: run.ruleset.flags) { continue }
            var effect = l.spec.effect
            if !l.spec.requires.isSubset(of: run.ruleset.flags) {
                guard let fallback = l.spec.fallback, fallback != .null else { continue }
                effect = fallback
            }
            guard let obj = effect.objectValue, obj.count == 1, let (name, args) = obj.first else { continue }
            guard let handling = Self.handling[name] else { throw EffectError.badArgument("\(l.source): unknown effect \(name)") }
            switch handling {
            case .dice: continue
            case .later(let phase): throw EffectError.notYet(name, phase: phase)
            default: break
            }
            if name == "surviveLethal", !ctx.lastWakeAllowed { continue }
            guard try holds(l.spec.condition, l, ctx, &run), applies(name, l, run) else { continue }
            guard run.budget.consume(l.source, effectIndex: l.effectIndex, budget: l.spec.budget) else {
                result.fired.append(FiredEffect(source: l.source, path: l.path, owner: l.owner, effect: name, detail: "budget used up"))
                continue
            }
            result.merge(try execute(name, args, l, def, ctx, &run))
        }
        return result
    }

    /// Fires an event and then its follow-ups, breadth first, until none is left (the recursion limit stops chains).
    public func fireAll(_ ctx: EffectContext, _ run: inout RunState) throws -> EffectResult {
        var total = EffectResult()
        var queue = [(ctx.event, ctx.actor)]
        while !queue.isEmpty {
            let (event, actor) = queue.removeFirst()
            var c = ctx
            c.event = event; c.actor = actor
            let r = try fire(c, &run)
            total.merge(r)
            queue += r.followUps.map { ($0.event, $0.actor) }
        }
        total.followUps = []
        return total
    }

    /// Effects that can do nothing in this state do not fire and use no budget (F4-56): Laatste Wake only at 0 HP.
    func applies(_ name: String, _ l: EffectListener, _ run: RunState) -> Bool {
        switch name {
        case "surviveLethal": return l.owner == .hero && run.hero.hp == 0
        default: return true
        }
    }

    // MARK: Conditional passives

    /// The passive stat lines with a condition that holds now (F4-49), as modifiers for `StatModifierStack.effective`.
    public func activePassives(of side: RollSide, _ run: inout RunState, stream: RNGStream = .combat) throws -> [TimedModifier] {
        var out: [TimedModifier] = []
        let ctx = EffectContext(TriggerEvent("passive"), stream: stream)
        for l in listeners(run) where l.owner == side && l.spec.trigger == "passive" && l.spec.condition != nil {
            guard let def = database[l.source.id], l.spec.requires.isSubset(of: run.ruleset.flags),
                  let name = l.spec.effectName, name == "statAdd" || name == "statMul" else { continue }
            guard try holds(l.spec.condition, l, ctx, &run) else { continue }
            if let m = try modifier(name, l.spec.effect[name] ?? .null, l, def, ctx, run, rounds: nil) { out.append(m) }
        }
        return out
    }

    // MARK: Scheduled effects

    /// Runs the effects scheduled for `round` (e.g. `removeEnemyDie` with `when: nextRound`) and removes them.
    public func runScheduled(round: Int, _ run: inout RunState) throws -> EffectResult {
        guard var combat = run.combat else { return EffectResult() }
        let due = combat.scheduled.filter { $0.round == round }
        combat.scheduled.removeAll { $0.round == round }
        run.combat = combat
        var result = EffectResult()
        for item in due {
            guard let def = database[item.source.id], let entry = def.allEffects.first(where: { $0.path == item.path }),
                  let name = entry.spec.effectName else { continue }
            let l = EffectListener(source: item.source, kind: .pet, owner: item.owner, effectIndex: 0, path: item.path,
                                   spec: entry.spec, scale: 1, slot: nil)
            var args = entry.spec.effect[name] ?? .null
            args["when"] = .string("thisRound")
            result.merge(try execute(name, args, l, def, EffectContext(TriggerEvent("onRoundStart")), &run))
        }
        return result
    }

    // MARK: Handlers

    func number(_ args: JSONValue, _ key: String, _ def: ContentDefinition) throws -> Double? {
        guard let raw = args[key] else { return nil }
        guard let ref = try? raw.decode(NumberRef.self), let v = ref.resolve(record: def.balance, balance: balance) else {
            throw EffectError.badArgument("\(def.id): '\(key)' does not resolve")
        }
        return v
    }

    static func whole(_ v: Double) -> Int { Int(v.rounded(.toNearestOrAwayFromZero)) }

    func execute(_ name: String, _ rawArgs: JSONValue, _ l: EffectListener, _ def: ContentDefinition, _ ctx: EffectContext,
                 _ run: inout RunState) throws -> EffectResult {
        var args = rawArgs
        if CombatSchema.numberShorthand.contains(name), rawArgs.objectValue == nil { args = .object(["amount": rawArgs]) }
        var result = EffectResult()
        func log(_ detail: String) {
            result.fired.append(FiredEffect(source: l.source, path: l.path, owner: l.owner, effect: name, detail: detail))
        }
        let s = l.scale
        let me = l.owner, them = l.owner.opponent
        let value = ctx.value ?? dieRoll(for: l, ctx, run)?.final

        switch name {
        case "heal", "healPct":
            guard let (hp, maxHP) = health(of: me, run) else { log("no target"); break }
            let raw = name == "heal" ? (try number(args, "amount", def) ?? 0) * s : Double(maxHP) * (try number(args, "pct", def) ?? 0) * s
            var amount = min(Self.whole(raw), maxHP - hp)
            if let combat = run.combat {   // passive heal: under the heal cap of this round (D28, F4-4)
                let side = me == .hero ? combat.hero : combat.enemySide
                amount = caps.allowedPassiveHeal(amount, alreadyHealed: side.healedThisRound, maxHP: maxHP)
            }
            setHP(me, hp + amount, &run)
            updateSide(me, &run) { $0.healedThisRound += amount }
            log("+\(amount) HP")
        case "addShield":
            guard let (_, maxHP) = health(of: me, run), run.combat != nil else { log("no fight"); break }
            var raw = 0.0
            if let a = try number(args, "amount", def) { raw = a * s }
            if let p = try number(args, "pctMaxHP", def) { raw = Double(maxHP) * p * s }
            if let m = try number(args, "valueMult", def) { raw = Double(value ?? 0) * m * s }
            // Torenschild (F6-2, `shieldFaceMult`): the hero's shield faces give more.
            if me == .hero, l.kind == .face, database[l.source.id]?.faceData?.role == .shield {
                raw *= ItemRules(resolver: self).shieldFaceMult(run)
            }
            // Waakschild (F6-2): `when: nextRound` keeps the shield for the start of the next round.
            if args["when"]?.stringValue == "nextRound", var combat = run.combat {
                combat.scheduled.append(ScheduledEffect(source: l.source, path: l.path, owner: me, round: combat.round + 1))
                run.combat = combat
                log("scheduled for round \(combat.round + 1)")
                break
            }
            let amount = max(0, Self.whole(raw))
            updateSide(me, &run) { $0.shield += amount }
            log("+\(amount) shield")
            if amount > 0 { result.followUps.append((ctx.event.caused("onShieldGained"), me)) }
        case "gainPotionCharge":
            guard me == .hero else { break }
            let n = min(Self.whole(try number(args, "amount", def) ?? 1), run.hero.potionCapacity - run.hero.potionCharges)
            run.hero.potionCharges += max(0, n)
            log("+\(max(0, n)) potion charges")
        case "selfDamage":
            guard let (hp, maxHP) = health(of: me, run) else { break }
            var raw = 0.0
            if let a = try number(args, "amount", def) { raw = a * s }
            if let p = try number(args, "pctMaxHP", def) { raw = Double(maxHP) * p * s }
            let floor = max(1, Self.whole(try number(args, "minHP", def) ?? 1))   // F4-12: never below 1 HP
            let newHP = max(min(hp, floor), hp - Self.whole(raw))
            setHP(me, newHP, &run)
            log("−\(hp - newHP) HP")
            if hp > newHP { result.followUps.append((ctx.event.caused("onSelfDamage"), me)) }
        case "gainGold":
            guard me == .hero else { break }
            var raw = 0.0
            if let a = try number(args, "amount", def) { raw = a * s }
            if let p = try number(args, "perLastValue", def) { raw = Double(value ?? 0) * p * s }
            if let p = try number(args, "perPip", def) {
                let pips = l.source.iid != nil ? (value ?? 0) : (roll(of: me, run)?.roll.dice.map(\.final).reduce(0, +) ?? 0)
                raw = Double(pips) * p * s
            }
            let granted = resources.takeGold(Self.whole(raw), &run)
            run.hero.gold += granted
            run.stats.goldEarned += granted   // step 9.4 (F4-76): counted where it is granted
            log("+\(granted) gold (asked \(Self.whole(raw)))")
        case "gainEngravingToken":
            let n = Self.whole(try number(args, "amount", def) ?? 1)
            let lost = try Crucible(database: database, balance: balance).gainEngravingTokens(n, in: &run)
            log("+\(n - lost) engraving tokens")
        case "dieCounterAdd":
            guard let iid = l.source.iid, let counter = args["counter"]?.stringValue else { log("no die"); break }
            let amount = Self.whole(try number(args, "amount", def) ?? 1)
            var face: Int? = args["face"]?.intValue
            if args["face"]?.stringValue == "random" {
                let faces = database[l.source.id]?.dieData?.faces.count ?? 0
                face = faces > 0 ? run.rng.with(ctx.stream) { $0.nextInt(upperBound: faces) } : nil
            }
            let added = try Crucible(database: database, balance: balance).addCounter(iid, counter, amount: amount, face: face, in: &run)
            log("\(counter) +\(added)")
        case "statAdd", "statMul":
            guard run.combat != nil else {
                // F5-136: outside a fight a flat stat line of the hero is a run-permanent gain (`hero.statGainsMilli`,
                // the layer of the stat steps, F4-48: Pelgrim). A percentage has no fight to last for and does nothing.
                guard name == "statAdd", me == .hero, let m = try modifier(name, args, l, def, ctx, run, rounds: nil) else {
                    log("outside a fight: no effect"); break
                }
                run.hero.statGainsMilli[m.stat, default: 0] += m.amountMilli
                log("\(m.stat) +\(m.amountMilli)‰ for the run")
                break
            }
            guard let m = try modifier(name, args, l, def, ctx, run, rounds: args["rounds"]?.intValue ?? 1) else { break }
            updateSide(me, &run) { $0.modifiers.append(m) }
            log("\(m.stat) \(m.mode.rawValue) \(m.amountMilli)‰ for \(m.roundsLeft.map(String.init) ?? "the fight")")
        case "statUp":
            guard me == .hero else { break }
            guard resources.takeStatStep(l.source, &run) else { log("stat steps of this floor used up"); break }
            let breakdown = stack.hero(run)
            let eligible = StatKey.allCases.filter { stat in
                balance.statStep.amounts[stat.rawValue] != nil && breakdown.line(stat).bound != .cap
                    && caps.clamp(stat, breakdown.line(stat).raw + (balance.statStep.amounts[stat.rawValue] ?? 0)).1 != .cap
            }
            guard !eligible.isEmpty else { log("every stat at its cap"); break }
            let stat = eligible[run.rng.with(ctx.stream) { $0.nextInt(upperBound: eligible.count) }]
            let milli = Milli.from(balance.statStep.amounts[stat.rawValue] ?? 0)
            run.hero.statGainsMilli[stat.rawValue, default: 0] += milli
            log("\(stat.rawValue) +\(milli)‰")
        case "removeEnemyDie":
            guard me == .hero, var combat = run.combat else { break }
            let count = Self.whole(try number(args, "count", def) ?? 1)
            if args["when"]?.stringValue == "nextRound" {
                combat.scheduled.append(ScheduledEffect(source: l.source, path: l.path, owner: me, round: combat.round + 1))
                run.combat = combat
                log("scheduled for round \(combat.round + 1)")
                break
            }
            // Bosses are immune: every boss die −1 (min 1) in this round's boss roll instead (F4-19, F4-72).
            if combat.encounter == .boss { result.bossDicePenalty = true; log("boss immune: boss dice −1 this round"); break }
            let removable = max(0, min(count, combat.enemy.dice.count - balance.caps.enemyDiceMin))
            combat.enemy.dice.removeLast(removable)
            run.combat = combat
            log("−\(removable) enemy dice")
        case "applyStatus":
            let status = args.stringValue ?? args["status"]?.stringValue ?? ""
            // Fase 6 (F6-2): `keen` is the hero's own status for the next fight (Tweelingdolk). It waits in
            // `hero.statuses` and becomes a modifier at the start of that fight (EnemyFactory); never stacks.
            if status == StatusSystem.keen {
                guard me == .hero else { log("keen is a hero status"); break }
                if !run.hero.statuses.contains(where: { $0.status == status }) {
                    run.hero.statuses.append(StatusInstance(status: status, stacks: 1, roundsLeft: 1))
                }
                log("keen for the next fight")
                break
            }
            guard run.combat != nil else { break }
            guard Vocabulary.coreStatuses.contains(status) else {
                throw EffectError.notYet("status \(status)", phase: "Fase 8")
            }
            let stacks = Self.whole(try number(args, "stacks", def) ?? 1)
            let sc = balance.statuses
            let rounds = Self.whole(try number(args, "rounds", def) ?? Double(status == "scorch" ? sc.scorch.rounds : 1))
            let maxStacks = status == "scorch" ? sc.scorch.maxStacks : 1
            updateSide(them, &run) { side in
                if let i = side.statuses.firstIndex(where: { $0.status == status }) {
                    side.statuses[i].stacks = min(maxStacks, side.statuses[i].stacks + stacks)
                    side.statuses[i].roundsLeft = max(side.statuses[i].roundsLeft, rounds)
                } else {
                    side.statuses.append(StatusInstance(status: status, stacks: min(maxStacks, stacks), roundsLeft: rounds))
                }
            }
            log("\(status) ×\(stacks), \(rounds) rounds on \(them)")
        case "surviveLethal":
            guard me == .hero, run.hero.hp == 0 else { log("not lethal"); break }
            guard resources.takeLastWake(&run) else { log("Laatste Wake already used this run"); break }
            let hp = max(1, Self.whole(try number(args, "hp", def) ?? 1))
            run.hero.hp = min(hp, health(of: .hero, run)?.1 ?? hp)
            log("survives with \(run.hero.hp) HP")
        case "modifyStrike":
            let mult = try number(args, "mult", def).map { 1 + ($0 - 1) * s }
            let add = try number(args, "add", def).map { $0 * s }
            result.strike.append((me, .modifyStrike(mult: mult, add: add, crit: args["crit"]?.stringValue,
                                                     noStrike: args["noStrike"]?.boolValue ?? false,
                                                     echoValueMult: try number(args, "echoValueMult", def))))
            if args["ignoreDef"]?.boolValue == true { result.strike.append((me, .ignoreDef)) }
            if let m = try number(args, "naturalCritLifestealMult", def) {
                result.strike.append((me, .naturalCritLifesteal(mult: 1 + (m - 1) * s)))
            }
            log("strike modifier")
        case "bonusDamage":
            result.strike.append((me, .bonusDamage(amount: try number(args, "amount", def).map { $0 * s },
                                                   atkMult: try number(args, "atkMult", def).map { $0 * s })))
            log("bonus damage")
        case "comboMultAdd":
            result.strike.append((me, .comboMultAdd((try number(args, "amount", def) ?? 0) * s)))
            log("rite mult")
        case "critRangeAdd":
            result.strike.append((me, .critRangeAdd(Self.whole((try number(args, "amount", def) ?? 0) * s))))
            log("crit range")
        case "addEcho":
            result.strike.append((me, .addEcho))
            log("echo")
        case "dealDamage":
            result.strike.append((me, .dealDamage(atkMult: (try number(args, "atkMult", def) ?? 0) * s)))
            log("damage outside a strike")
        case "custom":
            result.engine.append((me, def.id, args))
            log("custom \(args["rule"]?.stringValue ?? def.id.rawValue)")
        default:
            throw EffectError.badArgument("\(def.id): no handler for \(name)")
        }
        return result
    }

    /// A stat effect as a timed modifier (triggered: `rounds`, default the current round; conditional passive: nil).
    func modifier(_ name: String, _ args: JSONValue, _ l: EffectListener, _ def: ContentDefinition, _ ctx: EffectContext,
                  _ run: RunState, rounds: Int?) throws -> TimedModifier? {
        guard let stat = args["stat"]?.stringValue, StatKey(rawValue: stat) != nil, var amount = try number(args, "amount", def) else { return nil }
        amount *= l.scale
        if args["perPip"]?.boolValue == true { amount *= Double(ctx.value ?? dieRoll(for: l, ctx, run)?.final ?? 0) }
        let mode: TimedModifier.Mode
        if name == "statAdd" { mode = .flat }
        else if l.spec.stacking == "multiplicative" { mode = .mul; amount += 1 }
        else { mode = .pct }
        return TimedModifier(source: l.source, stat: stat, mode: mode, amountMilli: Milli.from(amount), roundsLeft: rounds)
    }

    func setHP(_ side: RollSide, _ hp: Int, _ run: inout RunState) {
        if side == .hero { run.hero.hp = hp } else { run.combat?.enemy.hp = hp }
    }

    func updateSide(_ side: RollSide, _ run: inout RunState, _ body: (inout CombatSide) -> Void) {
        guard var combat = run.combat else { return }
        if side == .hero { body(&combat.hero) } else { body(&combat.enemySide) }
        run.combat = combat
    }
}

extension TriggerEvent {
    /// An event caused by an effect: one level deeper.
    func caused(_ trigger: String) -> TriggerEvent { TriggerEvent(trigger, depth: depth + 1) }
}
