import Foundation

// BossRules (Fase 4 step 8, GAME_DESIGN §6.5, BALANCING §7.4, CATALOG §4, F4-19, F4-22, F4-44, F4-69..). The rules
// that only bosses have, as pure functions over RunState. Not a second engine: the CombatEngine keeps the rounds,
// rolls, strikes, triggers and death checks and asks BossRules at fixed moments:
// - after every damage (the death check): has the boss reached a later phase? → `pendingPhase` (F4-22);
// - first thing at a round start: enter the pending phases in order (dice, stats, phase effects; F4-69);
// - the potion: the heal multiplier of the active phase (Tollenaar, before the heal; F4-70);
// - the boss roll: −1 on every boss die (min 1) when a die was "removed" from the boss this round (F4-19, F4-72);
// - `custom` effects of boss records.
// Everything a boss keeps between save points is in RunState: `enemy.phase`, `enemy.pendingPhase`, the dice in
// `enemy.dice` and the phase stats as `TimedModifier`s without an end in `enemySide.modifiers` (R-1, savegame v2).

public struct BossRules: Sendable {
    public let database: ContentDatabase
    public let balance: BalanceConfig

    public init(database: ContentDatabase, balance: BalanceConfig) { self.database = database; self.balance = balance }

    public enum Error: Swift.Error, Equatable, CustomStringConvertible {
        /// A phase threshold that does not resolve (content error; CV catches it before play).
        case badThreshold(boss: ContentID, phase: Int)
        /// A `custom` rule of a boss record that BossRules does not know.
        case unknownRule(boss: ContentID, rule: String)
        /// A number argument of a boss rule that does not resolve.
        case badArgument(boss: ContentID, rule: String, key: String)

        public var description: String {
            switch self {
            case .badThreshold(let b, let p): return "\(b): the threshold of phase \(p) does not resolve"
            case .unknownRule(let b, let r): return "\(b): unknown boss rule '\(r)'"
            case .badArgument(let b, let r, let k): return "\(b): rule '\(r)' argument '\(k)' does not resolve"
            }
        }
    }

    /// One phase transition as it was applied: what the boss gained (for the event and the tests).
    public struct PhaseChange: Equatable, Sendable {
        public var from: Int
        public var to: Int
        public var addedDice: [ContentID]
        public var addedModifiers: [TimedModifier]
    }

    // MARK: Phases

    /// The boss record of the fight, or nil when the opponent is not a boss.
    public func boss(_ run: RunState) -> (def: ContentDefinition, data: BossData)? {
        guard let combat = run.combat, combat.encounter == .boss, let def = database[combat.enemy.id],
              let data = def.bossData else { return nil }
        return (def, data)
    }

    /// The content phases plus the generic phase 3 from `scaling.boss.phase3FromAscension` (BALANCING §7.4, §14).
    public func phaseCount(_ run: RunState) -> Int {
        guard let (_, data) = boss(run) else { return 1 }
        return data.phases.count + (run.ruleset.ascension >= balance.scaling.boss.phase3FromAscension ? 1 : 0)
    }

    /// The content phase whose effects apply in `phase`: the generic phase 3 keeps the last content phase (F4-44).
    public static func contentPhase(_ phase: Int, phases: Int) -> Int { min(max(phase, 1), max(phases, 1)) }

    /// The HP share at which phase `phase` (≥ 2) starts: the content threshold (default `phase2AtHPPct`), or
    /// `phase3AtHPPct` for the generic phase after the content phases.
    func threshold(_ phase: Int, _ def: ContentDefinition, _ data: BossData) throws -> Double {
        if phase > data.phases.count { return balance.scaling.boss.phase3AtHPPct }
        guard let ref = data.phases[phase - 1].atHPPct else { return balance.scaling.boss.phase2AtHPPct }
        guard let v = ref.resolve(record: def.balance, balance: balance) else { throw Error.badThreshold(boss: def.id, phase: phase) }
        return v
    }

    /// The highest phase above the current (or pending) one whose threshold the boss's HP has reached: inclusive,
    /// exact in thousandths, HP × 1000 ≤ threshold‰ × max HP (F4-22, F4-71). Nil when nothing new, or when the boss is
    /// dead (a dead boss never changes phase).
    public func reachedPhase(_ run: RunState) throws -> Int? {
        guard let (def, data) = boss(run), let combat = run.combat, combat.enemy.hp > 0 else { return nil }
        let current = combat.enemy.pendingPhase ?? combat.enemy.phase
        let count = phaseCount(run)
        guard current < count else { return nil }
        var reached: Int?
        for phase in (current + 1)...count {
            let limit = Milli.from(try threshold(phase, def, data)) * combat.enemySide.stats.maxHP
            if combat.enemy.hp * Milli.scale <= limit { reached = phase }
        }
        return reached
    }

