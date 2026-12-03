import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 5: StrikeResolver, StrikeTrace and StrikeEvaluator (UT-STR-01..14; TECH §5.5, BALANCING §3.2–3.4).
/// The golden values are worked out by hand in the comments; `afterDef` is rounded once (T6).
final class StrikeResolverTests: XCTestCase {
    var balance: BalanceConfig!
    var resolver: StrikeResolver { StrikeResolver(balance: balance) }

    override func setUpWithError() throws {
        balance = try BalanceConfig.load(profile: .core)
    }

    /// Stats in natural units (ATK 10, Def 1, crit 5 %, CritDMG 1,5, evasion 3 % = the hero base of BALANCING §2).
    func stats(atk: Double = 10, def: Double = 1, acc: Double = 0, crit: Double = 0.05, critDmg: Double = 1.5,
               eva: Double = 0.03, lifesteal: Double = 0, counter: Double = 0, critRange: Int = 0, maxHP: Int = 120) -> CombatStats {
        CombatStats(maxHP: maxHP, atkMilli: Milli.from(atk), defMilli: Milli.from(def), accuracyMilli: Milli.from(acc),
                    critRateMilli: Milli.from(crit), critDmgMilli: Milli.from(critDmg), evasionMilli: Milli.from(eva),
                    lifestealMilli: Milli.from(lifesteal), counterMilli: Milli.from(counter), critRange: critRange)
    }

    let state = StrikeState(defenderHP: 100, attackerHP: 60, attackerMaxHP: 120)
    /// Draws that hit, do not crit and do not counter (unless a chance is 1).
    let plain = StrikeDraws(hit: 0, crit: 0.99, counter: 0.99)

    func strike(_ input: StrikeInput, attacker: CombatStats? = nil, defender: CombatStats? = nil, state: StrikeState? = nil,
                draws: StrikeDraws? = nil) -> StrikeTrace {
        resolver.resolve(input, attacker: attacker ?? stats(), defender: defender ?? stats(), state: state ?? self.state,
                         draws: draws ?? plain)
    }

    func hero(_ value: Int, natural: Bool = false, max: Int? = 6) -> StrikeInput {
        StrikeInput(attacker: .hero, value: value, isNaturalMax: natural, naturalMax: max)
    }

    // MARK: UT-STR-01: hit chance and its clamp

    func test_UT_STR_01_hitChance() {
        // 0,95 + 0 − 0,03 = 0,92.
        XCTAssertEqual(resolver.hitChance(attacker: stats(), defender: stats()), 0.92, accuracy: 1e-12)
        // +10 accuracy, no evasion: 1,05 → 1,00.
        XCTAssertEqual(resolver.hitChance(attacker: stats(acc: 10), defender: stats(eva: 0)), 1.0)
        // −60 accuracy, evasion 0,6 (cap 0,5): 0,95 − 0,6 − 0,5 < 0,40 → 0,40.
        XCTAssertEqual(resolver.hitChance(attacker: stats(acc: -60), defender: stats(eva: 0.6)), 0.4)
        // The draw decides against the chance.
        XCTAssertTrue(strike(hero(3), draws: StrikeDraws(hit: 0.91, crit: 0.99, counter: 0.99)).hit)
        let miss = strike(hero(3), draws: StrikeDraws(hit: 0.93, crit: 0.0, counter: 0.99))
        XCTAssertFalse(miss.hit)
        XCTAssertFalse(miss.crit, "a miss does not crit")
        XCTAssertEqual(miss.rounded, 0)
        XCTAssertEqual(miss.defenderHPLeft, 100)
        XCTAssertEqual(miss.events, ["onStrike", "onMiss"])
    }

    // MARK: UT-STR-02: a natural maximum never misses and crits (D20)

