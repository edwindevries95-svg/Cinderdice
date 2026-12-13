import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 6: EnemyFactory, ScalingTable and StatusSystem (UT-ENM-01..07, UT-CFG-04; BALANCING §3.7, §7).
/// Stage 1 pool (expanded, ready): ash_wraith 48/5/0, grave_crawler 50/5/1, mourning_wolf 54/6/0, chain_knight 65/5/4 (HP of
/// the Asgeest and Rouwwolf since F5-134, issue #19). The Schaduwwacht, the Dief and the boss use the fixed Stage base
/// `scaling.stageBase` (F5-134): HP 48,75, ATK 5,25, Def 1,25, the pool average before that change.
final class EnemyFactoryTests: XCTestCase {
    var database: ContentDatabase!
    var balance: BalanceConfig!
    var factory: EnemyFactory { EnemyFactory(database: database, balance: balance) }
    let stage: ContentID = "stage.gravefields"

    override func setUpWithError() throws {
        database = try PackLoader.load(profile: .expanded).database
        balance = try BalanceConfig.load(profile: .expanded)
    }

    func make(_ id: ContentID?, _ encounter: CombatState.Encounter = .normal, floor: Int = 1, shadows: Int = 0) throws -> EnemyBlueprint {
        try factory.make(id, encounter: encounter, floor: floor, stage: stage, shadows: shadows, ruleset: .expanded)
    }

    func makeRun() throws -> RunState {
        try RunFactory.newRun(runID: CombatScenario.runID, seed: try XCTUnwrap(RunSeed(code: "7ZK3-M9QW-1XHT-R")), ruleset: .expanded,
                              stage: stage, meta: .empty, database: database, balance: balance)
    }

    // MARK: UT-CFG-04: scaling table without libm (R-3)

    func test_UT_CFG_04_scalingTable() throws {
        let table = ScalingTable(balance)
        XCTAssertEqual(table.stageFactorMilli, [1000, 1900, 3400, 4600])
        // stageFactor^0,8 = (x^4)^(1/5): golden thousandths, the same on Linux and macOS.
        XCTAssertEqual(table.stageATKFactorMilli, [1000, 1671, 2662, 3390])
        // ^0,6 (gear, Fase 6) with the same routine.
        XCTAssertEqual([1.0, 1.9, 3.4, 4.6].map { Milli.from(Numerics.rationalPower($0, 0.6)) }, [1000, 1470, 2084, 2498])
        XCTAssertEqual(Numerics.rationalPower(8, 2), 64)
        XCTAssertEqual(Numerics.rationalPower(4, 0.5), 2)
        XCTAssertEqual(Numerics.rationalPower(4, -0.5), 0.5)
        // Factors per floor and Stage.
        XCTAssertEqual(try table.hpFactor(floor: 4, stage: 2), 1.54 * 1.9, accuracy: 1e-12)
        XCTAssertEqual(try table.atkFactor(floor: 4, stage: 2), 1.45 * 1.671, accuracy: 1e-12)
        XCTAssertEqual(try table.def(4, floor: 4, stage: 2), 7, "4 + ⌊3/3⌋ + 2")
        XCTAssertEqual(try table.def(0, floor: 10, stage: 4), 9, "0 + ⌊9/3⌋ + 6")
        XCTAssertEqual(try table.traitFactor(floor: 4), 1.45, accuracy: 1e-12)
        XCTAssertThrowsError(try table.hpFactor(floor: 1, stage: 5)) { XCTAssertEqual($0 as? ScalingTable.Error, .unknownStage(5)) }
        XCTAssertThrowsError(try table.hpFactor(floor: 0, stage: 1)) { XCTAssertEqual($0 as? ScalingTable.Error, .invalidFloor(0)) }
    }

    // MARK: UT-ENM-01: scaling formulas (BALANCING §7.1)

    func test_UT_ENM_01_scaling() throws {
        let f1 = try make("enemy.chain_knight")
        XCTAssertEqual([f1.stats.maxHP, f1.stats.atkMilli, f1.stats.defMilli], [65, 5000, 4000])
        // Floor 4: HP 65 × 1,54 = 100,1 → 100; ATK 5 × 1,45 = 7,25; Def 4 + 1.
        let f4 = try make("enemy.chain_knight", floor: 4)
        XCTAssertEqual([f4.stats.maxHP, f4.stats.atkMilli, f4.stats.defMilli], [100, 7250, 5000])
        // Floor 7: 65 × 2,08 = 135,2 → 135; 5 × 1,9 = 9,5; Def 4 + 2.
        let f7 = try make("enemy.chain_knight", floor: 7)
        XCTAssertEqual([f7.stats.maxHP, f7.stats.atkMilli, f7.stats.defMilli], [135, 9500, 6000])
        // Evasion and speed are not scaled.
        let wraith = try make("enemy.ash_wraith", floor: 7)
        XCTAssertEqual([wraith.stats.evasionMilli, wraith.stats.speedMilli], [200, 1200])
        // Only ready stages (the expansion stage is a stub; Stage 2–3 are ready since step 5.10, F5-127).
        XCTAssertThrowsError(try factory.make("enemy.chain_knight", encounter: .normal, floor: 1, stage: "stage.ashrose_garden",
                                              ruleset: .expanded)) {
            XCTAssertEqual($0 as? EnemyFactory.Error, .unknownStage("stage.ashrose_garden"))
        }
    }

