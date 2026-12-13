import Foundation

// CombatEngine (Fase 4 step 7, GAME_DESIGN §6.1, TECH §5.2, F4-64..F4-68). The rules of a fight between two save points.
// The engine only coordinates; the rules themselves stay with their owners:
// - RollPipeline + ComboDetector + StrikeEvaluator: the rolls, value modifiers, ★ and the rite;
// - EffectResolver: who listens to a trigger, conditions, budgets and state effects; it returns strike effects and
//   `custom` engine effects, which the engine applies here;
// - StrikeResolver: one strike (hit, crit, damage, shield, lifesteal, counter chance) and its draws;
// - StatusSystem: Schroei ticks, Ketenvloek, durations; StatModifierStack: effective stats; CapPolicy: the caps.
//
// Round n (from save point `roundStart(n)`):
//  1 round start: onCombatStart (round 1) → scheduled effects → Regen (hero, enemy; heal cap) → status ticks (death
//    check) → pet cooldown −1 → Echo accumulator → onRoundStart
//  2 rolls: hero, then enemy (stream `combat`); value modifiers of the roll trigger; ★ and rite (hero, boss)
//  3 roll events (pipeline step 7): onCombatRoll/onEnemyRoll, onFaceRolled(v), onNaturalMax, onCombo(k)
//  4 initiative: highest effective Speed, equal → hero
//  5 strikes alternately in value order (A1, B1, A2 …; a Tweeling twice, the Vuist once); a side's Echo follows its own
//    last strike; per strike: onStrike → StrikeResolver → trace events → death check of the target (Laatste Wake at
//    onDamageTaken) → onKill | counter → death check of the attacker (F4-13)
//    In a group fight (F6-8) the enemies behind the front then strike the hero once each (flank strikes: direct
//    damage of `scaling.group.flankAtkMult` × their ATK, no counter); when the front falls the next one steps
//    forward at once and the fallen front's remaining strikes of the round lapse.
//  6 round end: onRoundEnd → round shields expire → durations −1 → potion decision or `roundStart(n+1)`
// A death ends the fight at once (F4-32): onKill → Kill Recovery → onCombatEnd → statuses expire → `ended`.
// Everything that outlives a save point is in RunState (R-1); the per-round bookkeeping below lives only inside one
// rule step, which CombatSession commits atomically.

public struct CombatEngine: CombatRules {
    /// Safety net against a rule bug (sudden death ends every fight long before it); not a game rule.
    public static let roundLimit = 200 // lint: allow safety net, not a game rule

    public enum Error: Swift.Error, Equatable, CustomStringConvertible {
        case noFight
        case roundLimit(Int)
        /// PT-08: an invariant broke after an event (only with `audit`). `event` is the index in the events of this
        /// rule step, `round` and `cursor` say where the fight was, `last` is the event itself; every problem starts
        /// with its invariant code (A1–A8, TECH §5.2) and carries the values involved.
        case auditFailed(event: Int, round: Int, cursor: String, last: String, problems: [String])

        public var description: String {
            switch self {
            case .noFight: return "no fight at a round start"
            case .roundLimit(let n): return "round \(n) exceeds the safety limit"
            case .auditFailed(let i, let round, let cursor, let last, let p):
                return "round \(round) (\(cursor)), after event \(i) \(last): \(p.joined(separator: "; "))"
            }
        }
    }

    /// Checks the PT-08 invariants after every event and throws on the first violation (tests, simulator).
    public var audit: Bool

    public init(audit: Bool = false) { self.audit = audit }

    /// Sudden death (F4-11): 1 + stepPct × (round − start + 1) from the start round (bosses later), else 1.
    public static func suddenDeathFactor(round: Int, boss: Bool, _ balance: BalanceConfig) -> Double {
        let s = balance.suddenDeath
        let start = boss ? s.bossStartRound : s.startRound
        guard s.enabled, round >= start else { return 1 }
        return 1 + s.stepPct * Double(round - start + 1)
    }

    // MARK: CombatRules

    public func playRound(_ run: inout RunState, _ ctx: CombatContext) throws -> [CombatEvent] {
        guard let combat = run.combat, case .roundStart(let n) = combat.cursor else { throw Error.noFight }
        guard n <= Self.roundLimit else { throw Error.roundLimit(n) }
        var turn = Turn(run: run, ctx: ctx, audit: audit)
        try turn.playRound(n)
        run = turn.run
        return turn.events
    }

    public func resolve(_ decision: DecisionPoint, option: String, _ run: inout RunState, _ ctx: CombatContext) throws -> [CombatEvent] {
        guard run.combat != nil else { throw Error.noFight }
        var turn = Turn(run: run, ctx: ctx, audit: audit)
        try turn.resolve(decision, option: option)
        run = turn.run
        return turn.events
    }

    /// Plays from the run's save point (TECH §5.2 `advance(_:until:)`), through the resume contract of CombatSession.
    public func advance(_ run: inout RunState, until target: CombatAdvance, threshold: Double,
                        context: CombatContext) throws -> [CombatEvent] {
        var session = try CombatSession(run: run, rules: self, context: context)
        let events = try session.advance(until: target, threshold: threshold)
        run = session.run
        return events
    }
}

// MARK: - One rule step

/// The state of one rule step: the run (the only thing that survives it) and the bookkeeping of the round being
/// played, which never crosses a save point. Internal (not private) so that tests can reach damage paths that no
/// ready content uses yet (F4-89: effect damage and boss-rule damage on the hero).
struct Turn {
    var run: RunState
    let ctx: CombatContext
    let audit: Bool
    var events: [CombatEvent] = []
    var outcome: CombatOutcome?