    func test_UT_STR_02_naturalMax() {
        let t = strike(hero(6, natural: true), draws: StrikeDraws(hit: 0.999, crit: 0.999, counter: 0.99))
        XCTAssertTrue(t.hit)
        XCTAssertEqual(t.hitReason, .natural)
        XCTAssertEqual(t.critReason, .natural)
        // 10 × 6 / 3,5 = 17,142857 × 1,5 = 25,714286 − 1 = 24,714286 → 25.
        XCTAssertEqual(t.base, 60 / 3.5, accuracy: 1e-12)
        XCTAssertEqual(t.afterDef, 60 / 3.5 * 1.5 - 1, accuracy: 1e-12)
        XCTAssertEqual(t.rounded, 25)
        XCTAssertEqual(t.defenderHPLeft, 75)
        XCTAssertEqual(t.events, ["onStrike", "onNaturalMax", "onHit", "onCrit", "onDamageTaken"])
        // `crit: natural` (bless.ember) hits and crits like it, without onNaturalMax (F4-39).
        var ember = hero(2)
        ember.critOverride = .natural
        let e = strike(ember, draws: StrikeDraws(hit: 0.999, crit: 0.999, counter: 0.99))
        XCTAssertTrue(e.hit && e.crit)
        XCTAssertFalse(e.naturalMax)
        XCTAssertFalse(e.events.contains("onNaturalMax"))
        // `crit: force` can miss.
        var force = hero(2)
        force.critOverride = .force
        XCTAssertFalse(strike(force, draws: StrikeDraws(hit: 0.999, crit: 0.999, counter: 0.99)).hit)
    }

    // MARK: UT-STR-03: crit range (F4-8)

    func test_UT_STR_03_critRange() {
        // Range 1: a 5 on a d6 crits by range, but is no natural maximum.
        let t = strike(hero(5), attacker: stats(critRange: 1))
        XCTAssertEqual(t.critReason, .range)
        XCTAssertFalse(t.naturalMax)
        // 10 × 5 / 3,5 = 14,285714 × 1,5 = 21,428571 − 1 = 20,428571 → 20.
        XCTAssertEqual(t.rounded, 20)
        // It can miss.
        XCTAssertFalse(strike(hero(5), attacker: stats(critRange: 1), draws: StrikeDraws(hit: 0.95, crit: 0.99, counter: 0.99)).hit)
        // A 4 is outside the range; a `critRangeAdd` of the strike widens it.
        XCTAssertEqual(strike(hero(4), attacker: stats(critRange: 1)).critReason, .none)
        var wider = hero(4)
        wider.critRangeAdd = 1
        XCTAssertEqual(strike(wider, attacker: stats(critRange: 1)).critReason, .range)
        // No natural maximum known (Spiegel, ★): no range.
        XCTAssertEqual(strike(hero(6, max: nil), attacker: stats(critRange: 2)).critReason, .none)
    }

    // MARK: UT-STR-04: crit chance cap 75 % and CritDMG cap ×3

    func test_UT_STR_04_critCaps() {
        let a = stats(crit: 0.9, critDmg: 4)
        XCTAssertEqual(strike(hero(3), attacker: a, draws: StrikeDraws(hit: 0, crit: 0.749, counter: 0.99)).critChance, 0.75)
        XCTAssertTrue(strike(hero(3), attacker: a, draws: StrikeDraws(hit: 0, crit: 0.749, counter: 0.99)).crit)
        XCTAssertFalse(strike(hero(3), attacker: a, draws: StrikeDraws(hit: 0, crit: 0.751, counter: 0.99)).crit)
        let t = strike(hero(3), attacker: a, draws: StrikeDraws(hit: 0, crit: 0, counter: 0.99))
        // 10 × 3 / 3,5 = 8,571429 × 3 (cap) = 25,714286 − 1 = 24,714286 → 25.
        XCTAssertEqual(t.critFactor, 3)
        XCTAssertEqual(t.rounded, 25)
        XCTAssertEqual(t.critReason, .roll)
    }

    // MARK: UT-STR-05: mult = (rite + Σadd) × Πmul, capped ×6 (core) / ×8 (expanded)

