import Foundation

// EnemyFactory (Fase 4 step 6, BALANCING §7, CATALOG §3.1/§4, F4-61..F4-62). Builds the opponent of a fight from
// content + BalanceConfig + floor and Stage, and freezes its stats as whole numbers (R-4):
// - normal: the record, HP × (1 + 0,18 (f−1)) × stageFactor, ATK × (1 + 0,15 (f−1)) × stageFactor^0,8 (table, R-3),
//   Def + ⌊(f−1)/3⌋ + 2 (s−1); regen of traits × (1 + 0,15 (f−1));
// - champion (Kampioen): a Stage enemy × `scaling.champion.statMult` on HP and ATK, `extraDice` more (its last die);
// - shadow (Schaduwwacht): the Stage pool average × `scaling.shadow.statMult`, Def average + `defAdd`, own
//   evasion/speed/dice from `scaling.shadow`, no traits;
// - boss (D21): pool average HP/ATK at the boss floor × stageFactor × multipliers × (1 + bonus × shadows), Def/evasion/
//   speed/dice from the boss record, crit `scaling.boss.critRate`;
// - elite: Fase 8 (throws).

public struct EnemyBlueprint: Equatable, Sendable {
    public var id: ContentID
    public var encounter: CombatState.Encounter
    public var floor: Int
    public var stage: Int
    /// Base values after scaling, before traits.
    public var scaled: ScaledEnemyStats
    public var dice: [ContentID]
    public var traits: [ContentID]
    /// The frozen stats (R-4) and how they were built.
    public var breakdown: StatBreakdown
    public var stats: CombatStats { breakdown.combatStats }
}

public struct EnemyFactory: Sendable {
    public let database: ContentDatabase
    public let balance: BalanceConfig
    public let table: ScalingTable
    let stack: StatModifierStack

    public enum Error: Swift.Error, Equatable, CustomStringConvertible {
        case notAnEnemy(ContentID)
        case notABoss(ContentID)
        case unknownDie(ContentID)
        case noDice(ContentID)
        case emptyPool(ContentID)
        case unknownStage(ContentID)
        case notYet(String, phase: String)

        public var description: String {
            switch self {
            case .notAnEnemy(let id): return "\(id) is not a ready enemy"
            case .notABoss(let id): return "\(id) is not a ready boss"
            case .unknownDie(let id): return "unknown enemy die \(id)"
            case .noDice(let id): return "\(id) has no dice"
            case .emptyPool(let id): return "\(id) has no ready enemies"
            case .unknownStage(let id): return "\(id) is not a ready stage"
            case .notYet(let what, let phase): return "\(what) is built in \(phase)"
            }
        }
    }

    public static let shadowID: ContentID = "enemy.shadow_warden"

    public init(database: ContentDatabase, balance: BalanceConfig) {
        self.database = database; self.balance = balance
        table = ScalingTable(balance)
        stack = StatModifierStack(database: database, balance: balance)
    }

    // MARK: Building