    // Round bookkeeping, index 0 = hero, 1 = enemy.
    var rolls: [FinalRoll?] = [nil, nil]
    /// Strike effects from the roll events (crowns, `onCombo`), for the own strikes of this round (F4-65).
    var roundEffects: [[StrikeEffect]] = [[], []]
    var extraEcho = [false, false]
    /// A die was "removed" from the boss this round: −1 on the boss dice of this round's roll (F4-19, F4-72).
    var bossDicePenalty = false
    var echoes = [0, 0]
    var suddenDeath = 1.0
    /// The last strike, Echo or counter (A4; direct damage does not count).
    var lastStrike: StrikeTrace?
    /// The boss phase after the round start's transitions; it may not change after that (A9, F4-22).
    var phaseAtStart: Int
    /// F6-8: the front of a group fell this round; the strikes of its roll lapse.
    var frontFell = false

    init(run: RunState, ctx: CombatContext, audit: Bool) {
        self.run = run; self.ctx = ctx; self.audit = audit
        phaseAtStart = run.combat?.enemy.phase ?? 1
    }

    var balance: BalanceConfig { ctx.balance }
    var c: CombatState {
        get { run.combat! }
        set { run.combat = newValue }
    }

    static func index(_ side: RollSide) -> Int { side == .hero ? 0 : 1 }
    static func whole(_ v: Double) -> Int { Int(v.rounded(.toNearestOrAwayFromZero)) }

    func side(_ s: RollSide) -> CombatSide { s == .hero ? c.hero : c.enemySide }
    mutating func update(_ s: RollSide, _ body: (inout CombatSide) -> Void) {
        if s == .hero { body(&c.hero) } else { body(&c.enemySide) }
    }
    func hp(_ s: RollSide) -> Int { s == .hero ? run.hero.hp : c.enemy.hp }
    mutating func setHP(_ s: RollSide, _ v: Int) { if s == .hero { run.hero.hp = v } else { c.enemy.hp = v } }

    /// The stats in effect now: frozen stats + timed modifiers + status modifiers + conditional passives (F4-49, F4-52).
    mutating func effective(_ s: RollSide) throws -> CombatStats {
        let passives = try ctx.effects.activePassives(of: s, &run)
        let mods = side(s).modifiers + ctx.statuses.modifiers(of: s, run) + passives
        return ctx.effects.stack.effective(side(s).stats, modifiers: mods)
    }

    // MARK: Events

    mutating func emit(_ event: CombatEvent) throws {
        events.append(event)
        // Step 9.4 (F4-76): the highest strike of the run is the damage a strike of the hero did (shield + HP, no
        // overkill); pet and other direct damage are no strike. Kept inside the rule step, so it is saved with it.
        if case .strike(let t) = event, t.attacker == .hero, t.kind != .direct {
            run.stats.highestStrike = max(run.stats.highestStrike, t.absorbed + t.hpDamage)
        }
        guard audit else { return }
        let problems = auditProblems(event)
        if !problems.isEmpty {
            throw CombatEngine.Error.auditFailed(event: events.count - 1, round: c.round, cursor: "\(c.cursor)",
                                                 last: "\(event)", problems: problems)
        }
        if case .strike(let t) = event, t.kind != .direct { lastStrike = t }
    }

    /// PT-08, the invariants after every event (TECH §5.2); each problem names its code and the values involved.
    /// A1 run invariants (HP and shields in range, statuses, cursor) · A2 passive heal ≤ heal cap · A3 strike values:
    /// mult ≤ multCap, crit chance ≤ cap, hit chance within [min, max], no negative damage · A4 a counter follows a
    /// counter-able strike of the opponent and is never countered · A5 every strike, Echo, counter and direct damage
    /// carries the sudden death factor of the round · A6 Echoes ≤ `echoPerRound` · A7 potions ≤ 1 per round, charges
    /// within [0, capacity] · A8 no budget above its maximum, Laatste Wake within its run budget.
    func auditProblems(_ event: CombatEvent) -> [String] {
        // Mid-round the cursor still names the round being played; normalise it so the save-point invariants apply.
        var snapshot = run
        if case .roundStart = c.cursor { snapshot.combat?.cursor = .roundStart(c.round + 1) }
        var p = snapshot.invariantViolations().map { "A1 \($0)" }
        let caps = balance.caps, combat = balance.combat
        for s in [RollSide.hero, .enemy] {
            let limit = ctx.caps.allowedPassiveHeal(Int.max, alreadyHealed: 0, maxHP: side(s).stats.maxHP)
            if side(s).healedThisRound > limit { p.append("A2 \(s) passive heal \(side(s).healedThisRound) > cap \(limit)") }
        }
        if case .strike(let t) = event {
            if t.mult > caps.multCap { p.append("A3 \(t.kind) mult \(t.mult) > multCap \(caps.multCap)") }
            if t.critChance > caps.critRate { p.append("A3 \(t.kind) crit chance \(t.critChance) > cap \(caps.critRate)") }
            if t.kind != .direct, t.hitReason != .noStrike, t.hitChance < combat.hitChanceMin || t.hitChance > combat.hitChanceMax {
                p.append("A3 \(t.kind) hit chance \(t.hitChance) outside [\(combat.hitChanceMin), \(combat.hitChanceMax)]")
            }
            if t.hpDamage < 0 || t.absorbed < 0 || t.rounded < 0 { p.append("A3 negative damage \(t.rounded)/\(t.absorbed)/\(t.hpDamage)") }
            if t.kind == .counter {
                if t.counter { p.append("A4 counter on a counter by \(t.attacker)") }
                if let l = lastStrike, l.kind == .counter || l.attacker != t.attacker.opponent || !l.counter {
                    p.append("A4 counter by \(t.attacker) after \(l.kind) of \(l.attacker) (counter \(l.counter))")
                } else if lastStrike == nil {
                    p.append("A4 counter by \(t.attacker) without a strike before it")
                }
            }
            if t.damageFactor != suddenDeath { p.append("A5 \(t.kind) damageFactor \(t.damageFactor) ≠ \(suddenDeath)") }
        }
        for s in [RollSide.hero, .enemy] where echoes[Self.index(s)] > caps.echoPerRound {
            p.append("A6 \(s) Echoes \(echoes[Self.index(s)]) > \(caps.echoPerRound)")
        }
        let potions = c.hero.counters.potionsThisRound
        if potions > 1 { p.append("A7 potions this round \(potions) > 1") }
        if run.hero.potionCharges < 0 || run.hero.potionCharges > run.hero.potionCapacity {
            p.append("A7 potion charges \(run.hero.potionCharges) outside [0, \(run.hero.potionCapacity)]")
        }
        for l in ctx.effects.listeners(run) {
            guard let b = l.spec.budget, let scope = BudgetScope(rawValue: b.scope) else { continue }
            let used = run.budget.used(l.source, effectIndex: l.effectIndex, scope: scope)
            if used > b.max { p.append("A8 budget \(l.source) #\(l.effectIndex) \(scope) \(used) > \(b.max)") }
        }
        p += ctx.bosses.invariantViolations(run)
        if c.enemy.phase != phaseAtStart { p.append("A9 boss phase \(phaseAtStart) → \(c.enemy.phase) outside a round start") }
        let wake = run.counters.resources.lastWakeUsed
        if wake > balance.budgets.lastWakePerRun { p.append("A8 Laatste Wake \(wake) > \(balance.budgets.lastWakePerRun)") }
        return p
    }