    func test_UT_STR_05_multCap() throws {
        var input = hero(4)
        input.riteMult = 3.5; input.multAdd = 3; input.multMul = 1
        let core = strike(input)
        XCTAssertEqual(core.multRaw, 6.5)
        XCTAssertEqual(core.mult, 6)
        // 10 × 4 / 3,5 = 11,428571 × 6 = 68,571429 − 1 = 67,571429 → 68.
        XCTAssertEqual(core.rounded, 68)
        balance = try BalanceConfig.load(profile: .expanded)
        let expanded = strike(input)
        XCTAssertEqual(expanded.mult, 6.5)
        // × 6,5 = 74,285714 − 1 = 73,285714 → 73.
        XCTAssertEqual(expanded.rounded, 73)
        // Πmul applies to the sum: (1,3 + 0,3) × 0,75 = 1,2.
        input.riteMult = 1.3; input.multAdd = 0.3; input.multMul = 0.75
        XCTAssertEqual(strike(input).mult, 1.2, accuracy: 1e-12)
    }

    // MARK: UT-STR-06: Def as a flat cut with a floor of 25 %

    func test_UT_STR_06_defFloor() {
        // 10 × 1 / 3,5 = 2,857143; Def 5 → floor 0,714286 → 1.
        let low = strike(hero(1), defender: stats(def: 5))
        XCTAssertEqual(low.afterDef, 10 / 3.5 * 0.25, accuracy: 1e-12)
        XCTAssertEqual(low.rounded, 1)
        // 10 × 3 / 3,5 = 8,571429 − 5 = 3,571429 > floor 2,142857 → 4.
        XCTAssertEqual(strike(hero(3), defender: stats(def: 5)).rounded, 4)
        // Def 0: the full value; 10 × 6 / 3,5 = 17,142857 → 17.
        XCTAssertEqual(strike(hero(6), defender: stats(def: 0)).rounded, 17)
    }

    // MARK: UT-STR-07: shield takes whole points before HP

    func test_UT_STR_07_shield() {
        // 10 × 6 / 3,5 − 1 = 16,142857 → 16; shield 10 → 6 to HP; the shield breaks.
        let broken = strike(hero(6), state: StrikeState(defenderHP: 100, defenderShield: 10, attackerHP: 60, attackerMaxHP: 120))
        XCTAssertEqual([broken.rounded, broken.absorbed, broken.shieldLeft, broken.hpDamage], [16, 10, 0, 6])
        XCTAssertEqual(broken.events, ["onStrike", "onHit", "onShieldBroken", "onDamageTaken"])
        // Shield 20: everything absorbed, 4 left, no damage taken.
        let held = strike(hero(6), state: StrikeState(defenderHP: 100, defenderShield: 20, attackerHP: 60, attackerMaxHP: 120))
        XCTAssertEqual([held.absorbed, held.shieldLeft, held.hpDamage], [16, 4, 0])
        XCTAssertEqual(held.events, ["onStrike", "onHit"])
    }

    // MARK: UT-STR-08: one rounding, half away from zero

    func test_UT_STR_08_rounding() {
        // ATK 7 × 2 / 3,5 = 4 + flat 0,5 = 4,5 → 5 (banker's rounding would give 4).
        var half = hero(2)
        half.flat = 0.5
        let t = strike(half, attacker: stats(atk: 7), defender: stats(def: 0))
        XCTAssertEqual(t.afterDef, 4.5)
        XCTAssertEqual(t.rounded, 5)
        // 7 × 1 / 3,5 = 2 + 0,5 = 2,5 → 3.
        var two = hero(1)
        two.flat = 0.5
        XCTAssertEqual(strike(two, attacker: stats(atk: 7), defender: stats(def: 0)).rounded, 3)
        // Flat bonuses are not multiplied by the crit: (2 × 1,5) + 0,5 = 3,5 → 4.
        XCTAssertEqual(strike(two, attacker: stats(atk: 7, crit: 0.5), defender: stats(def: 0),
                              draws: StrikeDraws(hit: 0, crit: 0, counter: 0.99)).rounded, 4)
        // Sudden death multiplies before Def: (2 + 0,5) × 1,2 = 3 − 1 = 2.
        two.damageFactor = 1.2
        XCTAssertEqual(strike(two, attacker: stats(atk: 7)).afterDef, 2, accuracy: 1e-12)
    }

