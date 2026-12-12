import Foundation

// Step 5.9 (F5-07, F5-08, F5-124): the end of a run. A run ends in exactly one committed step:
// - the step `finishCombat` of the boss fight: victory (phase `victory`) or defeat (phase `defeat`);
// - the step `finishCombat` of any other lost fight (not the duel, F5-121 S-5): defeat;
// - `RunManager.abandon()`: the player gives up (phase `defeat`, outcome `abandoned`).
//
// In that same step the run is settled (GAME_DESIGN §9.1, BALANCING §9.2): the Sintels and scherven move into
// `counters.pendingEmbers` / `counters.pendingShards` only; the profile follows in Fase 7. Nothing else leaves the run
// (no gold, items or dice), so a won boss fight draws no drops. The settlement and the run score are pure functions of
// the ended run: nothing is drawn, nothing new is saved besides the pending counters.

/// How a run ended.
public enum RunOutcome: String, Codable, Equatable, Sendable {
    case victory, defeat, abandoned
}

/// What the end of a run added to the pending meta currencies (BALANCING §9.2, F5-124 B-3).
public struct RunSettlement: Codable, Equatable, Sendable {
    /// The floor the hero reached (the run's floor at the end).
    public var floorsReached: Int
    public var bossDefeated: Bool
    /// Sintels added by the settlement itself (floors, boss, ascension bonus); duel embers were added during the run.
    public var embers: Int
    /// Scherven added by the settlement itself (the boss); shadow shards were added during the run.
    public var shards: Int
    /// The pending totals after the settlement.
    public var pendingEmbers: Int
    public var pendingShards: Int
}

/// The end of a run as the step that ended it reports it (`RunEvent.runEnded`).
public struct RunEnding: Codable, Equatable, Sendable {
    public var outcome: RunOutcome
    public var settlement: RunSettlement
    public var score: Int
}

public enum RunSettlementRules {
    /// The settlement of the ended run `run` (F5-124 B-3), computed in thousandths without libm:
    /// - per floor reached: `settlement.embersPerFloor` × stageFactor;
    /// - the boss (victory only): `bossEmbersPerStage` × stageFactor Sintels and `bossShardsPerStage` × stageFactor scherven;
    /// - the ascension bonus × (1 + `ascensionBonusPerLevel` × level) on all pending Sintels of the run (the duel
    ///   embers included); scherven get no bonus (the table gives none);
    /// - the first win of a Stage (+200 / +10) needs the profile and follows in Fase 7; the daily seed is × 1.
    /// Every product is rounded half away from zero once, at the end.
    public static func settle(_ run: RunState, outcome: RunOutcome, database: ContentDatabase,
                              balance: BalanceConfig) throws -> RunSettlement {
        let s = balance.settlement
        let order = try MinigameRules.stageOrder(run, database: database)
        let factor = Milli.from(try ScalingTable(balance).stageFactor(order))           // thousandths
        let boss = outcome == .victory
        var embersMilli = run.floor * s.embersPerFloor * factor
        var shardsMilli = 0
        if boss {
            embersMilli += s.bossEmbersPerStage * factor
            shardsMilli += s.bossShardsPerStage * factor
        }
        let bonus = Milli.scale + Milli.from(s.ascensionBonusPerLevel * Double(run.ruleset.ascension))   // thousandths
        // (pending + new) × bonus, all in millionths, rounded once.
        let totalEmbers = roundMicro((run.counters.pendingEmbers * Milli.scale + embersMilli) * bonus)
        let totalShards = run.counters.pendingShards + roundMilli(shardsMilli)
        return RunSettlement(floorsReached: run.floor, bossDefeated: boss,
                             embers: totalEmbers - run.counters.pendingEmbers,
                             shards: totalShards - run.counters.pendingShards,
                             pendingEmbers: totalEmbers, pendingShards: totalShards)
    }

    static func roundMilli(_ v: Int) -> Int { (v + Milli.scale / 2) / Milli.scale }
    static func roundMicro(_ v: Int) -> Int { (v + Milli.scale * Milli.scale / 2) / (Milli.scale * Milli.scale) }
}

/// The run score (GAME_DESIGN §9.3; a measurement, no currency):
/// `score = floors × 100 + kills × 10 + beacons × 25 + boss × 1000 + ⌊HP% × 2⌋ + highest strike ÷ 10`, × (1 + 0,1 ×
/// ascension), rounded half away from zero (F5-124 B-4):
/// - floors = `stats.floorsCleared`; kills = `stats.combatsWon`; beacons = the beacons on the board at the end;
/// - HP% = remaining HP / max HP × 100 (0 after a defeat);
/// - highest strike ÷ 10 rounded half away from zero; the ascension factor uses `settlement.ascensionBonusPerLevel`.
public enum RunScore {
    public struct Parts: Codable, Equatable, Sendable {
        public var floors: Int, kills: Int, beacons: Int, boss: Int, hp: Int, strike: Int
        public var subtotal: Int { floors + kills + beacons + boss + hp + strike }
    }

    public static func parts(_ run: RunState, outcome: RunOutcome, database: ContentDatabase, balance: BalanceConfig) -> Parts {
        let maxHP = max(1, StatModifierStack(database: database, balance: balance).hero(run).combatStats.maxHP)
        let hpPercentTimesTwo = max(0, run.hero.hp) * 200 / maxHP
        return Parts(floors: run.stats.floorsCleared * 100, kills: run.stats.combatsWon * 10,
                     beacons: run.board.beacons.count * 25, boss: outcome == .victory ? 1000 : 0,
                     hp: hpPercentTimesTwo, strike: (run.stats.highestStrike + 5) / 10)
    }

    public static func score(_ run: RunState, outcome: RunOutcome, database: ContentDatabase, balance: BalanceConfig) -> Int {
        let subtotal = parts(run, outcome: outcome, database: database, balance: balance).subtotal
        let factor = Milli.scale + Milli.from(balance.settlement.ascensionBonusPerLevel * Double(run.ruleset.ascension))
        return (subtotal * factor + Milli.scale / 2) / Milli.scale
    }
}

extension RunState {
    /// Step 5.9: the run is over (victory, defeat or given up); nothing can be applied any more.
    public var isEnded: Bool { phase == .victory || phase == .defeat }
}