    // MARK: UT-ENM-02: encounter kinds

    func test_UT_ENM_02_encounterKinds() throws {
        // Kampioen: Rouwwolf × 1,25 (54 → 67,5 → 68 since F5-134; ATK 6 → 7,5), one die more, its trait.
        let champion = try make("enemy.mourning_wolf", .champion)
        XCTAssertEqual([champion.stats.maxHP, champion.stats.atkMilli, champion.stats.defMilli], [68, 7500, 0])
        XCTAssertEqual(champion.dice.count, 3)
        XCTAssertEqual(champion.traits, ["trait.savage"])
        XCTAssertEqual(champion.id, "enemy.mourning_wolf")
        // Schaduwwacht (O-23, F5-144): Stage base × 1,2 (58,5 → 59; 6,3), Def round(1,25) + 1 = 2, Eva 0, Speed 1, d6 × 3,
        // no traits.
        let shadow = try make(nil, .shadow)
        XCTAssertEqual(shadow.id, EnemyFactory.shadowID)
        XCTAssertEqual([shadow.stats.maxHP, shadow.stats.atkMilli, shadow.stats.defMilli, shadow.stats.evasionMilli,
                        shadow.stats.speedMilli], [59, 6300, 2000, 0, 1000])
        XCTAssertEqual(shadow.dice, Array(repeating: "die.enemy.d6", count: 3))
        XCTAssertEqual(shadow.traits, [])
        // Floor 5: 48,75 × 1,2 × 1,72 = 100,62 → 101; 5,25 × 1,2 × 1,6 = 10,08; Def 2 + 1.
        let shadow5 = try make(nil, .shadow, floor: 5)
        XCTAssertEqual([shadow5.stats.maxHP, shadow5.stats.atkMilli, shadow5.stats.defMilli], [101, 10_080, 3000])
        // Baas (D21, O-16 F5-141): 48,75 × 2,62 × 16 = 2043,6 → 2044; 5,25 × 2,35 × 0,7 = 8,63625; Def/Eva/Speed of the record.
        let boss = try make("boss.pale_toll", .boss)
        XCTAssertEqual([boss.stats.maxHP, boss.stats.atkMilli, boss.stats.defMilli, boss.stats.speedMilli], [2044, 8_636, 3000, 1000])
        XCTAssertEqual(boss.dice.count, 3)
        XCTAssertEqual(try make("boss.pale_toll", .boss, floor: 7).stats, boss.stats, "a boss always scales to the boss floor")
        // Five shadows: HP × 1,25 = 2554,5 → 2555; ATK × 1,15 = 9,9316875 → 9,932; more than five count as five.
        let shadowed = try make("boss.pale_toll", .boss, shadows: 5)
        XCTAssertEqual([shadowed.stats.maxHP, shadowed.stats.atkMilli], [2555, 9_932])
        XCTAssertEqual(try make("boss.pale_toll", .boss, shadows: 9), shadowed)
        // Elite is Fase 8; wrong record kinds are refused.
        XCTAssertThrowsError(try make("enemy.chain_knight", .elite)) {
            XCTAssertEqual($0 as? EnemyFactory.Error, .notYet("elite encounters", phase: "Fase 8"))
        }
        XCTAssertThrowsError(try make("boss.pale_toll")) { XCTAssertEqual($0 as? EnemyFactory.Error, .notAnEnemy("boss.pale_toll")) }
        XCTAssertThrowsError(try make("enemy.chain_knight", .boss)) {
            XCTAssertEqual($0 as? EnemyFactory.Error, .notABoss("enemy.chain_knight"))
        }
        // A stub is refused (the Stage 2–3 enemies are ready since step 5.10, F5-127; the Kampioen record stays a stub).
        XCTAssertThrowsError(try make("enemy.champion")) { XCTAssertEqual($0 as? EnemyFactory.Error, .notAnEnemy("enemy.champion")) }
    }

    // MARK: UT-ENM-03: traits as effects (Bloedzuiger, Woest, Gepantserd, Regeneratie)

