import Foundation

// RewardRules (Fase 5 step 5.4-1; BALANCING §8.1, F5-35, F5-36, F5-38): the pure arithmetic of combat rewards.
// Every number comes from BalanceConfig (TR-7). No libm: the square root goes through Numerics.rationalPower (F4-62).
// Draws use only the stream `rewards`; `drawRarity` takes the stream as a parameter (step 5.5-2, F5-62), so the
// shop can draw a rarity from `shop` with the same rule. Nothing here is wired into the run yet: the RewardGenerator (5.4-4) and the
// RunManager (5.4-6) call these rules.

enum RewardRules {
    enum Error: Swift.Error, Equatable {
        case invalidFloor(Int)
        case noRarityRow(floor: Int)
    }

    /// The rarities of `drops.rarityByFloor`, in the order of the weights passed to `weightedIndex`.
    static let rarityOrder: [Rarity] = [.common, .uncommon, .rare, .legendary]

    // MARK: Gold (F5-35, F5-36)

    /// The gold of a won normal fight on `floor` of the Stage with order `stage` (F5-36):
    /// roundHalfAwayFromZero((normalGoldBase + normalGoldPerFloor × f) × √stageFactor).
    static func normalCombatGold(floor: Int, stage: Int, balance: BalanceConfig) throws -> Int {
        try combatGold(floor: floor, stage: stage, multiplier: 1, balance: balance)
    }

    /// The gold of a won Schaduwwacht fight (step 5.8, F5-121 S-4; BALANCING §8.1 "× 1,5"): the unrounded normal gold
    /// × `drops.shadowGoldMult`, rounded once half away from zero.
    static func shadowCombatGold(floor: Int, stage: Int, balance: BalanceConfig) throws -> Int {
        try combatGold(floor: floor, stage: stage, multiplier: balance.drops.shadowGoldMult, balance: balance)
    }

    static func combatGold(floor: Int, stage: Int, multiplier: Double, balance: BalanceConfig) throws -> Int {
        guard floor >= 1 else { throw Error.invalidFloor(floor) }
        let stageFactor = try ScalingTable(balance).stageFactor(stage)
        let linear = Double(balance.drops.normalGoldBase + balance.drops.normalGoldPerFloor * floor)
        let root = Numerics.rationalPower(stageFactor, 0.5) // lint: allow square root of the formula (F5-36)
        return Int((linear * root * multiplier).rounded(.toNearestOrAwayFromZero))
    }

    /// Grants combat gold (F5-35): straight into `hero.gold` and `stats.goldEarned`. It never goes through the trigger
    /// budget (`ResourceBudget.takeGold`), so `goldFromTriggersThisFloor` is unchanged and the full amount is granted,
    /// also when the budget of the floor is used up.
    static func grantCombatGold(_ gold: Int, to run: inout RunState) {
        run.hero.gold += gold
        run.stats.goldEarned += gold
    }

    // MARK: Drop chances (F5-38)

    /// The two independent drop chances of a won normal fight, in their fixed order (F5-38): first the gear chance,
    /// then the die chance. Both are always drawn; the details follow only for a drop.
    static func normalDropChances(_ run: inout RunState, balance: BalanceConfig) -> (gear: Bool, die: Bool) {
        dropChances(gear: balance.drops.normalGearChance, die: balance.drops.normalDieChance, &run)
    }

    /// The same two draws with the chances of a Schaduwwacht (step 5.8, F5-121 S-4): `shadowGearChance`, `shadowDieChance`.
    static func shadowDropChances(_ run: inout RunState, balance: BalanceConfig) -> (gear: Bool, die: Bool) {
        dropChances(gear: balance.drops.shadowGearChance, die: balance.drops.shadowDieChance, &run)
    }

    static func dropChances(gear gearChance: Double, die dieChance: Double, _ run: inout RunState) -> (gear: Bool, die: Bool) {
        run.rng.with(.rewards) { rng in
            let gear = rng.chance(gearChance)
            let die = rng.chance(dieChance)
            return (gear, die)
        }
    }

    // MARK: Rarity (F5-39, F5-42)

    /// The row of `drops.rarityByFloor` that holds for `floor`: the row with the highest `fromFloor` ≤ floor.
    static func rarityRow(floor: Int, balance: BalanceConfig) throws -> BalanceConfig.Drops.RarityRow {
        guard floor >= 1 else { throw Error.invalidFloor(floor) }
        var best: BalanceConfig.Drops.RarityRow?
        for row in balance.drops.rarityByFloor where row.fromFloor <= floor {
            if best.map({ row.fromFloor > $0.fromFloor }) ?? true { best = row }
        }
        guard let best else { throw Error.noRarityRow(floor: floor) }
        return best
    }

    /// Draws one rarity for `floor` from `stream` (`rewards` for a combat reward, `shop` for the shop, F5-62): one
    /// `weightedIndex` over `rarityOrder`. The caller applies what a rarity means for its kind of drop (legendary gear
    /// and dice: F5-41, F5-42).
    static func drawRarity(floor: Int, _ run: inout RunState, balance: BalanceConfig, stream: RNGStream = .rewards) throws -> Rarity {
        let row = try rarityRow(floor: floor, balance: balance)
        let weights = [row.common, row.uncommon, row.rare, row.legendary]
        let index = run.rng.with(stream) { $0.weightedIndex(weights) }
        return rarityOrder[index]
    }
}