    /// Logs what a trigger did. Every resolver result passes here, so this is also where the round notes a boss
    /// immunity penalty for its boss roll.
    mutating func log(_ result: EffectResult, trigger: String) throws {
        if result.bossDicePenalty { bossDicePenalty = true }
        for f in result.fired { try emit(.effect(EffectLog(f, trigger: trigger))) }
        for s in result.suppressed { try emit(.suppressed(trigger: s.trigger)) }
    }

    // MARK: Triggers

    /// Fires a trigger for every listener (and its follow-ups), then the pet's ability if it answers this trigger and
    /// is ready (F4-43, F4-67). Applies `custom` engine effects; strike effects go back to the caller.
    /// `lastWake: false` keeps Laatste Wake out of this event (a status tick, F4-89).
    mutating func fire(_ trigger: String, param: String? = nil, slot: Int? = nil, actor: RollSide? = nil, value: Int? = nil,
                       depth: Int = 0, lastWake: Bool = true) throws -> EffectResult {
        var ectx = EffectContext(TriggerEvent(trigger, param: param, slot: slot, depth: depth), actor: actor, value: value)
        ectx.lastWakeAllowed = lastWake
        let before = [hp(.hero), hp(.enemy)]
        var result = try ctx.effects.fireAll(ectx, &run)
        try log(result, trigger: trigger)
        if depth < balance.budgets.recursionDepth, let pet = c.pet, pet.cooldownLeft == 0, let ability = ctx.effects.abilityListener(run), ability.spec.trigger == trigger {
            var a = try ctx.effects.fireAbility(ectx, &run)
            if !a.fired.isEmpty {
                let def = ctx.database[pet.defID]
                c.pet?.cooldownLeft = def?.balance["cooldown"]?.intValue ?? 0
                try log(a, trigger: "pet.ability")
                for f in a.followUps {
                    var fctx = ectx
                    fctx.event = f.event; fctx.actor = f.actor
                    let r = try ctx.effects.fireAll(fctx, &run)
                    try log(r, trigger: f.event.trigger)
                    a.merge(r)
                }
            }
            a.followUps = []
            result.merge(a)
        }
        for e in result.engine { try custom(e.owner, e.id, e.args) }
        // HP lost inside the effects (self-damage, `loseHP`) can cross an onLowHP threshold: one level deeper (F4-81).
        for s in [RollSide.hero, .enemy] { try lowHP(s, before: before[Self.index(s)], landed: hp(s), depth: depth + 1) }
        return result
    }

    /// `custom` effects (F4-21, F4-46). `trait.flee`: the enemy flees at the end of round `round`. The boss rules
    /// (`boss.pale_toll`) are step 8.
    mutating func custom(_ owner: RollSide, _ id: ContentID, _ args: JSONValue) throws {
        if id.rawValue.hasPrefix("boss.") {
            if let line = try ctx.bosses.custom(id, args, &run) {
                let fired = FiredEffect(source: EffectSource(id), path: "custom", owner: owner, effect: "custom", detail: line)
                try emit(.effect(EffectLog(fired, trigger: args["rule"]?.stringValue ?? "custom")))
                // Boss-rule damage (`rerollCost`) is enemy damage that can kill (F4-12): through the death check, where
                // Laatste Wake answers (F4-89).
                if hp(.hero) == 0 { _ = try deathCheck(first: .hero, killer: .enemy) }
            }
            return
        }
        switch id.rawValue {
        case "trait.flee":
            guard owner == .enemy, let def = ctx.database[id], let round = try ctx.effects.number(args, "round", def) else { return }
            if c.round >= Self.whole(round), outcome == nil { outcome = .fled }
        default:
            throw EffectError.notYet("custom \(id)", phase: "Fase 4 stap 8 (BossRules)")
        }
    }