    // MARK: UT-STR-09: min 1 for a value ≥ 1; a 0-strike does 0 (F4-18)

    func test_UT_STR_09_minimumOne() {
        // ATK 1 × 1 / 3,5 = 0,285714; Def 1 → floor 0,071429 → 0 → min 1.
        let t = strike(hero(1), attacker: stats(atk: 1))
        XCTAssertEqual(Int(t.afterDef.rounded(.toNearestOrAwayFromZero)), 0)
        XCTAssertEqual(t.rounded, 1)
        // A 0-strike: a strike (hit, events, counter chance) with 0 damage, flat bonuses included.
        var zero = hero(0)
        zero.flat = 5
        let z = strike(zero, defender: stats(counter: 0.3), draws: StrikeDraws(hit: 0, crit: 0.99, counter: 0.1))
        XCTAssertTrue(z.hit)
        XCTAssertEqual(z.rounded, 0)
        XCTAssertEqual(z.events, ["onStrike", "onHit", "onCounter"])
        XCTAssertTrue(z.counter)
    }

    // MARK: UT-STR-10: lifesteal on HP damage, capped by the heal cap of the round

    func test_UT_STR_10_lifesteal() {
        let thief = stats(lifesteal: 0.4)   // cap 0,25
        // 16 to HP × 0,25 = 4.
        XCTAssertEqual(strike(hero(6), attacker: thief).lifestealHeal, 4)
        // Heal cap 15 % of 120 = 18; 16 healed already → 2.
        XCTAssertEqual(strike(hero(6), attacker: thief, state: StrikeState(defenderHP: 100, attackerHP: 60, attackerMaxHP: 120,
                                                                           attackerHealedThisRound: 16)).lifestealHeal, 2)
        // Never above max HP.
        let full = strike(hero(6), attacker: thief, state: StrikeState(defenderHP: 100, attackerHP: 119, attackerMaxHP: 120))
        XCTAssertEqual([full.lifestealHeal, full.attackerHPLeft], [1, 120])
        // No overkill (F4-23): 5 HP left → 5 to HP → 1,25 → 1; the defender dies.
        let kill = strike(hero(6), attacker: thief, state: StrikeState(defenderHP: 5, attackerHP: 60, attackerMaxHP: 120))
        XCTAssertEqual([kill.hpDamage, kill.lifestealHeal, kill.defenderHPLeft], [5, 1, 0])
        XCTAssertTrue(kill.killed)
        XCTAssertEqual(kill.events.suffix(2), ["onDamageTaken", "onKill"])
        // Shield damage gives no lifesteal.
        XCTAssertEqual(strike(hero(6), attacker: thief, state: StrikeState(defenderHP: 100, defenderShield: 30, attackerHP: 60,
                                                                          attackerMaxHP: 120)).lifestealHeal, 0)
    }

    // MARK: UT-STR-11: Echo and Counter without natural crit (D29); their values