    func test_UT_ENM_03_traits() throws {
        XCTAssertEqual(try make("enemy.grave_crawler").stats.lifestealMilli, 150, "trait.leech")
        XCTAssertEqual(try make("enemy.mourning_wolf").stats.critRange, 1, "trait.savage")
        let knight = try make("enemy.chain_knight")
        XCTAssertEqual(knight.traits, ["trait.armored"])
        XCTAssertEqual(knight.breakdown.line(.def).contributions, [], "Gepantserd: the armour is in the stats")
        // Regeneration grows with the floor: 4 × 1,45 = 5,8 on floor 4 (BALANCING §7.1).
        let stack = StatModifierStack(database: database, balance: balance)
        let base = ScaledEnemyStats(hp: 50, atk: 5, def: 0, evasion: 0, speed: 1, critRate: 0, critDmg: 1.5)
        XCTAssertEqual(stack.enemy(scaled: base, traits: ["trait.regenerate"], ruleset: .expanded,
                                   traitFactor: try ScalingTable(balance).traitFactor(floor: 4)).combatStats.regenMilli, 5800)
        // Event traits (Schroei, Ketenvloek, Tol, Vlucht) do not change the frozen stats.
        let plain = stack.enemy(scaled: base, traits: [], ruleset: .expanded).combatStats
        XCTAssertEqual(stack.enemy(scaled: base, traits: ["trait.scorch", "trait.chill", "trait.toll", "trait.flee"],
                                   ruleset: .expanded).combatStats, plain)
    }

    // MARK: UT-ENM-04: enemy crit (D20, F4-25)

    func test_UT_ENM_04_enemyCrit() throws {
        for id: ContentID in ["enemy.ash_wraith", "enemy.grave_crawler", "enemy.chain_knight"] {
            let s = try make(id).stats
            XCTAssertEqual([s.critRateMilli, s.critDmgMilli], [0, 1500], "\(id)")
        }
        XCTAssertEqual(try make(nil, .shadow).stats.critRateMilli, 0)
        let boss = try make("boss.extinguished_star", .boss).stats
        XCTAssertEqual([boss.critRateMilli, boss.critDmgMilli], [50, 1500])
        // In a strike: a normal enemy only crits on a natural maximum.
        let resolver = StrikeResolver(balance: balance)
        let enemy = try make("enemy.ash_wraith").stats
        let hero = StatModifierStack(database: database, balance: balance).hero(try makeRun()).combatStats
        let t = resolver.resolve(StrikeInput(attacker: .enemy, value: 3), attacker: enemy, defender: hero,
                                 state: StrikeState(defenderHP: 100, attackerHP: 38, attackerMaxHP: 38),
                                 draws: StrikeDraws(hit: 0, crit: 0, counter: 0.99))
        XCTAssertEqual(t.critChance, 0)
        XCTAssertFalse(t.crit)
    }

    // MARK: UT-ENM-05: every enemy has at least one die

    func test_UT_ENM_05_atLeastOneDie() throws {
        for def in database.ready(.enemy) where def.enemyData?.stages.contains(stage) == true {
            for kind: CombatState.Encounter in [.normal, .champion] {
                let b = try make(def.id, kind)
                XCTAssertFalse(b.dice.isEmpty, "\(def.id)")
                XCTAssertTrue(b.dice.allSatisfy { database[$0]?.dieData != nil })
            }
        }
        for def in database.ready(.boss) {
            XCTAssertGreaterThanOrEqual(try make(def.id, .boss).dice.count, balance.caps.enemyDiceMin, "\(def.id)")
        }
        XCTAssertGreaterThanOrEqual(try make(nil, .shadow).dice.count, balance.caps.enemyDiceMin)
        // In the fight: temporary iid's 1…n, unique.
        var run = try makeRun()
        try factory.start(&run, enemy: "enemy.mourning_wolf", encounter: .champion)
        XCTAssertEqual(run.combat?.enemy.dice.map(\.iid), [1, 2, 3])
        XCTAssertEqual(run.combat?.encounter, .champion)
        XCTAssertEqual(run.combat?.invariantViolations(heroHP: run.hero.hp), [])
    }

    // MARK: UT-ENM-06: stats frozen at the start (R-4)