    /// Strike effects outside a strike: damage outside a strike runs now (F4-20/F4-41), `addEcho` grants an Echo this
    /// round; at roll time the rest is kept for the own strikes of the round (F4-65), otherwise it has no strike to act on.
    mutating func handle(_ result: EffectResult, depth: Int, rollTime: Bool = false) throws {
        for (owner, effect) in result.strike {
            guard owner == .hero || owner == .enemy else { continue }
            switch effect {
            case .dealDamage(let atkMult): try direct(owner, atkMult: atkMult, depth: depth)
            case .addEcho: extraEcho[Self.index(owner)] = true
            default: if rollTime { roundEffects[Self.index(owner)].append(effect) }
            }
        }
    }

    // MARK: Round

    mutating func playRound(_ n: Int) throws {
        c.round = n
        run.budget.end(.perRound)
        suddenDeath = CombatEngine.suddenDeathFactor(round: n, boss: c.encounter == .boss, balance)
        for s in [RollSide.hero, .enemy] {
            update(s) { $0.healedThisRound = 0; $0.counters.damageTakenThisRound = 0; $0.counters.potionsThisRound = 0 }
        }
        try emit(.roundStarted(round: n))
        try enterBossPhases()
        try roundStart(n)
        if outcome == nil { try rollPhase(n) }
        if outcome == nil { try strikePhase() }
        if outcome == nil { try roundEnd(n) }
        if let o = outcome { try close(o) }
    }

    /// The first thing of a round (F4-22, F4-69): the boss enters the phases it reached during the previous round, in
    /// order. A transition only changes dice, stats and the active phase effects; it strikes, rolls and fires nothing.
    mutating func enterBossPhases() throws {
        while let change = ctx.bosses.enterNextPhase(&run) {
            phaseAtStart = change.to
            try emit(.bossPhase(from: change.from, to: change.to, addedDice: change.addedDice, addedModifiers: change.addedModifiers))
        }
    }

    mutating func roundStart(_ n: Int) throws {
        if n == 1 { try handle(try fire("onCombatStart"), depth: 0) }
        if try deathCheck() { return }
        // onBossStart: once, in round 1, right after onCombatStart, only against a boss (TECH §6.1, F4-73).
        if n == 1, c.encounter == .boss {
            try handle(try fire("onBossStart"), depth: 0)
            if try deathCheck() { return }
        }
        // Scheduled effects (`when: nextRound`, the Grafhond) take effect now, like the trigger that scheduled them.
        let scheduled = try ctx.effects.runScheduled(round: n, &run)
        try log(scheduled, trigger: "scheduled")
        for e in scheduled.engine { try custom(e.owner, e.id, e.args) }
        try handle(scheduled, depth: 0)
        if try deathCheck() { return }
        // Regen under the heal cap of the round (D28, F4-4), hero first.
        for s in [RollSide.hero, .enemy] {
            let regen = Self.whole(Milli.toDouble(try effective(s).regenMilli))
            guard regen > 0 else { continue }
            let maxHP = side(s).stats.maxHP
            let wanted = min(regen, maxHP - hp(s))
            let amount = ctx.caps.allowedPassiveHeal(wanted, alreadyHealed: side(s).healedThisRound, maxHP: maxHP)
            setHP(s, hp(s) + amount)
            update(s) { $0.healedThisRound += amount }
            try emit(.heal(side: s, source: "regen", amount: amount, wanted: regen, hpLeft: hp(s)))
        }
        // Status ticks (F4-63): damage taken can kill. Laatste Wake does not save from status damage (F4-89).
        // A status death has no killer, so no onKill (F4-85); onLowHP follows the death check.
        let beforeTicks = [hp(.hero), hp(.enemy)]
        let ticks = try ctx.statuses.roundStart(&run)
        let afterTicks = [hp(.hero), hp(.enemy)]
        for tick in ticks {
            try emit(.statusTick(tick: tick))
            if tick.damage > tick.absorbed { try handle(try fire("onDamageTaken", actor: tick.side, value: nil, lastWake: false), depth: 0) }
        }
        if try deathCheck(rescue: false) { return }
        for s in [RollSide.hero, .enemy] { try lowHP(s, before: beforeTicks[Self.index(s)], landed: afterTicks[Self.index(s)], depth: 0) }
        if outcome != nil { return }
        if let pet = c.pet, pet.cooldownLeft > 0 { c.pet?.cooldownLeft = pet.cooldownLeft - 1 }
        // Echo accumulator (BALANCING §3.4, F4-27): + (Speed − 1) when Speed > 1.
        for s in [RollSide.hero, .enemy] {
            let speed = try effective(s).speedMilli
            if speed > Milli.scale { update(s) { $0.echoAccMilli += speed - Milli.scale } }
        }
        try handle(try fire("onRoundStart"), depth: 0)
        _ = try deathCheck()
    }

