import Foundation
import XCTest
@testable import CinderCore

/// Fase 3 stap 7: pipeline steps 4–5 (value modifiers), step 7 events and the TriggerBudget.
/// UT-PIPE-05, UT-BUD-01, UT-BUD-02 and the dieValueAdd/setDieValue content rules.
final class DiceModifierTests: XCTestCase {
    var db: ContentDatabase!
    var balance: BalanceConfig!
    var pipeline: RollPipeline { RollPipeline(database: db, balance: balance) }

    override func setUpWithError() throws {
        db = try PackLoader.load(profile: .lab).database
        balance = try BalanceConfig.load(profile: .lab)
    }

    func roll(_ dice: [ContentID], faces: [Int], side: RollSide = .hero, context: RollContext = .combat) throws -> RollResult {
        let rollDice = dice.enumerated().map { i, id in
            side == .hero ? RollDie.hero(DieInstance(iid: DieIID(i + 1), defID: id, origin: .run, location: .row(i))) : .definition(id)
        }
        let resolved = try rollDice.map { try pipeline.resolve($0, context: context) }
        return pipeline.evaluate(rollDice, resolved, faces: faces, context: context, side: side, environment: .init())
    }

    func mod(_ source: ContentID, _ op: DiceModifier.Operation, owner: RollSide = .hero, target: DiceModifier.Target = .each,
             when condition: String? = nil, budget: EffectSpec.Budget? = nil, iid: DieIID? = nil) throws -> DiceModifier {
        DiceModifier(source: EffectSource(source, iid: iid), effectIndex: 0, owner: owner, operation: op, target: target,
                     condition: try condition.map { try JSONValue.parse($0) }, budget: budget)
    }

    func apply(_ r: RollResult, _ mods: [DiceModifier], round: Int = 1) throws -> RollResult {
        var budget = TriggerBudget(), rng = RNGStreams(seed: 1)
        return try pipeline.applyModifiers(r, mods, environment: RollEnvironment(round: round), budget: &budget, rng: &rng)
    }

    // MARK: UT-PIPE-05 hero before enemy

