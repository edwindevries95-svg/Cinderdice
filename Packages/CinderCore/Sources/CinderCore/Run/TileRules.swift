import Foundation

// TileRules (Fase 5 step 5.3, CONTENT_CATALOG §2): what the ready tiles do when the hero passes or lands. Used by the
// RunManager inside a committed step; every draw comes from a named RNG stream, so a step is deterministic.
//
// - De Poort (`tile.gate`), below the last floor, passed or landed on (after the floor was completed and refreshed):
//   Slagrij growth on floors 4 and 8 (D19), +1 potion charge up to the capacity, heal `combat.gateHealPct` of max HP
//   up to max HP (rounded half away from zero, like the potion). Landing adds `economy.gateLandGold`. This gold is a
//   tile effect, not trigger gold: it does not count against the per-floor gold budget (F5-23).
// - Stille Weg: nothing, in both profiles; its EXP Asgloed follows with X2 in Fase 8 (F5-20).
// - Zegenschrijn: up to `structure.blessingChoiceCount` ready blessings the hero does not have, drawn uniformly without
//   replacement from stream `rewards` (F5-18); none left → nothing happens.
// - Bloedpad: a normal enemy drawn uniformly from the ready Stage pool (ID order) from stream `board` (F5-22).
// - Smeltkroes: a choice of one die operation (`Crucible`, free engraving, rearranging, melting any die; F5-21).
// - Smous (`tile.shop`): active on the floors that are a multiple of `structure.shopEveryNFloors` (3, 6, 9; F5-02);
//   landing there opens the Peddler (step 5.5-6, F5-59, F5-76). On every other floor it works as the Stille Weg.
// - De Nachtmarkt (`tile.night_market`): landing opens the Night Market on every floor (F5-67).
// - Every other tile does nothing until its step (F5-24).
public enum TileRules {
    public static let gate: ContentID = "tile.gate"
    public static let quietRoad: ContentID = "tile.quiet_road"
    public static let blessingShrine: ContentID = "tile.blessing_shrine"
    public static let bloodPath: ContentID = "tile.blood_path"
    public static let crucible: ContentID = "tile.crucible"

    /// The shop a landing on `tile` opens on `floor`, or nil (F5-02, F5-59, F5-67): the Smous only when active, the
    /// Night Market always. Passing a shop tile never opens it.
    static func shop(on tile: ContentID, floor: Int, balance: BalanceConfig) -> ShopKind? {
        switch tile {
        case ShopKind.peddler.tile: return peddlerIsActive(floor: floor, balance: balance) ? .peddler : nil
        case ShopKind.nightMarket.tile: return .nightMarket
        default: return nil
        }
    }

    /// The Smous is active on every `structure.shopEveryNFloors`-th floor (F5-02).
    static func peddlerIsActive(floor: Int, balance: BalanceConfig) -> Bool {
        let every = balance.structure.shopEveryNFloors
        return every > 0 && floor % every == 0
    }

    /// The gains of De Poort: the effects of passing (D19, CATALOG §2). Returns what was gained.
    static func passGate(_ run: inout RunState, database: ContentDatabase, balance: BalanceConfig)
        -> (slots: Int, potionCharges: Int, healed: Int) {
        let slots = DiceLoadout(database: database, balance: balance).applySlotGrowth(in: &run)
        let charge = run.hero.potionCharges < run.hero.potionCapacity ? 1 : 0
        run.hero.potionCharges += charge
        let maxHP = StatModifierStack(database: database, balance: balance).hero(run).combatStats.maxHP
        let heal = min(max(maxHP - run.hero.hp, 0),
                       Int((Double(maxHP) * balance.combat.gateHealPct).rounded(.toNearestOrAwayFromZero)))
        run.hero.hp += heal
        return (slots, charge, heal)
    }

    /// Landing on De Poort: the gold on top of the passage (counted in the statistics like all gold).
    static func landOnGate(_ run: inout RunState, balance: BalanceConfig) -> Int {
        let gold = balance.economy.gateLandGold
        run.hero.gold += gold
        run.stats.goldEarned += gold
        return gold
    }

    /// The blessings a Zegenschrijn offers (F5-18). `count` (default `structure.blessingChoiceCount`) and `stream`
    /// (default `rewards`) let an event ask for a different number from its own stream (Kaars in het Raam: 1 uit 2 from
    /// `events`, F5-80 E8); the defaults give the Zegenschrijn unchanged (F5-89).
    static func blessingOptions(_ run: inout RunState, database: ContentDatabase, balance: BalanceConfig,
                                count wanted: Int? = nil, stream: RNGStream = .rewards) -> [ContentID] {
        let owned = Set(run.hero.blessings)
        var pool = database.all(.bless)
            .filter { $0.isReady && $0.requires.isSubset(of: run.ruleset.flags) && !owned.contains($0.id) }
            .map(\.id)
        let count = min(pool.count, wanted ?? balance.structure.blessingChoiceCount)
        guard count > 0 else { return [] }
        run.rng.with(stream) { rng in
            for i in 0..<count { pool.swapAt(i, i + rng.nextInt(upperBound: pool.count - i)) }
        }
        return Array(pool.prefix(count))
    }

    /// The enemy of a Bloedpad (F5-22).
    static func bloodPathEnemy(_ run: inout RunState, database: ContentDatabase) throws -> ContentID {
        let pool = database.enemyPool(of: run.stageID)
            .filter { $0.isReady && $0.requires.isSubset(of: run.ruleset.flags) }
            .map(\.id)
        guard !pool.isEmpty else { throw EnemyFactory.Error.emptyPool(run.stageID) }
        let index = run.rng.with(.board) { $0.nextInt(upperBound: pool.count) }
        return pool[index]
    }
}
