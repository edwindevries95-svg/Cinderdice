import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 4: EffectResolver, conditions and resource budgets (UT-EFF-01..17, UT-BUD-03, 04, 06; TECH §6,
/// BALANCING §12). Every test uses real content of the expanded profile; effects that no ready record carries yet
/// (heal, gainPotionCharge, gainEngravingToken, statUp, addEcho) are called through the handler with a real source.
final class EffectResolverTests: XCTestCase {
    var database: ContentDatabase!
    var balance: BalanceConfig!
    var resolver: EffectResolver { EffectResolver(database: database, balance: balance) }

    override func setUpWithError() throws {
        database = try PackLoader.load(profile: .expanded).database
        balance = try BalanceConfig.load(profile: .expanded)
    }

    // MARK: Helpers

    /// A probe fight (hero 60/120 HP) with optional meta, gear and enemy traits.
    func makeFight(relics: [RelicLoadoutEntry] = [], pet: ContentID? = nil, traits: [ContentID]? = nil,
                   encounter: CombatState.Encounter = .normal) throws -> RunState {
        var run = try RunFactory.newRun(runID: CombatScenario.runID, seed: try XCTUnwrap(RunSeed(code: "7ZK3-M9QW-1XHT-R")),
                                        ruleset: .expanded, stage: "stage.gravefields", meta: {
                                            var m = MetaLoadout.empty
                                            m.relics = relics
                                            m.pet = pet.map { .init(defID: $0, level: 1) }
                                            return m
                                        }(), database: database, balance: balance)
        run.hero.hp = 60
        try CombatScenario.start(&run, enemy: "enemy.chain_knight", encounter: encounter, database: database, balance: balance)
        if let traits { run.combat?.enemy.traits = traits }
        return run
    }

    /// Puts `ids` in the first row slots, rolls the hero's dice and then fixes the final values and special faces.
    @discardableResult
    func setRoll(_ run: inout RunState, dice ids: [ContentID] = [], values: [Int], specials: [ContentID?] = []) throws -> SavedRoll {
        let rowIndices = run.hero.dice.indices.filter { run.hero.dice[$0].location.area == .row }
            .sorted { run.hero.dice[$0].location.index < run.hero.dice[$1].location.index }
        for (n, id) in ids.enumerated() { run.hero.dice[rowIndices[n]].defID = id }
        let ctx = CombatContext(database: database, balance: balance, ruleset: run.ruleset)
        var roll = try ctx.pipeline.rollHeroCombat(&run, environment: RollEnvironment(round: 1))
        for (i, v) in values.enumerated() where i < roll.dice.count { roll.dice[i].final = v }
        for (i, s) in specials.enumerated() where i < roll.dice.count { roll.dice[i].special = s }
        let saved = SavedRoll(ctx.detector.finish(roll))
        run.combat?.lastRolls.hero = saved
        return saved
    }

    func listener(_ id: ContentID, owner: RollSide = .hero, scale: Double = 1, iid: DieIID? = nil) throws -> (EffectListener, ContentDefinition) {
        let def = try XCTUnwrap(database[id])
        let spec = try XCTUnwrap(def.allEffects.first).spec
        return (EffectListener(source: EffectSource(id, iid: iid), kind: .relic, owner: owner, effectIndex: 0,
                               path: "effects[0]", spec: spec, scale: scale, slot: nil), def)
    }

    func dieIID(_ run: RunState, _ id: ContentID) throws -> DieIID { try XCTUnwrap(run.hero.dice.first { $0.defID == id }).iid }

    // MARK: UT-EFF-01: every vocabulary effect has a handling (acceptance of step 4)

    func test_UT_EFF_01_everyEffectHasAHandling() throws {
        XCTAssertEqual(Set(EffectResolver.handling.keys), Set(Vocabulary.effects.keys))
        // Every effect in the content has one, in every profile.
        for profile in [RulesetProfile.core, .expanded, .lab] {
            let db = try PackLoader.load(profile: profile).database
            for def in db.definitions.values.sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
                for entry in def.allEffects {
                    guard let name = entry.spec.effectName else { continue }
                    XCTAssertNotNil(EffectResolver.handling[name], "\(def.id) \(entry.path) \(name)")
                }
            }
        }
        // A later-phase effect throws instead of guessing.
        var run = try makeFight()
        try setRoll(&run, dice: ["die.blood"], values: [3])
        XCTAssertThrowsError(try resolver.fire(EffectContext(TriggerEvent("onMovementRoll"), actor: .hero), &run)) { error in
            XCTAssertEqual(error as? EffectError, .notYet("teleport", phase: "Fase 5 (bord)"))
        }
        let (l, def) = try listener("trait.scorch", owner: .enemy)
        XCTAssertThrowsError(try resolver.execute("applyStatus", .object(["status": "burn"]), l, def,
                                                  EffectContext(TriggerEvent("onHit")), &run)) { error in
            XCTAssertEqual(error as? EffectError, .notYet("status burn", phase: "Fase 8"))
        }
    }

    // MARK: UT-EFF-02: listener order (F4-53)

    func test_UT_EFF_02_listenerOrder() throws {
        var run = try makeFight(relics: [RelicLoadoutEntry(defID: "relic.splinter_one", stars: 1),
                                         RelicLoadoutEntry(defID: "relic.cup_moss", stars: 1)],
                                pet: "pet.ash_raven", traits: ["trait.scorch", "trait.toll"])
        run.hero.gear["weapon"] = GearInstance(defID: "gear.weapon.toll_crown_sword", rarity: .rare, lines: [])
        run.hero.blessings = ["bless.pairs"]
        try setRoll(&run, dice: ["die.gold", "die.blood"], values: [2, 4], specials: ["face.shield"])
        let ls = resolver.listeners(run)
        let kinds = ls.map(\.kind)
        let order: [EffectListener.Kind] = [.relic, .gear, .blessing, .upgrade, .pet, .die, .face, .trait, .boss]
        // Kinds appear in TECH §5.3 order; a face follows its own die.
        let runs = kinds.enumerated().filter { $0.offset == 0 || kinds[$0.offset - 1] != $0.element }.map(\.element.rawValue)
        XCTAssertEqual(runs, ["relic", "gear", "blessing", "pet", "die", "face", "die", "trait"])
        XCTAssertEqual(kinds.filter { $0 != .face }, kinds.filter { $0 != .face }.sorted { order.firstIndex(of: $0)! < order.firstIndex(of: $1)! })
        XCTAssertEqual(ls.map(\.source.id).prefix(2), ["relic.splinter_one", "relic.cup_moss"])
        XCTAssertEqual(ls.filter { $0.kind == .gear }.map(\.source.id).first, "gearBase.sword")
        XCTAssertFalse(ls.contains { $0.path == "pet.ability" })
        let dieOrFace = ls.filter { $0.kind == .die || $0.kind == .face }
        XCTAssertEqual(dieOrFace.first?.source.id, "die.gold")
        XCTAssertEqual(dieOrFace.first { $0.kind == .face }?.slot, 0)
        XCTAssertTrue(order.contains(.boss))
        XCTAssertEqual(resolver.listeners(run), ls, "the same state gives the same order")
        // Relic stars scale the listener (F4-54).
        run.metaSnapshot.relics[0].stars = 3
        XCTAssertEqual(resolver.listeners(run).first?.scale, balance.rarity.relicStarMult.last)
    }

    // MARK: UT-EFF-03: conditions (TECH §6.2, F4-55)

    func test_UT_EFF_03_conditions() throws {
        var run = try makeFight(relics: [RelicLoadoutEntry(defID: "relic.splinter_one", stars: 1)])
        run.combat?.round = 6
        run.combat?.hero.counters.strikes = 10
        try setRoll(&run, dice: ["die.gold"], values: [3, 3, 5], specials: [nil, "face.shield"])
        let (l, _) = try listener("relic.splinter_one")
        let ctx = EffectContext(TriggerEvent("onStrike", slot: 1), actor: .hero)
        func check(_ json: String, file: StaticString = #filePath, line: UInt = #line) throws -> Bool {
            try resolver.holds(try JSONValue.parse(json), l, ctx, &run)
        }
        XCTAssertTrue(try check(#"{"valueIs": 3}"#))
        XCTAssertTrue(try check(#"{"valueIs": [1, 3]}"#))
        XCTAssertTrue(try check(#"{"faceIs": "face.shield"}"#))
        XCTAssertFalse(try check(#"{"faceIs": "plain"}"#))
        let slot1 = try XCTUnwrap(run.combat?.lastRolls.hero?.roll.dice[1].defID)
        XCTAssertTrue(try check(#"{"dieIs": "\#(slot1.rawValue)"}"#))
        XCTAssertFalse(try check(#"{"dieIs": "die.gold"}"#), "the event's slot counts, not the listener")
        XCTAssertTrue(try check(#"{"rollIs": "double"}"#))
        XCTAssertTrue(try check(#"{"rollIs": {"contains": 5}}"#))
        XCTAssertTrue(try check(#"{"comboAtLeast": "combo.pair"}"#))
        XCTAssertTrue(try check(#"{"hpBelowPct": 0.6}"#))
        XCTAssertFalse(try check(#"{"hpBelowPct": 0.5}"#), "60/120 is not below half")
        XCTAssertTrue(try check(#"{"hpAbovePct": 0.4}"#))
        XCTAssertTrue(try check(#"{"floorGte": 1}"#))
        XCTAssertTrue(try check(#"{"stageIs": "stage.gravefields"}"#))
        XCTAssertTrue(try check(#"{"goldGte": 0}"#))
        XCTAssertTrue(try check(#"{"roundGte": 6}"#))
        XCTAssertTrue(try check(#"{"roundEvery": {"n": 3, "offset": 0}}"#))
        XCTAssertFalse(try check(#"{"roundEvery": {"n": 4, "offset": 0}}"#))
        XCTAssertTrue(try check(#"{"strikeEvery": {"n": 5}}"#))
        XCTAssertFalse(try check(#"{"isBoss": true}"#))
        XCTAssertTrue(try check(#"{"isElite": false}"#))
        XCTAssertTrue(try check(#"{"and": [{"isBoss": false}, {"not": {"isElite": true}}]}"#))
        XCTAssertTrue(try check(#"{"or": [{"isBoss": true}, {"roundGte": 1}]}"#))
        XCTAssertTrue(try check(#"{"tagCount": {"tag": "relic", "n": 0}}"#))
        // `chance` draws from the combat stream: the same state gives the same answer.
        var copy = run
        let a = try check(#"{"chance": 0.5}"#)
        XCTAssertEqual(try resolver.holds(try JSONValue.parse(#"{"chance": 0.5}"#), l, ctx, &copy), a)
        XCTAssertEqual(copy.rng, run.rng)
        // Later phases throw; unknown conditions too.
        XCTAssertThrowsError(try check(#"{"riteIs": "rite.double"}"#)) {
            XCTAssertEqual($0 as? EffectError, .notYet("condition riteIs", phase: "Fase 5 (bord, Wegrites)"))
        }
        XCTAssertThrowsError(try check(#"{"emberGte": 1}"#))
        XCTAssertThrowsError(try check(#"{"moonIs": 1}"#)) { XCTAssertEqual($0 as? EffectError, .unknownCondition("moonIs")) }
    }

    // MARK: UT-EFF-04: statAdd triggered (die.thorn, perPip, budget perRound)

    func test_UT_EFF_04_statAddTriggered() throws {
        var run = try makeFight()
        try setRoll(&run, dice: ["die.thorn"], values: [4])
        let r = try resolver.fire(EffectContext(TriggerEvent("onCombatRoll"), actor: .hero), &run)
        let thorn = try dieIID(run, "die.thorn")
        XCTAssertEqual(run.combat?.hero.modifiers, [TimedModifier(source: EffectSource("die.thorn", iid: thorn), stat: "counter",
                                                                  mode: .flat, amountMilli: 200, roundsLeft: 1)])
        XCTAssertEqual(r.fired.map(\.effect), ["statAdd"])
        // Budget perRound 1: a second roll in the same round adds nothing.
        let again = try resolver.fire(EffectContext(TriggerEvent("onCombatRoll"), actor: .hero), &run)
        XCTAssertEqual(again.fired.map(\.detail), ["budget used up"])
        XCTAssertEqual(run.combat?.hero.modifiers.count, 1)
        // Outside a fight a triggered `statAdd` of the hero is a gain for the whole run (issue #54, F5-136; until then it
        // did nothing): it goes to `hero.statGainsMilli`, no modifier is added.
        var calm = run
        calm.combat = nil
        let gains = calm.hero.statGainsMilli["atk"] ?? 0
        let (l, def) = try listener("die.thorn")
        XCTAssertEqual(try resolver.execute("statAdd", .object(["stat": "atk", "amount": 1]), l, def,
                                            EffectContext(TriggerEvent("x")), &calm).fired.map(\.detail), ["atk +1000‰ for the run"])
        XCTAssertEqual(calm.hero.statGainsMilli["atk"], gains + Milli.scale)
    }

    // MARK: UT-EFF-05: statMul as a conditional passive (relic.mourning_crown, stars)

    func test_UT_EFF_05_statMulConditionalPassive() throws {
        var run = try makeFight(relics: [RelicLoadoutEntry(defID: "relic.mourning_crown", stars: 2)])
        XCTAssertEqual(try resolver.activePassives(of: .hero, &run), [], "60/120 HP is not below 30 %")
        run.hero.hp = 30
        XCTAssertEqual(try resolver.activePassives(of: .hero, &run),
                       [TimedModifier(source: EffectSource("relic.mourning_crown"), stat: "speed", mode: .flat, amountMilli: 450, roundsLeft: nil),
                        TimedModifier(source: EffectSource("relic.mourning_crown"), stat: "atk", mode: .pct, amountMilli: 300, roundsLeft: nil)],
                       "★2: × relicStarMult 1.5")
        // The stack applies it: 10 ATK × 1.3.
        let stats = resolver.stack.effective(try XCTUnwrap(run.combat).hero.stats, modifiers: try resolver.activePassives(of: .hero, &run))
        XCTAssertEqual(stats.atkMilli, 13_000)
        XCTAssertEqual(try resolver.activePassives(of: .enemy, &run), [])
    }

    // MARK: UT-EFF-06: heal and healPct under the passive heal cap (trait.potion_leech, subject opponent)

    func test_UT_EFF_06_heal() throws {
        var run = try makeFight(traits: ["trait.potion_leech"])
        let maxHP = try XCTUnwrap(run.combat).enemySide.stats.maxHP
        run.combat?.enemy.hp = 10
        // The enemy listens to the hero's potion (subject opponent): the enemy's own potion is not heard.
        XCTAssertEqual(try resolver.fire(EffectContext(TriggerEvent("onPotionUsed"), actor: .enemy), &run).fired, [])
        let r = try resolver.fire(EffectContext(TriggerEvent("onPotionUsed"), actor: .hero), &run)
        let wanted = Int((Double(maxHP) * 0.1).rounded(.toNearestOrAwayFromZero))
        let allowed = CapPolicy(balance).allowedPassiveHeal(wanted, alreadyHealed: 0, maxHP: maxHP)
        XCTAssertEqual(run.combat?.enemy.hp, 10 + allowed)
        XCTAssertEqual(run.combat?.enemySide.healedThisRound, allowed)
        XCTAssertEqual(r.fired.map(\.owner), [.enemy])
        // heal: flat, never above max HP, and the round's cap counts what was healed already.
        let (l, def) = try listener("relic.cup_moss")
        run.hero.hp = 119
        _ = try resolver.execute("heal", .int(10), l, def, EffectContext(TriggerEvent("x")), &run)
        XCTAssertEqual(run.hero.hp, 120)
        run.hero.hp = 50
        run.combat?.hero.healedThisRound = 0
        _ = try resolver.execute("heal", .int(1000), l, def, EffectContext(TriggerEvent("x")), &run)
        let cap = CapPolicy(balance).allowedPassiveHeal(1000, alreadyHealed: 0, maxHP: 120)
        XCTAssertEqual(run.hero.hp, 50 + cap)
        _ = try resolver.execute("heal", .int(1000), l, def, EffectContext(TriggerEvent("x")), &run)
        XCTAssertEqual(run.hero.hp, 50 + cap, "the cap of this round is used up")
    }

    // MARK: UT-EFF-07: addShield (face.shield valueMult) and recursion depth

    func test_UT_EFF_07_addShieldAndRecursion() throws {
        var run = try makeFight()
        try setRoll(&run, values: [3, 5], specials: ["face.shield"])
        let r = try resolver.fireAll(EffectContext(TriggerEvent("onFaceRolled", slot: 0), actor: .hero, value: 3), &run)
        XCTAssertEqual(run.combat?.hero.shield, 6, "3 × shieldFaceMultiplier 2")
        // The face of slot 1 is plain: only slot 0 fired.
        XCTAssertEqual(r.fired.map(\.effect), ["addShield"])
        // The follow-up onShieldGained (depth 1) reaches the recursion limit: logged, never fired.
        XCTAssertEqual(r.suppressed, [TriggerEvent("onShieldGained", depth: 1)])
        // Another slot does not wake this face.
        _ = try resolver.fire(EffectContext(TriggerEvent("onFaceRolled", slot: 1), actor: .hero, value: 5), &run)
        XCTAssertEqual(run.combat?.hero.shield, 6)
        // boss.extinguished_star phase 2: pctMaxHP every third round, only in that phase.
        var boss = try makeFight(encounter: .boss)
        boss.combat?.enemy.id = "boss.extinguished_star"
        boss.combat?.round = 3
        _ = try resolver.fire(EffectContext(TriggerEvent("onRoundStart")), &boss)
        XCTAssertEqual(boss.combat?.enemySide.shield, 0, "phase 1 has no shield")
        boss.combat?.enemy.phase = 2
        _ = try resolver.fire(EffectContext(TriggerEvent("onRoundStart")), &boss)
        let maxHP = try XCTUnwrap(boss.combat).enemySide.stats.maxHP
        XCTAssertEqual(boss.combat?.enemySide.shield, Int((Double(maxHP) * 0.1).rounded(.toNearestOrAwayFromZero)))
    }

    // MARK: UT-EFF-08: selfDamage (die.blood: 2 % max HP, never below 1 HP)

    func test_UT_EFF_08_selfDamage() throws {
        var run = try makeFight()
        try setRoll(&run, dice: ["die.blood"], values: [4])
        let r = try resolver.fire(EffectContext(TriggerEvent("onCombatRoll"), actor: .hero), &run)
        XCTAssertEqual(run.hero.hp, 58, "2 % of 120 = 2.4 → 2")
        XCTAssertEqual(r.followUps.map(\.event), [TriggerEvent("onSelfDamage", depth: 1)])
        run.hero.hp = 2
        _ = try resolver.fire(EffectContext(TriggerEvent("onCombatRoll"), actor: .hero), &run)
        XCTAssertEqual(run.hero.hp, 1)
        _ = try resolver.fire(EffectContext(TriggerEvent("onCombatRoll"), actor: .hero), &run)
        XCTAssertEqual(run.hero.hp, 1, "self-damage never kills (F4-12)")
        // The enemy's roll does not wake the hero's die.
        _ = try resolver.fire(EffectContext(TriggerEvent("onCombatRoll"), actor: .enemy), &run)
        XCTAssertEqual(run.hero.hp, 1)
    }

    // MARK: UT-EFF-09: gainGold (die.gold perLastValue, budget perCombat)

    func test_UT_EFF_09_gainGold() throws {
        var run = try makeFight()
        try setRoll(&run, dice: ["die.gold"], values: [5])
        let gold = run.hero.gold
        // The kill of the Gouden Steen's own strike carries its slot (F4-88: a kill without a slot fires no die).
        XCTAssertEqual(try resolver.fire(EffectContext(TriggerEvent("onKill"), actor: .hero), &run).fired, [], "no slot, no die")
        _ = try resolver.fire(EffectContext(TriggerEvent("onKill", slot: 0), actor: .hero), &run)
        XCTAssertEqual(run.hero.gold, gold + 15, "5 × killGoldPerPip 3")
        XCTAssertEqual(run.counters.resources.goldFromTriggersThisFloor, 15)
        _ = try resolver.fire(EffectContext(TriggerEvent("onKill", slot: 0), actor: .hero), &run)
        XCTAssertEqual(run.hero.gold, gold + 15, "budget perCombat 1")
        run.budget.end(.perCombat)
        _ = try resolver.fire(EffectContext(TriggerEvent("onKill", slot: 0), actor: .enemy), &run)
        XCTAssertEqual(run.hero.gold, gold + 15, "a kill by the enemy is not the hero's")
    }

    // MARK: UT-EFF-10: dieCounterAdd (die.soul at a boss kill; die.ash on a random face)

    func test_UT_EFF_10_dieCounterAdd() throws {
        var run = try makeFight(encounter: .boss)
        try setRoll(&run, dice: ["die.soul", "die.ash"], values: [2, 2])
        let soul = try dieIID(run, "die.soul"), ash = try dieIID(run, "die.ash")
        _ = try resolver.fire(EffectContext(TriggerEvent("onKill", slot: 0), actor: .hero), &run)   // its own strike (F4-88)
        XCTAssertEqual(run.hero.dice.first { $0.iid == soul }?.counters["soul"], 1)
        var normal = try makeFight()
        try setRoll(&normal, dice: ["die.soul"], values: [2])
        _ = try resolver.fire(EffectContext(TriggerEvent("onKill", slot: 0), actor: .hero), &normal)
        XCTAssertEqual(normal.hero.dice.first { $0.defID == "die.soul" }?.counters["soul"], nil, "isBoss fails; isElite needs challenges")
        // die.ash: growth on a face drawn from the combat stream.
        let before = run.rng
        _ = try resolver.fire(EffectContext(TriggerEvent("onCombatEnd")), &run)
        XCTAssertNotEqual(run.rng, before)
        let growth = run.hero.dice.first { $0.iid == ash }?.counters.filter { $0.key.hasPrefix("growth") }.map(\.value) ?? []
        XCTAssertEqual(growth, [1])
    }

    // MARK: UT-EFF-11: applyStatus (trait.scorch on a hit, stacks capped; trait.chill)

    func test_UT_EFF_11_applyStatus() throws {
        var run = try makeFight(traits: ["trait.scorch", "trait.chill"])
        for _ in 0..<5 { _ = try resolver.fire(EffectContext(TriggerEvent("onHit"), actor: .enemy), &run) }
        let statuses = try XCTUnwrap(run.combat).hero.statuses
        XCTAssertEqual(statuses, [StatusInstance(status: "scorch", stacks: balance.statuses.scorch.maxStacks, roundsLeft: balance.statuses.scorch.rounds),
                                  StatusInstance(status: "curse_slow", stacks: 1, roundsLeft: 2)])
        XCTAssertEqual(run.combat?.enemySide.statuses, [])
        // The hero's hit does not wake the enemy's traits.
        var other = try makeFight(traits: ["trait.scorch"])
        _ = try resolver.fire(EffectContext(TriggerEvent("onHit"), actor: .hero), &other)
        XCTAssertEqual(other.combat?.hero.statuses, [])
    }

    // MARK: UT-EFF-12: removeEnemyDie (pet.grave_hound ability, next round, minimum, bosses immune)

    func test_UT_EFF_12_removeEnemyDie() throws {
        var run = try makeFight(pet: "pet.grave_hound")
        let die = try XCTUnwrap(run.combat?.enemy.dice.first)
        run.combat?.enemy.dice = [die, EnemyDie(iid: 2, defID: die.defID)]
        run.combat?.round = 1
        let r = try resolver.fireAbility(EffectContext(TriggerEvent("onRoundEnd")), &run)
        XCTAssertEqual(r.fired.map(\.detail), ["scheduled for round 2"])
        XCTAssertEqual(run.combat?.enemy.dice.count, 2)
        XCTAssertEqual(try resolver.runScheduled(round: 1, &run).fired, [])
        _ = try resolver.runScheduled(round: 2, &run)
        XCTAssertEqual(run.combat?.enemy.dice.map(\.iid), [die.iid])
        XCTAssertEqual(run.combat?.scheduled, [])
        // Never below caps.enemyDiceMin.
        _ = try resolver.fireAbility(EffectContext(TriggerEvent("onRoundEnd")), &run)
        _ = try resolver.runScheduled(round: 2, &run)
        XCTAssertEqual(run.combat?.enemy.dice.count, balance.caps.enemyDiceMin)
        // Bosses are immune (F4-19, F4-72): the removal is scheduled as usual; executed, the boss keeps its dice and
        // the boss roll of that round is −1 per die instead. The normal listeners never include the ability.
        var boss = try makeFight(pet: "pet.grave_hound", encounter: .boss)
        boss.combat?.round = 1
        let bossDice = boss.combat?.enemy.dice
        XCTAssertEqual(try resolver.fireAbility(EffectContext(TriggerEvent("onRoundEnd")), &boss).fired.map(\.detail), ["scheduled for round 2"])
        let executed = try resolver.runScheduled(round: 2, &boss)
        XCTAssertEqual(executed.fired.map(\.detail), ["boss immune: boss dice −1 this round"])
        XCTAssertTrue(executed.bossDicePenalty)
        XCTAssertEqual(boss.combat?.enemy.dice, bossDice)
        XCTAssertEqual(try resolver.fire(EffectContext(TriggerEvent("onRoundEnd")), &boss).fired, [])
    }

    // MARK: UT-EFF-13: surviveLethal (relic.last_stand)

    func test_UT_EFF_13_surviveLethal() throws {
        var run = try makeFight(relics: [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)])
        _ = try resolver.fire(EffectContext(TriggerEvent("onDamageTaken"), actor: .hero), &run)
        XCTAssertEqual(run.hero.hp, 60, "not lethal: nothing happens")
        XCTAssertEqual(run.counters.resources.lastWakeUsed, 0)
        XCTAssertEqual(run.budget, TriggerBudget(), "and no budget is used (F4-56)")
        run.hero.hp = 0
        _ = try resolver.fire(EffectContext(TriggerEvent("onDamageTaken"), actor: .hero), &run)
        XCTAssertEqual(run.hero.hp, 1)
        XCTAssertEqual(run.counters.resources.lastWakeUsed, 1)
    }

    // MARK: UT-EFF-14: strike effects (resolved numbers for the StrikeResolver)

    func test_UT_EFF_14_strikeEffects() throws {
        var run = try makeFight(relics: [RelicLoadoutEntry(defID: "relic.splinter_one", stars: 3)], traits: ["trait.toll"])
        run.hero.gear["weapon"] = GearInstance(defID: "gearBase.axe", rarity: .common, lines: [])
        run.hero.blessings = ["bless.pairs", "bless.ember"]
        try setRoll(&run, values: [1, 1, 6])
        let hit1 = try resolver.fire(EffectContext(TriggerEvent("onStrike", slot: 0), actor: .hero, value: 1), &run)
        XCTAssertEqual(hit1.strike.map(\.effect), [.bonusDamage(amount: nil, atkMult: 1.0),
                                                     .modifyStrike(mult: nil, add: nil, crit: "natural", noStrike: false, echoValueMult: nil)],
                       "splinter_one ★3 (0.5 × 2); the axe wants 5–9; bless.ember once per fight")
        let hit2 = try resolver.fire(EffectContext(TriggerEvent("onStrike", slot: 2), actor: .hero, value: 6), &run)
        XCTAssertEqual(hit2.strike.map(\.effect), [.bonusDamage(amount: 2, atkMult: nil)])
        XCTAssertEqual(try resolver.fire(EffectContext(TriggerEvent("onCombo", param: "combo.pair"), actor: .hero), &run).strike.map(\.effect),
                       [.comboMultAdd(0.3)])
        XCTAssertEqual(try resolver.fire(EffectContext(TriggerEvent("onCombo", param: "combo.triple"), actor: .hero), &run).strike.count, 0)
        // trait.toll: the enemy's strike every third round.
        run.combat?.round = 3
        XCTAssertEqual(try resolver.fire(EffectContext(TriggerEvent("onStrike"), actor: .enemy), &run).strike.map(\.effect),
                       [.modifyStrike(mult: 2, add: nil, crit: nil, noStrike: false, echoValueMult: nil)])
        // gear.weapon.toll_crown_sword: every fifth strike.
        var sword = try makeFight()
        sword.hero.gear["weapon"] = GearInstance(defID: "gear.weapon.toll_crown_sword", rarity: .rare, lines: [])
        sword.combat?.hero.counters.strikes = 4
        XCTAssertFalse(try resolver.fire(EffectContext(TriggerEvent("onStrike"), actor: .hero, value: 3), &sword).strike
            .contains { $0.effect == .modifyStrike(mult: 2, add: nil, crit: nil, noStrike: false, echoValueMult: nil) })
        sword.combat?.hero.counters.strikes = 5
        XCTAssertTrue(try resolver.fire(EffectContext(TriggerEvent("onStrike"), actor: .hero, value: 3), &sword).strike
            .contains { $0.effect == .modifyStrike(mult: 2, add: nil, crit: nil, noStrike: false, echoValueMult: nil) })
        // gearBase.dagger: a passive critRangeAdd belongs to the stack, not to a trigger.
        let (dagger, def) = try listener("gearBase.dagger")
        XCTAssertEqual(try resolver.execute("critRangeAdd", .object(["amount": 1]), dagger, def, EffectContext(TriggerEvent("x")), &run)
            .strike.map(\.effect), [.critRangeAdd(1)])
        XCTAssertEqual(try resolver.execute("addEcho", .object([:]), dagger, def, EffectContext(TriggerEvent("x")), &run)
            .strike.map(\.effect), [.addEcho])
    }

    // MARK: UT-EFF-15: dealDamage (pet.ash_raven ability with comboAtLeast)

    func test_UT_EFF_15_dealDamage() throws {
        var run = try makeFight(pet: "pet.ash_raven")
        try setRoll(&run, values: [2, 4, 6])
        XCTAssertEqual(try resolver.fireAbility(EffectContext(TriggerEvent("onCombatRoll"), actor: .hero), &run).strike.count, 0,
                       "no pair: no peck")
        try setRoll(&run, values: [4, 4, 6])
        let r = try resolver.fireAbility(EffectContext(TriggerEvent("onCombatRoll"), actor: .hero), &run)
        XCTAssertEqual(r.strike.map(\.effect), [.dealDamage(atkMult: 0.6)])
        XCTAssertEqual(r.strike.map(\.owner), [.hero])
    }

    // MARK: UT-EFF-16: custom goes to the engine (trait.flee)

    func test_UT_EFF_16_custom() throws {
        var run = try makeFight(traits: ["trait.flee"])
        let r = try resolver.fire(EffectContext(TriggerEvent("onRoundEnd")), &run)
        XCTAssertEqual(r.engine.map(\.id), ["trait.flee"])
        XCTAssertEqual(r.engine.map(\.owner), [.enemy])
        XCTAssertEqual(r.engine.first?.args["round"], .string("{fleeRound}"))
    }

    // MARK: UT-EFF-17: run effects without a ready carrier (gainPotionCharge, gainEngravingToken, statUp)

    func test_UT_EFF_17_runEffects() throws {
        var run = try makeFight()
        let (l, def) = try listener("relic.cup_moss")
        let ctx = EffectContext(TriggerEvent("x"))
        run.hero.potionCharges = run.hero.potionCapacity - 1
        _ = try resolver.execute("gainPotionCharge", .int(3), l, def, ctx, &run)
        XCTAssertEqual(run.hero.potionCharges, run.hero.potionCapacity)
        run.hero.engravingTokens = balance.caps.engravingTokensMax - 1
        _ = try resolver.execute("gainEngravingToken", .int(2), l, def, ctx, &run)
        XCTAssertEqual(run.hero.engravingTokens, balance.caps.engravingTokensMax)
        // statUp: one stat from the statStep table, drawn on the combat stream.
        let gains = run.hero.statGainsMilli
        _ = try resolver.execute("statUp", .object([:]), l, def, ctx, &run)
        let changed = run.hero.statGainsMilli.filter { gains[$0.key] != $0.value }
        XCTAssertEqual(changed.count, 1)
        let (stat, milli) = try XCTUnwrap(changed.first)
        XCTAssertEqual(milli - (gains[stat] ?? 0), Milli.from(try XCTUnwrap(balance.statStep.amounts[stat])))
        // The enemy has no run to grow.
        let (enemy, _) = try listener("relic.cup_moss", owner: .enemy)
        XCTAssertEqual(try resolver.execute("gainGold", .int(5), enemy, def, ctx, &run).fired, [])
    }

    // MARK: UT-BUD-03: stat steps per floor per source

    func test_UT_BUD_03_statStepsPerFloor() throws {
        var run = try makeFight()
        let (l, def) = try listener("relic.cup_moss")
        let (other, _) = try listener("bless.sun")
        for _ in 0..<balance.budgets.statGainPerFloor { _ = try resolver.execute("statUp", .object([:]), l, def, EffectContext(TriggerEvent("x")), &run) }
        let full = run.hero.statGainsMilli
        let r = try resolver.execute("statUp", .object([:]), l, def, EffectContext(TriggerEvent("x")), &run)
        XCTAssertEqual(r.fired.map(\.detail), ["stat steps of this floor used up"])
        XCTAssertEqual(run.hero.statGainsMilli, full)
        // Another source has its own steps.
        _ = try resolver.execute("statUp", .object([:]), other, def, EffectContext(TriggerEvent("x")), &run)
        XCTAssertNotEqual(run.hero.statGainsMilli, full)
        // A new floor starts the count again.
        resolver.resources.endFloor(&run)
        XCTAssertTrue(resolver.resources.takeStatStep(l.source, &run))
        XCTAssertEqual(run.counters.resources.statStepsThisFloor, ["relic.cup_moss": 1])
    }

    // MARK: UT-BUD-04: gold from triggers per floor

    func test_UT_BUD_04_goldPerFloor() throws {
        var run = try makeFight()
        let budget = resolver.resources
        XCTAssertEqual(budget.goldPerFloor, 60)
        XCTAssertEqual(budget.takeGold(45, &run), 45)
        XCTAssertEqual(budget.takeGold(45, &run), 15)
        XCTAssertEqual(budget.takeGold(1, &run), 0)
        XCTAssertEqual(budget.takeGold(-3, &run), 0)
        // Through the resolver: die.gold asks 18, gets nothing more this floor.
        try setRoll(&run, dice: ["die.gold"], values: [6])
        let gold = run.hero.gold
        let r = try resolver.fire(EffectContext(TriggerEvent("onKill", slot: 0), actor: .hero), &run)
        XCTAssertEqual(run.hero.gold, gold)
        XCTAssertEqual(r.fired.map(\.detail), ["+0 gold (asked 18)"])
        budget.endFloor(&run)
        XCTAssertEqual(budget.takeGold(60, &run), 60)
    }

    // MARK: UT-BUD-06: Laatste Wake once per run

    func test_UT_BUD_06_lastWakePerRun() throws {
        var run = try makeFight(relics: [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)])
        run.hero.hp = 0
        _ = try resolver.fire(EffectContext(TriggerEvent("onDamageTaken"), actor: .hero), &run)
        XCTAssertEqual(run.hero.hp, 1)
        // A second lethal hit, even with the trigger budget reset (e.g. a second relic of the kind): no wake.
        run.budget = TriggerBudget()
        run.hero.hp = 0
        let r = try resolver.fire(EffectContext(TriggerEvent("onDamageTaken"), actor: .hero), &run)
        XCTAssertEqual(run.hero.hp, 0)
        XCTAssertEqual(r.fired.map(\.detail), ["Laatste Wake already used this run"])
        // A new floor does not give it back.
        resolver.resources.endFloor(&run)
        XCTAssertFalse(resolver.resources.takeLastWake(&run))
    }
}
