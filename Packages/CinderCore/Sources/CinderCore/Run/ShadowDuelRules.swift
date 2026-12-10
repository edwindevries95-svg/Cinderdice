import Foundation

// ShadowDuelRules (Fase 5 step 5.8, DECISION_LOG F5-121; GAME_DESIGN §3/§8, CATALOG §2, BALANCING §8.1/§8.3/§9.2).
// The Asvorst-schaduwen on the board and the Duelkring. Pure rules on a run; the RunManager calls them inside a
// committed step. Every number comes from BalanceConfig (TR-7); the records `tile.duel_ring`, `tile.boss_shadow`,
// `enemy.shadow_warden` and `enemy.champion` stay stubs (S-1, the reading of F5-92 T1 for the Thief).
//
// Shadows (S-2..S-4):
// - from floor `structure.shadowsFromFloor` (5) on, every Poort passage that raises the floor places one shadow, after
//   the board refresh, on a Bloedpad without a shadow, drawn uniformly (ascending index order) from stream `board`;
//   never more than `caps.shadowsOnBoardMax` (4) on the board. No free Bloedpad, or the board full: nothing is placed and
//   nothing is drawn. The refresh keeps every tile with a shadow (it stays a Bloedpad);
// - a shadow is an overlay (`board.shadows`, ascending): landing on its tile starts the fight against the Schaduwwacht
//   (encounter `shadow`) in place of the tile's own effect; passing it does nothing;
// - a won shadow fight removes the shadow and gives `settlement.shadowShards` (1) pending shards, the gold × 1,5 and the
//   drops with the shadow chances (RewardGenerator). The shadows still on the board at the boss strengthen it (5.9).
//
// Duelkring (S-5, S-6):
// - landing starts a duel (encounter `duel`) against a Stage enemy drawn as on a Bloedpad (stream `board`), with
//   `scaling.champion` (× 1,25 HP/ATK, one die more); no potions, and the duel stops at 1 HP: a lost duel leaves the hero
//   at 1 HP on the board (CombatEngine, CombatFinish);
// - a won duel raises `duelStreak` and gives `settlement.duelEmbers` (10) pending embers and the streak reward, drawn
//   from stream `rewards`: streak 1 an uncommon gear, streak 2 a rare gear (the Teken of EXP follows in Fase 8), streak 3
//   and more one rare stone (searched down and up as F5-50; none at all: no die). A lost duel sets the streak to 0
//   (absent); a duel the champion fled changes nothing.
enum ShadowDuelRules {
    /// De Duelkring (CATALOG §2).
    static let duelRing: ContentID = "tile.duel_ring"
    /// The streak rewards (S-6): gear rarity for streak 1 and 2 (index streak − 1), a stone of this rarity from streak 3 on.
    static let streakGear: [Rarity] = [.uncommon, .rare]
    static let streakDieRarity: Rarity = .rare

    /// The Bloedpad tiles that can take a new shadow, ascending.
    static func freeBloodPaths(_ run: RunState) -> [Int] {
        run.board.tiles.indices.filter { run.board.tiles[$0] == TileRules.bloodPath && !run.board.shadows.contains($0) }
    }

    /// The shadow of a Poort passage onto `run.floor` (S-2). Returns the tile, or nil when none is placed (too early,
    /// board full, no free Bloedpad); then nothing is drawn.
    static func placeShadow(_ run: inout RunState, balance: BalanceConfig) -> Int? {
        guard run.floor >= balance.structure.shadowsFromFloor,
              run.board.shadows.count < balance.caps.shadowsOnBoardMax else { return nil }
        let free = freeBloodPaths(run)
        guard !free.isEmpty else { return nil }
        let tile = free[run.rng.with(.board) { $0.nextInt(upperBound: free.count) }]
        run.board.shadows = (run.board.shadows + [tile]).sorted()
        return tile
    }

    /// A won shadow fight on `tile` (S-4): the shadow is gone and the shards are pending. Returns the shards.
    static func banishShadow(on tile: Int, _ run: inout RunState, balance: BalanceConfig) -> Int {
        run.board.shadows.removeAll { $0 == tile }
        let shards = balance.settlement.shadowShards
        run.counters.pendingShards += shards
        return shards
    }

    /// A won duel (S-6): the streak goes up and the embers are pending. Returns the new streak and the embers.
    static func winDuel(_ run: inout RunState, balance: BalanceConfig) -> (streak: Int, embers: Int) {
        let streak = (run.duelStreak ?? 0) + 1
        run.duelStreak = streak
        let embers = balance.settlement.duelEmbers
        run.counters.pendingEmbers += embers
        return (streak, embers)
    }

    /// The reward of streak `streak` (S-6), from stream `rewards`; nil when no stone could be found.
    static func streakReward(_ streak: Int, _ run: inout RunState, database: ContentDatabase,
                             balance: BalanceConfig) throws -> PendingReward? {
        guard let order = database[run.stageID]?.stageData?.order else { throw EnemyFactory.Error.unknownStage(run.stageID) }
        if streakGear.indices.contains(streak - 1) {
            let rarity = streakGear[streak - 1]
            let gear = try GearFactory(database: database, balance: balance)
                .make(floor: run.floor, stage: order, &run, rarity: rarity, stream: .rewards)
            return PendingReward(gear: gear)
        }
        let dice = DieDropFactory(database: database, balance: balance)
        let found = try dice.options(floor: run.floor, pool: dice.pool(run.ruleset), &run, count: 1,
                                     rarity: streakDieRarity, stream: .rewards)
        return found.isEmpty ? nil : PendingReward(dieOptions: found)
    }
}