    func test_UT_ENM_06_frozenAtStart() throws {
        var run = try makeRun()
        run.floor = 4
        try factory.start(&run, enemy: "enemy.chain_knight")
        let frozen = try XCTUnwrap(run.combat)
        XCTAssertEqual([frozen.enemySide.stats.maxHP, frozen.enemySide.stats.atkMilli], [100, 7250])
        XCTAssertEqual(frozen.enemy.hp, 100)
        // A later floor or new content values do not change a running fight.
        run.floor = 7
        XCTAssertEqual(run.combat, frozen)
        // Whole numbers survive a save round trip byte for byte.
        let data = try JSONValue.encode(run.combat).canonicalString()
        let back = try JSONValue.parse(data).decode(CombatState.self)
        XCTAssertEqual(back, frozen)
        XCTAssertEqual(try JSONValue.encode(back).canonicalString(), data)
        // The probe scenario on floor 1 is unchanged by the factory (DT-09/DT-10 stay valid).
        let probe = try CombatScenario.probe(seed: try XCTUnwrap(RunSeed(code: "7ZK3-M9QW-1XHT-R")), database: database, balance: balance)
        XCTAssertEqual(probe.combat?.enemySide.stats, try make("enemy.chain_knight").stats)
    }

    // MARK: UT-ENM-07: statuses (Schroei, Ketenvloek; F4-14, F4-26, F4-29, F4-30)

    func test_UT_ENM_07_statuses() throws {
        let system = StatusSystem(balance: balance)
        // Schroei: 3 stacks × 2 × 1,45 (floor 4) = 8,7 → 9.
        XCTAssertEqual(try system.scorchDamage(stacks: 3, floor: 4), 9)
        XCTAssertEqual(try system.scorchDamage(stacks: 1, floor: 1), 2)
        var run = try makeRun()
        try factory.start(&run, enemy: "enemy.chain_knight")
        run.combat?.hero.statuses = [StatusInstance(status: "scorch", stacks: 3, roundsLeft: 2)]
        run.combat?.hero.heldShield = 4
        run.combat?.hero.shield = 50
        let hp = run.hero.hp
        let ticks = try system.roundStart(&run)
        // 6 damage, the held shield takes 4, the round shield nothing; Def is ignored.
        XCTAssertEqual(ticks, [StatusTick(side: .hero, status: "scorch", stacks: 3, damage: 6, absorbed: 4, hpLeft: hp - 2)])
        XCTAssertEqual(run.hero.hp, hp - 2)
        XCTAssertEqual(run.combat?.hero.heldShield, 0)
        XCTAssertEqual(run.combat?.hero.shield, 50)
        // Schroei can kill.
        run.hero.hp = 3
        _ = try system.roundStart(&run)
        XCTAssertEqual(run.hero.hp, 0)

        // Ketenvloek via trait.chill: Speed −0,2 while it lasts; it does not stack (F4-26).
        var chill = try makeRun()
        try factory.start(&chill, enemy: "enemy.chain_knight")
        chill.combat?.enemy.traits = ["trait.chill"]
        let resolver = EffectResolver(database: database, balance: balance)
        for _ in 0..<2 { _ = try resolver.fire(EffectContext(TriggerEvent("onHit"), actor: .enemy), &chill) }
        XCTAssertEqual(chill.combat?.hero.statuses, [StatusInstance(status: "curse_slow", stacks: 1, roundsLeft: 2)])
        let mods = system.modifiers(of: .hero, chill)
        let stack = StatModifierStack(database: database, balance: balance)
        let speed = stack.effective(try XCTUnwrap(chill.combat).hero.stats, modifiers: mods).speedMilli
        XCTAssertEqual(speed, 800)
        XCTAssertEqual(system.modifiers(of: .enemy, chill), [])
        // Countdown at round end: 2 rounds, then gone; a one-round modifier goes, a fight-long one stays.
        chill.combat?.hero.modifiers = [TimedModifier(source: EffectSource("die.thorn"), stat: "counter", mode: .flat, amountMilli: 50, roundsLeft: 1),
                                        TimedModifier(source: EffectSource("relic.cup_moss"), stat: "regen", mode: .flat, amountMilli: 1000, roundsLeft: nil)]
        system.roundEnd(&chill)
        XCTAssertEqual(chill.combat?.hero.statuses.map(\.roundsLeft), [1])
        XCTAssertEqual(chill.combat?.hero.modifiers.map(\.source.id), ["relic.cup_moss"])
        system.roundEnd(&chill)
        XCTAssertEqual(chill.combat?.hero.statuses, [])
        XCTAssertEqual(system.modifiers(of: .hero, chill), [])
        // End of the fight: Schroei and Ketenvloek expire.
        chill.combat?.enemySide.statuses = [StatusInstance(status: "scorch", stacks: 1, roundsLeft: 2)]
        chill.combat?.hero.statuses = [StatusInstance(status: "curse_slow", stacks: 1, roundsLeft: 2)]
        system.combatEnd(&chill)
        XCTAssertEqual(chill.combat?.hero.statuses, [])
        XCTAssertEqual(chill.combat?.enemySide.statuses, [])
    }
}