    mutating func rollPhase(_ n: Int) throws {
        // The faces of the previous round must not answer this round's value modifiers or ★ (F4-65).
        c.lastRolls = .none
        let hero = try roll(.hero, round: n)
        let enemy = try roll(.enemy, round: n)
        rolls = [hero, enemy]
        c.lastRolls = CombatRolls(hero: SavedRoll(hero), enemy: SavedRoll(enemy))
        for (s, f) in [(RollSide.hero, hero), (.enemy, enemy)] {
            let values = f.roll.dice.isEmpty ? [f.roll.fist ?? 0] : f.roll.dice.map(\.final)
            try emit(.diceRolled(side: s, values: values, rite: f.rite?.candidate.id))
        }
        // Pipeline step 7 events of each roll (TECH §5.4); the roll triggers are side-absolute (F4-46).
        for (s, f) in [(RollSide.hero, hero), (.enemy, enemy)] {
            for e in ctx.pipeline.events(f) {
                guard outcome == nil else { return }
                let absolute = e.trigger == "onCombatRoll" || e.trigger == "onEnemyRoll"
                let value = e.trigger == "onFaceRolled" ? e.param.flatMap { Int($0) } : nil
                let r = try fire(e.trigger, param: e.param, slot: e.slot, actor: absolute ? nil : s, value: value)
                try handle(r, depth: 0, rollTime: true)
                if try deathCheck() { return }
            }
        }
    }

    /// Rolls a side: pipeline steps 1–3, the value modifiers of its roll trigger (own first, then the opponent's;
    /// TECH §5.3 order), then ★ and rite by the StrikeEvaluator. Normal enemies use no rite (GAME_DESIGN §6.1).
    mutating func roll(_ s: RollSide, round: Int) throws -> FinalRoll {
        let env = RollEnvironment(round: round)
        var r = s == .hero
            ? try ctx.pipeline.rollHeroCombat(&run, environment: env)
            : try ctx.pipeline.rollEnemy(c.enemy.dice.map(\.defID), environment: env, rng: &run.rng)
        if r.fist == nil, let trigger = RollPipeline.rollTrigger(for: s, context: .combat) {
            r = try ctx.pipeline.applyModifiers(r, try diceModifiers(trigger), environment: env, budget: &run.budget, rng: &run.rng)
        }
        if s == .enemy, c.encounter == .boss, bossDicePenalty { r = ctx.bosses.applyImmunity(r, boss: c.enemy.id) }
        guard s == .hero || c.encounter == .boss else {
            return FinalRoll(roll: r, rite: nil, valueSlots: r.dice.flatMap { Array(repeating: $0.slot, count: $0.countsAs) })
        }
        let atk = Milli.toDouble(try effective(s).atkMilli)
        return ctx.detector.finish(r, evaluator: StrikeEvaluator.forRoll(r, side: s, atk: atk, run: run, resolver: ctx.effects))
    }

    /// The value modifiers of a roll trigger from the listeners, in listener order (F4-53), one entry per source.
    func diceModifiers(_ trigger: String) throws -> [DiceModifier] {
        // Per listener (one effect each), so a boss reads only the effects of its active phase.
        var out: [DiceModifier] = []
        for l in ctx.effects.listeners(run) where l.spec.trigger == trigger {
            guard let def = ctx.database[l.source.id], def.requires.isSubset(of: run.ruleset.flags) else { continue }
            out += try DiceModifier.from(def, effects: [(l.effectIndex, l.spec)], iid: l.source.iid, owner: l.owner,
                                         trigger: trigger, ruleset: run.ruleset, balance: balance)
        }
        return out
    }

    // MARK: Strikes

    struct Entry { var side: RollSide; var die: DieRoll?; var scoring: Bool }

    /// One entry per combination value (a Tweeling twice), in roll order; the Vuist is one entry without a die.
    func entries(_ s: RollSide) -> [Entry] {
        guard let f = rolls[Self.index(s)] else { return [] }
        if f.roll.dice.isEmpty { return [Entry(side: s, die: nil, scoring: false)] }
        return f.valueSlots.enumerated().map { i, slot in
            Entry(side: s, die: f.roll.dice.first { $0.slot == slot }, scoring: f.rite?.candidate.scoring.contains(i) ?? false)
        }
    }

    /// The dice of a side that strike this round (Doornsteen not); the Vuist when it has no dice (F4-9, F4-64).
    func striking(_ s: RollSide) -> [DieRoll] {
        guard let f = rolls[Self.index(s)] else { return [] }
        return f.roll.dice.filter { StrikeEvaluator.strikes($0, run: run, resolver: ctx.effects) }
    }

    func strikingValues(_ s: RollSide) -> [Int] {
        guard let f = rolls[Self.index(s)] else { return [] }
        if f.roll.dice.isEmpty { return [f.roll.fist ?? balance.combat.fistValue] }
        return striking(s).map(\.final)
    }

    mutating func strikePhase() throws {
        let heroSpeed = try effective(.hero).speedMilli, enemySpeed = try effective(.enemy).speedMilli
        let first: RollSide = heroSpeed >= enemySpeed ? .hero : .enemy
        try emit(.initiative(first: first, heroSpeedMilli: heroSpeed, enemySpeedMilli: enemySpeed))
        let a = entries(first), b = entries(first.opponent)
        for k in 0..<max(a.count, b.count) {
            for list in [a, b] where k < list.count {
                guard outcome == nil else { return }
                // F6-8: the roll of a fallen front strikes no more.
                if frontFell && list[k].side == .enemy { continue }
                try strike(list[k])
                if outcome == nil, k == list.count - 1 { try echo(list[k].side) }
            }
        }
        try flankStrikes()
    }