    func test_UT_STR_11_echoAndCounter() {
        var echo = hero(6, natural: true)
        echo.kind = .echo
        let e = strike(echo, attacker: stats(critRange: 2), draws: StrikeDraws(hit: 0.95, crit: 0.99, counter: 0.99))
        XCTAssertFalse(e.hit, "an Echo can miss")
        XCTAssertFalse(e.naturalMax)
        let e2 = strike(echo, attacker: stats(critRange: 2))
        XCTAssertEqual(e2.critReason, .none, "no natural crit and no range")
        // die.echo: value × 1,5 → 10 × 6 × 1,5 / 3,5 = 25,714286 − 1 = 24,714286 → 25.
        echo.valueMult = balance.combat.echoMultiplierEchoDie
        XCTAssertEqual(strike(echo).rounded, 25)
        var counter = hero(6, natural: true)
        counter.kind = .counter
        let c = strike(counter, defender: stats(counter: 0.4), draws: StrikeDraws(hit: 0, crit: 0.99, counter: nil))
        XCTAssertEqual(c.critReason, .none)
        XCTAssertFalse(c.counter, "never a counter on a counter")
        XCTAssertEqual(c.counterChance, 0)
        // Values.
        XCTAssertEqual(StrikeResolver.echoValue([3, 6, 2]), 6)
        XCTAssertEqual(resolver.counterValue([3, 1, 5]), 1)
        XCTAssertEqual(resolver.counterValue([3, 1, 5], highest: true), 5)
        XCTAssertEqual(resolver.counterValue([]), balance.combat.fistValue)
    }

    // MARK: UT-STR-12: counter chance, draws and the run (F4-9, F4-16)

    func test_UT_STR_12_counterDrawsAndRun() throws {
        let defender = stats(counter: 0.5)   // cap 0,4
        XCTAssertTrue(strike(hero(3), defender: defender, draws: StrikeDraws(hit: 0, crit: 0.99, counter: 0.39)).counter)
        XCTAssertFalse(strike(hero(3), defender: defender, draws: StrikeDraws(hit: 0, crit: 0.99, counter: 0.41)).counter)
        // Also after a miss; not when the defender died.
        XCTAssertTrue(strike(hero(3), defender: defender, draws: StrikeDraws(hit: 0.99, crit: 0.99, counter: 0)).counter)
        XCTAssertFalse(strike(hero(6), defender: defender, state: StrikeState(defenderHP: 3, attackerHP: 60, attackerMaxHP: 120),
                              draws: StrikeDraws(hit: 0, crit: 0.99, counter: 0)).counter)

        // On a run: three draws per strike, two for a Counter, none for Doornsteen or `direct`.
        let database = try PackLoader.load(profile: .expanded).database
        var run = try CombatScenario.probe(seed: try XCTUnwrap(RunSeed(code: "7ZK3-M9QW-1XHT-R")), database: database,
                                           balance: try BalanceConfig.load(profile: .expanded))
        var reference = run.rng
        let heroStats = try XCTUnwrap(run.combat).hero.stats, enemyStats = try XCTUnwrap(run.combat).enemySide.stats
        let enemyHP = try XCTUnwrap(run.combat).enemy.hp
        run.combat?.enemySide.shield = 2
        let t = resolver.strike(hero(6, natural: true), attacker: heroStats, defender: enemyStats, &run)
        let expected = reference.with(.combat) { r in (r.nextDouble(), r.nextDouble(), r.nextDouble()) }
        XCTAssertEqual(t.draws, StrikeDraws(hit: expected.0, crit: expected.1, counter: expected.2))
        XCTAssertEqual(run.rng, reference)
        XCTAssertEqual(run.combat?.enemy.hp, enemyHP - t.hpDamage)
        XCTAssertEqual(run.combat?.enemySide.shield, t.shieldLeft)
        XCTAssertEqual(run.combat?.enemySide.counters.damageTakenThisRound, t.hpDamage + t.absorbed)
        XCTAssertEqual(run.combat?.hero.counters.strikes, 1)

        var counter = StrikeInput(kind: .counter, attacker: .enemy, value: 2)
        _ = resolver.strike(counter, attacker: enemyStats, defender: heroStats, &run)
        _ = reference.with(.combat) { r in (r.nextDouble(), r.nextDouble()) }
        XCTAssertEqual(run.rng, reference)
        XCTAssertEqual(run.combat?.enemySide.counters.strikes, 0, "a Counter is no own strike (F4-40)")
        counter.kind = .normal; counter.noStrike = true
        let thorn = resolver.strike(counter, attacker: enemyStats, defender: heroStats, &run)
        XCTAssertEqual(thorn.hitReason, .noStrike)
        XCTAssertEqual(thorn.events, [])
        XCTAssertEqual(run.rng, reference)
        XCTAssertEqual(run.combat?.enemySide.counters.strikes, 0)

        // `direct` (dealDamage, F4-20): ATK 10 × 0,6 = 6 − Def 1 = 5; no hit, crit or counter.
        let peck = resolver.resolve(.direct(attacker: .hero, atkMult: 0.6), attacker: stats(), defender: stats(counter: 0.4),
                                    state: state, draws: nil)
        XCTAssertEqual([peck.rounded, peck.hpDamage], [5, 5])
        XCTAssertEqual(peck.events, ["onDamageTaken"])
        XCTAssertFalse(peck.crit || peck.counter)
        XCTAssertNil(resolver.draws(for: .direct(attacker: .hero, atkMult: 0.6), &run.rng))
    }

