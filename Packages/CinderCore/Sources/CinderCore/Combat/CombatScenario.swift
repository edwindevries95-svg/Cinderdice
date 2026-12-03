import Foundation

/// Builds a fight without a full run (Fase 4 step 2a): a fresh run from `RunFactory` with a `CombatState` at
/// `roundStart(1)`. Since step 6 the enemy comes from the EnemyFactory as a normal enemy on the run's floor and Stage;
/// `encounter` only labels the fight (for tests of encounter-dependent effects). `heroStats` overrides the hero's
/// derived stats for tests.
public enum CombatScenario {
    public static let runID = UUID(uuidString: "00000000-0000-4000-8000-00000000c0b7")!

    /// Starts a fight in `run` (which must have none) against `enemy`.
    public static func start(_ run: inout RunState, enemy enemyID: ContentID, encounter: CombatState.Encounter = .normal,
                             heroStats: CombatStats? = nil, database: ContentDatabase, balance: BalanceConfig) throws {
        let factory = EnemyFactory(database: database, balance: balance)
        var blueprint = try factory.make(enemyID, encounter: .normal, floor: run.floor, stage: run.stageID, ruleset: run.ruleset)
        blueprint.encounter = encounter
        factory.start(&run, blueprint, heroStats: heroStats)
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

    /// Plays a scenario fight with the real rules (CombatEngine) to the end, one save point at a time, and renders every event and save point as one line
    /// of canonical JSON (DT-10). Decisions use the automatic choice (F4-33).
    public static func simulate(_ run: RunState, database: ContentDatabase, balance: BalanceConfig,
                                rules: CombatRules = CombatEngine()) throws -> (lines: [String], final: RunState) {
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