    /// F6-8: every enemy behind the front of a group strikes the hero once, in order: direct damage of
    /// `scaling.group.flankAtkMult` × its own ATK against the hero's Def, with the round's sudden death factor; no
    /// counter, no lifesteal. A death ends the fight as any damage does.
    mutating func flankStrikes() throws {
        guard let waiting = c.group?.waiting else { return }
        for member in waiting {
            guard outcome == nil else { return }
            var input = StrikeInput.direct(attacker: .enemy, atkMult: balance.scaling.group.flankAtkMult)
            input.damageFactor = suddenDeath
            var stats = ctx.effects.stack.effective(member.side.stats, modifiers: member.side.modifiers)
            stats.lifestealMilli = 0
            let t = ctx.strikes.strike(input, attacker: stats, defender: try effective(.hero), &run)
            try emit(.strike(trace: t))
            try afterStrike(t, slot: nil, depth: 1)
        }
    }

    /// F6-8: the next enemy of the group takes the front: its own state replaces the fallen one's, the fallen front's
    /// roll is forgotten, and the event says who stepped forward.
    mutating func advanceGroup() throws {
        guard var group = c.group, !group.waiting.isEmpty else { return }
        let next = group.waiting.removeFirst()
        let from = c.enemy.id, fromMax = c.enemySide.stats.maxHP
        group.fallen.append(from)
        c.group = group
        c.enemy = next.enemy
        c.enemySide = next.side
        c.lastRolls.enemy = nil
        rolls[Self.index(.enemy)] = nil
        frontFell = true
        try emit(.enemyAdvanced(from: from, fromMaxHP: fromMax, to: next.enemy.id, hp: next.enemy.hp,
                                maxHP: next.side.stats.maxHP))
    }

    /// The rite mult of a scoring die of this side.
    func riteMult(_ s: RollSide) -> Double { rolls[Self.index(s)]?.rite?.candidate.mult ?? 1 }

    /// Folds strike effects into an input; `comboMultAdd` only counts for scoring dice (F4-10, F4-58).
    func fold(_ effects: [StrikeEffect], into input: inout StrikeInput, scoring: Bool, atk: Double) -> [StrikeEffect] {
        input.apply(effects.filter { if case .comboMultAdd = $0 { return scoring }; return true }, atk: atk)
    }

    mutating func strike(_ entry: Entry) throws {
        let s = entry.side
        var input: StrikeInput
        if let die = entry.die {
            input = .die(die, attacker: s, riteMult: entry.scoring ? riteMult(s) : 1)
            input.damageFactor = suddenDeath
            if !StrikeEvaluator.strikes(die, run: run, resolver: ctx.effects) {
                // A die that does not strike (Doornsteen): no onStrike, no draws, no strike count (F4-40, F4-64).
                input.noStrike = true
                let t = ctx.strikes.strike(input, attacker: try effective(s), defender: try effective(s.opponent), &run)
                try emit(.strike(trace: t))
                return
            }
        } else {
            input = StrikeInput(attacker: s, value: rolls[Self.index(s)]?.roll.fist ?? balance.combat.fistValue)
        }
        input.damageFactor = suddenDeath
        let r = try fire("onStrike", slot: entry.die?.slot, actor: s, value: input.value)
        if try deathCheck() { return }
        try resolveStrike(&input, extra: r.strike.map(\.effect), scoring: entry.scoring, slot: entry.die?.slot)
    }

    /// The Echo of a side after its own last strike (BALANCING §3.4, D29, F4-27, F4-64): the highest striking die,
    /// rite mult 1, no natural crit; from the accumulator (−1) or an `addEcho`; at most `caps.echoPerRound`.
    mutating func echo(_ s: RollSide) throws {
        let i = Self.index(s)
        let fromAccumulator = side(s).echoAccMilli >= Milli.scale
        guard echoes[i] < balance.caps.echoPerRound, fromAccumulator || extraEcho[i],
              let value = StrikeResolver.echoValue(strikingValues(s)) else { return }
        if extraEcho[i] { extraEcho[i] = false } else { update(s) { $0.echoAccMilli -= Milli.scale } }
        echoes[i] += 1
        let slot = striking(s).first { $0.final == value }?.slot
        var input = StrikeInput(kind: .echo, attacker: s, value: value)
        input.damageFactor = suddenDeath
        var extra = try fire("onStrike", slot: slot, actor: s, value: value).strike.map(\.effect)
        if try deathCheck() { return }
        extra += try fire("onEcho", actor: s, value: value).strike.map(\.effect)
        if try deathCheck() { return }
        try resolveStrike(&input, extra: extra, scoring: false, slot: slot)
    }

    /// Resolves a normal strike or Echo after its onStrike effects: round effects + trigger effects → StrikeResolver →
    /// trace events → death checks and counter (F4-13); damage or Echo granted by onStrike follows the strike.
    mutating func resolveStrike(_ input: inout StrikeInput, extra: [StrikeEffect], scoring: Bool, slot: Int?) throws {
        guard outcome == nil else { return }
        let s = input.attacker
        let attacker = try effective(s), defender = try effective(s.opponent)
        let atk = Milli.toDouble(attacker.atkMilli)
        var rest = fold(roundEffects[Self.index(s)], into: &input, scoring: scoring, atk: atk)
        rest += fold(extra, into: &input, scoring: scoring, atk: atk)
        let t = ctx.strikes.strike(input, attacker: attacker, defender: defender, &run)
        try emit(.strike(trace: t))
        try afterStrike(t, slot: slot, depth: 0)
        run.budget.end(.perStrike)
        guard outcome == nil else { return }
        var later = EffectResult()
        later.strike = rest.map { (s, $0) }
        try handle(later, depth: 0)
    }