    /// The opponent of `encounter` on `floor` of `stageID`. `enemy` is the record (normal, champion), the boss
    /// (boss) or ignored (shadow). `shadows`: Schaduwwachten of this Stage for the boss bonus (max `caps.shadowsTotalMax`).
    public func make(_ enemy: ContentID?, encounter: CombatState.Encounter, floor: Int, stage stageID: ContentID,
                     shadows: Int = 0, ruleset: Ruleset) throws -> EnemyBlueprint {
        guard let stageDef = database[stageID], stageDef.isReady, let order = stageDef.stageData?.order else {
            throw Error.unknownStage(stageID)
        }
        let stage = order
        let crit = (balance.enemy.critRate, balance.enemy.critDmg)
        var id: ContentID
        var scaled: ScaledEnemyStats
        var dice: [ContentID]
        var traits: [ContentID] = []

        switch encounter {
        case .normal, .champion:
            guard let enemy, let def = database[enemy], def.isReady, let data = def.enemyData else {
                throw Error.notAnEnemy(enemy ?? "")
            }
            let mult = encounter == .champion ? balance.scaling.champion.statMult : 1
            id = def.id
            scaled = ScaledEnemyStats(
                hp: Self.whole(Double(data.stats.hp) * mult * (try table.hpFactor(floor: floor, stage: stage))),
                atk: Double(data.stats.atk) * mult * (try table.atkFactor(floor: floor, stage: stage)),
                def: try table.def(data.stats.def, floor: floor, stage: stage),
                evasion: data.stats.evasion, speed: data.stats.speed, critRate: crit.0, critDmg: crit.1)
            dice = data.dice
            if encounter == .champion, let last = dice.last {
                dice += Array(repeating: last, count: balance.scaling.champion.extraDice)
            }
            traits = data.traits
        case .shadow:
            let pool = try self.pool(stageID, ruleset: ruleset)
            let s = balance.scaling.shadow
            let avg = Self.average(pool)
            id = Self.shadowID
            scaled = ScaledEnemyStats(
                hp: Self.whole(avg.hp * s.statMult * (try table.hpFactor(floor: floor, stage: stage))),
                atk: avg.atk * s.statMult * (try table.atkFactor(floor: floor, stage: stage)),
                def: try table.def(Self.whole(avg.def) + s.defAdd, floor: floor, stage: stage),
                evasion: s.evasion, speed: s.speed, critRate: crit.0, critDmg: crit.1)
            dice = Array(repeating: ContentID(s.die), count: s.dice)
        case .boss:
            guard let enemy, let def = database[enemy], def.isReady, let data = def.bossData else {
                throw Error.notABoss(enemy ?? "")
            }
            let b = balance.scaling.boss
            let avg = Self.average(try pool(stageID, ruleset: ruleset))
            let n = Double(min(max(shadows, 0), balance.caps.shadowsTotalMax))
            let bossFloor = table.bossFloor()
            id = def.id
            scaled = ScaledEnemyStats(
                hp: Self.whole(avg.hp * (try table.hpFactor(floor: bossFloor, stage: stage)) * b.hpMultiplier * (1 + b.shadowHPBonus * n)),
                atk: avg.atk * (try table.atkFactor(floor: bossFloor, stage: stage)) * b.atkMultiplier * (1 + b.shadowATKBonus * n),
                def: data.stats.def, evasion: data.stats.evasion, speed: data.stats.speed,
                critRate: b.critRate, critDmg: crit.1)
            dice = data.dice
        case .elite:
            throw Error.notYet("elite encounters", phase: "Fase 8")
        case .thief:
            // Step 5.6-3 (F5-91): the encounter is saved from 5.6-3, its stats (`scaling.thief`, F5-82) follow in
            // 5.6-4 and the fight in 5.6-6. Temporary; replaced in 5.6-6.
            throw Error.notYet("the Thief fight", phase: "step 5.6-6")
        }

        guard !dice.isEmpty else { throw Error.noDice(id) }
        for die in dice where database[die]?.dieData == nil { throw Error.unknownDie(die) }
        let breakdown = stack.enemy(scaled: scaled, traits: traits, ruleset: ruleset,
                                    traitFactor: try table.traitFactor(floor: floor))
        return EnemyBlueprint(id: id, encounter: encounter, floor: floor, stage: stage, scaled: scaled, dice: dice,
                              traits: traits, breakdown: breakdown)
    }

    /// Ready enemies of a Stage whose flags the ruleset has, in ID order.
    public func pool(_ stage: ContentID, ruleset: Ruleset) throws -> [EnemyData] {
        let pool = database.enemyPool(of: stage)
            .filter { $0.isReady && $0.requires.isSubset(of: ruleset.flags) }
            .compactMap(\.enemyData)
        guard !pool.isEmpty else { throw Error.emptyPool(stage) }
        return pool
    }

    static func average(_ pool: [EnemyData]) -> (hp: Double, atk: Double, def: Double) {
        let n = Double(pool.count)
        return (Double(pool.reduce(0) { $0 + $1.stats.hp }) / n, Double(pool.reduce(0) { $0 + $1.stats.atk }) / n,
                Double(pool.reduce(0) { $0 + $1.stats.def }) / n)
    }

    static func whole(_ v: Double) -> Int { Int(v.rounded(.toNearestOrAwayFromZero)) }

    // MARK: Starting a fight

    /// Starts a fight in `run` (which must have none) on the run's floor and Stage: the hero's stats from the stack
    /// (or `heroStats`), the enemy from the blueprint, both frozen (R-4), the pet with its ability ready (F4-28),
    /// cursor `roundStart(1)`.
    public func start(_ run: inout RunState, enemy: ContentID?, encounter: CombatState.Encounter = .normal, shadows: Int = 0,
                      heroStats: CombatStats? = nil) throws {
        let blueprint = try make(enemy, encounter: encounter, floor: run.floor, stage: run.stageID, shadows: shadows,
                                 ruleset: run.ruleset)
        start(&run, blueprint, heroStats: heroStats)
    }

    public func start(_ run: inout RunState, _ blueprint: EnemyBlueprint, heroStats: CombatStats? = nil) {
        let hero = heroStats ?? stack.hero(run).combatStats
        let enemyStats = blueprint.stats
        let dice = blueprint.dice.enumerated().map { EnemyDie(iid: $0.offset + 1, defID: $0.element) }
        run.hero.hp = min(run.hero.hp, hero.maxHP)
        run.combat = CombatState(encounter: blueprint.encounter, cursor: .roundStart(1), round: 0,
                                 enemy: EnemyCombatant(id: blueprint.id, hp: enemyStats.maxHP, dice: dice, traits: blueprint.traits),
                                 hero: CombatSide(stats: hero), enemySide: CombatSide(stats: enemyStats),
                                 pet: run.metaSnapshot.pet.map { PetCombatState(defID: $0.defID) })   // F4-28: ability ready
        run.phase = .combat
    }
}
