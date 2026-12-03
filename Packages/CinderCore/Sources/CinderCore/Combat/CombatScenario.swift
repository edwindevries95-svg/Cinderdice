import Foundation

/// Builds a fight without a full run (Fase 4 step 2a): a fresh run from `RunFactory` with a `CombatState` at
/// `roundStart(1)`. Both sides' stats come from the StatModifierStack (step 3); the enemy's base values come unscaled
/// from its content record (scaling is EnemyFactory, step 6). `heroStats` overrides the hero's derived stats for tests.
public enum CombatScenario {
    public static let runID = UUID(uuidString: "00000000-0000-4000-8000-00000000c0b7")!

    public enum Error: Swift.Error, Equatable { case notAnEnemy(ContentID), unknownDie(ContentID) }

    /// Starts a fight in `run` (which must have none) against `enemy`.
    public static func start(_ run: inout RunState, enemy enemyID: ContentID, encounter: CombatState.Encounter = .normal,
                             heroStats: CombatStats? = nil, database: ContentDatabase, balance: BalanceConfig) throws {
        guard let def = database[enemyID], let data = def.enemyData else { throw Error.notAnEnemy(enemyID) }
        for die in data.dice where database[die] == nil { throw Error.unknownDie(die) }
        let s = data.stats
        let stack = StatModifierStack(database: database, balance: balance)
        let enemyStats = stack.enemy(base: s, traits: data.traits, ruleset: run.ruleset).combatStats
        let heroStats = heroStats ?? stack.hero(run).combatStats
        let dice = data.dice.enumerated().map { EnemyDie(iid: $0.offset + 1, defID: $0.element) }
        run.hero.hp = min(run.hero.hp, heroStats.maxHP)
        run.combat = CombatState(encounter: encounter, cursor: .roundStart(1), round: 0,
                                 enemy: EnemyCombatant(id: def.id, hp: enemyStats.maxHP, dice: dice, traits: data.traits),
                                 hero: CombatSide(stats: heroStats), enemySide: CombatSide(stats: enemyStats))
        run.phase = .combat
    }

    /// The standard probe scenario of DT-09/DT-10: an expanded run with seed `seed` and hero HP `hp` (stats from the
    /// stack: 120 max HP without meta), against `enemy`.
    public static func probe(seed: RunSeed, enemy: ContentID = "enemy.chain_knight", hp: Int = 60, // lint: allow test-scenario default
                             database: ContentDatabase, balance: BalanceConfig) throws -> RunState {
        var run = try RunFactory.newRun(runID: runID, seed: seed, ruleset: .expanded, stage: "stage.gravefields",
                                        meta: .empty, database: database, balance: balance)
        run.hero.hp = hp
        try start(&run, enemy: enemy, database: database, balance: balance)
        return run
    }

    /// Plays a probe fight to the end, one save point at a time, and renders every event and save point as one line
    /// of canonical JSON (DT-10). Decisions use the automatic choice (F4-33).
    public static func simulate(_ run: RunState, database: ContentDatabase, balance: BalanceConfig,
                                rules: CombatRules = ProbeCombatRules()) throws -> (lines: [String], final: RunState) {
        var session = try CombatSession(run: run, rules: rules,
                                        context: CombatContext(database: database, balance: balance, ruleset: run.ruleset))
        let threshold = balance.combat.decisionHPThreshold
        var lines = ["cursor " + session.cursor.description]
        while !session.isEnded {
            let events = session.pendingDecision == nil
                ? try session.step()
                : try session.decide(session.automaticChoice(threshold: threshold) ?? "")
            lines += try events.map { try JSONValue.encode($0).canonicalString() }
            lines.append("cursor " + session.cursor.description)
        }
        return (lines, session.run)
    }
}
