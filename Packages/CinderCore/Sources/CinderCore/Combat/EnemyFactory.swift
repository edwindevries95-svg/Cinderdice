import Foundation

// EnemyFactory (Fase 4 step 6, BALANCING §7, CATALOG §3.1/§4, F4-61..F4-62). Builds the opponent of a fight from
// content + BalanceConfig + floor and Stage, and freezes its stats as whole numbers (R-4):
// - normal: the record, HP × (1 + 0,18 (f−1)) × stageFactor, ATK × (1 + 0,15 (f−1)) × stageFactor^0,8 (table, R-3),
//   Def + ⌊(f−1)/3⌋ + 2 (s−1); regen of traits × (1 + 0,15 (f−1));
// - champion (Kampioen): a Stage enemy × `scaling.champion.statMult` on HP and ATK, `extraDice` more (its last die);
// - shadow (Schaduwwacht): the Stage base × `scaling.shadow.statMult`, Def base + `defAdd`, own
//   evasion/speed/dice from `scaling.shadow`, no traits; the record `enemy.shadow_warden` stays a stub (step 5.8,
//   F5-121 S-1, as the Thief);
// - boss (D21): Stage base HP/ATK at the boss floor × stageFactor × multipliers × (1 + bonus × shadows), Def/evasion/
//   speed/dice from the boss record, crit `scaling.boss.critRate`;
// - thief (De Dief, step 5.6-6, F5-82, F5-92 T1, F5-96 D-1): the Stage base × `scaling.thief.statMult` on HP and
//   ATK with the floor and Stage factors, Def always `scaling.thief.def` (0, never scaled), own evasion/speed/dice and
//   traits (`trait.flee`) from `scaling.thief`; the record `enemy.thief` stays a stub;
// - elite: Fase 8 (throws).
// The Stage base is `scaling.stageBase[stage]` (F5-134, issue #19): fixed numbers in the balance (the pool averages
// of step 5.10), so tuning a single Stage enemy no longer changes the Schaduwwacht, the Dief or the boss.
// At every combat start an active Ketenvloek gives the hero a Speed modifier for the whole fight (F5-81, F5-96 D-4).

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
        /// A ready stage without `scaling.stageBase` (CV-22 rules this out for valid content).
        case noStageBase(ContentID)

        public var description: String {
            switch self {
            case .notAnEnemy(let id): return "\(id) is not a ready enemy"
            case .notABoss(let id): return "\(id) is not a ready boss"
            case .unknownDie(let id): return "unknown enemy die \(id)"
            case .noDice(let id): return "\(id) has no dice"
            case .emptyPool(let id): return "\(id) has no ready enemies"
            case .unknownStage(let id): return "\(id) is not a ready stage"
            case .notYet(let what, let phase): return "\(what) is built in \(phase)"
            case .noStageBase(let id): return "\(id) has no scaling.stageBase"
            }
        }
    }

    public static let shadowID: ContentID = "enemy.shadow_warden"
    /// De Dief (F5-92 T1): a stub record, built from `scaling.thief`; a Thief fight always has this enemy ID (F5-96 D-2).
    public static let thiefID: ContentID = "enemy.thief"

    /// The stub record a fight of `encounter` is always fought against, or nil when the fight needs a ready enemy:
    /// the Thief (F5-96 D-2) and the Schaduwwacht (step 5.8, F5-121 S-1); both are built from their `scaling` entry.
    public static func fixedEnemy(of encounter: CombatState.Encounter) -> ContentID? {
        switch encounter {
        case .thief: return thiefID
        case .shadow: return shadowID
        default: return nil
        }
    }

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
        case .normal, .champion, .duel:
            guard let enemy, let def = database[enemy], def.isReady, let data = def.enemyData else {
                throw Error.notAnEnemy(enemy ?? "")
            }
            let mult = encounter != .normal ? balance.scaling.champion.statMult : 1
            id = def.id
            scaled = ScaledEnemyStats(
                hp: Self.whole(Double(data.stats.hp) * mult * (try table.hpFactor(floor: floor, stage: stage))),
                atk: Double(data.stats.atk) * mult * (try table.atkFactor(floor: floor, stage: stage)),
                def: try table.def(data.stats.def, floor: floor, stage: stage),
                evasion: data.stats.evasion, speed: data.stats.speed, critRate: crit.0, critDmg: crit.1)
            dice = data.dice
            if encounter != .normal, let last = dice.last {
                dice += Array(repeating: last, count: balance.scaling.champion.extraDice)
            }
            traits = data.traits
        case .shadow:
            let s = balance.scaling.shadow
            let avg = try base(stageID, ruleset: ruleset)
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
            let avg = try base(stageID, ruleset: ruleset)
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
            // Step 5.6-6 (F5-82, F5-96 D-1): HP and ATK scale with floor and Stage like the Schaduwwacht; Def is the
            // absolute `scaling.thief.def` (the Thief has no defence), without the floor and Stage steps.
            let t = balance.scaling.thief
            let avg = try base(stageID, ruleset: ruleset)
            id = Self.thiefID
            scaled = ScaledEnemyStats(
                hp: Self.whole(avg.hp * t.statMult * (try table.hpFactor(floor: floor, stage: stage))),
                atk: avg.atk * t.statMult * (try table.atkFactor(floor: floor, stage: stage)),
                def: t.def, evasion: t.evasion, speed: t.speed, critRate: crit.0, critDmg: crit.1)
            dice = Array(repeating: ContentID(t.die), count: t.dice)
            traits = t.traits.map { ContentID($0) }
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

    /// The fixed Stage base of the special encounters (F5-134). The Stage must still have a ready pool, as before.
    func base(_ stage: ContentID, ruleset: Ruleset) throws -> (hp: Double, atk: Double, def: Double) {
        _ = try pool(stage, ruleset: ruleset)
        guard let b = balance.scaling.stageBase[stage.rawValue] else { throw Error.noStageBase(stage) }
        return (b.hp, b.atk, b.def)
    }

    static func whole(_ v: Double) -> Int { Int(v.rounded(.toNearestOrAwayFromZero)) }

    // MARK: Starting a fight

    /// Starts a fight in `run` (which must have none) on the run's floor and Stage: the hero's stats from the stack
    /// (or `heroStats`), the enemy from the blueprint, both frozen (R-4), the pet with its ability ready (F4-28),
    /// cursor `roundStart(1)`, and the modifier of an active Ketenvloek (`curseModifiers`).
    /// `companions` (F6-8): the enemies that stand with the front in a group fight, built like it (only `normal`).
    public func start(_ run: inout RunState, enemy: ContentID?, encounter: CombatState.Encounter = .normal, shadows: Int = 0,
                      heroStats: CombatStats? = nil, companions: [ContentID] = []) throws {
        let blueprint = try make(enemy, encounter: encounter, floor: run.floor, stage: run.stageID, shadows: shadows,
                                 ruleset: run.ruleset)
        let group = encounter == .normal
            ? try companions.map { try make($0, encounter: .normal, floor: run.floor, stage: run.stageID, ruleset: run.ruleset) }
            : []
        start(&run, blueprint, heroStats: heroStats, group: group)
    }

    public func start(_ run: inout RunState, _ blueprint: EnemyBlueprint, heroStats: CombatStats? = nil,
                      group: [EnemyBlueprint] = []) {
        let hero = heroStats ?? stack.hero(run).combatStats
        let enemyStats = blueprint.stats
        let dice = blueprint.dice.enumerated().map { EnemyDie(iid: $0.offset + 1, defID: $0.element) }
        run.hero.hp = min(run.hero.hp, hero.maxHP)
        run.combat = CombatState(encounter: blueprint.encounter, cursor: .roundStart(1), round: 0,
                                 enemy: EnemyCombatant(id: blueprint.id, hp: enemyStats.maxHP, dice: dice, traits: blueprint.traits),
                                 hero: CombatSide(stats: hero), enemySide: CombatSide(stats: enemyStats),
                                 pet: run.metaSnapshot.pet.map { PetCombatState(defID: $0.defID) })   // F4-28: ability ready
        run.combat!.hero.modifiers = curseModifiers(run) + keenModifiers(&run)
        if !group.isEmpty {
            let waiting = group.map { b in
                GroupMember(enemy: EnemyCombatant(id: b.id, hp: b.stats.maxHP,
                                                  dice: b.dice.enumerated().map { EnemyDie(iid: $0.offset + 1, defID: $0.element) },
                                                  traits: b.traits),
                            side: CombatSide(stats: b.stats))
            }
            run.combat!.group = GroupFight(size: group.count + 1, waiting: waiting)
        }
        run.phase = .combat
    }

    /// Step 5.6-6 (F5-81, F5-86, F5-96 D-4): an active Ketenvloek in `run.curses` gives the hero Speed
    /// `statuses.curseSlow.speed` for the whole fight, as a modifier without a duration from `modifier.curse_slow`. It
    /// is written once at combat start and saved with the fight, so a fight that is already on keeps its stats (R-4,
    /// F5-86 c). The Ketenvloek is the only curse an event writes; another modifier in `curses` has no combat effect.
    /// Fase 6 (F6-2): a waiting `keen` status (Tweelingdolk) becomes Crit Rate `statuses.keen.critRate` for this whole
    /// fight and leaves `hero.statuses`; saved with the fight like the curse.
    func keenModifiers(_ run: inout RunState) -> [TimedModifier] {
        guard run.hero.statuses.contains(where: { $0.status == StatusSystem.keen }) else { return [] }
        run.hero.statuses.removeAll { $0.status == StatusSystem.keen }
        return [TimedModifier(source: EffectSource(StatusSystem.keenSource), stat: StatKey.critRate.rawValue, mode: .flat,
                              amountMilli: Milli.from(balance.statuses.keen.critRate), roundsLeft: nil)]
    }

    func curseModifiers(_ run: RunState) -> [TimedModifier] {
        guard run.curses?.contains(where: { $0.modifier == StatusSystem.curseSlowSource }) == true else { return [] }
        return [TimedModifier(source: EffectSource(StatusSystem.curseSlowSource), stat: StatKey.speed.rawValue, mode: .flat,
                              amountMilli: Milli.from(balance.statuses.curseSlow.speed), roundsLeft: nil)]
    }
}