    /// Enters the next phase towards the pending one (F4-22): its dice and stats stay from now on; the generic phase 3
    /// adds `phase3ATKBonus` ATK. Nothing else changes: statuses, shields, modifiers and the Echo accumulator are kept
    /// (F4-69). The phase effects follow from `enemy.phase` (listeners, F4-53). Nil when no phase is pending.
    public func enterNextPhase(_ run: inout RunState) -> PhaseChange? {
        guard let (def, data) = boss(run), var combat = run.combat, let target = combat.enemy.pendingPhase,
              target > combat.enemy.phase else { return nil }
        let phase = combat.enemy.phase + 1
        var change = PhaseChange(from: combat.enemy.phase, to: phase, addedDice: [], addedModifiers: phaseModifiers(phase, def, data))
        if phase <= data.phases.count {
            for die in data.phases[phase - 1].addDice {
                let iid = (combat.enemy.dice.map(\.iid).max() ?? 0) + 1
                combat.enemy.dice.append(EnemyDie(iid: iid, defID: die))
                change.addedDice.append(die)
            }
        }
        combat.enemySide.modifiers += change.addedModifiers
        combat.enemy.phase = phase
        if phase == target { combat.enemy.pendingPhase = nil }
        run.combat = combat
        return change
    }

    /// The permanent modifiers phase `phase` adds: its `addStats` (sorted by stat), or `phase3ATKBonus` ATK for the
    /// generic phase after the content phases.
    func phaseModifiers(_ phase: Int, _ def: ContentDefinition, _ data: BossData) -> [TimedModifier] {
        guard phase > 1 else { return [] }
        guard phase <= data.phases.count else {
            return [TimedModifier(source: EffectSource(def.id), stat: StatKey.atk.rawValue, mode: .pct,
                                  amountMilli: Milli.from(balance.scaling.boss.phase3ATKBonus), roundsLeft: nil)]
        }
        let content = data.phases[phase - 1]
        return BossPhase.stats.sorted().compactMap { stat in
            content.addStats[stat].map {
                TimedModifier(source: EffectSource(def.id), stat: stat, mode: .flat, amountMilli: Milli.from($0), roundsLeft: nil)
            }
        }
    }

    /// All pending phases, one by one, in order, none skipped (F4-22).
    public func enterPendingPhases(_ run: inout RunState) -> [PhaseChange] {
        var changes: [PhaseChange] = []
        while let change = enterNextPhase(&run) { changes.append(change) }
        return changes
    }

    /// A9 (TECH §5.2): the phase and the pending phase are within the boss's phases; the boss has exactly the dice
    /// (in order) and the permanent phase modifiers of its entered phases — bosses never lose dice (F4-19) and a
    /// transition resets nothing (F4-69). Also checked when a save is loaded (step 9.2). A fight that is not a boss
    /// fight has no phases.
    public func invariantViolations(_ run: RunState) -> [String] {
        guard let combat = run.combat else { return [] }
        guard combat.encounter == .boss else {
            if combat.enemy.phase != 1 || combat.enemy.pendingPhase != nil { return ["A9 phase \(combat.enemy.phase) in a fight without a boss"] }
            return []
        }
        guard let (def, data) = boss(run) else { return ["A9 boss fight against \(combat.enemy.id), which is no boss"] }
        var p: [String] = []
        let count = phaseCount(run)
        if combat.enemy.phase > count { p.append("A9 phase \(combat.enemy.phase) > \(count) phases") }
        if let pending = combat.enemy.pendingPhase, pending > count { p.append("A9 pending phase \(pending) > \(count) phases") }
        let entered = data.phases.prefix(min(combat.enemy.phase, data.phases.count))
        let dice = data.dice + entered.dropFirst().flatMap(\.addDice)
        if combat.enemy.dice.map(\.defID) != dice {
            p.append("A9 boss dice \(combat.enemy.dice.map(\.defID.rawValue)) ≠ \(dice.map(\.rawValue)) in phase \(combat.enemy.phase)")
        }
        let expected = (1...max(1, min(combat.enemy.phase, count))).flatMap { phaseModifiers($0, def, data) }
        let permanent = combat.enemySide.modifiers.filter { $0.source.id == def.id && $0.roundsLeft == nil }
        if permanent != expected {
            p.append("A9 phase modifiers \(permanent.map { "\($0.stat) \($0.amountMilli)" }) ≠ \(expected.map { "\($0.stat) \($0.amountMilli)" }) in phase \(combat.enemy.phase)")
        }
        return p
    }

