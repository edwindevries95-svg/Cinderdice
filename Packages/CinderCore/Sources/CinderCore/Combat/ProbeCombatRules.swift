import Foundation

/// A deliberately trivial fight to test the resume framework (Fase 4 step 2a) before the CombatEngine exists.
/// **Not a game rule** and not shown to players: the CombatEngine (step 7) replaces it, and DT-09 then runs on the real
/// rules. It uses the real dice machinery (RollPipeline, ComboDetector, stream `combat`), the potion decision point
/// and the closing of a fight, so every kind of save point and every piece of saved state is exercised.
///
/// Round n: hero roll and enemy roll → the hero deals the sum of its values, then (if alive) the enemy deals the sum
/// of its values → round end. Below `combat.decisionHPThreshold` with a charge left: decision `potion`
/// (`drink` heals `combat.potionHealPct` of max HP, at most once per round). Ends with victory or defeat.
public struct ProbeCombatRules: CombatRules {
    /// Safety net against a rule bug; a probe fight never comes close.
    public static let roundLimit = 200 // lint: allow probe safety net, not a game rule

    public init() {}

    public func playRound(_ run: inout RunState, _ ctx: CombatContext) throws -> [CombatEvent] {
        guard var c = run.combat, case .roundStart(let n) = c.cursor else { return [] }
        guard n <= Self.roundLimit else { throw ProbeError.tooManyRounds }
        var events: [CombatEvent] = [.roundStarted(round: n)]
        c.round = n
        run.budget.end(.perRound)
        for side in [\CombatState.hero, \CombatState.enemySide] {
            c[keyPath: side].healedThisRound = 0
            c[keyPath: side].counters.damageTakenThisRound = 0
            c[keyPath: side].counters.potionsThisRound = 0
        }

        // Rolls: hero first, then the enemy (fixed order on stream `combat`).
        let env = RollEnvironment(round: n)
        let hero = ctx.detector.finish(try ctx.pipeline.rollHeroCombat(&run, environment: env))
        let enemy = ctx.detector.finish(try ctx.pipeline.rollEnemy(c.enemy.dice.map(\.defID), environment: env, rng: &run.rng))
        c.lastRolls = CombatRolls(hero: SavedRoll(hero), enemy: SavedRoll(enemy))
        events.append(.diceRolled(side: .hero, values: Self.values(hero.roll), rite: hero.rite?.candidate.id))
        events.append(.diceRolled(side: .enemy, values: Self.values(enemy.roll), rite: enemy.rite?.candidate.id))

        // Hero hits, then the enemy if it still stands.
        let heroDamage = Self.values(hero.roll).reduce(0, +)
        c.enemy.hp = max(0, c.enemy.hp - heroDamage)
        c.hero.counters.strikes += 1
        c.enemySide.counters.damageTakenThisRound += heroDamage
        events.append(.damage(target: .enemy, amount: heroDamage, hpLeft: c.enemy.hp))
        if c.enemy.hp == 0 { return close(&run, &c, .victory, events) }

        let enemyDamage = Self.values(enemy.roll).reduce(0, +)
        run.hero.hp = max(0, run.hero.hp - enemyDamage)
        c.enemySide.counters.strikes += 1
        c.hero.counters.damageTakenThisRound += enemyDamage
        events.append(.damage(target: .hero, amount: enemyDamage, hpLeft: run.hero.hp))
        if run.hero.hp == 0 { return close(&run, &c, .defeat, events) }

        events.append(.roundEnded(round: n))
        let threshold = Milli.from(ctx.balance.combat.decisionHPThreshold)
        if run.hero.hp * Milli.scale < threshold * c.hero.stats.maxHP && run.hero.potionCharges > 0 {
            let point = DecisionPoint(kind: .potion, options: ["drink", "skip"])
            c.cursor = .decision(.potion)
            c.pendingDecision = point
            events.append(.decision(point: point))
        } else {
            c.cursor = .roundStart(n + 1)
        }
        run.combat = c
        return events
    }

    public func resolve(_ decision: DecisionPoint, option: String, _ run: inout RunState, _ ctx: CombatContext) throws -> [CombatEvent] {
        guard var c = run.combat else { return [] }
        var events: [CombatEvent] = [.decided(kind: decision.kind, option: option)]
        if decision.kind == .potion, option == "drink", run.hero.potionCharges > 0, c.hero.counters.potionsThisRound == 0 {
            let maxHP = c.hero.stats.maxHP
            let heal = min(maxHP - run.hero.hp, Milli.from(ctx.balance.combat.potionHealPct) * maxHP / Milli.scale)
            run.hero.hp += heal
            run.hero.potionCharges -= 1
            c.hero.counters.potionsThisRound += 1
            events.append(.potion(healed: heal, chargesLeft: run.hero.potionCharges))
        }
        c.pendingDecision = nil
        c.cursor = .roundStart(c.round + 1)
        run.combat = c
        return events
    }

    /// Closes the fight (F4-32 in its minimal form): the combat budgets end, the cursor is `ended`.
    private func close(_ run: inout RunState, _ c: inout CombatState, _ outcome: CombatOutcome, _ events: [CombatEvent]) -> [CombatEvent] {
        run.budget.end(.perCombat)
        c.cursor = .ended(outcome)
        c.pendingDecision = nil
        run.combat = c
        return events + [.combatEnded(outcome: outcome)]
    }

    static func values(_ roll: RollResult) -> [Int] {
        roll.dice.isEmpty ? [roll.fist ?? 0] : roll.dice.map(\.final)
    }

    public enum ProbeError: Error { case tooManyRounds }
}