    // MARK: UT-STR-13: strike effects folded into the input (F4-58)

    func test_UT_STR_13_applyEffects() {
        var input = hero(4)
        let rest = input.apply([.modifyStrike(mult: 0.75, add: 1, crit: "force", noStrike: false, echoValueMult: nil),
                                .modifyStrike(mult: 2, add: nil, crit: "natural", noStrike: false, echoValueMult: nil),
                                .modifyStrike(mult: nil, add: nil, crit: "force", noStrike: false, echoValueMult: nil),
                                .bonusDamage(amount: 2, atkMult: nil), .bonusDamage(amount: nil, atkMult: 0.5),
                                .comboMultAdd(0.3), .critRangeAdd(1), .addEcho, .dealDamage(atkMult: 0.6)], atk: 10)
        XCTAssertEqual(input.multMul, 1.5)
        XCTAssertEqual(input.flat, 8, "1 + 2 + 0,5 × 10")
        XCTAssertEqual(input.critOverride, .natural, "natural is not overruled by force")
        XCTAssertEqual(input.multAdd, 0.3)
        XCTAssertEqual(input.critRangeAdd, 1)
        XCTAssertEqual(rest, [.addEcho, .dealDamage(atkMult: 0.6)])
        var echo = StrikeInput(kind: .echo, attacker: .hero, value: 5)
        echo.apply([.modifyStrike(mult: nil, add: nil, crit: nil, noStrike: false, echoValueMult: 1.5),
                    .modifyStrike(mult: nil, add: nil, crit: nil, noStrike: false, echoValueMult: 1.2)], atk: 10)
        XCTAssertEqual(echo.valueMult, 1.5, "highestOnly")
        var normal = hero(5)
        normal.apply([.modifyStrike(mult: nil, add: nil, crit: nil, noStrike: true, echoValueMult: 1.5)], atk: 10)
        XCTAssertEqual(normal.valueMult, 1)
        XCTAssertTrue(normal.noStrike)
    }

    // MARK: UT-STR-14: StrikeEvaluator chooses the rite by raw damage with die factors and rite bonuses (F4-15)