    /// The consequences of every kind of damage (strike, Echo, counter, direct damage; F4-60, F4-13, F4-42): the
    /// trace events in order — `onDamageTaken` among them, where Laatste Wake answers — then the shared death check
    /// (target first; `onKill` by the attacker when the target is still at 0), then `onLowHP` of the target, then the
    /// counter of a living target. `onStrike` fired before the strike and `onNaturalMax` at the roll (F4-65).
    mutating func afterStrike(_ t: StrikeTrace, slot: Int?, depth: Int) throws {
        let attacker = t.attacker, target = t.attacker.opponent
        for name in t.events where !["onStrike", "onNaturalMax", "onKill", "onCounter"].contains(name) {
            let actor = name == "onShieldBroken" || name == "onDamageTaken" ? target : attacker
            try handle(try fire(name, slot: slot, actor: actor, value: t.value, depth: depth), depth: depth)
            if outcome != nil { return }
        }
        // Laatste Wake answered `onDamageTaken` above, unless the recursion limit suppressed it (direct and pet damage are
        // one level deeper): then the death check asks it (F4-89).
        let suppressed = !TriggerEvent("onDamageTaken", depth: depth).mayFire(recursionDepth: balance.budgets.recursionDepth)
        if try deathCheck(first: target, killer: attacker, slot: slot, value: t.value, depth: depth, rescue: suppressed) { return }
        try lowHP(target, before: t.defenderHPLeft + t.hpDamage, landed: t.defenderHPLeft, depth: depth)
        if outcome != nil { return }
        if t.counter {
            try handle(try fire("onCounter", actor: target, depth: depth), depth: depth)
            if try deathCheck() { return }
            try counter(by: target, depth: depth)
        }
    }

    /// A Counter (F4-9): the lowest striking value of the countering side (the Vuist without dice), rite mult 1, no
    /// natural crit, no onStrike (D29), never countered. Kliefschild (F6-2, `counterHighestDie`): the hero counters with
    /// the highest striking value.
    mutating func counter(by s: RollSide, depth: Int) throws {
        // F6-8: the enemy that just stepped forward has no roll this round, so it does not counter yet.
        if s == .enemy && frontFell { return }
        let highest = s == .hero && ItemRules(resolver: ctx.effects).countersUseHighestDie(run)
        var input = StrikeInput(kind: .counter, attacker: s, value: ctx.strikes.counterValue(strikingValues(s), highest: highest))
        input.damageFactor = suddenDeath
        let t = ctx.strikes.strike(input, attacker: try effective(s), defender: try effective(s.opponent), &run)
        try emit(.strike(trace: t))
        try afterStrike(t, slot: nil, depth: depth)
    }

    /// Damage outside a strike (`dealDamage`, pet): F4-20; its consequences are one level deeper (BALANCING §12).
    mutating func direct(_ owner: RollSide, atkMult: Double, depth: Int) throws {
        guard outcome == nil else { return }
        var input = StrikeInput.direct(attacker: owner, atkMult: atkMult)
        input.damageFactor = suddenDeath
        let t = ctx.strikes.strike(input, attacker: try effective(owner), defender: try effective(owner.opponent), &run)
        try emit(.strike(trace: t))
        try afterStrike(t, slot: nil, depth: depth + 1)
    }

    /// The one death check of every damage source (F4-13, F4-32): `first` is checked first (the target of a strike;
    /// otherwise the hero, who cannot win at 0). A side at 0 HP loses; when the damage has a killer on the other side
    /// (strike, Echo, counter, direct or pet damage) its `onKill` fires first, while the fight is already decided, so
    /// nothing strikes after it. Call it after the `onDamageTaken` of the damage (Laatste Wake). Returns whether the
    /// fight is over.
    /// `rescue`: whether Laatste Wake still has to be asked for a hero at 0 HP (F4-89): every lethal damage except a
    /// status tick, and except a strike whose `onDamageTaken` already asked it.
    mutating func deathCheck(first: RollSide = .hero, killer: RollSide? = nil, slot: Int? = nil, value: Int? = nil,
                             depth: Int = 0, rescue: Bool = true) throws -> Bool {
        guard outcome == nil else { return true }
        // Step 5.8 (F5-121 S-5): a duel (Kampioen) stops at 1 HP. A hero brought to 0 keeps 1 HP and loses the duel,
        // unless the champion fell in the same damage; Laatste Wake is not asked (nothing to rescue).
        if c.encounter == .duel, hp(.hero) == 0 {
            // The 1 HP is an event too, so a replay of the events ends on the engine's hit points.
            setHP(.hero, 1)
            try emit(.heal(side: .hero, source: "duel", amount: 1, wanted: 1, hpLeft: hp(.hero)))
            if hp(.enemy) > 0 {
                outcome = .defeat
                return true
            }
        }
        if rescue, hp(.hero) == 0 {
            try log(try ctx.effects.fireLastWake(EffectContext(TriggerEvent("onDamageTaken"), actor: .hero), &run), trigger: "onDamageTaken")
        }
        for s in [first, first.opponent] where hp(s) == 0 {
            // F6-8: a fallen front of a group gives way to the next enemy; the fight goes on.
            if s == .enemy, let waiting = c.group?.waiting, !waiting.isEmpty {
                if let killer, killer == .hero {
                    try handle(try fire("onKill", slot: slot, actor: killer, value: value, depth: depth), depth: depth)
                    if outcome != nil { return true }
                }
                try advanceGroup()
                continue
            }
            outcome = s == .hero ? .defeat : .victory
            if let killer, killer == s.opponent {
                try handle(try fire("onKill", slot: slot, actor: killer, value: value, depth: depth), depth: depth)
            }
            return true
        }
        // A living boss that reached a later phase waits for the next round start (F4-22).
        if let phase = try ctx.bosses.reachedPhase(run) { c.enemy.pendingPhase = phase }
        return false
    }

