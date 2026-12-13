import Foundation

// RewardGenerator (Fase 5 step 5.4-4; BALANCING §8.1, F5-32, F5-34, F5-35..F5-38, F5-42, F5-50): the reward of a won
// fight, as fixed values (F5-34). It takes the encounter type as input (F5-37): in 5.4 only `normal` gives a reward;
// every other type gives nothing and draws nothing. Not wired into the run yet: the RunManager step `finishCombat`
// (5.4-6) calls `generate` for a won fight, grants the gold and stores the choice; CombatEngine and CombatSession know
// nothing of rewards (F5-33).
//
// Order (F5-38), all draws from the stream `rewards`:
//   0. gold: computed, draws nothing (F5-36);
//   1. gear chance, 2. die chance (always both, `RewardRules.normalDropChances`);
//   3. gear details only after a gear drop (`GearFactory.make`: rarity → slot → base → bonus lines, F5-39);
//   4. die options only after a die drop (`DieDropFactory.options`: per option a rarity, then a stone, F5-42/F5-50).
// Floor and Stage come from the run: f = `run.floor`, the Stage is `stageData.order` of `run.stageID` (as EnemyFactory).
// The run changes only when everything succeeds: the draws happen on a copy that replaces `run` at the end.

struct RewardGenerator {
    let database: ContentDatabase
    let balance: BalanceConfig

    enum Error: Swift.Error, Equatable {
        case unknownStage(ContentID)
    }

    /// The reward of one won fight, with every drawn value fixed (F5-34). No gold is granted here (F5-32: the
    /// RunManager does that); `gold` is the amount to grant.
    struct CombatReward: Equatable, Sendable {
        let gold: Int
        /// The gear offer, or nil without a gear drop.
        let gear: GearInstance?
        /// The die options in draw order; empty without a die drop, or when no option could be filled (F5-42 c).
        let dieOptions: [ContentID]
    }

    /// The reward of a won fight against an opponent of type `encounter` (F5-37). Nil for every type other than
    /// `normal` and `shadow` (step 5.8), without touching the run.
    /// `enemies` (F6-8): a won group fight of 2 or 3 enemies gives gold × `scaling.group.goldMult`, the gear and die
    /// chances of the group and gear of at least `minGearRarity`; 1, the default, draws exactly as before.
    func generate(encounter: CombatState.Encounter, enemies: Int = 1, _ run: inout RunState) throws -> CombatReward? {
        try generate(encounter: encounter, enemies: enemies, diePool: nil, &run)
    }

    /// The same with a given die pool (in ContentID order), so empty pools and lapsed options can be tested through
    /// the whole draw order. Nil uses `DieDropFactory.pool(run.ruleset)`.
    func generate(encounter: CombatState.Encounter, enemies: Int = 1, diePool: [DieDropFactory.Candidate]?,
                  _ run: inout RunState) throws -> CombatReward? {
        // F5-37: no reward and no draw, except the normal fight and (step 5.8, F5-121 S-4) the Schaduwwacht.
        guard encounter == .normal || encounter == .shadow else { return nil }
        guard let stage = database[run.stageID], stage.isReady, let order = stage.stageData?.order else {
            throw Error.unknownStage(run.stageID)
        }
        let floor = run.floor
        let shadow = encounter == .shadow
        let group = !shadow && enemies > 1
        let gold = shadow ? try RewardRules.shadowCombatGold(floor: floor, stage: order, balance: balance)
                 : group ? try RewardRules.combatGold(floor: floor, stage: order,
                                                      multiplier: GroupRules.goldMult(size: enemies, balance: balance), balance: balance)
                          : try RewardRules.normalCombatGold(floor: floor, stage: order, balance: balance)

        var work = run
        let g = balance.scaling.group
        let drops = shadow ? RewardRules.shadowDropChances(&work, balance: balance)
                  : group ? RewardRules.dropChances(gear: g.gearChance, die: g.dieChance, &work)
                           : RewardRules.normalDropChances(&work, balance: balance)
        let gear = drops.gear
            ? try GearFactory(database: database, balance: balance).make(floor: floor, stage: order, &work,
                                                                         minimumRarity: group ? Rarity(rawValue: g.minGearRarity) : nil)
            : nil
        var dieOptions: [ContentID] = []
        if drops.die {
            let dice = DieDropFactory(database: database, balance: balance)
            dieOptions = try dice.options(floor: floor, pool: diePool ?? dice.pool(work.ruleset), &work)
        }
        run = work
        return CombatReward(gold: gold, gear: gear, dieOptions: dieOptions)
    }
}
