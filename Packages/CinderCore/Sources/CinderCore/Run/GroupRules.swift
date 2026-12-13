import Foundation

// GroupRules (F6-8; user 2026-12-13: "zorg er ook voor dat je soms meer dan 1 vijand kan krijgen in een battle maar ook
// betere rewards krijgt dan", chosen: "Samen in de arena", "Soms: 20 % vanaf verdieping 3", "Per vijand meer").
// A normal fight on a Bloedpad from floor `scaling.group.fromFloor` is a group fight with chance `chance`: two enemies,
// from `threeFromFloor` three with chance `threeChance`. The companions are drawn uniformly from the Stage pool, like
// the front enemy. Shadows, duels, the Dief, champions and bosses stay one on one.
//
// The draws do not come from a game stream: a group draws from its own generator, seeded with the run seed and the
// fight's place (Stage, floor, tile, fights won so far). So no existing stream shifts and the savegame keeps its
// streams; the same run and the same choices give the same group.

enum GroupRules {
    /// The generator of the group draw of the fight on `tile`.
    static func generator(_ run: RunState, tile: Int) -> SeededRNG {
        SeededRNG(seed: RNGStreams.derive(run.rng.seed,
                                          "group:\(run.stageID.rawValue):\(run.floor):\(tile):\(run.stats.combatsWon)"))
    }

    /// The companions of the front enemy of the fight on `tile`: empty for a fight on its own, else one or two enemy
    /// IDs of the Stage pool.
    static func companions(_ run: RunState, tile: Int, database: ContentDatabase, balance: BalanceConfig) -> [ContentID] {
        let g = balance.scaling.group
        guard run.floor >= g.fromFloor else { return [] }
        var rng = generator(run, tile: tile)
        guard rng.chance(g.chance) else { return [] }
        // One companion, or two from `threeFromFloor` with chance `threeChance`.
        let count = 1 + (run.floor >= g.threeFromFloor && rng.chance(g.threeChance) ? 1 : 0)
        let pool = database.enemyPool(of: run.stageID)
            .filter { $0.isReady && $0.requires.isSubset(of: run.ruleset.flags) }
            .map(\.id)
        guard !pool.isEmpty else { return [] }
        return (0..<count).map { _ in pool[rng.nextInt(upperBound: pool.count)] }
    }

    /// The gold multiplier of a won fight against `size` enemies: 1 for one, `goldMult[size − 2]` for a group.
    static func goldMult(size: Int, balance: BalanceConfig) -> Double {
        let mults = balance.scaling.group.goldMult
        guard size > 1, !mults.isEmpty else { return 1 }
        return mults[min(size - 1, mults.count) - 1]
    }
}