    func test_UT_PIPE_05_heroModifiersThenEnemyModifiers() throws {
        let r = try roll(["die.bone", "die.bone", "die.bone"], faces: [0, 5, 2])          // 1 6 3
        let anvil = try mod("bless.anvil", .set(2), when: #"{"valueIs":1}"#)              // step 4: 1 counts as 2
        let gloves = try mod("gear.gloves.dice_gloves", .add(1), target: .lowest)         // step 4: lowest +1
        let king = try mod("boss.sixless_king", .set(0), owner: .enemy, when: #"{"valueIs":6}"#) // step 5: 6 → 0
        let out = try apply(r, [king, anvil, gloves])                                     // passed in mixed order
        XCTAssertEqual(out.dice.map(\.final), [3, 0, 3], "1→2→3 (anvil, then gloves on the lowest), 6→0 (king)")
        XCTAssertEqual(out.dice[0].trace.filter { $0.step >= 4 }.map(\.description),
                       ["step 4 bless.anvil: 1 → 2", "step 4 gear.gloves.dice_gloves: 2 → 3"])
        XCTAssertEqual(out.dice[1].trace.last, RollTraceEntry(step: 5, source: "boss.sixless_king", from: 6, to: 0))
        XCTAssertTrue(out.dice[1].isNaturalMax, "natural max is measured before steps 4–5 (crit stays)")
        XCTAssertEqual(out.dice.map(\.base), [1, 6, 3], "steps 4–5 never touch the base")

        // For an enemy roll the roles swap: its own modifiers are step 4, the hero's step 5.
        let enemy = try roll(["die.enemy.d6", "die.enemy.d6"], faces: [5, 0], side: .enemy)        // 6 1
        let relic = try mod("relic.x", .add(-1), when: #"{"valueIs":6}"#)                          // hero: enemy 6s −1
        let affix = try mod("trait.affix_cursed", .set(5), owner: .enemy, when: #"{"valueIs":6}"#)  // enemy: own 6 → 5
        let e = try apply(enemy, [relic, affix])
        XCTAssertEqual(e.dice.map(\.final), [5, 1], "affix first (step 4): the relic then sees no 6")
        XCTAssertEqual(e.dice[0].trace.last?.step, 4)
    }

    func test_UT_PIPE_05_clampTargetsAndWildcards() throws {
        let r = try roll(["die.bone", "die.bone", "die.star"], faces: [5, 0, 5])                  // 6 1 ★
        XCTAssertEqual(try apply(r, [try mod("x", .add(5))]).dice.map(\.final), [9, 6, 1], "clamped to 9; ★ skipped (F3-15)")
        XCTAssertEqual(try apply(r, [try mod("x", .set(-3))]).dice.map(\.final), [0, 0, 1], "clamped to 0")
        XCTAssertEqual(try apply(r, [try mod("x", .add(1), target: .highest)]).dice.map(\.final), [7, 1, 1])
        let tie = try roll(["die.bone", "die.bone"], faces: [2, 2])
        XCTAssertEqual(try apply(tie, [try mod("x", .add(1), target: .lowest)]).dice.map(\.final), [4, 3], "tie: lowest slot")
        XCTAssertEqual(try apply(tie, [try mod("x", .add(1), target: .highest)]).dice.map(\.final), [4, 3])
        XCTAssertEqual(try apply(r, []), r, "no modifiers: unchanged")
    }

    func test_conditions() throws {
        let r = try roll(["die.blessed", "die.gold", "die.iron"], faces: [0, 5, 5])               // 1🛡 6 5
        func values(_ cond: String, round: Int = 1) throws -> [Int] { try apply(r, [try mod("x", .set(0), when: cond)], round: round).dice.map(\.final) }
        XCTAssertEqual(try values(#"{"faceIs":"shield"}"#), [0, 6, 5], "role name")
        XCTAssertEqual(try values(#"{"faceIs":"face.shield"}"#), [0, 6, 5], "face ID")
        XCTAssertEqual(try values(#"{"faceIs":"plain"}"#), [1, 0, 0])
        XCTAssertEqual(try values(#"{"dieIs":"die.iron"}"#), [1, 6, 0])
        XCTAssertEqual(try values(#"{"dieTag":"gold"}"#), [1, 0, 5])
        XCTAssertEqual(try values(#"{"valueIs":[5,6]}"#), [1, 0, 0])
        XCTAssertEqual(try values(#"{"and":[{"valueIs":6},{"not":{"dieTag":"gold"}}]}"#), [1, 6, 5])
        XCTAssertEqual(try values(#"{"or":[{"valueIs":1},{"dieIs":"die.iron"}]}"#), [0, 6, 0])
        XCTAssertEqual(try values(#"{"roundGte":3}"#, round: 2), [1, 6, 5])
        XCTAssertEqual(try values(#"{"roundGte":3}"#, round: 3), [0, 0, 0])
        XCTAssertEqual(try values(#"{"chance":1.0}"#), [0, 0, 0])
        XCTAssertEqual(try values(#"{"chance":0}"#), [1, 6, 5])
        XCTAssertThrowsError(try values(#"{"hpBelowPct":0.5}"#)) {
            XCTAssertEqual($0 as? RollError, .unsupportedCondition("hpBelowPct"), "run-level conditions are Fase 4, never guessed")
        }
    }

    func test_chanceDrawsFromTheContextStreamDeterministically() throws {
        let r = try roll(["die.bone", "die.bone", "die.bone", "die.bone"], faces: [0, 1, 2, 3])
        let m = try mod("x", .set(9), when: #"{"chance":0.5}"#)
        var b1 = TriggerBudget(), b2 = TriggerBudget(), rng1 = RNGStreams(seed: 77), rng2 = RNGStreams(seed: 77)
        let a = try pipeline.applyModifiers(r, [m], budget: &b1, rng: &rng1)
        XCTAssertEqual(a, try pipeline.applyModifiers(r, [m], budget: &b2, rng: &rng2))
        var expected = RNGStreams(seed: 77)
        _ = expected.with(.combat) { s in (0..<4).map { _ in s.chance(0.5) } }
        XCTAssertEqual(rng1, expected, "one chance draw per die, from the combat stream only")
    }

    // MARK: UT-BUD-01 budgets and scopes

    func test_UT_BUD_01_modifierBudgetPerSourceInstance() throws {
        let r = try roll(["die.bone", "die.bone", "die.bone"], faces: [0, 0, 0])
        let once = EffectSpec.Budget(scope: "perRound", max: 1)
        var budget = TriggerBudget(), rng = RNGStreams(seed: 1)
        let a = try mod("die.gold", .add(1), budget: once, iid: DieIID(7))
        let b = try mod("die.gold", .add(1), budget: once, iid: DieIID(8))
        var out = try pipeline.applyModifiers(r, [a], budget: &budget, rng: &rng)
        XCTAssertEqual(out.dice.map(\.final), [2, 1, 1], "F3-16: one firing per die changed")
        out = try pipeline.applyModifiers(r, [a, b], budget: &budget, rng: &rng)
        XCTAssertEqual(out.dice.map(\.final), [2, 1, 1], "die #7 is spent; die #8 has its own budget")
        budget.end(.perRound)
        XCTAssertEqual(try pipeline.applyModifiers(r, [a], budget: &budget, rng: &rng).dice.map(\.final), [2, 1, 1], "a new round")
    }

    func test_UT_BUD_01_scopesResetNarrowerScopes() {
        var budget = TriggerBudget()
        let src = EffectSource("relic.x")
        for scope in BudgetScope.allCases {
            XCTAssertTrue(budget.consume(src, effectIndex: 0, budget: .init(scope: scope.rawValue, max: 1)))
            XCTAssertFalse(budget.consume(src, effectIndex: 0, budget: .init(scope: scope.rawValue, max: 1)), "\(scope) is spent")
        }
        func used() -> [Int] { BudgetScope.allCases.map { budget.used(src, effectIndex: 0, scope: $0) } }
        budget.end(.perStrike);  XCTAssertEqual(used(), [0, 1, 1, 1, 1])
        budget.end(.perCombat);  XCTAssertEqual(used(), [0, 0, 0, 1, 1], "a combat ends its rounds and strikes")
        budget.end(.perFloor);   XCTAssertEqual(used(), [0, 0, 0, 0, 1])
        budget.end(.perRun);     XCTAssertEqual(used(), [0, 0, 0, 0, 0])
        XCTAssertTrue(budget.consume(src, effectIndex: 1, budget: nil), "no budget: always allowed")
        XCTAssertEqual(budget.counts, [:], "unbudgeted effects are not counted")
        XCTAssertFalse(budget.allows(src, effectIndex: 0, budget: .init(scope: "perEternity", max: 9)))
        XCTAssertTrue(budget.consume(src, effectIndex: 0, budget: .init(scope: "perRound", max: 2)))
        XCTAssertTrue(budget.consume(src, effectIndex: 1, budget: .init(scope: "perRound", max: 1)), "effect index has its own count")
    }

    func test_triggerBudgetRoundTrips() throws {
        var budget = TriggerBudget()
        budget.consume(EffectSource("die.gold", iid: DieIID(3)), effectIndex: 1, budget: .init(scope: "perCombat", max: 1))
        XCTAssertEqual(try JSONValue.encode(budget).decode(TriggerBudget.self), budget)
    }

    // MARK: UT-BUD-02 recursion and step 7 events

    func test_UT_BUD_02_recursionDepth() {
        let limit = balance.budgets.recursionDepth
        XCTAssertEqual(limit, 1)
        XCTAssertTrue(TriggerEvent("onCrit").mayFire(recursionDepth: limit))
        XCTAssertFalse(TriggerEvent("onCrit", depth: 1).mayFire(recursionDepth: limit), "an effect's event fires nothing")
        XCTAssertEqual(TriggerEvent("onCombo", param: "combo.pair", depth: 1).description, "onCombo(combo.pair) [depth 1]")
    }

    func test_step7Events() throws {
        let detector = ComboDetector(database: db, ruleset: Ruleset(profile: .lab), balance: balance)
        let combat = detector.finish(try roll(["die.bone", "die.bone", "die.iron"], faces: [5, 5, 2]))   // 6 6 3
        XCTAssertEqual(pipeline.events(combat).map(\.description),
                       ["onCombatRoll", "onFaceRolled(6)@0", "onNaturalMax@0", "onFaceRolled(6)@1", "onNaturalMax@1",
                        "onFaceRolled(3)@2", "onCombo(combo.pair)"])
        XCTAssertTrue(pipeline.events(combat).allSatisfy { $0.depth == 0 })

        let enemy = detector.finish(try roll(["die.enemy.d6"], faces: [0], side: .enemy))
        XCTAssertEqual(pipeline.events(enemy).first?.trigger, "onEnemyRoll")

        let move = detector.finish(try roll(["die.bone", "die.bone"], faces: [2, 2], context: .movement))
        XCTAssertEqual(pipeline.events(move).map(\.description), ["onMovementRoll", "onDouble", "onRite(rite.double)"])

        let fist = detector.finish(RollResult(context: .combat, side: .hero, dice: [], fist: 1))
        XCTAssertEqual(pipeline.events(fist), [], "the Vuist rolls nothing")
    }
}

/// The content side: DiceModifier.from reads records; CV-04 checks the arguments.
extension ContentValidatorRuleTests {
    func test_CV_04_dieValueEffects() throws {
        func withEffects(_ id: String, _ effects: String, balance: String = "") -> String {
            die(id, record: balance).replacingOccurrences(of: #""tags":[],"#, with: #""tags":[],"effects":[\#(effects)],"#)
        }
        let dice = [
            Self.bone,
            withEffects("die.ok", #"{"trigger":"onCombatRoll","effect":{"dieValueAdd":{"amount":"{bonus}","target":"lowest"}}},{"trigger":"onCombatRoll","condition":{"valueIs":1},"effect":{"setDieValue":{"value":2}}}"#,
                        balance: #","bonus":1"#),
            withEffects("die.no_amount", #"{"trigger":"onCombatRoll","effect":{"dieValueAdd":{}}}"#),
            withEffects("die.bad_target", #"{"trigger":"onCombatRoll","effect":{"dieValueAdd":{"amount":1,"target":"middle"}}}"#),
            withEffects("die.bad_value", #"{"trigger":"onCombatRoll","effect":{"setDieValue":{"value":12}}}"#),
            withEffects("die.bad_form", #"{"trigger":"onCombatRoll","effect":{"setDieValue":{"value":"lots"}}}"#),
        ]
        let d = try run(["core/die.json": "[\(dice.joined(separator: ","))]"])
        XCTAssertEqual(Set(d.errors.filter { $0.rule == "CV-04" }.compactMap(\.id)), ["die.no_amount", "die.bad_target", "die.bad_value", "die.bad_form"],
                       d.map(\.description).joined(separator: "\n"))

        let db = try PackLoader.load(packs: RulesetProfile.lab.packs, profile: .lab, from: root).database
        let balance = try BalanceConfig.load(profile: .lab)
        let mods = try DiceModifier.from(try XCTUnwrap(db["die.ok"]), iid: DieIID(4), owner: .hero, trigger: "onCombatRoll",
                                         ruleset: Ruleset(profile: .lab), balance: balance)
        XCTAssertEqual(mods.map(\.operation), [.add(1), .set(2)], "{bonus} resolved from the record's balance")
        XCTAssertEqual(mods.map(\.target), [.lowest, .each])
        XCTAssertEqual(mods.map(\.effectIndex), [0, 1])
        XCTAssertEqual(mods[0].source, EffectSource("die.ok", iid: DieIID(4)))
        XCTAssertEqual(try DiceModifier.from(try XCTUnwrap(db["die.ok"]), owner: .hero, trigger: "onEnemyRoll",
                                             ruleset: Ruleset(profile: .lab), balance: balance), [], "other triggers are not modifiers")
    }

    func test_diceModifierFlagsAndFallback() throws {
        let effects = #"{"trigger":"onCombatRoll","requires":["diceControl"],"fallback":{"dieValueAdd":{"amount":1}},"effect":{"setDieValue":{"value":6}}},{"trigger":"onCombatRoll","requires":["diceControl"],"fallback":null,"effect":{"dieValueAdd":{"amount":2}}}"#
        let rec = die("die.x").replacingOccurrences(of: #""tags":[],"#, with: #""tags":[],"effects":[\#(effects)],"#)
        _ = try run(["core/die.json": "[\(Self.bone),\(rec)]"])
        let db = try PackLoader.load(packs: RulesetProfile.lab.packs, profile: .lab, from: root).database
        let balance = try BalanceConfig.load(profile: .lab)
        let def = try XCTUnwrap(db["die.x"])
        let with = try DiceModifier.from(def, owner: .hero, trigger: "onCombatRoll", ruleset: Ruleset(profile: .lab), balance: balance)
        XCTAssertEqual(with.map(\.operation), [.set(6), .add(2)])
        let without = try DiceModifier.from(def, owner: .hero, trigger: "onCombatRoll",
                                            ruleset: Ruleset(profile: .expanded, flags: Set(RulesetFlag.allCases).subtracting([.diceControl])), balance: balance)
        XCTAssertEqual(without.map(\.operation), [.add(1)], "fallback used; the effect with fallback null is skipped")
    }
}