    // MARK: Boss rules (CATALOG §4)

    /// A number argument of a `custom` boss rule (`"{potionHealMult}"`, `"@…"` or a literal).
    func number(_ args: JSONValue, _ key: String, _ def: ContentDefinition) throws -> Double {
        guard let ref = try? args[key]?.decode(NumberRef.self), let v = ref.resolve(record: def.balance, balance: balance) else {
            throw Error.badArgument(boss: def.id, rule: args["rule"]?.stringValue ?? "?", key: key)
        }
        return v
    }

    /// The custom rules of the boss record that listen to `trigger` in the current phase (listener order, F4-53).
    func rules(_ trigger: String, named rule: String, _ run: RunState, resolver: EffectResolver) -> [(def: ContentDefinition, args: JSONValue)] {
        guard let (def, _) = boss(run) else { return [] }
        return resolver.listeners(run).compactMap { l in
            guard l.source.id == def.id, l.spec.trigger == trigger, l.spec.requires.isSubset(of: run.ruleset.flags),
                  let args = l.spec.effect["custom"], args["rule"]?.stringValue == rule else { return nil }
            return (def, args)
        }
    }

    /// Tollenaar phase 1: "drankjes helen 50% minder" (CATALOG §4, BALANCING §3.5). The rule hangs on `onPotionUsed`
    /// but is read **before** the heal, like a value modifier at a roll (F4-70): the potion event shows the real
    /// amount and the rule does nothing more when `onPotionUsed` fires. 1 without such a rule.
    public func potionHealMult(_ run: RunState, resolver: EffectResolver) throws -> Double {
        try rules("onPotionUsed", named: "potionHeal", run, resolver: resolver).reduce(1) { $0 * (try number($1.args, "mult", $1.def)) }
    }

    /// What a `custom` boss rule does when its trigger fires. `potionHeal` was applied before the heal (nothing to do
    /// here); `rerollCost` (Tollenaar, EXP): the hero loses `pctMaxHP` of max HP per Asgloed reroll — boss damage, which
    /// can kill (F4-12); it only fires with `onReroll`, which comes with the Asgloed rerolls of Fase 8 (F4-73).
    /// Returns a line for the log when the rule changed something.
    /// Every `custom` rule a boss may use (checked by CV-17). There is no flee rule: a boss never flees (F4-77).
    public static let rules: Set<String> = ["potionHeal", "rerollCost"]

    public func custom(_ id: ContentID, _ args: JSONValue, _ run: inout RunState) throws -> String? {
        guard let def = database[id] else { throw Error.unknownRule(boss: id, rule: "?") }
        let rule = args["rule"]?.stringValue ?? ""
        switch rule {
        case "potionHeal":
            _ = try number(args, "mult", def)
            return nil
        case "rerollCost":
            let pct = try number(args, "pctMaxHP", def)
            guard let combat = run.combat else { return "no fight" }
            let loss = min(run.hero.hp, Int((Double(combat.hero.stats.maxHP) * pct).rounded(.toNearestOrAwayFromZero)))
            run.hero.hp -= loss
            return "−\(loss) HP"
        default:
            throw Error.unknownRule(boss: id, rule: rule)
        }
    }

    // MARK: Immunity (F4-19)

    /// Bosses are immune to losing dice: instead every boss die is −1 (min 1) in the roll of the round in which a
    /// removal is executed (F4-19, F4-72). Fixed −1, however many removals (F4-19 names no stacking); a 1 or 0 stays.
    public static func immunity(_ value: Int, penalized: Bool) -> Int {
        guard penalized, value > 1 else { return value }
        return value - 1
    }

    /// The boss roll after the immunity penalty, with a trace line per changed die (pipeline step 5: a change by the
    /// opponent; the natural maximum was measured before it, GAME_DESIGN §5.3).
    public func applyImmunity(_ roll: RollResult, boss: ContentID) -> RollResult {
        var r = roll
        for i in r.dice.indices {
            let from = r.dice[i].final, to = Self.immunity(from, penalized: true)
            guard to != from else { continue }
            r.dice[i].final = to
            r.dice[i].trace.append(RollTraceEntry(step: Self.opponentStep, source: "\(boss) immunity", from: from, to: to))
        }
        return r
    }

    /// Pipeline step of the opponent's value modifiers (TECH §5.4).
    static let opponentStep = 5 // lint: allow pipeline step number (TECH §5.4)
}
