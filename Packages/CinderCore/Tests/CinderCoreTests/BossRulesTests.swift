import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 8: BossRules and boss phases (GAME_DESIGN §6.5, BALANCING §7.4, CATALOG §4, F4-19, F4-22, F4-44,
/// F4-69..). UT-BOSS-01..06 and the step's extra cases. Every fight runs through the ResumeHarness with the engine in
/// audit mode (PT-08 incl. A9), so the phase invariants are checked after every event of every fight here.
final class BossRulesTests: XCTestCase {
    var database: ContentDatabase!
    var balance: BalanceConfig!
    var dir: URL!

    override func setUpWithError() throws {
        database = try PackLoader.load(profile: .expanded).database
        balance = try BalanceConfig.load(profile: .expanded)
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-boss-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    var harness: ResumeHarness { ResumeHarness(database: database, balance: balance) }
    var rules: BossRules { BossRules(database: database, balance: balance) }
    static let seeds = CombatResumeTests.seeds + ["0000-0000-0000-2", "0000-0000-0000-3", "0000-0000-0000-4"]

    // MARK: Helpers

    /// A boss fight of Stage 1 (expanded). `hero` changes the hero's frozen stats (default: strong enough to reach
    /// phase 2), `prepare` changes the fight before round 1.
    func bossFight(_ boss: ContentID = "boss.pale_toll", seed: String = CombatResumeTests.seeds[0], dice: [ContentID]? = nil,
                   pet: ContentID? = nil, ascension: Int = 0, hero: ((inout CombatStats) -> Void)? = nil,
                   prepare: ((inout RunState) -> Void)? = nil) throws -> RunState {
        var meta = MetaLoadout.empty
        meta.pet = pet.map { .init(defID: $0, level: 1) }
        var run = try RunFactory.newRun(runID: CombatScenario.runID, seed: try XCTUnwrap(RunSeed(code: seed)), ruleset: .expanded,
                                        stage: "stage.gravefields", meta: meta, database: database, balance: balance)
        run.ruleset.ascension = ascension
        if let dice {
            let row = run.hero.dice.indices.filter { run.hero.dice[$0].location.area == .row }
                .sorted { run.hero.dice[$0].location.index < run.hero.dice[$1].location.index }
            for (n, i) in row.enumerated() {
                if n < dice.count { run.hero.dice[i].defID = dice[n] } else { run.hero.dice[i].location = .reserve(n) }
            }
        }
        var stats = StatModifierStack(database: database, balance: balance).hero(run).combatStats
        stats.atkMilli = 12_000; stats.maxHP = 600
        hero?(&stats)
        run.hero.hp = stats.maxHP
        try EnemyFactory(database: database, balance: balance).start(&run, enemy: boss, encounter: .boss, heroStats: stats)
        prepare?(&run)
        return run
    }

    func play(_ run: RunState) throws -> (events: [CombatEvent], final: RunState) {
        let p = try harness.uninterrupted(run)
        return (p.events, p.final)
    }

    func rounds(_ events: [CombatEvent]) -> [[CombatEvent]] {
        var out: [[CombatEvent]] = []
        for e in events {
            if case .roundStarted = e { out.append([]) }
            if !out.isEmpty { out[out.count - 1].append(e) }
        }
        return out
    }

    func traces(_ events: [CombatEvent]) -> [StrikeTrace] {
        events.compactMap { if case .strike(let t) = $0 { return t }; return nil }
    }

    func phaseChanges(_ events: [CombatEvent]) -> [(from: Int, to: Int)] {
        events.compactMap { if case .bossPhase(let f, let t, _, _) = $0 { return (f, t) }; return nil }
    }

    func outcome(_ run: RunState) -> CombatOutcome? { if case .ended(let o) = run.combat?.cursor { return o }; return nil }

    /// The boss's HP after every event that changed it, with the event index.
    func bossHP(_ events: [CombatEvent], start: Int) -> [(index: Int, hp: Int)] {
        var out: [(Int, Int)] = []
        var hp = start
        for (i, e) in events.enumerated() {
            switch e {
            case .strike(let t) where t.attacker == .hero: hp = t.defenderHPLeft
            case .strike(let t) where t.attacker == .enemy: hp = t.attackerHPLeft
            case .heal(.enemy, _, _, _, let left): hp = left
            case .statusTick(let tick) where tick.side == .enemy: hp = tick.hpLeft
            default: continue
            }
            out.append((i, hp))
        }
        return out
    }

    // MARK: UT-BOSS-01: initialisation

    func test_UT_BOSS_01_initialisation() throws {
        for id in ["boss.pale_toll", "boss.mother_of_chains", "boss.extinguished_star"] as [ContentID] {
            let run = try bossFight(id)
            let data = try XCTUnwrap(database[id]?.bossData)
            let c = try XCTUnwrap(run.combat)
            XCTAssertEqual(c.enemy.phase, 1, "\(id)")
            XCTAssertNil(c.enemy.pendingPhase)
            XCTAssertEqual(c.enemy.dice.map(\.defID), data.dice)
            XCTAssertEqual(c.enemySide.stats.critRateMilli, Milli.from(balance.scaling.boss.critRate))
            XCTAssertEqual(c.enemySide.modifiers, [])
            XCTAssertEqual(rules.phaseCount(run), 2)
            var ascended = run
            ascended.ruleset.ascension = balance.scaling.boss.phase3FromAscension
            XCTAssertEqual(rules.phaseCount(ascended), 3)
            ascended.ruleset.ascension -= 1
            XCTAssertEqual(rules.phaseCount(ascended), 2)
        }
        // A normal enemy has no phases.
        var normal = try bossFight()
        normal.combat!.encounter = .normal
        XCTAssertNil(try rules.reachedPhase(normal))
    }

    // MARK: UT-BOSS-02: thresholds and the transition at the next round start

    func test_UT_BOSS_02_thresholdIsInclusiveAndExact() throws {
        var run = try bossFight()
        let maxHP = run.combat!.enemySide.stats.maxHP
        XCTAssertEqual(maxHP, 2044)
        // HP × 1000 ≤ 500 × max HP: 1022 of 2044 is phase 2, 1023 is not.
        for (hp, phase) in [(1023, nil), (1022, 2), (1, 2), (0, nil)] as [(Int, Int?)] {
            run.combat!.enemy.hp = hp
            XCTAssertEqual(try rules.reachedPhase(run), phase, "hp \(hp)")
        }
        // An odd maximum: 0.5 × 1021 = 510.5 → 510 is phase 2, 511 is not.
        run.combat!.enemySide.stats.maxHP = 1021
        run.combat!.enemy.hp = 511
        XCTAssertNil(try rules.reachedPhase(run))
        run.combat!.enemy.hp = 510
        XCTAssertEqual(try rules.reachedPhase(run), 2)
        // A pending phase is not reached again.
        run.combat!.enemy.pendingPhase = 2
        XCTAssertNil(try rules.reachedPhase(run))
    }

    func test_UT_BOSS_02_transitionAtTheNextRoundStart() throws {
        var seen = 0
        for code in Self.seeds {
            // O-16 (F5-141): the boss's max HP doubled (1022 → 2044); it starts 511 HP above the 50 % threshold, as
            // it did at full HP before, so the same fights reach the threshold.
            let run = try bossFight(seed: code, prepare: { $0.combat!.enemy.hp = $0.combat!.enemySide.stats.maxHP * 3 / 4 })
            let (events, final) = try play(run)
            let all = rounds(events)
            let maxHP = run.combat!.enemySide.stats.maxHP
            // The first event at which the boss is at ≤ 50 % and alive.
            let hp = bossHP(events, start: run.combat!.enemy.hp)
            guard let crossing = hp.first(where: { $0.hp > 0 && $0.hp * 1000 <= 500 * maxHP }) else { continue }
            let n = events[..<crossing.index].filter { if case .roundStarted = $0 { return true }; return false }.count - 1
            XCTAssertTrue(phaseChanges(all[n]).isEmpty, "no change within the round of the crossing")
            guard n + 1 < all.count else { continue }   // the fight ended in that round
            seen += 1
            let next = all[n + 1]
            // The transition is the very first thing of the next round.
            guard case .bossPhase(1, 2, let dice, let mods) = next[1] else { return XCTFail("\(code): \(next[1])") }
            XCTAssertEqual(dice, [])
            XCTAssertEqual(mods, [TimedModifier(source: EffectSource("boss.pale_toll"), stat: "speed", mode: .flat, amountMilli: 500, roundsLeft: nil)])
            // Tollenaar phase 2: Speed 1.0 + 0.5 from that round on.
            XCTAssertTrue(next.contains { if case .initiative(_, _, 1500) = $0 { return true }; return false }, code)
            XCTAssertEqual(phaseChanges(events).count, 1)
            XCTAssertEqual(final.combat!.enemy.phase, 2)
        }
        XCTAssertGreaterThan(seen, 2)
    }

    // MARK: Extra: several thresholds in one round, none skipped

    func test_severalThresholdsInOneRoundAreEnteredInOrder() throws {
        let level = balance.scaling.boss.phase3FromAscension
        // From full HP to below 20 % in round 1: phase 2 and phase 3 at the start of round 2, in that order.
        let run = try bossFight("boss.extinguished_star", ascension: level, hero: { $0.atkMilli = 12_000 }, prepare: {
            $0.combat!.enemy.hp = $0.combat!.enemySide.stats.maxHP * 15 / 100
        })
        var s = try harness.session(run)
        let first = try harness.step(&s)
        XCTAssertTrue(phaseChanges(first).isEmpty)
        guard s.run.combat!.enemy.hp > 0 else { return XCTFail("the boss died in round 1; choose a weaker hero") }
        XCTAssertEqual(s.run.combat!.enemy.pendingPhase, 3, "both thresholds reached, one pending phase")
        XCTAssertEqual(s.run.combat!.enemy.phase, 1)
        let second = try harness.step(&s)
        let changes = phaseChanges(second)
        XCTAssertEqual(changes.map(\.from), [1, 2])
        XCTAssertEqual(changes.map(\.to), [2, 3])
        XCTAssertTrue({ if case .bossPhase(1, 2, _, _) = second[1], case .bossPhase(2, 3, _, _) = second[2] { return true }; return false }())
        let c = s.run.combat!
        XCTAssertEqual(c.enemy.phase, 3)
        XCTAssertNil(c.enemy.pendingPhase)
        XCTAssertEqual(c.enemy.dice.count, 5, "the +1 die of phase 2 was not skipped")
        XCTAssertEqual(c.enemySide.modifiers.map(\.stat), ["atk"])
        XCTAssertEqual(c.enemySide.modifiers.first?.amountMilli, Milli.from(balance.scaling.boss.phase3ATKBonus))
        // Phase 3 keeps the effects of phase 2 (the shield every 3rd round), not those of phase 1 (Regen).
        let listeners = EffectResolver(database: database, balance: balance).listeners(s.run)
            .filter { $0.source.id == "boss.extinguished_star" }.map(\.path)
        XCTAssertEqual(listeners, ["boss.phases[1].effects[0]"])
        XCTAssertFalse(second.contains { if case .heal(.enemy, _, _, _, _) = $0 { return true }; return false }, "no phase-1 Regen")
        // Without the ascension level the same fight stops at phase 2.
        var plain = try bossFight("boss.extinguished_star", prepare: { $0.combat!.enemy.hp = $0.combat!.enemySide.stats.maxHP * 15 / 100 })
        plain.ruleset.ascension = 0
        var p = try harness.session(plain)
        _ = try harness.step(&p)
        XCTAssertEqual(p.run.combat!.enemy.pendingPhase, 2)
    }

    // MARK: Extra: a boss that dies never changes phase

    func test_aBossThatDiesDoesNotChangePhase() throws {
        // The threshold is passed and the boss dies in the same (last) round: the phase is marked (pendingPhase) but
        // never entered, so there is no transition and the phase at the end is the phase of that round.
        var found = 0
        for code in Self.seeds {
            // O-16 (F5-141): the boss's max HP doubled (1022 → 2044), so its HP and the hero's ATK are doubled too
            // (before: ATK 60–120, HP 520–640), the same fractions of the threshold.
            for atk in [120_000, 180_000, 240_000] { for hp in stride(from: 1040, through: 1280, by: 60) {
                let run = try bossFight(seed: code, hero: { $0.atkMilli = atk }, prepare: { $0.combat!.enemy.hp = hp })
                let (events, final) = try play(run)
                guard outcome(final) == .victory, let start = events.lastIndex(where: { if case .roundStarted = $0 { return true }; return false })
                else { continue }
                let maxHP = run.combat!.enemySide.stats.maxHP
                let hps = bossHP(events, start: hp)
                let before = hps.last { $0.index < start }?.hp ?? hp
                let passed = before * 1000 > 500 * maxHP
                    && hps.contains { $0.index > start && $0.hp > 0 && $0.hp * 1000 <= 500 * maxHP }
                guard passed else { continue }
                found += 1
                XCTAssertTrue(phaseChanges(events).isEmpty, code)
                XCTAssertEqual(final.combat!.enemy.pendingPhase, 2, "marked, never entered")
                XCTAssertEqual(final.combat!.enemy.phase, 1, code)
            } }
        }
        XCTAssertGreaterThan(found, 0)
        // The transition round itself: the boss enters phase 2 at the round start and dies in that round; the fight
        // ends in phase 2 and nothing else changes phase.
        let run = try bossFight(hero: { $0.atkMilli = 30_000 }, prepare: { $0.combat!.enemy.hp = 400; $0.combat!.enemy.pendingPhase = 2 })
        let (events, final) = try play(run)
        XCTAssertEqual(phaseChanges(events).map(\.to), [2])
        XCTAssertEqual(outcome(final), .victory)
        XCTAssertEqual(final.combat!.enemy.phase, 2)
    }

    // MARK: Extra: a transition resets nothing

    func test_aTransitionKeepsStatusesShieldsModifiersAndEcho() throws {
        var run = try bossFight()
        let own = TimedModifier(source: EffectSource("trait.chill"), stat: "def", mode: .flat, amountMilli: 1000, roundsLeft: 3)
        run.combat!.enemy.pendingPhase = 2
        run.combat!.enemySide.statuses = [StatusInstance(status: "scorch", stacks: 2, roundsLeft: 3)]
        run.combat!.enemySide.shield = 7
        run.combat!.enemySide.heldShield = 4
        run.combat!.enemySide.modifiers = [own]
        run.combat!.enemySide.echoAccMilli = 400
        run.combat!.enemySide.healedThisRound = 5
        run.combat!.hero.statuses = [StatusInstance(status: "curse_slow", stacks: 1, roundsLeft: 2)]
        let before = run
        let changes = rules.enterPendingPhases(&run)
        XCTAssertEqual(changes.map(\.to), [2])
        var expected = before
        expected.combat!.enemy.phase = 2
        expected.combat!.enemy.pendingPhase = nil
        expected.combat!.enemySide.modifiers = [own] + changes[0].addedModifiers
        XCTAssertEqual(run, expected, "only the phase, the pending phase and the added stats change")
        // Nothing pending: nothing changes.
        var again = run
        XCTAssertEqual(rules.enterPendingPhases(&again), [])
        XCTAssertEqual(again, run)
    }

    // MARK: UT-BOSS-03: the CORE boss rules

    func effects(_ events: [CombatEvent], source: String, trigger: String? = nil) -> [EffectLog] {
        events.compactMap { e -> EffectLog? in
            guard case .effect(let l) = e, l.source.hasPrefix(source), trigger == nil || l.trigger == trigger,
                  !l.detail.contains("budget") else { return nil }
            return l
        }
    }

    func test_UT_BOSS_03_paleTollPotionRule() throws {
        let threshold = balance.combat.decisionHPThreshold
        // Phase 1: the potion heals 30 % × 0.5 of max HP, shown at once; the rule fires once at onPotionUsed and
        // changes nothing more (F4-70).
        for (phase, healed) in [(1, 90), (2, 180)] {
            let run = try bossFight(hero: { $0.atkMilli = 1000 }, prepare: {
                $0.hero.hp = 100
                if phase == 2 { $0.combat!.enemy.pendingPhase = 2; $0.combat!.enemy.hp = 400 }
            })
            var s = try harness.session(run)
            _ = try s.advance(until: .nextDecision, threshold: threshold)
            XCTAssertNotNil(s.pendingDecision, "phase \(phase)")
            XCTAssertEqual(s.run.combat!.enemy.phase, phase)
            let hp = s.run.hero.hp
            let events = try s.decide("drink")
            XCTAssertTrue(events.contains(.potion(healed: healed, chargesLeft: run.hero.potionCharges - 1)), "phase \(phase): \(events)")
            XCTAssertEqual(s.run.hero.hp, hp + healed, "no correction afterwards")
            XCTAssertEqual(effects(events, source: "boss.pale_toll", trigger: "onPotionUsed").count, phase == 1 ? 1 : 0)
        }
    }

    func test_UT_BOSS_03_paleTollRerollCostIsPreparedNotActive() throws {
        // The rule itself (EXP): 3 % of max HP per Asgloed reroll, boss damage that can kill (F4-12).
        var run = try bossFight()
        let args: JSONValue = .object(["id": .string("boss.pale_toll"), "rule": .string("rerollCost"), "pctMaxHP": .string("{rerollHPPct}")])
        XCTAssertEqual(try rules.custom("boss.pale_toll", args, &run), "−18 HP")
        XCTAssertEqual(run.hero.hp, 600 - 18)
        run.hero.hp = 10
        _ = try rules.custom("boss.pale_toll", args, &run)
        XCTAssertEqual(run.hero.hp, 0)
        XCTAssertThrowsError(try rules.custom("boss.pale_toll", .object(["rule": .string("tollTwice")]), &run)) {
            XCTAssertEqual($0 as? BossRules.Error, .unknownRule(boss: "boss.pale_toll", rule: "tollTwice"))
        }
        // Not active yet: combat rerolls (onReroll) come with Fase 8, so a whole fight never runs it.
        let (events, _) = try play(try bossFight(hero: { $0.atkMilli = 3000 }))
        XCTAssertFalse(events.contains { if case .effect(let l) = $0 { return l.detail.contains("rerollCost") || l.trigger == "rerollCost" }; return false })
    }

    func test_UT_BOSS_03_motherOfChainsWithEchoAndCounters() throws {
        // Phase 2: the hero's highest die counts as 1 each round (pipeline step 5, once); the Echo then takes the
        // highest *remaining* striking die and a counter the lowest (which is now 1).
        var echoes = 0, counters = 0
        for code in Self.seeds.prefix(4) {
            let run = try bossFight("boss.mother_of_chains", seed: code, dice: ["die.bone", "die.bone", "die.bone"],
                                    hero: { $0.atkMilli = 3000; $0.speedMilli = 2000; $0.counterMilli = 400 },
                                    prepare: { $0.combat!.enemy.pendingPhase = 2; $0.combat!.enemy.hp = 500 })
            let (events, _) = try play(run)
            for round in rounds(events) {
                guard case .diceRolled(.hero, let values, _)? = round.first(where: { if case .diceRolled(.hero, _, _) = $0 { return true }; return false }) else { continue }
                XCTAssertTrue(values.contains(1), "\(code) \(values)")
                let t = traces(round)
                if let echo = t.first(where: { $0.kind == .echo && $0.attacker == .hero }) {
                    echoes += 1
                    XCTAssertEqual(echo.value, values.max())
                }
                for c in t where c.kind == .counter && c.attacker == .hero { counters += 1; XCTAssertEqual(c.value, 1) }
            }
        }
        XCTAssertGreaterThan(echoes, 0)
        XCTAssertGreaterThan(counters, 0)
        // Exactly one change per round, by the boss, at step 5; none in phase 1.
        let phase2 = try bossFight("boss.mother_of_chains", hero: { $0.atkMilli = 3000 }, prepare: { $0.combat!.enemy.pendingPhase = 2 })
        var s = try harness.session(phase2)
        _ = try harness.step(&s)
        let roll = try XCTUnwrap(s.run.combat!.lastRolls.hero)
        let changes = roll.roll.dice.flatMap(\.trace).filter { $0.source.hasPrefix("boss.mother_of_chains") }
        XCTAssertEqual(changes.count, roll.roll.dice.map(\.base).max() == 1 ? 0 : 1)
        XCTAssertEqual(changes.first?.step, 5)
        XCTAssertEqual(changes.first?.to, 1)
        var one = try harness.session(try bossFight("boss.mother_of_chains", hero: { $0.atkMilli = 3000 }))
        _ = try harness.step(&one)
        XCTAssertFalse(try XCTUnwrap(one.run.combat!.lastRolls.hero).roll.dice.flatMap(\.trace).contains { $0.source.hasPrefix("boss.") })
    }

    func test_UT_BOSS_03_extinguishedStar() throws {
        // Phase 1: Regen 3 % of max HP at each round start, under the heal cap (once per round).
        let run = try bossFight("boss.extinguished_star", hero: { $0.atkMilli = 1500; $0.maxHP = 3000 }, prepare: {
            $0.combat!.enemy.hp = $0.combat!.enemySide.stats.maxHP * 4 / 5
        })
        let maxHP = run.combat!.enemySide.stats.maxHP
        let regen = Int((Double(maxHP) * 0.03).rounded(.toNearestOrAwayFromZero))
        let (events, final) = try play(run)
        let all = rounds(events)
        for (n, round) in all.enumerated() {
            let phase1 = phaseChanges(Array(events[..<events.firstIndex(of: round[0])!])).isEmpty && phaseChanges(round).isEmpty
            let heals = effects(round, source: "boss.extinguished_star", trigger: "onRoundStart").filter { $0.effect == "healPct" }
            XCTAssertEqual(heals.count, phase1 ? 1 : 0, "round \(n + 1)")
            if let h = heals.first, phase1 { XCTAssertTrue(h.detail == "+\(regen) HP" || h.detail.hasPrefix("+"), h.detail) }
        }
        // Phase 2: +1 die, and a shield of 10 % of max HP in rounds 3, 6, 9 … of the fight (F4-74), not in between.
        let star = try bossFight("boss.extinguished_star", hero: { $0.atkMilli = 1000; $0.maxHP = 3000 }, prepare: {
            $0.combat!.enemy.pendingPhase = 2
        })
        let shield = Int((Double(star.combat!.enemySide.stats.maxHP) * 0.1).rounded(.toNearestOrAwayFromZero))
        let (starEvents, starFinal) = try play(star)
        let starRounds = rounds(starEvents)
        XCTAssertGreaterThan(starRounds.count, 6)
        for (n, round) in starRounds.enumerated() where n + 1 < starRounds.count {
            let shields = effects(round, source: "boss.extinguished_star").filter { $0.effect == "addShield" }
            XCTAssertEqual(shields.map(\.detail), (n + 1) % 3 == 0 ? ["+\(shield) shield"] : [], "round \(n + 1)")
            let enemyDice = round.compactMap { e -> Int? in if case .diceRolled(.enemy, let v, _) = e { return v.count }; return nil }
            XCTAssertEqual(enemyDice, [5], "round \(n + 1)")
        }
        XCTAssertEqual(starFinal.combat!.enemy.phase, 2)
        _ = final
    }

    // MARK: UT-BOSS-04: the generic phase 3 (Asniveau ≥ 6)

    func test_UT_BOSS_04_phase3AddsATK() throws {
        let level = balance.scaling.boss.phase3FromAscension
        let run = try bossFight(ascension: level, hero: { $0.atkMilli = 1000 }, prepare: {
            $0.combat!.enemy.hp = 150; $0.combat!.enemy.pendingPhase = 3
        })
        let atk = run.combat!.enemySide.stats.atkMilli
        var s = try harness.session(run)
        let events = try harness.step(&s)
        XCTAssertEqual(phaseChanges(events).map(\.to), [2, 3])
        let enemy = traces(events).filter { $0.attacker == .enemy && $0.hit }
        let stats = StatModifierStack(database: database, balance: balance)
            .effective(s.run.combat!.enemySide.stats, modifiers: s.run.combat!.enemySide.modifiers)
        XCTAssertEqual(stats.atkMilli, Int((Double(atk) * 1.2).rounded(.toNearestOrAwayFromZero)))
        XCTAssertEqual(stats.speedMilli, 1500, "the Speed of phase 2 stays")
        XCTAssertFalse(enemy.isEmpty || enemy.allSatisfy { $0.base == 0 })
    }

    // MARK: UT-BOSS-05: immunity (F4-19)

    func test_UT_BOSS_05_immunity() throws {
        XCTAssertEqual([0, 1, 2, 6].map { BossRules.immunity($0, penalized: true) }, [0, 1, 1, 5])
        XCTAssertEqual(BossRules.immunity(6, penalized: false), 6)
        var checked = 0
        for code in Self.seeds.prefix(4) {
            // The Grafhond fires at the end of round 1 (scheduled for round 2): the boss keeps its 3 dice, each −1 (min 1)
            // in round 2 only. Without the pet, rounds 1 and 2 roll the same values (the pet draws nothing).
            let with = try bossFight(seed: code, pet: "pet.grave_hound", hero: { $0.atkMilli = 1000 })
            let without = try bossFight(seed: code, hero: { $0.atkMilli = 1000 })
            let a = rounds(try play(with).events), b = rounds(try play(without).events)
            guard a.count > 2, b.count > 2 else { continue }
            func enemy(_ r: [CombatEvent]) -> [Int] { for e in r { if case .diceRolled(.enemy, let v, _) = e { return v } }; return [] }
            XCTAssertEqual(enemy(a[0]), enemy(b[0]))
            XCTAssertEqual(enemy(a[1]), enemy(b[1]).map { BossRules.immunity($0, penalized: true) }, code)
            XCTAssertEqual(enemy(a[1]).count, 3, "a boss loses no die")
            XCTAssertEqual(effects(a[1], source: "pet.grave_hound").map(\.detail), ["boss immune: boss dice −1 this round"])
            checked += 1
        }
        XCTAssertGreaterThan(checked, 1)
    }

    // MARK: UT-BOSS-06: boss rite and crit

    func test_UT_BOSS_06_riteAndCrit() throws {
        var rites = 0, crits = 0, strikes = 0
        for code in Self.seeds {
            let (events, _) = try play(try bossFight(seed: code, hero: { $0.atkMilli = 1000; $0.maxHP = 3000 }))
            for e in events { if case .diceRolled(.enemy, _, let rite?) = e { rites += 1; XCTAssertTrue(rite.rawValue.hasPrefix("combo.")) } }
            for t in traces(events) where t.attacker == .enemy && t.kind == .normal {
                strikes += 1
                XCTAssertEqual(t.critChance, balance.scaling.boss.critRate, accuracy: 1e-12)
                if t.crit && t.critReason == .roll { crits += 1 }
            }
        }
        XCTAssertGreaterThan(rites, 20)
        XCTAssertGreaterThan(crits, 0)
        XCTAssertGreaterThan(strikes, 100)
    }

    // MARK: Extra: onBossStart, sudden death, closing

    func test_onBossStartFiresOnceOnlyAgainstABoss() throws {
        var defs = database.definitions
        defs["relic.last_stand"]!.effects = [EffectSpec(trigger: "onBossStart", triggerParam: nil, condition: nil,
                                                        effect: .object(["addShield": .object(["amount": .int(1)])]),
                                                        budget: nil, stacking: nil, fallback: nil, requires: [])]
        database = ContentDatabase(profile: database.profile, packs: database.packs, definitions: defs, localization: database.localization,
                                   locOrigin: database.locOrigin, tags: database.tags, deprecated: database.deprecated,
                                   contentHash: database.contentHash)
        var run = try bossFight()
        run.metaSnapshot.relics = [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)]
        let (events, _) = try play(run)
        let fired = events.indices.filter { if case .effect(let l) = events[$0] { return l.trigger == "onBossStart" }; return false }
        XCTAssertEqual(fired.count, 1)
        let firstRoll = try XCTUnwrap(events.firstIndex { if case .diceRolled = $0 { return true }; return false })
        XCTAssertLessThan(fired[0], firstRoll, "round 1, before the rolls")
        var normal = run
        normal.combat!.encounter = .normal
        XCTAssertFalse(try play(normal).events.contains { if case .effect(let l) = $0 { return l.trigger == "onBossStart" }; return false })
    }

    func test_suddenDeathStartsAtRound20ForBosses() throws {
        let run = try bossFight("boss.extinguished_star", hero: { $0.atkMilli = 700; $0.maxHP = 20_000; $0.counterMilli = 200 })
        let all = rounds(try play(run).events)
        XCTAssertGreaterThan(all.count, 21)
        for (n, round) in all.enumerated() {
            let factor = CombatEngine.suddenDeathFactor(round: n + 1, boss: true, balance)
            XCTAssertEqual(factor > 1, n + 1 >= balance.suddenDeath.bossStartRound)
            for t in traces(round) where t.hitReason != .noStrike { XCTAssertEqual(t.damageFactor, factor, "round \(n + 1)") }
        }
    }

    func test_closingABossFight() throws {
        // Victory: Kill Recovery, onCombatEnd, statuses cleared, the phase stays as it was.
        let win = try bossFight(hero: { $0.atkMilli = 40_000; $0.killRecoveryMilli = 100 }, prepare: {
            $0.combat!.enemy.hp = 300; $0.combat!.enemy.pendingPhase = 2
            $0.combat!.enemySide.statuses = [StatusInstance(status: "scorch", stacks: 1, roundsLeft: 9)]
        })
        let (events, final) = try play(win)
        XCTAssertEqual(outcome(final), .victory)
        XCTAssertEqual(events.last, .combatEnded(outcome: .victory))
        XCTAssertTrue(events.contains { if case .heal(.hero, "killRecovery", _, _, _) = $0 { return true }; return false })
        XCTAssertEqual(final.combat!.enemySide.statuses, [])
        XCTAssertEqual(final.combat!.enemy.phase, 2)
        // Defeat against a boss: the fight ends the same way, without Kill Recovery.
        let lose = try bossFight(hero: { $0.atkMilli = 500; $0.maxHP = 50 }, prepare: { $0.hero.potionCharges = 0 })
        let (lost, lostFinal) = try play(lose)
        XCTAssertEqual(outcome(lostFinal), .defeat)
        XCTAssertEqual(lost.last, .combatEnded(outcome: .defeat))
        XCTAssertFalse(lost.contains { if case .heal(_, "killRecovery", _, _, _) = $0 { return true }; return false })
    }

    func test_PT_07_08_randomBossFights() throws {
        var rng = SeededRNG(seed: 0xB055)
        let bosses: [ContentID] = ["boss.pale_toll", "boss.mother_of_chains", "boss.extinguished_star"]
        let dice: [ContentID] = ["die.bone", "die.iron", "die.gold", "die.blood", "die.twin", "die.thorn", "die.echo", "die.crown"]
        var phases = 0
        for i in 0..<30 {
            let seed = RunSeed(UInt64(rng.nextInt(upperBound: Int(Int32.max))))
            let row = (0..<rng.nextInt(in: 1...5)).map { _ in dice[rng.nextInt(upperBound: dice.count)] }
            let atk = rng.nextInt(in: 2000...20_000), hp = rng.nextInt(in: 100...1500), speed = rng.nextInt(in: 600...2000)
            let counter = rng.nextInt(in: 0...400), ascension = rng.nextInt(in: 0...1) * balance.scaling.boss.phase3FromAscension
            let pet: ContentID? = rng.nextInt(upperBound: 2) == 0 ? nil : "pet.grave_hound"
            let run = try bossFight(bosses[i % bosses.count], seed: seed.code, dice: row, pet: pet, ascension: ascension, hero: {
                $0.atkMilli = atk; $0.maxHP = hp; $0.speedMilli = speed; $0.counterMilli = counter
            })
            let (events, final) = try play(run)   // audit mode: A1–A9 after every event
            XCTAssertNotNil(outcome(final))
            phases += phaseChanges(events).count
            // Never a phase back, never one skipped, never one after the end.
            let changes = phaseChanges(events)
            for (k, c) in changes.enumerated() { XCTAssertEqual(c.to, c.from + 1); XCTAssertEqual(c.from, k + 1) }
        }
        XCTAssertGreaterThan(phases, 10)
    }

    // MARK: Determinism and resume (DT-09 on boss fights)

    func test_bossFightsAreDeterministicAndResumable() throws {
        var phases = 0
        for (i, code) in Self.seeds.prefix(4).enumerated() {
            for (j, boss) in (["boss.pale_toll", "boss.mother_of_chains", "boss.extinguished_star"] as [ContentID]).enumerated() {
                let run = try bossFight(boss, seed: code, pet: "pet.grave_hound", hero: { $0.speedMilli = 1400; $0.counterMilli = 200 })
                let a = try play(run), b = try play(run)
                XCTAssertEqual(a.events, b.events)
                XCTAssertEqual(a.final, b.final)
                phases += phaseChanges(a.events).count
                let label = "\(boss) \(code)"
                XCTAssertEqual(try harness.verify(run, directory: dir.appendingPathComponent("v\(i)-\(j)")), [], label)
                XCTAssertEqual(try harness.chained(run, directory: dir.appendingPathComponent("c\(i)-\(j)")).problems, [], label)
            }
        }
        XCTAssertGreaterThan(phases, 3, "transitions were part of the resumed fights")
    }
}