    /// `onLowHP(p)` (TECH §6.1; F4-81): fires for side `s` when its HP fell from ≥ p to < p of
    /// max HP (strictly, in thousandths, like `hpBelowPct`), once per fall, for every threshold a listener of the fight
    /// uses, in listener order. Only for the side that lost HP, and not when it is dead (the death check comes first).
    /// Every damage source checks only its own fall, `before` → `landed` (the HP right after that damage); HP that
    /// later consequences take (nested damage, self-damage in effects) is checked by those consequences at their own
    /// depth, so one fall never fires twice. The side must still be below p when the check comes.
    mutating func lowHP(_ s: RollSide, before: Int, landed: Int, depth: Int) throws {
        guard outcome == nil, hp(s) > 0, landed < before else { return }
        let maxHP = side(s).stats.maxHP
        var specs = ctx.effects.listeners(run).map(\.spec)
        if let ability = ctx.effects.abilityListener(run) { specs.append(ability.spec) }
        var seen: [String] = []
        for spec in specs where spec.trigger == "onLowHP" {
            guard let raw = spec.triggerParam, let param = TriggerEvent.param(raw), !seen.contains(param),
                  let p = raw.doubleValue else { continue }
            seen.append(param)
            let limit = Milli.from(p) * maxHP
            guard before * Milli.scale >= limit, landed * Milli.scale < limit, hp(s) * Milli.scale < limit else { continue }
            try handle(try fire("onLowHP", param: param, actor: s, depth: depth), depth: depth)
            if try deathCheck() { return }
        }
    }

    // MARK: Round end and decisions

    mutating func roundEnd(_ n: Int) throws {
        try handle(try fire("onRoundEnd"), depth: 0)
        if try deathCheck() { return }
        // Round shields expire after onRoundEnd (F4-1); the held shield of `relic.ward_seal` is Fase 6.
        for s in [RollSide.hero, .enemy] where side(s).shield > 0 {
            let amount = side(s).shield
            update(s) { $0.shield = 0 }
            try emit(.shieldExpired(side: s, amount: amount))
        }
        ctx.statuses.roundEnd(&run)
        try emit(.roundEnded(round: n))
        let threshold = Milli.from(balance.combat.decisionHPThreshold)
        // Step 5.8 (F5-121 S-5): no potions in a duel.
        if c.encounter != .duel && run.hero.hp * Milli.scale < threshold * c.hero.stats.maxHP && run.hero.potionCharges > 0 {
            let point = DecisionPoint(kind: .potion, options: ["drink", "skip"])
            c.cursor = .decision(.potion)
            c.pendingDecision = point
            try emit(.decision(point: point))
        } else {
            c.cursor = .roundStart(n + 1)
        }
    }

    /// The potion between rounds (BALANCING §3.5): `combat.potionHealPct` of max HP, outside the heal cap, once per
    /// round; then `onPotionUsed` (Drankzuiger). The fight goes on with the next round.
    mutating func resolve(_ decision: DecisionPoint, option: String) throws {
        suddenDeath = CombatEngine.suddenDeathFactor(round: c.round, boss: c.encounter == .boss, balance)
        try emit(.decided(kind: decision.kind, option: option))
        c.pendingDecision = nil
        c.cursor = .roundStart(c.round + 1)
        if decision.kind == .potion, option == "drink", run.hero.potionCharges > 0, c.hero.counters.potionsThisRound == 0 {
            let maxHP = c.hero.stats.maxHP
            // The Tollenaar's rule is read before the heal, so the event shows what was really healed (F4-70).
            let mult = try ctx.bosses.potionHealMult(run, resolver: ctx.effects)
            let heal = min(maxHP - run.hero.hp, Self.whole(Double(maxHP) * balance.combat.potionHealPct * mult))
            run.hero.hp += heal
            run.hero.potionCharges -= 1
            c.hero.counters.potionsThisRound += 1
            try emit(.potion(healed: heal, chargesLeft: run.hero.potionCharges))
            try handle(try fire("onPotionUsed", actor: .hero), depth: 0)
            if try deathCheck(), let o = outcome { try close(o) }
        }
    }

    /// Closes the fight (F4-32): onKill already fired → Kill Recovery (hero, victory; outside the heal cap) →
    /// onCombatEnd → statuses expire → the combat budgets end → `ended`. A victory counts in `combatsWon` here, in the
    /// step that ends the fight (step 9.4, F4-76); fleeing never does. The run moves on with `finishCombat`.
    mutating func close(_ outcome: CombatOutcome) throws {
        if outcome == .victory {
            run.stats.combatsWon += 1
            let kr = ctx.caps.clamp(CapPolicy.CappedStat.killRecovery, Milli.toDouble(try effective(.hero).killRecoveryMilli))
            let maxHP = c.hero.stats.maxHP
            let wanted = Self.whole(Double(maxHP) * kr)
            if wanted > 0 {
                let amount = min(wanted, maxHP - run.hero.hp)
                run.hero.hp += amount
                try emit(.heal(side: .hero, source: "killRecovery", amount: amount, wanted: wanted, hpLeft: run.hero.hp))
            }
        }
        let end = try fire("onCombatEnd")
        _ = end
        ctx.statuses.combatEnd(&run)
        run.budget.end(.perCombat)
        c.cursor = .ended(outcome)
        c.pendingDecision = nil
        try emit(.combatEnded(outcome: outcome))
    }
}