    func test_UT_STR_14_evaluator() throws {
        let database = try PackLoader.load(profile: .core).database
        let detector = ComboDetector(database: database, ruleset: .core, balance: balance)
        let plainEval = StrikeEvaluator(atk: 3.5, divisor: 3.5, multCap: balance.caps.multCap)
        // Without factors the evaluator equals the sum formula: small straight (3,4,5 × 1,5 = 18) + 3 = 21.
        XCTAssertEqual(detector.bestSlagrite([3, 3, 4, 5], evaluator: plainEval)?.candidate.id, "combo.small_straight")
        XCTAssertEqual(detector.bestSlagrite([3, 3, 4, 5], evaluator: plainEval)?.damage, 21)
        // A pair bonus of +1,0 (bless.pairs-like): pair 3 × 2,3 × 2 = 13,8 + 9 = 22,8 > 21.
        let pairs = StrikeEvaluator(atk: 3.5, divisor: 3.5, multCap: balance.caps.multCap,
                                    riteBonuses: [.init(rite: "combo.pair", amount: 1)])
        XCTAssertEqual(detector.bestSlagrite([3, 3, 4, 5], evaluator: pairs)?.candidate.id, "combo.pair")
        // A Doornsteen (0) on the first 3 makes that pair worthless: 3 × 2,3 × 0 + 3 × 2,3 + 9 = 15,9 < 21.
        let thorn = StrikeEvaluator(atk: 3.5, divisor: 3.5, multCap: balance.caps.multCap,
                                    dieFactors: [[.init(mult: 0)], [], [], []], riteBonuses: [.init(rite: "combo.pair", amount: 1)])
        XCTAssertEqual(detector.bestSlagrite([3, 3, 4, 5], evaluator: thorn)?.candidate.id, "combo.small_straight")
        // A valueIs factor counts only for its values; a crown bonus needs the rank; the cap holds per die.
        let cursed = StrikeEvaluator(atk: 3.5, divisor: 3.5, multCap: balance.caps.multCap,
                                     dieFactors: [[.init(values: [6], mult: 1.5)]], riteBonuses: [.init(minRank: 1, amount: 0.5)])
        let loose = ComboCandidate(id: "combo.loose", rank: 0, mult: 1, scoring: [], filledGap: nil)
        let pair = ComboCandidate(id: "combo.pair", rank: 1, mult: 1.3, scoring: [0, 1], filledGap: nil)
        XCTAssertEqual(cursed.damage(values: [6, 2], candidate: loose), 6 * 1.5 + 2, accuracy: 1e-12)
        XCTAssertEqual(cursed.damage(values: [5, 2], candidate: loose), 7, accuracy: 1e-12)
        XCTAssertEqual(cursed.damage(values: [6, 6], candidate: pair), 6 * 1.8 * 1.5 + 6 * 1.8, accuracy: 1e-12)
        let capped = StrikeEvaluator(atk: 3.5, divisor: 3.5, multCap: 6, riteBonuses: [.init(amount: 10)])
        XCTAssertEqual(capped.damage(values: [2, 2], candidate: pair), 2 * 6 * 2, accuracy: 1e-12)

        // forRoll reads the dice and listeners of a real fight.
        let expanded = try PackLoader.load(profile: .expanded).database
        let eb = try BalanceConfig.load(profile: .expanded)
        var run = try CombatScenario.probe(seed: try XCTUnwrap(RunSeed(code: "7ZK3-M9QW-1XHT-R")), database: expanded, balance: eb)
        let rows = run.hero.dice.indices.filter { run.hero.dice[$0].location.area == .row }
            .sorted { run.hero.dice[$0].location.index < run.hero.dice[$1].location.index }
        for (n, id) in ([ "die.gold", "die.thorn", "die.cursed"] as [ContentID]).enumerated() where n < rows.count { run.hero.dice[rows[n]].defID = id }
        run.hero.blessings = ["bless.pairs"]
        let ctx = CombatContext(database: expanded, balance: eb, ruleset: run.ruleset)
        let roll = try ctx.pipeline.rollHeroCombat(&run, environment: RollEnvironment(round: 1))
        let eval = StrikeEvaluator.forRoll(roll, side: .hero, atk: 10, run: run, resolver: EffectResolver(database: expanded, balance: eb))
        XCTAssertEqual(eval.dieFactors.prefix(3).map { $0 }, [[.init(mult: 0.75)], [.init(mult: 0)], [.init(values: [6], mult: 1.5)]]
            .prefix(min(3, rows.count)).map { $0 })
        XCTAssertEqual(eval.riteBonuses.filter { $0.rite != nil },
                       [.init(rite: "combo.pair", amount: 0.3), .init(rite: "combo.two_pair", amount: 0.3)])
        XCTAssertEqual(eval.multCap, 8)
    }
}
