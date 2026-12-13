import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 3: StatModifierStack, StatBreakdown and CapPolicy (UT-STAT-01..06; TECH §5.3, BALANCING §2–§4).
final class StatStackTests: XCTestCase {
    var database: ContentDatabase!
    var balance: BalanceConfig!
    var stack: StatModifierStack { StatModifierStack(database: database, balance: balance) }

    override func setUpWithError() throws {
        database = try PackLoader.load(profile: .expanded).database
        balance = try BalanceConfig.load(profile: .expanded)
    }

    func makeRun(meta: MetaLoadout = .empty, ruleset: Ruleset = .expanded) throws -> RunState {
        try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: SaveSchemaTests.seed, ruleset: ruleset,
                              stage: "stage.gravefields", meta: meta, database: database, balance: balance)
    }

    func assertClose(_ a: Double, _ b: Double, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a, b, accuracy: 1e-9, message, file: file, line: line)
    }

    // MARK: UT-STAT-01: base values and layer order

    func test_UT_STAT_01_baseValuesAndOrder() throws {
        let b = stack.hero(try makeRun())
        // Without anything equipped the stats are exactly BALANCING §2.
        XCTAssertEqual(b.combatStats, CombatStats(maxHP: 120, atkMilli: 10_000, defMilli: 1000, accuracyMilli: 0, speedMilli: 1000,
                                                  critRateMilli: 50, critDmgMilli: 1500, evasionMilli: 30, lifestealMilli: 0,
                                                  regenMilli: 0, counterMilli: 0, killRecoveryMilli: 0, critRange: 0))
        XCTAssertEqual(b.lines.map(\.stat), StatKey.allCases)
        XCTAssertTrue(b.lines.allSatisfy { $0.contributions.isEmpty })

        // With every layer present, the explanation follows TECH §5.3.
        var meta = MetaLoadout.empty
        meta.training = ["atk": 5]
        meta.relics = [RelicLoadoutEntry(defID: "relic.cup_moss", stars: 1)]
        meta.pet = .init(defID: "pet.ash_raven", level: 1)
        var r = try makeRun(meta: meta)
        r.hero.gear["weapon"] = GearInstance(defID: "gearBase.axe", rarity: .common, lines: [GearLine(stat: "atk", amountMilli: 3000)])
        r.hero.blessings = ["bless.sun", "bless.stone"]
        r.hero.statGainsMilli = ["atk": 1000, "critRate": 10]
        let full = stack.hero(r)
        let atkLayers = full.line(.atk).contributions.map(\.layer)
        XCTAssertEqual(atkLayers, [.archetype, .meta, .gear, .blessings, .runGains])
        XCTAssertEqual(atkLayers, atkLayers.sorted())
        XCTAssertEqual(full.line(.critRate).contributions.map(\.layer), [.runGains, .pet])
        XCTAssertEqual(full.line(.regen).contributions.map(\.source), ["relic.cup_moss"])
        XCTAssertEqual(full.line(.def).contributions.map(\.source), ["bless.stone"])
        // The same input always gives the same breakdown.
        XCTAssertEqual(stack.hero(r), full)
    }

    // MARK: UT-STAT-02: (b + Σplat) × (1 + Σpct) × Πmul

    func test_UT_STAT_02_formula() throws {
        var meta = MetaLoadout.empty
        meta.training = ["atk": 5, "maxHP": 2, "def": 4, "accuracy": 3, "critRate": 2]
        var r = try makeRun(meta: meta)
        r.hero.gear["weapon"] = GearInstance(defID: "gearBase.axe", rarity: .common, lines: [GearLine(stat: "atk", amountMilli: 3000)])
        r.hero.blessings = ["bless.sun", "bless.stone"]
        let b = stack.hero(r)
        // ATK: (10 + 3 line) × (1 + 0.10 training + 0.08 sun) × 1.2 axe.
        assertClose(b.line(.atk).raw, (10 + 3) * (1 + 0.10 + 0.08) * 1.2)
        XCTAssertEqual(b.combatStats.atkMilli, 18_408)
        // Max HP: 120 × (1 + 0.06) = 127.2 → 127 HP.
        XCTAssertEqual(b.combatStats.maxHP, 127)
        // Def: 1 + 2 (training 4 × 0.5) + 3 (stone); accuracy 0 + 3; crit 0.05 + 0.01.
        XCTAssertEqual(b.combatStats.defMilli, 6000)
        XCTAssertEqual(b.combatStats.accuracyMilli, 3000)
        XCTAssertEqual(b.combatStats.critRateMilli, 60)
        // Axe: speed is the weak stat, ×0.8.
        XCTAssertEqual(b.combatStats.speedMilli, 800)
        XCTAssertEqual(b.line(.speed).contributions, [StatContribution(layer: .archetype, source: "gearBase.axe", kind: .mul, amount: 0.8)])

        // Pure Run: no training.
        var pure = Ruleset.expanded
        pure.pureRun = true
        var p = try makeRun(meta: meta)
        p.ruleset = pure
        XCTAssertEqual(stack.hero(p).combatStats.atkMilli, 10_000)
        XCTAssertEqual(stack.hero(p).combatStats.maxHP, 120)
    }

    /// Max HP rounds half away from zero; the rest is kept in thousandths (R-2).
    func test_UT_STAT_02_rounding() throws {
        var meta = MetaLoadout.empty
        meta.pet = .init(defID: "pet.grave_hound", level: 1) // +5 % max HP: 126.0
        var r = try makeRun(meta: meta)
        XCTAssertEqual(stack.hero(r).combatStats.maxHP, 126)
        r.hero.statGainsMilli = ["maxHP": 500, "speed": 55] // 120.5 × 1.05 = 126.525 → 127; speed 1.055
        XCTAssertEqual(stack.hero(r).combatStats.maxHP, 127)
        XCTAssertEqual(stack.hero(r).combatStats.speedMilli, 1055)
    }

    // MARK: UT-STAT-03: floors and caps only through CapPolicy

    func test_UT_STAT_03_floorsAndCaps() throws {
        var r = try makeRun()
        r.hero.statGainsMilli = ["critRate": 900, "critDmg": 5000, "evasion": -500, "atk": -50_000, "maxHP": -500_000,
                                 "speed": 3000, "lifesteal": 1000, "counter": 1000, "killRecovery": 1000, "regen": -3000]
        let b = stack.hero(r)
        let c = balance.caps
        XCTAssertEqual(b.value(.critRate), c.critRate); XCTAssertEqual(b.line(.critRate).bound, .cap)
        XCTAssertEqual(b.value(.critDmg), c.critDmg); XCTAssertEqual(b.line(.critDmg).bound, .cap)
        XCTAssertEqual(b.value(.speed), c.speedMax)
        XCTAssertEqual(b.value(.lifesteal), c.lifesteal)
        XCTAssertEqual(b.value(.counter), c.counter)
        XCTAssertEqual(b.value(.killRecovery), c.killRecovery)
        XCTAssertEqual(b.value(.evasion), 0); XCTAssertEqual(b.line(.evasion).bound, .floor)
        XCTAssertEqual(b.value(.atk), 1); XCTAssertEqual(b.line(.atk).bound, .floor)
        XCTAssertEqual(b.value(.maxHP), 1)
        XCTAssertEqual(b.value(.regen), 0)
        XCTAssertNil(b.line(.def).bound)
        // The raw value is kept for the explanation.
        assertClose(b.line(.critRate).raw, 0.95)

        // Hammer: accuracy −10 on a base of 0 stops at the floor 0.
        r = try makeRun()
        r.hero.gear["weapon"] = GearInstance(defID: "gearBase.hammer", rarity: .common)
        let hammer = stack.hero(r)
        XCTAssertEqual(hammer.value(.accuracy), 0)
        XCTAssertEqual(hammer.line(.accuracy).bound, .floor)
        assertClose(hammer.line(.accuracy).raw, -10)

        // CapPolicy is the one place: every stat clamps there and gives the same result as the stack.
        let policy = CapPolicy(balance)
        for stat in StatKey.allCases {
            XCTAssertEqual(policy.clamp(stat, b.line(stat).raw).0, b.value(stat), "\(stat)")
        }
        XCTAssertEqual(policy.clamp(.def, -3).0, 0)
        XCTAssertEqual(policy.clamp(.speed, 0.1).0, c.speedMin)
        XCTAssertEqual(policy.clamp(.critDmg, 0.5).0, 1)
    }

    // MARK: UT-STAT-04: archetype ×1.2 / ×0.8 (HP and Evasion ×1.1 / ×0.9)

    func test_UT_STAT_04_archetype() throws {
        let g = balance.gear
        XCTAssertEqual([g.archetypeStrong, g.archetypeWeak, g.archetypeHPEvaStrong, g.archetypeHPEvaWeak], [1.2, 0.8, 1.1, 0.9])

        var r = try makeRun()
        r.hero.gear["weapon"] = GearInstance(defID: "gearBase.hammer", rarity: .common)
        XCTAssertEqual(stack.hero(r).combatStats.atkMilli, 12_000)

        // Dagger: ATK ×0.8 and crit range +1 (a passive effect of the base).
        r.hero.gear["weapon"] = GearInstance(defID: "gearBase.dagger", rarity: .common)
        let dagger = stack.hero(r)
        XCTAssertEqual(dagger.combatStats.atkMilli, 8000)
        XCTAssertEqual(dagger.combatStats.critRange, 1)
        XCTAssertEqual(dagger.critRange.map(\.source), ["gearBase.dagger"])

        // A named piece takes the archetype and the effects of its base, then its own.
        r.hero.gear["weapon"] = GearInstance(defID: "gear.weapon.toll_crown_sword", rarity: .legendary)
        let named = stack.hero(r)
        let base = try XCTUnwrap(database["gear.weapon.toll_crown_sword"]?.gearData?.base)
        let archetype = database[base]?.gearBaseData?.archetype
        let expected = [archetype?.strong, archetype?.weak].compactMap { $0 }.compactMap(StatKey.init(rawValue:))
        XCTAssertEqual(StatKey.allCases.filter { s in named.line(s).contributions.contains { $0.layer == .archetype } }, expected)
        // Its strike effect is not a stat effect: it neither counts nor is listed.
        XCTAssertEqual(named.skipped, [])

        // HP and Evasion use their own factors (no ready base has them yet: checked on the rule itself).
        XCTAssertEqual(stack.archetypeFactor(.maxHP, strong: true), 1.1)
        XCTAssertEqual(stack.archetypeFactor(.evasion, strong: false), 0.9)
        XCTAssertEqual(stack.archetypeFactor(.speed, strong: true), 1.2)
        XCTAssertEqual(stack.archetypeFactor(.atk, strong: false), 0.8)
    }

    // MARK: UT-STAT-05: relic stars, pets, blessings, Tekens; what does not count

    func test_UT_STAT_05_sources() throws {
        for (stars, regen, counter) in [(1, 2000, 120), (2, 3000, 180), (3, 4000, 240)] {
            var meta = MetaLoadout.empty
            meta.relics = [RelicLoadoutEntry(defID: "relic.cup_moss", stars: stars), RelicLoadoutEntry(defID: "relic.thorn_seal", stars: stars)]
            let s = stack.hero(try makeRun(meta: meta)).combatStats
            XCTAssertEqual(s.regenMilli, regen, "★\(stars)")
            XCTAssertEqual(s.counterMilli, counter, "★\(stars)")
        }

        var meta = MetaLoadout.empty
        meta.relics = [RelicLoadoutEntry(defID: "relic.mourning_crown", stars: 1), RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)]
        meta.pet = .init(defID: "pet.ash_raven", level: 1)
        var r = try makeRun(meta: meta)
        r.hero.blessings = ["bless.anvil", "bless.leech"]
        let b = stack.hero(r)
        XCTAssertEqual(b.combatStats.critRateMilli, 80, "Asraaf +3 %")
        // Conditional passives wait for the fight; triggered lines are not stats; stubs do not count.
        XCTAssertTrue(b.skipped.contains { $0.hasPrefix("relic.mourning_crown effects[0]: conditional") }, "\(b.skipped)")
        XCTAssertFalse(b.skipped.contains { $0.hasPrefix("relic.last_stand") }, "not a stat effect: not listed")
        XCTAssertFalse(b.skipped.contains { $0.hasPrefix("bless.anvil") })
        if database["bless.leech"].map({ !$0.isReady }) ?? false {
            XCTAssertTrue(b.skipped.contains("bless.leech: stub"), "\(b.skipped)")
        }
        XCTAssertEqual(b.line(.atk).contributions, [])

        // An unknown ID is reported, not fatal.
        r.hero.upgrades = ["upgrade.nope"]
        XCTAssertTrue(stack.hero(r).skipped.contains("upgrade.nope: unknown content"))
    }

    // MARK: UT-STAT-06: StatBreakdown, enemy stack, timed modifiers

    func test_UT_STAT_06_enemyAndModifiers() throws {
        // The Rouwwolf has 54 HP since F5-134 (issue #19; it was 42).
        let wolf = try XCTUnwrap(database["enemy.mourning_wolf"]?.enemyData)
        let e = stack.enemy(base: wolf.stats, traits: wolf.traits, ruleset: .expanded)
        XCTAssertEqual(e.combatStats, CombatStats(maxHP: 54, atkMilli: 6000, defMilli: 0, speedMilli: 1300,
                                                  critRateMilli: Milli.from(balance.enemy.critRate), critDmgMilli: Milli.from(balance.enemy.critDmg),
                                                  evasionMilli: 50, critRange: 1))
        let crawler = try XCTUnwrap(database["enemy.grave_crawler"]?.enemyData)
        let c = stack.enemy(base: crawler.stats, traits: crawler.traits, ruleset: .expanded)
        XCTAssertEqual(c.combatStats.lifestealMilli, 150)
        XCTAssertEqual(c.line(.lifesteal).contributions.map(\.layer), [.enemyTraits])
        let riposte = stack.enemy(base: crawler.stats, traits: ["trait.riposte", "trait.regenerate"], ruleset: .expanded).combatStats
        XCTAssertEqual(riposte.counterMilli, 250)
        XCTAssertEqual(riposte.regenMilli, 4000)

        // Timed modifiers on top of the frozen stats (F4-52), then the caps again.
        let frozen = stack.hero(try makeRun()).combatStats
        XCTAssertEqual(stack.effective(frozen, modifiers: []), frozen)
        let slow = TimedModifier(source: EffectSource("trait.chill"), stat: "speed", mode: .flat, amountMilli: -200, roundsLeft: 2)
        let rage = TimedModifier(source: EffectSource("bless.x"), stat: "atk", mode: .pct, amountMilli: 500, roundsLeft: nil)
        let double = TimedModifier(source: EffectSource("boss.x"), stat: "atk", mode: .mul, amountMilli: 2000, roundsLeft: 1)
        let fast = TimedModifier(source: EffectSource("x"), stat: "speed", mode: .flat, amountMilli: 5000, roundsLeft: 1)
        let eff = stack.effective(frozen, modifiers: [slow, rage, double])
        XCTAssertEqual(eff.speedMilli, 800)
        XCTAssertEqual(eff.atkMilli, 30_000) // 10 × 1.5 × 2
        XCTAssertEqual(eff.critRange, frozen.critRange)
        XCTAssertEqual(stack.effective(frozen, modifiers: [fast]).speedMilli, Milli.from(balance.caps.speedMax))
        // The order of the modifiers does not change the result.
        XCTAssertEqual(stack.effective(frozen, modifiers: [double, slow, rage]), eff)
    }

    /// The scenario builder now takes both sides from the stack.
    func test_scenarioUsesTheStack() throws {
        var r = try makeRun()
        r.hero.blessings = ["bless.stone"]
        try CombatScenario.start(&r, enemy: "enemy.grave_crawler", database: database, balance: balance)
        XCTAssertEqual(r.combat?.hero.stats.defMilli, 4000)
        XCTAssertEqual(r.combat?.enemySide.stats.lifestealMilli, 150)
    }
}
