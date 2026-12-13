import Foundation
import XCTest
@testable import CinderCore

/// Fase 6 (F6-1, F6-2): one test per item made ready, pinning its effect (UT-ITM-01..16). Relics and the pet come from
/// the profile (`metaSnapshot`, Fase 7) and unique gear from an unlock that is also Fase 7, so the tests put them in
/// the snapshot or the gear slots themselves.
final class ItemEffectTests: XCTestCase {
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .core).database,
                                                                        try! BalanceConfig.load(profile: .core))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }
    var resolver: EffectResolver { EffectResolver(database: db, balance: balance) }
    var stack: StatModifierStack { StatModifierStack(database: db, balance: balance) }

    func newRun(relics: [ContentID] = [], pet: ContentID? = nil, gear: [GearSlot: ContentID] = [:], seed: UInt64 = 0x6_0001) throws -> RunState {
        var meta = MetaLoadout.empty
        meta.relics = relics.map { RelicLoadoutEntry(defID: $0, stars: 1) }
        meta.pet = pet.map { .init(defID: $0, level: 1) }
        var run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .core,
                                        stage: "stage.gravefields", meta: meta, database: db, balance: balance)
        for (slot, id) in gear { run.hero.gear[slot.rawValue] = GearInstance(defID: id, rarity: .legendary) }
        return run
    }

    func fight(_ run: inout RunState) throws {
        try CombatScenario.start(&run, enemy: "enemy.chain_knight", encounter: .normal, database: db, balance: balance)
    }

    func hero(_ run: RunState) -> CombatStats { stack.hero(run).combatStats }

    // MARK: UT-ITM-01: the passive stat relics

    func test_UT_ITM_01_statRelicsAddTheirStat() throws {
        let base = hero(try newRun())
        XCTAssertEqual(hero(try newRun(relics: ["relic.iron_seal"])).defMilli - base.defMilli, 2_000)   // +2 Def since F6-10 (was +3)
        XCTAssertEqual(hero(try newRun(relics: ["relic.mist_seal"])).evasionMilli - base.evasionMilli, 50)
        XCTAssertEqual(hero(try newRun(relics: ["relic.wolf_fang"])).critRateMilli - base.critRateMilli, 60)
        XCTAssertEqual(hero(try newRun(relics: ["relic.cup_blood"])).lifestealMilli - base.lifestealMilli, 40)
        let crown = hero(try newRun(relics: ["relic.ember_crown"])).atkMilli
        XCTAssertEqual(Double(crown), (Double(base.atkMilli) * 1.06).rounded(), accuracy: 1, "+6 % ATK")
    }

    // MARK: UT-ITM-02/03: a floor completed at the Poort

    func test_UT_ITM_02_pilgrimCupHealsOnTopOfTheGate() throws {
        var run = try newRun(relics: ["relic.cup_pilgrim"])
        let maxHP = hero(run).maxHP
        run.hero.hp = 10
        _ = try RunTriggers(database: db, balance: balance).floorCompleted(&run)
        XCTAssertEqual(run.hero.hp, 10 + Int((Double(maxHP) * 0.2).rounded()))
    }

    func test_UT_ITM_03_pilgrimSolesGiveAnEngravingToken() throws {
        var run = try newRun(gear: [.boots: "gear.boots.pilgrim_soles"])
        let before = run.hero.engravingTokens
        _ = try RunTriggers(database: db, balance: balance).floorCompleted(&run)
        XCTAssertEqual(run.hero.engravingTokens, before + 1)
    }

    // MARK: UT-ITM-04: Rouwlaarzen — Kill Recovery ×2 from floor 7

    func test_UT_ITM_04_lastMarchDoublesKillRecoveryFromFloorSeven() throws {
        for (floor, active) in [(6, false), (7, true), (10, true)] {
            var run = try newRun(gear: [.boots: "gear.boots.last_march"])
            run.floor = floor
            try fight(&run)
            let mods = try resolver.activePassives(of: .hero, &run)
            let kr = mods.filter { $0.stat == StatKey.killRecovery.rawValue && $0.source.id == "gear.boots.last_march" }
            XCTAssertEqual(kr.count, active ? 1 : 0, "floor \(floor)")
            if active { XCTAssertEqual(kr.first?.amountMilli, 1_000, "+100 % = ×2") }
        }
    }

    // MARK: UT-ITM-05: Dobbelaarshandschoenen — the lowest strike die +1

    func test_UT_ITM_05_diceGlovesRaiseTheLowestStrikeDie() throws {
        let def = try XCTUnwrap(db["gear.gloves.dice_gloves"])
        let mods = try DiceModifier.from(def, owner: .hero, trigger: "onCombatRoll", ruleset: .core, balance: balance)
        XCTAssertEqual(mods.count, 1)
        XCTAssertEqual(mods.first?.operation, .add(1))
        XCTAssertEqual(mods.first?.target, .lowest)
    }

    // MARK: UT-ITM-06: Kaarsmot

    func test_UT_ITM_06_candleMothHealsOnOnesAndWithItsAbility() throws {
        var run = try newRun(pet: "pet.candle_moth")
        run.hero.hp = 40
        try fight(&run)
        var healed = 0
        for _ in 0..<5 {
            let r = try resolver.fire(EffectContext(TriggerEvent("onFaceRolled", param: "1"), actor: .hero, value: 1), &run)
            healed += r.fired.filter { $0.effect == "heal" && $0.detail != "budget used up" }.count
        }
        XCTAssertEqual(run.hero.hp, 43, "+1 per rolled 1, max 3 per round")
        XCTAssertEqual(healed, 3)
        _ = try resolver.fire(EffectContext(TriggerEvent("onFaceRolled", param: "2"), actor: .hero, value: 2), &run)
        XCTAssertEqual(run.hero.hp, 43, "a 2 heals nothing")
        let ability = try XCTUnwrap(resolver.abilityListener(run))
        XCTAssertEqual(ability.spec.trigger, "onRoundEnd")
        XCTAssertNotNil(ability.spec.effect["healPct"])
    }

    // MARK: UT-ITM-07/08/09: the start and the Bouwveld

    func test_UT_ITM_07_deepCupAddsPotionCapacity() throws {
        XCTAssertEqual(try newRun(relics: ["relic.cup_deep"]).hero.potionCapacity, try newRun().hero.potionCapacity + 1)
    }

    func test_UT_ITM_08_chainLinkStartsWithTheFloorFourSlot() throws {
        var run = try newRun(relics: ["relic.chain_link"])
        let plain = try newRun()
        XCTAssertEqual(run.hero.combatSlots, plain.hero.combatSlots + 1)
        let loadout = DiceLoadout(database: db, balance: balance)
        let growth = balance.structure.combatSlotGrowthFloors.sorted()
        run.floor = growth[0]
        XCTAssertEqual(loadout.applySlotGrowth(in: &run), 0, "the floor-4 growth is already there")
        run.floor = growth[1]
        XCTAssertEqual(loadout.applySlotGrowth(in: &run), 1)
        XCTAssertEqual(run.hero.combatSlots, loadout.combatSlots(onFloor: growth[1]), "the maximum stays the same")
    }

    func test_UT_ITM_09_buildersEyePlacesOneMoreBeacon() throws {
        var plain = try newRun()
        var eye = try newRun(relics: ["relic.builder_eye"])
        // The board is laid at `beginRun`; a plain ring of 24 is enough for the beacon walk.
        let ring = BoardState(tiles: Array(repeating: "tile.empty", count: 24), position: 0, beacons: [], shadows: [])
        plain.board = ring; eye.board = ring
        let a = try MinigameRules.buildBeacons(on: 0, &plain, database: db, balance: balance)
        let b = try MinigameRules.buildBeacons(on: 0, &eye, database: db, balance: balance)
        XCTAssertEqual(a.roll, b.roll, "same seed, same roll")
        XCTAssertEqual(b.placed.count, min(a.placed.count + 1, balance.caps.beaconsMax))
    }

    // MARK: UT-ITM-10: Waakschild

    func test_UT_ITM_10_vigilShieldShieldsTheNextRoundAfterARoundWithoutDamage() throws {
        for damage in [0, 5] {
            var run = try newRun(gear: [.shield: "gear.shield.vigil_shield"])
            try fight(&run)
            run.combat!.round = 2
            run.combat!.hero.counters.damageTakenThisRound = damage
            _ = try resolver.fire(EffectContext(TriggerEvent("onRoundEnd")), &run)
            XCTAssertEqual(run.combat!.hero.shield, 0, "not in this round")
            _ = try resolver.runScheduled(round: 3, &run)
            XCTAssertEqual(run.combat!.hero.shield, damage == 0 ? 4 : 0, "damage \(damage)")
        }
    }

    // MARK: UT-ITM-11/12: Klokhamer and Zuigersgreep in the StrikeResolver

    func test_UT_ITM_11_ignoreDefSkipsDef() {
        let r = StrikeResolver(balance: balance)
        let a = CombatStats(maxHP: 100, atkMilli: 20_000)
        let d = CombatStats(maxHP: 100, atkMilli: 0, defMilli: 4_000)
        let state = StrikeState(defenderHP: 100, defenderShield: 0, attackerHP: 50, attackerMaxHP: 100, attackerHealedThisRound: 0)
        let draws = StrikeDraws(hit: 0, crit: 1, counter: 1)
        var input = StrikeInput(attacker: .hero, value: 6)
        let withDef = r.resolve(input, attacker: a, defender: d, state: state, draws: draws)
        input.apply([.ignoreDef], atk: 20)
        let without = r.resolve(input, attacker: a, defender: d, state: state, draws: draws)
        XCTAssertEqual(without.def, 0)
        XCTAssertGreaterThan(without.rounded, withDef.rounded)
    }

    func test_UT_ITM_12_leechGripDoublesLifestealOnANaturalCrit() {
        let r = StrikeResolver(balance: balance)
        let a = CombatStats(maxHP: 200, atkMilli: 20_000, lifestealMilli: 100)
        let d = CombatStats(maxHP: 200, atkMilli: 0)
        let state = StrikeState(defenderHP: 200, defenderShield: 0, attackerHP: 10, attackerMaxHP: 200, attackerHealedThisRound: 0)
        let draws = StrikeDraws(hit: 0, crit: 1, counter: 1)
        for natural in [true, false] {
            var plain = StrikeInput(attacker: .hero, value: 6, isNaturalMax: natural, naturalMax: 6)
            var grip = plain
            grip.apply([.naturalCritLifesteal(mult: 2)], atk: 20)
            plain.apply([], atk: 20)
            let p = r.resolve(plain, attacker: a, defender: d, state: state, draws: draws)
            let g = r.resolve(grip, attacker: a, defender: d, state: state, draws: draws)
            if natural {
                XCTAssertEqual(g.lifestealHeal, Int((Double(g.hpDamage) * 0.2).rounded()), "×2 on a natural crit")
                XCTAssertGreaterThan(g.lifestealHeal, p.lifestealHeal)
            } else {
                XCTAssertEqual(g.lifestealHeal, p.lifestealHeal, "no natural crit: unchanged")
            }
        }
    }

    func test_UT_ITM_13_bellHammerAndLeechGripGiveTheirStrikeEffects() throws {
        var run = try newRun(gear: [.weapon: "gear.weapon.bell_hammer", .gloves: "gear.gloves.leech_grip"])
        try fight(&run)
        let strike = EffectContext(TriggerEvent("onStrike", slot: 0), actor: .hero, value: 3)
        // No rite yet: only the Zuigersgreep answers.
        var r = try resolver.fire(strike, &run)
        XCTAssertFalse(r.strike.contains { $0.effect == .ignoreDef })
        XCTAssertTrue(r.strike.contains { $0.effect == .naturalCritLifesteal(mult: 2) })
        // A triple: the Klokhamer too.
        run.combat!.lastRolls.hero = SavedRoll(roll: RollResult(context: .combat, side: .hero, dice: [], fist: nil),
                                               rite: SavedRite(id: "combo.triple", scoring: [], filledGap: nil), valueSlots: [])
        r = try resolver.fire(strike, &run)
        XCTAssertTrue(r.strike.contains { $0.effect == .ignoreDef })
    }

    // MARK: UT-ITM-14: Tweelingdolk

    func test_UT_ITM_14_twinDaggerMakesTheNextFightKeen() throws {
        var run = try newRun(gear: [.weapon: "gear.weapon.twin_dagger"])
        let events = try RunTriggers(database: db, balance: balance).fire("onDouble", movementRoll: [3, 3], &run)
        XCTAssertFalse(events.isEmpty)
        XCTAssertEqual(run.hero.statuses.map(\.status), ["keen"])
        _ = try RunTriggers(database: db, balance: balance).fire("onDouble", movementRoll: [4, 4], &run)
        XCTAssertEqual(run.hero.statuses.count, 1, "never stacks")
        try fight(&run)
        XCTAssertTrue(run.hero.statuses.isEmpty, "used by this fight")
        let keen = run.combat!.hero.modifiers.filter { $0.source.id == StatusSystem.keenSource }
        XCTAssertEqual(keen.map(\.amountMilli), [150])
        XCTAssertEqual(keen.first?.stat, StatKey.critRate.rawValue)
        XCTAssertNil(keen.first?.roundsLeft, "the whole fight")
        // The next fight has no keen any more.
        var next = run
        next.combat = nil
        try fight(&next)
        XCTAssertTrue(next.combat!.hero.modifiers.filter { $0.source.id == StatusSystem.keenSource }.isEmpty)
    }

    // MARK: UT-ITM-15/16: Torenschild and Kliefschild (issue #55)

    func test_UT_ITM_15_towerShieldGivesMoreShieldFromShieldFaces() throws {
        for (tower, mult) in [(false, 1.0), (true, 1.5)] {
            var run = try newRun(gear: tower ? [.shield: "gear.shield.vigil_shield"] : [:])
            try fight(&run)
            XCTAssertEqual(ItemRules(database: db, balance: balance).shieldFaceMult(run), mult)
            let face = try XCTUnwrap(db["face.shield"])
            let entry = try XCTUnwrap(face.allEffects.first)
            let l = EffectListener(source: EffectSource(face.id, iid: run.hero.dice[0].iid), kind: .face, owner: .hero,
                                   effectIndex: 0, path: entry.path, spec: entry.spec, scale: 1, slot: 0)
            let name = try XCTUnwrap(entry.spec.effectName)
            _ = try resolver.execute(name, entry.spec.effect[name] ?? .null, l, face, EffectContext(TriggerEvent("onFaceRolled"), value: 4), &run)
            let expected = Int((4 * balance.combat.shieldFaceMultiplier * mult).rounded(.toNearestOrAwayFromZero))
            XCTAssertEqual(run.combat!.hero.shield, expected, "tower \(tower)")
        }
    }

    func test_UT_ITM_16_cleaverShieldCountersWithTheHighestDie() throws {
        let plain = try newRun()
        let cleaver = try newRun(gear: [.shield: "gearBase.cleaver_shield"])
        let rules = ItemRules(database: db, balance: balance)
        XCTAssertFalse(rules.countersUseHighestDie(plain))
        XCTAssertTrue(rules.countersUseHighestDie(cleaver))
        let r = StrikeResolver(balance: balance)
        XCTAssertEqual(r.counterValue([2, 6, 4], highest: true), 6)
        XCTAssertEqual(r.counterValue([2, 6, 4]), 2)
        // Archetype: Counter strong, Def weak; Torenschild: Def strong, Speed weak.
        XCTAssertEqual(db["gearBase.cleaver_shield"]?.gearBaseData?.archetype?.strong, "counter")
        XCTAssertEqual(db["gearBase.tower"]?.gearBaseData?.archetype?.weak, "speed")
    }

    // MARK: Every Fase 6 item is ready and valid

    func test_UT_ITM_00_everyFase6ItemIsReady() {
        let ids: [ContentID] = ["relic.ember_crown", "relic.iron_seal", "relic.mist_seal", "relic.wolf_fang", "relic.cup_blood",
                                "relic.cup_pilgrim", "relic.cup_deep", "relic.builder_eye", "relic.chain_link",
                                "gear.boots.last_march", "gear.boots.pilgrim_soles", "gear.gloves.dice_gloves",
                                "gear.gloves.leech_grip", "gear.shield.vigil_shield", "gear.weapon.bell_hammer",
                                "gear.weapon.twin_dagger", "gearBase.tower", "gearBase.cleaver_shield", "pet.candle_moth"]
        for id in ids { XCTAssertEqual(db[id]?.isReady, true, "\(id)") }
    }
}
