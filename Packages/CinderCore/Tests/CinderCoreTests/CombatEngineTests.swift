import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 7: the CombatEngine with the real rules (GAME_DESIGN §6.1, BALANCING §3, F4-1..F4-33, F4-64..F4-68).
/// UT-CMB-01..10, PT-07, PT-08 and the step's extra cases (order, triggers, several strikes per side, a side without a
/// strike, resume, edges of sudden death and the heal cap). Every fight is played through the ResumeHarness with the
/// engine in audit mode, so the PT-08 invariants are checked after every event of every fight here.
final class CombatEngineTests: XCTestCase {
    var database: ContentDatabase!
    var balance: BalanceConfig!
    var dir: URL!

    override func setUpWithError() throws {
        database = try PackLoader.load(profile: .expanded).database
        balance = try BalanceConfig.load(profile: .expanded)
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-engine-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    var harness: ResumeHarness { ResumeHarness(database: database, balance: balance) }
    static let seed = "7ZK3-M9QW-1XHT-R"

    // MARK: Helpers

    /// A fight on floor 1 of Stage 1 (expanded). `dice` replaces the row (an empty list leaves the Vuist), `hero` changes the
    /// hero's frozen stats, `prepare` changes the fight before round 1.
    func fight(seed: String = seed, enemy: ContentID = "enemy.chain_knight", encounter: CombatState.Encounter = .normal,
               hp: Int? = nil, dice: [ContentID]? = nil, relics: [RelicLoadoutEntry] = [], pet: ContentID? = nil,
               hero: ((inout CombatStats) -> Void)? = nil, prepare: ((inout RunState) -> Void)? = nil) throws -> RunState {
        var meta = MetaLoadout.empty
        meta.relics = relics
        meta.pet = pet.map { .init(defID: $0, level: 1) }
        var run = try RunFactory.newRun(runID: CombatScenario.runID, seed: try XCTUnwrap(RunSeed(code: seed)), ruleset: .expanded,
                                        stage: "stage.gravefields", meta: meta, database: database, balance: balance)
        if let dice {
            let row = run.hero.dice.indices.filter { run.hero.dice[$0].location.area == .row }
                .sorted { run.hero.dice[$0].location.index < run.hero.dice[$1].location.index }
            for (n, i) in row.enumerated() {
                if n < dice.count { run.hero.dice[i].defID = dice[n] } else { run.hero.dice[i].location = .reserve(n) }
            }
        }
        var stats = StatModifierStack(database: database, balance: balance).hero(run).combatStats
        hero?(&stats)
        run.hero.hp = hp ?? stats.maxHP
        let factory = EnemyFactory(database: database, balance: balance)
        try factory.start(&run, enemy: enemy, encounter: encounter, heroStats: stats)
        prepare?(&run)
        return run
    }

    func play(_ run: RunState) throws -> (events: [CombatEvent], final: RunState) {
        let p = try harness.uninterrupted(run)
        return (p.events, p.final)
    }

    func traces(_ events: [CombatEvent]) -> [StrikeTrace] {
        events.compactMap { if case .strike(let t) = $0 { return t }; return nil }
    }

    /// The events per round (index 0 = round 1); decisions between rounds belong to the round before.
    func rounds(_ events: [CombatEvent]) -> [[CombatEvent]] {
        var out: [[CombatEvent]] = []
        for e in events {
            if case .roundStarted = e { out.append([]) }
            if !out.isEmpty { out[out.count - 1].append(e) }
        }
        return out
    }

    func outcome(_ run: RunState) -> CombatOutcome? { if case .ended(let o) = run.combat?.cursor { return o }; return nil }

    func diceValues(_ round: [CombatEvent], _ side: RollSide) -> [Int] {
        for e in round { if case .diceRolled(let s, let v, _) = e, s == side { return v } }
        return []
    }

    func roundEnded(_ round: [CombatEvent]) -> Bool { round.contains { if case .roundEnded = $0 { return true }; return false } }

    // MARK: UT-CMB-01: round order (GAME_DESIGN §6.1)

    func test_UT_CMB_01_roundOrder() throws {
        let run = try fight(hp: 60)
        let (events, final) = try play(run)
        XCTAssertNotNil(outcome(final))
        for (n, round) in rounds(events).enumerated() {
            func index(_ match: (CombatEvent) -> Bool) -> Int? { round.firstIndex(where: match) }
            XCTAssertEqual(round.first, .roundStarted(round: n + 1))
            let hero = try XCTUnwrap(index { if case .diceRolled(.hero, _, _) = $0 { return true }; return false })
            let enemy = try XCTUnwrap(index { if case .diceRolled(.enemy, _, _) = $0 { return true }; return false })
            let initiative = try XCTUnwrap(index { if case .initiative = $0 { return true }; return false })
            let firstStrike = try XCTUnwrap(index { if case .strike = $0 { return true }; return false })
            XCTAssertTrue(hero < enemy && enemy < initiative && initiative < firstStrike, "round \(n + 1)")
            if let end = index({ if case .roundEnded = $0 { return true }; return false }) {
                XCTAssertFalse(round[(end + 1)...].contains { if case .strike = $0 { return true }; return false })
            }
        }
        // The rolls draw on stream `combat` in the order hero, enemy (and nothing before them in round 1).
        var copy = run
        let ctx = CombatContext(database: database, balance: balance, ruleset: run.ruleset)
        let env = RollEnvironment(round: 1)
        let heroRoll = try ctx.pipeline.rollHeroCombat(&copy, environment: env)
        let enemyRoll = try ctx.pipeline.rollEnemy(run.combat!.enemy.dice.map(\.defID), environment: env, rng: &copy.rng)
        let first = rounds(events)[0]
        XCTAssertEqual(diceValues(first, .hero), heroRoll.dice.map(\.final))
        XCTAssertEqual(diceValues(first, .enemy), enemyRoll.dice.map(\.final))
    }

    // MARK: UT-CMB-02: initiative (equal → hero)

    func test_UT_CMB_02_initiative() throws {
        for (speed, first) in [(800, RollSide.hero), (790, .enemy), (1000, .hero)] {
            let (events, _) = try play(try fight(hero: { $0.speedMilli = speed }))
            let round = rounds(events)[0]
            XCTAssertTrue(round.contains(.initiative(first: first, heroSpeedMilli: speed, enemySpeedMilli: 800)), "speed \(speed)")
            XCTAssertEqual(traces(round).first?.attacker, first, "speed \(speed)")
        }
        // Ketenvloek counts: the hero at 0.9 Speed with Ketenvloek (−0.2) is slower than the Ketenknecht.
        let slowed = try fight(hero: { $0.speedMilli = 900 }) {
            $0.combat!.hero.statuses = [StatusInstance(status: "curse_slow", stacks: 1, roundsLeft: 1)]
        }
        let round = rounds(try play(slowed).events)
        XCTAssertTrue(round[0].contains(.initiative(first: .enemy, heroSpeedMilli: 700, enemySpeedMilli: 800)))
        XCTAssertTrue(round[1].contains(.initiative(first: .hero, heroSpeedMilli: 900, enemySpeedMilli: 800)), "expired after one round")
    }

    // MARK: UT-CMB-03: Echo accumulator (BALANCING §3.4, F4-27, F4-64)

    func test_UT_CMB_03_echoAccumulator() throws {
        let run = try fight(hero: { $0.speedMilli = 1600; $0.atkMilli = 2000; $0.maxHP = 400 })
        let (events, final) = try play(run)
        let all = rounds(events)
        XCTAssertGreaterThan(all.count, 6)
        var acc = 0
        for (n, round) in all.enumerated() {
            acc += 600
            let expected = acc >= 1000
            if expected { acc -= 1000 }
            let t = traces(round)
            let echoes = t.filter { $0.kind == .echo && $0.attacker == .hero }
            if !roundEnded(round), echoes.isEmpty { continue }   // the last round may stop before the Echo
            XCTAssertEqual(echoes.count, expected ? 1 : 0, "round \(n + 1)")
            guard let echo = echoes.first else { continue }
            XCTAssertEqual(echo.value, diceValues(round, .hero).max(), "highest striking die")
            XCTAssertNotEqual(echo.critReason, .natural)
            XCTAssertEqual(echo.multRaw == 0 || echo.multRaw == 1, true, "rite mult 1")
            // Right after the hero's own last strike.
            let i = try XCTUnwrap(t.firstIndex(of: echo))
            XCTAssertEqual(t[..<i].filter { $0.attacker == .hero && $0.kind == .normal }.count, diceValues(round, .hero).count)
        }
        if roundEnded(all.last!) { XCTAssertEqual(final.combat!.hero.echoAccMilli, acc) }
        // Speed 1.0 never echoes; Speed 2.0 at most once per round.
        XCTAssertFalse(traces(try play(try fight()).events).contains { $0.kind == .echo })
        for round in rounds(try play(try fight(hero: { $0.speedMilli = 2000; $0.atkMilli = 2000 })).events) {
            XCTAssertLessThanOrEqual(traces(round).filter { $0.kind == .echo }.count, balance.caps.echoPerRound)
        }
    }

    // MARK: UT-CMB-04: Tweeling, Doornsteen, Vuist (F4-40, F4-64)

    func test_UT_CMB_04_twinThornFist() throws {
        // A Tweeling strikes twice.
        for round in rounds(try play(try fight(dice: ["die.twin", "die.bone", "die.bone"], hero: { $0.atkMilli = 3000 })).events)
        where roundEnded(round) {
            XCTAssertEqual(traces(round).filter { $0.attacker == .hero && $0.kind == .normal }.count, 4)
        }
        // A Doornsteen does not strike: no draws, no damage, no strike count; it adds Counter (perPip).
        let thorn = try fight(dice: ["die.thorn", "die.bone", "die.bone"], hero: { $0.atkMilli = 3000 })
        let (events, final) = try play(thorn)
        var counted = 0
        for round in rounds(events) {
            let hero = traces(round).filter { $0.attacker == .hero && $0.kind != .counter }
            let thornTrace = try XCTUnwrap(hero.first)
            XCTAssertEqual(thornTrace.hitReason, .noStrike)
            XCTAssertNil(thornTrace.draws)
            XCTAssertEqual(thornTrace.hpDamage, 0)
            XCTAssertEqual(thornTrace.value, diceValues(round, .hero)[0])
            counted += hero.filter { $0.hitReason != .noStrike }.count
        }
        XCTAssertEqual(final.combat!.hero.counters.strikes, counted)
        // The Vuist: one strike of value 1 per round.
        let fist = try fight(dice: [], hero: { $0.atkMilli = 20000 })
        for round in rounds(try play(fist).events) {
            XCTAssertEqual(diceValues(round, .hero), [balance.combat.fistValue])
            let hero = traces(round).filter { $0.attacker == .hero && $0.kind == .normal }
            XCTAssertEqual(hero.map(\.value), [balance.combat.fistValue])
        }
    }

    // MARK: UT-CMB-05: counters (F4-9)

    func test_UT_CMB_05_counters() throws {
        var seen = 0
        for code in CombatResumeTests.seeds {
            let run = try fight(seed: code, dice: ["die.thorn", "die.bone", "die.iron"],
                                hero: { $0.counterMilli = 400; $0.maxHP = 400; $0.atkMilli = 3000 })
            let (events, _) = try play(run)
            for round in rounds(events) {
                let t = traces(round)
                for (i, trace) in t.enumerated() where trace.kind == .counter {
                    seen += 1
                    let source = t[i - 1]
                    XCTAssertTrue(source.counter, "a counter follows a strike that rolled one")
                    XCTAssertTrue(source.kind == .normal || source.kind == .echo)
                    XCTAssertEqual(trace.attacker, source.attacker.opponent)
                    XCTAssertFalse(trace.counter, "never a counter on a counter")
                    XCTAssertNil(trace.draws?.counter, "a counter draws no counter chance")
                    if trace.hit { XCTAssertEqual(trace.riteMult(), 1) }
                    // Lowest striking die of the round; the Doornsteen does not count.
                    XCTAssertEqual(trace.value, Array(diceValues(round, .hero).dropFirst()).min())
                }
                // A counter never follows a miss of a dead defender, nor a strike that killed.
                for trace in t where trace.killed { XCTAssertFalse(trace.counter) }
            }
        }
        XCTAssertGreaterThan(seen, 5)
    }

    // MARK: UT-CMB-06: potion decision (< 40 %, between rounds, once per round)

    func test_UT_CMB_06_potionDecision() throws {
        let run = try fight(hp: 50)
        let threshold = balance.combat.decisionHPThreshold
        var s = try harness.session(run)
        _ = try s.advance(until: .nextDecision, threshold: threshold)
        XCTAssertEqual(s.cursor, .decision(.potion))
        let hp = s.run.hero.hp
        XCTAssertLessThan(hp * 1000, Milli.from(threshold) * 120)
        let charges = s.run.hero.potionCharges
        var drink = s
        let events = try drink.decide("drink")
        let heal = min(36, 120 - hp)
        XCTAssertEqual(Array(events.prefix(2)), [.decided(kind: .potion, option: "drink"), .potion(healed: heal, chargesLeft: charges - 1)])
        XCTAssertEqual(drink.run.hero.hp, hp + heal)
        XCTAssertEqual(drink.run.combat!.hero.counters.potionsThisRound, 1)
        XCTAssertEqual(drink.cursor, .roundStart(2), "between rounds: the next round has not started")
        var skip = s
        XCTAssertEqual(try skip.decide("skip"), [.decided(kind: .potion, option: "skip")])
        XCTAssertEqual(skip.run.hero.hp, hp)
        // Without charges there is no decision.
        let none = try fight(hp: 50, prepare: { $0.hero.potionCharges = 0 })
        XCTAssertFalse(try play(none).events.contains { if case .decision = $0 { return true }; return false })
    }

    // MARK: UT-CMB-07: statuses in the fight (F4-14, F4-26, F4-63)

    func test_UT_CMB_07_statuses() throws {
        let run = try fight(hero: { $0.atkMilli = 2000; $0.maxHP = 400 }) {
            $0.combat!.hero.statuses = [StatusInstance(status: "scorch", stacks: 2, roundsLeft: 2)]
        }
        let all = rounds(try play(run).events)
        let ticks = all.map { $0.compactMap { e -> StatusTick? in if case .statusTick(let t) = e { return t }; return nil } }
        XCTAssertEqual(ticks[0].map(\.damage), [4])
        XCTAssertEqual(ticks[1].map(\.damage), [4])
        XCTAssertEqual(ticks[2], [], "two rounds")
        // Kilte (trait.chill): a hit of the enemy puts Ketenvloek on the hero (onHit).
        let chill = try fight(hero: { $0.atkMilli = 2000; $0.maxHP = 400 }) { $0.combat!.enemy.traits = ["trait.chill"] }
        let (events, _) = try play(chill)
        let applied = events.firstIndex { if case .effect(let l) = $0 { return l.source == "trait.chill" && l.trigger == "onHit" }; return false }
        let i = try XCTUnwrap(applied)
        let next = events[i...].first { if case .initiative = $0 { return true }; return false }
        guard case .initiative(_, let speed, _)? = next else { return XCTFail("no later round") }
        XCTAssertEqual(speed, 800, "Speed 1.0 − 0.2")
    }

    // MARK: UT-CMB-08: sudden death (F4-11)

    func test_UT_CMB_08_suddenDeath() throws {
        XCTAssertEqual(CombatEngine.suddenDeathFactor(round: 11, boss: false, balance), 1)
        XCTAssertEqual(CombatEngine.suddenDeathFactor(round: 12, boss: false, balance), 1.15, accuracy: 1e-12)
        XCTAssertEqual(CombatEngine.suddenDeathFactor(round: 14, boss: false, balance), 1.45, accuracy: 1e-12)
        XCTAssertEqual(CombatEngine.suddenDeathFactor(round: 19, boss: true, balance), 1)
        XCTAssertEqual(CombatEngine.suddenDeathFactor(round: 20, boss: true, balance), 1.15, accuracy: 1e-12)
        let off = try balance.with { $0.suddenDeath.enabled = false }
        XCTAssertEqual(CombatEngine.suddenDeathFactor(round: 30, boss: false, off), 1)

        // A long fight: every strike (normal, Echo, Counter) carries the factor of its round; Schroei does not.
        let run = try fight(hero: { $0.atkMilli = 1000; $0.maxHP = 2000; $0.counterMilli = 200; $0.speedMilli = 1500 }) {
            $0.combat!.hero.statuses = [StatusInstance(status: "scorch", stacks: 1, roundsLeft: 40)]
        }
        let all = rounds(try play(run).events)
        XCTAssertGreaterThan(all.count, 13)
        for (n, round) in all.enumerated() {
            let factor = CombatEngine.suddenDeathFactor(round: n + 1, boss: false, balance)
            for t in traces(round) where t.hitReason != .noStrike { XCTAssertEqual(t.damageFactor, factor, "round \(n + 1)") }
            for e in round { if case .statusTick(let tick) = e { XCTAssertEqual(tick.damage, 2, "round \(n + 1)") } }
        }
    }

    // MARK: UT-CMB-09: a kill stops the remaining strikes

    func test_UT_CMB_09_killEndsTheFight() throws {
        var outcomes = Set<CombatOutcome>()
        for code in CombatResumeTests.seeds {
            for (enemy, hp) in [("enemy.chain_knight", 120), ("enemy.mourning_wolf", 20)] as [(ContentID, Int)] {
                let (events, final) = try play(try fight(seed: code, enemy: enemy, hp: hp))
                let o = try XCTUnwrap(outcome(final))
                outcomes.insert(o)
                let last = try XCTUnwrap(rounds(events).last)
                let t = traces(last)
                let kill = try XCTUnwrap(t.lastIndex { $0.killed })
                XCTAssertEqual(kill, t.count - 1, "nothing strikes after the kill")
                XCTAssertEqual(t[kill].attacker, o == .victory ? .hero : .enemy)
                XCTAssertFalse(roundEnded(last), "the round does not end normally")
                XCTAssertEqual(events.last, .combatEnded(outcome: o))
                XCTAssertNil(final.combat!.pendingDecision)
            }
        }
        XCTAssertEqual(outcomes, [.victory, .defeat])
    }

    // MARK: UT-CMB-10: simultaneous death and Laatste Wake (F4-13, F4-42)

    func test_UT_CMB_10_lastWakeAndSimultaneousDeath() throws {
        // Laatste Wake: the lethal hit leaves the hero at 1 HP, without onKill; the next lethal hit ends the fight.
        let run = try fight(hp: 3, relics: [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)], hero: { $0.atkMilli = 1000 })
        let (events, final) = try play(run)
        let wake = events.filter { if case .effect(let l) = $0 { return l.source == "relic.last_stand" && l.effect == "surviveLethal" && !l.detail.contains("budget") }; return false }
        XCTAssertEqual(wake.count, 1)
        if case .effect(let l) = wake[0] { XCTAssertTrue(l.detail.contains("1 HP"), l.detail) }
        XCTAssertEqual(outcome(final), .defeat)
        XCTAssertEqual(final.counters.resources.lastWakeUsed, 1)
        let lethal = traces(events).filter { $0.attacker == .enemy && $0.killed }
        XCTAssertEqual(lethal.count, 2, "one survived, one fatal")

        // A counter that kills the attacker ends the fight with the counter as last strike (target alive first).
        var found = 0
        for code in CombatResumeTests.seeds + ["0000-0000-0000-2", "0000-0000-0000-3", "0000-0000-0000-4"] {
            let r = try fight(seed: code, hero: { $0.counterMilli = 400; $0.speedMilli = 500 }) { $0.combat!.enemy.hp = 1 }
            let (ev, fin) = try play(r)
            let t = traces(ev)
            guard let last = t.last, last.kind == .counter else { continue }
            found += 1
            XCTAssertEqual(last.attacker, .hero)
            XCTAssertTrue(last.killed)
            XCTAssertEqual(outcome(fin), .victory)
            XCTAssertGreaterThan(fin.hero.hp, 0, "the defender lived when it countered")
        }
        XCTAssertGreaterThan(found, 0)
    }

    // MARK: Extra: determinism and order

    func test_sameInputSameFight() throws {
        for code in CombatResumeTests.seeds {
            let run = try fight(seed: code, dice: ["die.twin", "die.crown", "die.gold"], pet: "pet.ash_raven",
                                hero: { $0.speedMilli = 1400; $0.counterMilli = 100 })
            let a = try CombatScenario.simulate(run, database: database, balance: balance)
            let b = try CombatScenario.simulate(run, database: database, balance: balance)
            XCTAssertEqual(a.lines, b.lines, code)
            XCTAssertEqual(a.final, b.final, code)
        }
        let one = try CombatScenario.simulate(try fight(seed: "0000-0000-0000-1"), database: database, balance: balance)
        let two = try CombatScenario.simulate(try fight(seed: "0000-0000-0000-2"), database: database, balance: balance)
        XCTAssertNotEqual(one.lines, two.lines)
    }

    // MARK: Extra: triggers are fired once, in order, without chains

    func test_triggersFireAtTheirMoment() throws {
        // Asraaf (pet): onCombatRoll with a Paar → damage outside a strike; its consequences are one level deeper and
        // suppressed; then the ability waits `cooldown` rounds (F4-67).
        let run = try fight(dice: ["die.bone", "die.bone", "die.bone"], pet: "pet.ash_raven", hero: { $0.atkMilli = 2000; $0.maxHP = 400 })
        let all = rounds(try play(run).events)
        var fired: [Int] = []
        for (n, round) in all.enumerated() {
            let direct = traces(round).filter { $0.kind == .direct }
            guard let d = direct.first else { continue }
            fired.append(n + 1)
            XCTAssertEqual(direct.count, 1)
            XCTAssertEqual(d.attacker, .hero)
            XCTAssertTrue(round.contains { if case .effect(let l) = $0 { return l.trigger == "pet.ability" }; return false })
            if d.hpDamage > 0 { XCTAssertTrue(round.contains(.suppressed(trigger: "onDamageTaken"))) }
            // The Pair was there: the rite of the hero's roll.
            XCTAssertTrue(round.contains { if case .diceRolled(.hero, _, let rite?) = $0 { return rite != "combo.loose" }; return false })
        }
        XCTAssertFalse(fired.isEmpty)
        for (a, b) in zip(fired, fired.dropFirst()) { XCTAssertGreaterThanOrEqual(b - a, 2, "cooldown 2") }

        // Gouden Steen: onKill pays gold once (budget perCombat), after the killing strike.
        let gold = try fight(dice: ["die.gold", "die.gold", "die.gold"], hero: { $0.atkMilli = 20000 })
        let (events, final) = try play(gold)
        XCTAssertEqual(outcome(final), .victory)
        let paid = events.filter { if case .effect(let l) = $0 { return l.effect == "gainGold" && l.trigger == "onKill" && !l.detail.contains("budget") }; return false }
        XCTAssertEqual(paid.count, 1)
        XCTAssertGreaterThan(final.hero.gold, gold.hero.gold)
        XCTAssertEqual(final.budget.counts.keys.filter { $0.hasPrefix("perCombat") }, [], "combat budgets end with the fight")
    }

    func test_graveHoundRemovesADieNextRound() throws {
        let run = try fight(pet: "pet.grave_hound", hero: { $0.atkMilli = 1500; $0.maxHP = 400 })
        let all = rounds(try play(run).events)
        // Round 1 end: the ability fires (scheduled); round 2: the enemy rolls one die less; cooldown 4 (F6-11) → again at round 5.
        let fired = all.indices.filter { n in all[n].contains { if case .effect(let l) = $0 { return l.trigger == "pet.ability" }; return false } }
        XCTAssertEqual(Array(fired.prefix(2)), [0, 4])
        XCTAssertEqual(diceValues(all[0], .enemy).count, 2)
        XCTAssertEqual(diceValues(all[1], .enemy).count, balance.caps.enemyDiceMin)
    }

    // MARK: Extra: several strikes per side, a side without a strike

    func test_strikeSequenceAndAnEnemyWithoutStrikes() throws {
        // Champion (3 dice) against the Vuist: H E E E.
        let run = try fight(encounter: .champion, dice: [], hero: { $0.maxHP = 400; $0.speedMilli = 1000 })
        XCTAssertEqual(run.combat!.enemy.dice.count, 3)
        for round in rounds(try play(run).events) where roundEnded(round) {
            XCTAssertEqual(traces(round).filter { $0.kind != .counter }.map(\.attacker), [.hero, .enemy, .enemy, .enemy])
        }
        // Three against two, the enemy first (A1 B1 A2 B2 A3).
        let fast = try fight(enemy: "enemy.mourning_wolf", hero: { $0.maxHP = 400 })
        for round in rounds(try play(fast).events) where roundEnded(round) {
            XCTAssertEqual(traces(round).filter { $0.kind == .normal }.map(\.attacker), [.enemy, .hero, .enemy, .hero, .hero])
        }
        // An enemy whose only die does not strike never damages the hero with a strike.
        let harmless = try fight(prepare: { $0.combat!.enemy.dice = [EnemyDie(iid: 1, defID: "die.thorn")] })
        let (events, final) = try play(harmless)
        XCTAssertEqual(outcome(final), .victory)
        for t in traces(events) where t.attacker == .enemy {
            XCTAssertEqual(t.hitReason, .noStrike)
            XCTAssertEqual(t.hpDamage, 0)
        }
        XCTAssertEqual(final.hero.hp, harmless.hero.hp)
    }

    // MARK: Extra: heal cap edges (D28, F4-4)

    func test_healCapEdges() throws {
        // Regen far above the cap: 15 % of 120 = 18 per round; Lifesteal finds the cap used; the potion is outside it.
        let run = try fight(hp: 10, hero: { $0.regenMilli = 100_000; $0.lifestealMilli = 500 })
        var s = try harness.session(run)
        let events = try s.advance(until: .nextDecision, threshold: balance.combat.decisionHPThreshold)
        XCTAssertTrue(events.contains(.heal(side: .hero, source: "regen", amount: 18, wanted: 100, hpLeft: 28)))
        for t in traces(events) where t.attacker == .hero { XCTAssertEqual(t.lifestealHeal, 0) }
        XCTAssertEqual(s.run.combat!.hero.healedThisRound, 18)
        if s.pendingDecision != nil {
            let hp = s.run.hero.hp
            let after = try s.decide("drink")
            XCTAssertTrue(after.contains(.potion(healed: 36, chargesLeft: run.hero.potionCharges - 1)))
            XCTAssertEqual(s.run.hero.hp, hp + 36)
        }
        // The next round the cap is fresh again.
        let next = try s.step()
        XCTAssertTrue(next.contains { if case .heal(.hero, "regen", 18, _, _) = $0 { return true }; return false })

        // Kill Recovery is outside the cap.
        let kr = try fight(hp: 60, dice: ["die.iron", "die.iron", "die.iron"],
                           hero: { $0.killRecoveryMilli = 250; $0.regenMilli = 100_000; $0.atkMilli = 20000 })
        let (krEvents, krFinal) = try play(kr)
        XCTAssertEqual(outcome(krFinal), .victory)
        XCTAssertTrue(krEvents.contains { if case .heal(.hero, "killRecovery", let a, 30, _) = $0 { return a > 0 }; return false })
    }

    // MARK: Check 1: the roll triggers run in one phase each (F4-65)

    func effects(_ events: [CombatEvent], source: String, trigger: String? = nil) -> [EffectLog] {
        events.compactMap { e -> EffectLog? in
            guard case .effect(let l) = e, l.source.hasPrefix(source), trigger == nil || l.trigger == trigger,
                  !l.detail.contains("budget") else { return nil }
            return l
        }
    }

    func test_rollTriggersRunInOnePhaseEach() throws {
        // bless.anvil is a value modifier of onCombatRoll: it changes the roll (a 1 becomes 2) and is never executed
        // again as an effect of the roll event.
        var ones = 0
        for code in CombatResumeTests.seeds {
            let plain = try fight(seed: code, dice: ["die.bone", "die.bone", "die.bone"], hero: { $0.maxHP = 400 })
            var blessed = plain
            blessed.hero.blessings = ["bless.anvil"]
            let without = rounds(try play(plain).events)[0], with = try play(blessed).events
            for (w, a) in zip(diceValues(without, .hero), diceValues(rounds(with)[0], .hero)) {
                if w == 1 { ones += 1 }
                XCTAssertEqual(a, w == 1 ? 2 : w, code)
            }
            for round in rounds(with) { XCTAssertFalse(diceValues(round, .hero).contains(1), code) }
            XCTAssertEqual(effects(with, source: "bless.anvil"), [], "no second phase")
        }
        XCTAssertGreaterThan(ones, 0)
        // die.thorn is an event effect of onCombatRoll (budget perRound 1): exactly once per round, from the event.
        let thorn = try fight(dice: ["die.thorn", "die.bone", "die.bone"], hero: { $0.maxHP = 400 })
        for round in rounds(try play(thorn).events) where round.contains(where: { if case .diceRolled = $0 { return true }; return false }) {
            XCTAssertEqual(effects(round, source: "die.thorn", trigger: "onCombatRoll").count, 1)
        }
    }

    // MARK: Check 2: Echo and counters (F4-9, F4-27, F4-64)

    func test_echoTakesTheFirstOfTheHighestStrikingDice() throws {
        // Gouden Steen (onStrike: mult × 0.75) answers the Echo only when its slot is the first highest striking die.
        var equal = 0, echoes = 0
        for (row, goldFirst) in [(["die.gold", "die.bone"] as [ContentID], true), (["die.bone", "die.gold"], false)] {
            for code in CombatResumeTests.seeds {
                let run = try fight(seed: code, dice: row, hero: { $0.speedMilli = 2000; $0.maxHP = 400; $0.atkMilli = 1500 })
                for round in rounds(try play(run).events) {
                    guard let echo = traces(round).first(where: { $0.kind == .echo && $0.attacker == .hero }), echo.hit else { continue }
                    echoes += 1
                    let v = diceValues(round, .hero)
                    let top = try XCTUnwrap(v.max())
                    XCTAssertEqual(echo.value, top)
                    if v[0] == v[1] { equal += 1 }
                    let goldSlot = goldFirst ? 0 : 1
                    XCTAssertEqual(echo.multRaw, v.firstIndex(of: top) == goldSlot ? 0.75 : 1, accuracy: 1e-12, "\(row) \(v)")
                }
            }
        }
        XCTAssertGreaterThan(echoes, 10)
        XCTAssertGreaterThan(equal, 0, "equal values were tested")
    }

    func test_noStrikingDiceMeansNoEchoAndTheVuistCounters() throws {
        let run = try fight(dice: ["die.thorn", "die.thorn", "die.thorn"], hero: { $0.speedMilli = 2000; $0.maxHP = 400; $0.counterMilli = 300 })
        let (events, final) = try play(run)
        let t = traces(events)
        XCTAssertFalse(t.contains { $0.attacker == .hero && $0.kind == .echo })
        XCTAssertFalse(t.contains { $0.attacker == .hero && $0.kind == .normal && $0.hitReason != .noStrike }, "no hero strike at all")
        let counters = t.filter { $0.attacker == .hero && $0.kind == .counter }
        XCTAssertFalse(counters.isEmpty)
        for c in counters { XCTAssertEqual(c.value, balance.combat.fistValue) }
        // The accumulator is not spent: +1.0 per round started.
        XCTAssertEqual(final.combat!.hero.echoAccMilli, Milli.scale * rounds(events).count)
    }

    /// F4-88 (O-6(g)): a counter has no slot, so its kill fires no die's `onKill` (it did before the decision).
    func test_aCounterThatKillsTheAttackerFiresNoDieOnKill() throws {
        var found = 0
        for code in CombatResumeTests.seeds + ["0000-0000-0000-2", "0000-0000-0000-3", "0000-0000-0000-4"] {
            let r = try fight(seed: code, dice: ["die.gold"], hero: { $0.counterMilli = 400; $0.speedMilli = 500 }, prepare: {
                $0.combat!.enemy.hp = 1
            })
            let (events, final) = try play(r)
            guard let last = traces(events).last, last.kind == .counter else { continue }
            found += 1
            XCTAssertEqual(last.attacker, .hero)
            XCTAssertTrue(last.killed)
            XCTAssertEqual(outcome(final), .victory)
            // No onKill of the Gouden Steen after the counter (F4-88), then the end; nothing strikes after it.
            let i = try XCTUnwrap(events.lastIndex(of: .strike(trace: last)))
            XCTAssertEqual(effects(Array(events[i...]), source: "die.gold", trigger: "onKill").count, 0)
            XCTAssertEqual(events.last, .combatEnded(outcome: .victory))
        }
        XCTAssertGreaterThan(found, 0)
    }

    func test_anEchoThatKillsEndsTheFight() throws {
        var found = 0, paid = 0
        for code in CombatResumeTests.seeds + ["0000-0000-0000-2", "0000-0000-0000-3", "0000-0000-0000-4"] {
            for enemyHP in [4, 8, 12, 16, 20] {
                let run = try fight(seed: code, dice: ["die.gold", "die.bone"], hero: { $0.speedMilli = 2000; $0.atkMilli = 1000 }, prepare: {
                    $0.combat!.enemy.hp = enemyHP
                })
                let (events, final) = try play(run)
                guard let last = traces(events).last, last.kind == .echo else { continue }
                found += 1
                XCTAssertEqual(last.attacker, .hero)
                XCTAssertTrue(last.killed)
                XCTAssertFalse(last.counter, "no counter from a dead target")
                XCTAssertEqual(outcome(final), .victory)
                // onKill answers on the slot of the die whose value the Echo took: the Gouden Steen pays only for its own.
                let v = diceValues(try XCTUnwrap(rounds(events).last), .hero)
                let goldsEcho = v.firstIndex(of: last.value) == 0
                let i = try XCTUnwrap(events.lastIndex(of: .strike(trace: last)))
                XCTAssertEqual(effects(Array(events[i...]), source: "die.gold", trigger: "onKill").count, goldsEcho ? 1 : 0, "\(v)")
                if goldsEcho { paid += 1 }
            }
        }
        XCTAssertGreaterThan(found, 0)
        XCTAssertGreaterThan(paid, 0)
    }

    func test_orderOfStrikesCountersAndEchoes() throws {
        var echoes = 0, counters = 0
        for code in CombatResumeTests.seeds {
            let run = try fight(seed: code, enemy: "enemy.mourning_wolf", dice: ["die.bone", "die.bone"],
                                hero: { $0.speedMilli = 2000; $0.counterMilli = 400; $0.maxHP = 400 })
            for round in rounds(try play(run).events) {
                let t = traces(round).filter { $0.kind != .direct }
                for (i, x) in t.enumerated() {
                    switch x.kind {
                    case .counter:
                        // Right after the strike or Echo of the opponent that rolled it.
                        counters += 1
                        let source = t[i - 1]
                        XCTAssertTrue(source.kind == .normal || source.kind == .echo)
                        XCTAssertEqual(source.attacker, x.attacker.opponent)
                        XCTAssertTrue(source.counter)
                    case .echo:
                        // After the side's own last strike (and the counter on it, if any); none of its strikes follow.
                        echoes += 1
                        let own = t[..<i].filter { $0.attacker == x.attacker && $0.kind == .normal }
                        let before = t[i - 1].kind == .counter ? t[i - 2] : t[i - 1]
                        XCTAssertEqual(before, own.last)
                        XCTAssertFalse(t[(i + 1)...].contains { $0.attacker == x.attacker && $0.kind == .normal })
                    default: break
                    }
                }
            }
        }
        XCTAssertGreaterThan(echoes, 5)
        XCTAssertGreaterThan(counters, 5)
    }

    // MARK: Check 3 and 8: onLowHP (TECH §6.1, O-7)

    /// The database with the effects of one record replaced (a test listener for a trigger without ready content).
    func patched(_ id: ContentID, effects: [EffectSpec]) -> ContentDatabase {
        var defs = database.definitions
        defs[id]!.effects = effects
        return ContentDatabase(profile: database.profile, packs: database.packs, definitions: defs, localization: database.localization,
                               locOrigin: database.locOrigin, tags: database.tags, deprecated: database.deprecated,
                               contentHash: database.contentHash)
    }

    func test_onLowHPFiresOnceWhenHPFallsBelowItsThreshold() throws {
        let shield = JSONValue.object(["addShield": .object(["amount": .int(1)])])
        database = patched("relic.last_stand", effects: [EffectSpec(trigger: "onLowHP", triggerParam: .double(0.5), condition: nil,
                                                                    effect: shield, budget: nil, stacking: nil, fallback: nil, requires: [])])
        let relic = [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)]
        func lowHP(_ events: [CombatEvent]) -> [Int] {
            events.indices.filter { if case .effect(let l) = events[$0] { return l.trigger == "onLowHP" }; return false }
        }
        func isStrike(_ e: CombatEvent) -> Bool { if case .strike = e { return true }; return false }
        // Strikes: without regen, lifesteal or potions the hero's HP only falls, so it crosses 50 % at most once.
        var crossed = 0
        for code in CombatResumeTests.seeds {
            let run = try fight(seed: code, relics: relic, hero: { $0.regenMilli = 0; $0.lifestealMilli = 0; $0.atkMilli = 300 },
                                prepare: { $0.hero.potionCharges = 0 })
            let maxHP = run.combat!.hero.stats.maxHP
            let events = try play(run).events
            let crossing = events.firstIndex {
                if case .strike(let t) = $0 { return t.attacker == .enemy && t.defenderHPLeft > 0 && t.defenderHPLeft * 2 < maxHP }
                return false
            }
            let fired = lowHP(events)
            guard let crossing else { XCTAssertEqual(fired, [], code); continue }
            crossed += 1
            XCTAssertEqual(fired.count, 1, code)
            XCTAssertGreaterThan(fired[0], crossing)
            XCTAssertFalse(events[(crossing + 1)..<fired[0]].contains(where: isStrike), "right after the strike")
        }
        XCTAssertGreaterThan(crossed, 0)
        // A status tick: 61 → 57 of 120 fires in round 1 before the rolls; 64 → 60 is not below 50 % (strict).
        for (hp, fires) in [(61, true), (64, false)] {
            let run = try fight(hp: hp, relics: relic, hero: { $0.regenMilli = 0 }, prepare: {
                $0.combat!.hero.statuses = [StatusInstance(status: "scorch", stacks: 2, roundsLeft: 1)]
            })
            let first = rounds(try play(run).events)[0]
            let rolled = try XCTUnwrap(first.firstIndex { if case .diceRolled = $0 { return true }; return false })
            XCTAssertEqual(lowHP(Array(first[..<rolled])).count, fires ? 1 : 0, "hp \(hp)")
        }
        // Self-damage inside an effect (Bloedsteen at the roll) is one level deeper: logged as suppressed (BALANCING §12).
        let blood = try fight(hp: 61, dice: ["die.blood", "die.bone", "die.bone"], relics: relic, hero: { $0.regenMilli = 0 })
        let first = rounds(try play(blood).events)[0]
        XCTAssertTrue(first.contains(.suppressed(trigger: "onLowHP")))
        let initiative = try XCTUnwrap(first.firstIndex { if case .initiative = $0 { return true }; return false })
        XCTAssertEqual(lowHP(Array(first[..<initiative])), [])
    }

    // MARK: O-7 decided (option b, user decision after step 10 planning)

    /// One onLowHP listener line (logged with the trigger "onLowHP"; `path` tells the lines apart).
    func lowHPLine(_ p: Double, subject: EffectSubject = .owner) -> EffectSpec {
        var spec = EffectSpec(trigger: "onLowHP", triggerParam: .double(p), condition: nil,
                              effect: .object(["addShield": .object(["amount": .int(1)])]), budget: nil, stacking: nil,
                              fallback: nil, requires: [])
        spec.subject = subject
        return spec
    }

    func lowHPFires(_ events: [CombatEvent]) -> [EffectLog] {
        events.compactMap { if case .effect(let l) = $0, l.trigger == "onLowHP" { return l }; return nil }
    }

    /// The hero's HP after every event that changes it, in order (strikes, heals, status ticks, potions).
    func heroHPTrack(_ events: [CombatEvent], start: Int) -> [(index: Int, hp: Int)] {
        var hp = start, out: [(Int, Int)] = []
        for (i, e) in events.enumerated() {
            switch e {
            case .strike(let t) where t.attacker == .enemy: hp = t.defenderHPLeft
            case .strike(let t) where t.attacker == .hero: hp = t.attackerHPLeft
            case .heal(let side, _, _, _, let left) where side == .hero: hp = left
            case .statusTick(let tick) where tick.side == .hero: hp = tick.hpLeft
            case .potion(let healed, _): hp += healed
            default: continue
            }
            out.append((i, hp))
        }
        return out
    }

    /// O-7 (b), rules 2 and 6: onLowHP fires exactly once per fall from ≥ p to < p, and again after a heal back to
    /// ≥ p. Oracle: the hero's HP from the events; every crossing (not to 0) is answered by one onLowHP.
    func test_O7_onLowHPFiresOncePerFallAndAgainAfterAHeal() throws {
        database = patched("relic.last_stand", effects: [lowHPLine(0.5)])
        let relic = [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)]
        var refired = 0, total = 0
        for code in CombatResumeTests.seeds {
            let run = try fight(seed: code, relics: relic, hero: { $0.regenMilli = 9_000; $0.lifestealMilli = 0; $0.atkMilli = 200 },
                                prepare: { $0.hero.potionCharges = 0 })
            let maxHP = run.combat!.hero.stats.maxHP
            let events = try play(run).events
            var prev = run.hero.hp, crossings = 0
            for (_, hp) in heroHPTrack(events, start: run.hero.hp) {
                if prev * 2 >= maxHP && hp * 2 < maxHP && hp > 0 { crossings += 1 }
                prev = hp
            }
            let fired = lowHPFires(events).count
            XCTAssertEqual(fired, crossings, code)
            total += fired
            if fired >= 2 { refired += 1 }
        }
        XCTAssertGreaterThan(total, 0)
        XCTAssertGreaterThan(refired, 0, "a heal back above the threshold lets a new fall fire again")
    }

    /// O-7 (b), rule 3: the death check comes first; a fall from ≥ p straight to 0 fires nothing.
    func test_O7_aLethalFallFiresNoOnLowHP() throws {
        database = patched("relic.last_stand", effects: [lowHPLine(0.5)])
        let run = try fight(hp: 61, relics: [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)],
                            hero: { $0.regenMilli = 0; $0.lifestealMilli = 0; $0.defMilli = 0 },
                            prepare: { $0.hero.potionCharges = 0; $0.combat!.enemySide.stats.atkMilli = 500_000 })
        let p = try play(run)
        XCTAssertEqual(outcome(p.final), .defeat)
        let lethal = try XCTUnwrap(traces(p.events).first { $0.attacker == .enemy && $0.hpDamage > 0 })
        XCTAssertEqual(lethal.defenderHPLeft, 0, "the first hit is lethal")
        XCTAssertEqual(lowHPFires(p.events), [])
    }

    /// O-7 (b), rules 4 and 5: every threshold with a listener is checked on its own, only for the side that loses
    /// HP; a listener on the opponent hears the opponent's fall, not its own side's.
    func test_O7_everyThresholdOnItsOwnOnlyForTheSideThatLosesHP() throws {
        // Lines: [0] own 0.5, [1] own 0.25, [2] own 0.5 again (same threshold: one check, both lines hear it),
        // [3] opponent 0.5.
        database = patched("relic.last_stand", effects: [lowHPLine(0.5), lowHPLine(0.25), lowHPLine(0.5), lowHPLine(0.5, subject: .opponent)])
        let relic = [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)]
        // A status tick 61 → 29 of 120: crosses 50 % and 25 % in one fall (status damage, no strike).
        let both = try fight(hp: 61, relics: relic, hero: { $0.regenMilli = 0 }, prepare: {
            $0.combat!.hero.statuses = [StatusInstance(status: "scorch", stacks: 16, roundsLeft: 1)]
        })
        let first = rounds(try play(both).events)[0]
        let rolled = try XCTUnwrap(first.firstIndex { if case .diceRolled = $0 { return true }; return false })
        let before = Array(first[..<rolled])
        let tick = try XCTUnwrap(before.compactMap { if case .statusTick(let t) = $0 { return t }; return nil }.first)
        let fires = lowHPFires(before)
        if tick.hpLeft * 4 < 120 && tick.hpLeft > 0 {
            XCTAssertEqual(fires.map(\.path).sorted(), [lowHPPath(0), lowHPPath(1), lowHPPath(2)], "\(tick)")
        } else {
            XCTFail("the tick must fall below 25 %: \(tick)")
        }
        XCTAssertTrue(fires.allSatisfy { $0.owner == .hero })
        // The enemy falling below 50 %: only the opponent line fires, once per fall.
        let enemy = try fight(relics: relic, hero: { $0.regenMilli = 0; $0.atkMilli = 400 }, prepare: { $0.hero.potionCharges = 0 })
        let maxEnemy = enemy.combat!.enemySide.stats.maxHP
        let events = try play(enemy).events
        var hp = enemy.combat!.enemy.hp, crossings = 0, heroCrossings = 0, heroHP = enemy.hero.hp
        let maxHero = enemy.combat!.hero.stats.maxHP
        for e in events {
            if case .strike(let t) = e, t.attacker == .hero {
                if hp * 2 >= maxEnemy && t.defenderHPLeft * 2 < maxEnemy && t.defenderHPLeft > 0 { crossings += 1 }
                hp = t.defenderHPLeft
            }
            if case .strike(let t) = e, t.attacker == .enemy {
                if heroHP * 2 >= maxHero && t.defenderHPLeft * 2 < maxHero && t.defenderHPLeft > 0 { heroCrossings += 1 }
                heroHP = t.defenderHPLeft
            }
        }
        let fired = lowHPFires(events)
        XCTAssertEqual(fired.filter { $0.path == lowHPPath(3) }.count, crossings)
        XCTAssertEqual(fired.filter { $0.path == lowHPPath(0) }.count, heroCrossings)
        XCTAssertGreaterThan(crossings + heroCrossings, 0)
    }

    func lowHPPath(_ i: Int) -> String { "effects[\(i)]" }

    /// O-7 (b), rule 2 with nested damage: damage caused inside the consequences of a strike (an `onHit` dealDamage of
    /// the attacker) is checked by that damage itself, one level deeper (BALANCING §12), and never again by the strike:
    /// every fall is answered exactly once, fired or (at the recursion limit) suppressed.
    func nestedFalls(recursionDepth: Int) throws -> (crossings: Int, byNested: Int, fired: Int, suppressed: Int) {
        balance = try balance.with { $0.budgets.recursionDepth = recursionDepth }
        let hit = EffectSpec(trigger: "onHit", triggerParam: nil, condition: nil,
                             effect: .object(["dealDamage": .object(["atkMult": .double(60)])]), budget: nil, stacking: nil,
                             fallback: nil, requires: [])
        database = patched("relic.last_stand", effects: [hit, lowHPLine(0.5, subject: .opponent)])
        let relic = [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)]
        var total = (crossings: 0, byNested: 0, fired: 0, suppressed: 0)
        for code in CombatResumeTests.seeds {
            let run = try fight(seed: code, relics: relic, hero: { $0.regenMilli = 0; $0.atkMilli = 300 }, prepare: { $0.hero.potionCharges = 0 })
            let maxEnemy = run.combat!.enemySide.stats.maxHP
            let events = try play(run).events
            var hp = run.combat!.enemy.hp, crossings = 0, byNested = 0
            for e in events {
                guard case .strike(let t) = e, t.attacker == .hero else { continue }
                if hp * 2 >= maxEnemy && t.defenderHPLeft * 2 < maxEnemy && t.defenderHPLeft > 0 {
                    crossings += 1
                    if t.kind == .direct { byNested += 1 }
                }
                hp = t.defenderHPLeft
            }
            let fired = lowHPFires(events).count
            let suppressed = events.filter { $0 == .suppressed(trigger: "onLowHP") }.count
            XCTAssertEqual(fired + suppressed, crossings, "\(code) depth \(recursionDepth): one answer per fall")
            total.crossings += crossings; total.byNested += byNested; total.fired += fired; total.suppressed += suppressed
        }
        return total
    }

    func test_O7_nestedDamageIsOneFallAtEveryRecursionDepth() throws {
        let limited = try nestedFalls(recursionDepth: 1)
        XCTAssertGreaterThan(limited.byNested, 0, "the nested damage itself crosses the threshold")
        XCTAssertEqual(limited.suppressed, limited.byNested, "at the limit only the nested falls are suppressed")
        for depth in [2, 3] {
            let deeper = try nestedFalls(recursionDepth: depth)
            XCTAssertEqual(deeper.suppressed, 0)
            XCTAssertEqual(deeper.fired, deeper.crossings, "depth \(depth): every fall fires exactly once")
            XCTAssertGreaterThan(deeper.byNested, 0)
        }
    }

    // MARK: O-6(a)–(d), (f) confirmed (issue 17): F4-82..F4-86

    func spec(_ trigger: String, _ effect: JSONValue, param: JSONValue? = nil) -> EffectSpec {
        EffectSpec(trigger: trigger, triggerParam: param, condition: nil, effect: effect, budget: nil, stacking: nil, fallback: nil, requires: [])
    }

    /// F4-82 (O-6(a)): `onStrike` of an Echo fires on the slot of the die whose value it took (existing test
    /// `test_echoTakesTheFirstOfTheHighestStrikingDice`); `onEcho` has no slot, so every die listening to it hears it.
    func test_O6a_onEchoFiresWithoutASlot() throws {
        database = patched("die.bone", effects: [spec("onEcho", .object(["bonusDamage": .object(["amount": .int(0)])]))])
        var echoes = 0
        for code in CombatResumeTests.seeds {
            let run = try fight(seed: code, dice: ["die.bone", "die.bone", "die.bone"], hero: { $0.speedMilli = 2000; $0.maxHP = 400 })
            for round in rounds(try play(run).events) {
                let echo = traces(round).filter { $0.kind == .echo && $0.attacker == .hero }.count
                let heard = round.filter { if case .effect(let l) = $0 { return l.trigger == "onEcho" && l.source.hasPrefix("die.bone") && l.owner == .hero }; return false }
                XCTAssertEqual(heard.count, echo * 3, "every die hears onEcho, not only the Echo's slot")
                echoes += echo
            }
        }
        XCTAssertGreaterThan(echoes, 5)
    }

    /// F4-83 (O-6(b)): `addEcho` grants an Echo outside the accumulator (it is not spent) and within
    /// `caps.echoPerRound` (never a second Echo in a round).
    func test_O6b_addEchoIsOutsideTheAccumulatorAndWithinTheCap() throws {
        database = patched("relic.last_stand", effects: [spec("onCombatRoll", .object(["addEcho": .object([:])]))])
        let relic = [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)]
        for speed in [1000, 2000] {
            let run = try fight(relics: relic, hero: { $0.speedMilli = speed; $0.maxHP = 400; $0.atkMilli = 1000 })
            let (events, final) = try play(run)
            var rolled = 0
            for round in rounds(events) {
                guard round.contains(where: { if case .diceRolled(.hero, _, _) = $0 { return true }; return false }) else { continue }
                let echo = traces(round).filter { $0.kind == .echo && $0.attacker == .hero }.count
                // Without the fight ending first, every hero roll grants exactly one Echo, never two.
                XCTAssertLessThanOrEqual(echo, balance.caps.echoPerRound)
                if round.contains(.roundEnded(round: rolled + 1)) { XCTAssertEqual(echo, 1, "speed \(speed)") }
                rolled += 1
            }
            XCTAssertGreaterThan(rolled, 1)
            // The accumulator is never spent: + (Speed − 1) per round start, nothing taken.
            XCTAssertEqual(final.combat!.hero.echoAccMilli, (speed - 1000) * rolled, "speed \(speed)")
        }
    }

    /// F4-84 (O-6(c)): strike modifiers from roll events count for every own strike of that round — the normal strikes
    /// and the Echo — and not for counters or damage outside a strike (hits only: a miss computes no damage).
    func test_O6c_rollModifiersCountForEveryOwnStrikeOfTheRound() throws {
        database = patched("relic.last_stand", effects: [spec("onCombatRoll", .object(["bonusDamage": .object(["amount": .int(5)])]))])
        var normal = 0, echo = 0, counter = 0
        for code in CombatResumeTests.seeds {
            let run = try fight(seed: code, relics: [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)],
                                hero: { $0.speedMilli = 2000; $0.maxHP = 400; $0.counterMilli = 400; $0.atkMilli = 300 })
            for t in traces(try play(run).events) where t.attacker == .hero && t.hit {
                switch t.kind {
                case .normal: XCTAssertEqual(t.flat, 5, accuracy: 1e-12); normal += 1
                case .echo: XCTAssertEqual(t.flat, 5, accuracy: 1e-12); echo += 1
                case .counter: XCTAssertEqual(t.flat, 0, accuracy: 1e-12); counter += 1
                case .direct: break
                }
            }
        }
        XCTAssertGreaterThan(normal, 10); XCTAssertGreaterThan(echo, 5); XCTAssertGreaterThan(counter, 0)
    }

    /// F4-85 (O-6(d)): a death by a status tick has no killer: victory or defeat without `onKill`.
    func test_O6d_aStatusDeathFiresNoOnKill() throws {
        let run = try fight(dice: ["die.gold", "die.gold", "die.gold"], prepare: {
            $0.combat!.enemy.hp = 1
            $0.combat!.enemySide.statuses = [StatusInstance(status: "scorch", stacks: 3, roundsLeft: 2)]
        })
        let (events, final) = try play(run)
        XCTAssertEqual(outcome(final), .victory)
        XCTAssertTrue(events.contains { if case .statusTick(let t) = $0 { return t.side == .enemy && t.hpLeft == 0 }; return false })
        XCTAssertFalse(events.contains { if case .strike = $0 { return true }; return false }, "dead before any strike")
        XCTAssertEqual(effects(events, source: "die.gold", trigger: "onKill"), [])
        XCTAssertFalse(events.contains { if case .effect(let l) = $0 { return l.trigger == "onKill" }; return false })
    }

    /// F4-88 (O-6(g)): a kill by the companion (direct damage, no slot) fires no die's `onKill`: the Gouden Steen pays
    /// nothing and the Zielensteen gains no soul, also against a boss. A kill by a die's own strike still pays. (Before
    /// F4-88 this already held through the recursion limit — the kill is one level deeper — so this test guards the
    /// decision itself, independent of that limit; the counter test above is the behaviour that changed.)
    func test_F4_88_aCompanionKillFiresNoDieOnKill() throws {
        var direct = 0, own = 0
        for code in CombatResumeTests.seeds + ["0000-0000-0000-2", "0000-0000-0000-3", "0000-0000-0000-4"] {
            for enemyHP in [1, 3, 6, 10] {
                let run = try fight(seed: code, enemy: "boss.pale_toll", encounter: .boss, dice: ["die.soul", "die.gold", "die.soul"],
                                    pet: "pet.ash_raven", hero: { $0.atkMilli = 30000; $0.maxHP = 400 },
                                    prepare: { $0.combat!.enemy.hp = enemyHP })
                let (events, final) = try play(run)
                XCTAssertEqual(outcome(final), .victory)
                let killer = try XCTUnwrap(traces(events).last { $0.attacker == .hero && $0.killed })
                let onKill = events.filter { if case .effect(let l) = $0 { return l.trigger == "onKill" }; return false }
                if killer.kind == .direct {
                    direct += 1
                    XCTAssertEqual(onKill, [], code)
                    XCTAssertEqual(final.hero.gold, run.hero.gold, "no gold from the kill")
                    XCTAssertEqual(final.hero.dice.map { $0.counters["soul"] ?? 0 }, run.hero.dice.map { $0.counters["soul"] ?? 0 })
                } else if killer.kind == .normal {
                    own += 1
                    XCTAssertFalse(onKill.isEmpty, "a kill by a die's own strike fires its onKill")
                }
            }
        }
        XCTAssertGreaterThan(direct, 0, "a companion kill was played")
        XCTAssertGreaterThan(own, 0)
    }

    // MARK: F4-89 (O-6(e), issue 8): Laatste Wake saves from every lethal damage except status damage

    func wake(_ events: [CombatEvent]) -> [EffectLog] {
        events.compactMap { if case .effect(let l) = $0, l.source == "relic.last_stand", l.effect == "surviveLethal",
                                  !l.detail.contains("budget"), !l.detail.contains("already") { return l }; return nil }
    }

    /// Direct damage of the enemy (one level deeper, its `onDamageTaken` is suppressed): the death check asks Laatste
    /// Wake; once per run, the second lethal hit ends the fight. No ready content deals it yet, so the step is called.
    func test_F4_89_lastWakeSavesFromDirectDamage() throws {
        let run = try fight(hp: 3, relics: [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)])
        var turn = Turn(run: run, ctx: CombatContext(database: database, balance: balance, ruleset: run.ruleset), audit: false)
        try turn.direct(.enemy, atkMult: 50, depth: 0)
        XCTAssertTrue(turn.events.contains(.suppressed(trigger: "onDamageTaken")), "the damage is one level deeper")
        XCTAssertEqual(wake(turn.events).count, 1)
        XCTAssertNil(turn.outcome)
        XCTAssertEqual(turn.run.hero.hp, 1)
        XCTAssertEqual(turn.run.counters.resources.lastWakeUsed, 1)
        try turn.direct(.enemy, atkMult: 50, depth: 0)
        XCTAssertEqual(turn.outcome, .defeat, "once per run")
        XCTAssertEqual(wake(turn.events).count, 1)
        // Without the relic the same damage kills at once.
        var bare = Turn(run: try fight(hp: 3), ctx: CombatContext(database: database, balance: balance, ruleset: run.ruleset), audit: false)
        try bare.direct(.enemy, atkMult: 50, depth: 0)
        XCTAssertEqual(bare.outcome, .defeat)
    }

    /// Boss-rule damage (`rerollCost` of the Tollenaar, F4-12) goes through the death check: Laatste Wake saves once.
    func test_F4_89_rerollCostGoesThroughTheDeathCheck() throws {
        let run = try fight(enemy: "boss.pale_toll", encounter: .boss, hp: 2, relics: [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)])
        var turn = Turn(run: run, ctx: CombatContext(database: database, balance: balance, ruleset: run.ruleset), audit: false)
        let args: JSONValue = .object(["id": .string("boss.pale_toll"), "rule": .string("rerollCost"), "pctMaxHP": .double(0.5)])
        try turn.custom(.enemy, "boss.pale_toll", args)
        XCTAssertEqual(wake(turn.events).count, 1)
        XCTAssertNil(turn.outcome)
        XCTAssertEqual(turn.run.hero.hp, 1)
        try turn.custom(.enemy, "boss.pale_toll", args)
        XCTAssertEqual(turn.outcome, .defeat)
        XCTAssertEqual(turn.run.hero.hp, 0)
    }

    /// Status damage is the exception: a lethal Schroei tick is not saved, Laatste Wake stays unused (F4-89); the
    /// death has no killer and fires no onKill (F4-85, unchanged).
    func test_F4_89_lastWakeDoesNotSaveFromStatusDamage() throws {
        let run = try fight(hp: 1, relics: [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)], prepare: {
            $0.combat!.hero.statuses = [StatusInstance(status: "scorch", stacks: 3, roundsLeft: 2)]
        })
        let (events, final) = try play(run)
        XCTAssertEqual(outcome(final), .defeat)
        XCTAssertTrue(events.contains { if case .statusTick(let t) = $0 { return t.side == .hero && t.hpLeft == 0 }; return false })
        XCTAssertFalse(events.contains { if case .strike = $0 { return true }; return false }, "dead before any strike")
        XCTAssertEqual(wake(events), [])
        XCTAssertEqual(final.counters.resources.lastWakeUsed, 0)
        XCTAssertFalse(events.contains { if case .effect(let l) = $0 { return l.trigger == "onKill" }; return false })
    }

    /// F4-86 (O-6(f)): a companion with cooldown N that fired in round r is ready again in round r + N — every gap
    /// between two firings of an ability that fires whenever it is ready is exactly N.
    func test_O6f_companionCooldownReadyInRoundRPlusN() throws {
        let n = try XCTUnwrap(database["pet.grave_hound"]?.balance["cooldown"]?.intValue)
        let run = try fight(pet: "pet.grave_hound", hero: { $0.atkMilli = 300; $0.maxHP = 2000 }, prepare: { $0.hero.potionCharges = 0 })
        let all = rounds(try play(run).events)
        let fired = all.indices.filter { i in all[i].contains { if case .effect(let l) = $0 { return l.trigger == "pet.ability" }; return false } }
        XCTAssertGreaterThanOrEqual(fired.count, 3)
        XCTAssertEqual(fired.first, 0, "ready in round 1")
        for (a, b) in zip(fired, fired.dropFirst()) { XCTAssertEqual(b - a, n, "fired in round \(a + 1), again in \(b + 1)") }
    }

    /// F4-66 (confirmed): at the round start `onCombatStart` (round 1) and scheduled effects come before the Regen,
    /// and the companion cooldown goes down only after the status ticks (a status death ends the fight before it).
    func test_F4_66_roundStartOrder() throws {
        func index(_ round: [CombatEvent], _ match: (CombatEvent) -> Bool) throws -> Int { try XCTUnwrap(round.firstIndex(where: match)) }
        func isRegen(_ e: CombatEvent) -> Bool { if case .heal(.hero, "regen", _, _, _) = e { return true }; return false }
        // onCombatStart before the Regen of round 1.
        database = patched("relic.last_stand", effects: [spec("onCombatStart", .object(["addShield": .object(["amount": .int(1)])]))])
        let started = try fight(hp: 100, relics: [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)],
                                pet: "pet.grave_hound", hero: { $0.regenMilli = 5000; $0.maxHP = 400; $0.atkMilli = 300 })
        let all = rounds(try play(started).events)
        let combatStart = try index(all[0]) { if case .effect(let l) = $0 { return l.trigger == "onCombatStart" }; return false }
        XCTAssertLessThan(combatStart, try index(all[0], isRegen))
        // Scheduled effects (the Grafhond fired at the end of round 1) before the Regen of round 2.
        let scheduled = try index(all[1]) { if case .effect(let l) = $0 { return l.trigger == "scheduled" }; return false }
        XCTAssertLessThan(scheduled, try index(all[1], isRegen))
        // The cooldown goes down after the status ticks: a status death in round 2 leaves it untouched.
        let dying = try fight(pet: "pet.grave_hound", prepare: {
            $0.combat!.pet?.cooldownLeft = 2
            $0.combat!.enemy.hp = 1
            $0.combat!.enemySide.statuses = [StatusInstance(status: "scorch", stacks: 3, roundsLeft: 2)]
        })
        let (events, final) = try play(dying)
        XCTAssertEqual(outcome(final), .victory)
        XCTAssertTrue(events.contains { if case .statusTick(let t) = $0 { return t.side == .enemy && t.hpLeft == 0 }; return false })
        XCTAssertEqual(final.combat?.pet?.cooldownLeft, 2, "no cooldown step after a status death")
        // Without the status death the same start lowers it by one before the rolls.
        let living = try fight(pet: "pet.grave_hound", hero: { $0.maxHP = 400 }, prepare: { $0.combat!.pet?.cooldownLeft = 2 })
        var session = try CombatSession(run: living, rules: CombatEngine(),
                                        context: CombatContext(database: database, balance: balance, ruleset: living.ruleset))
        _ = try session.step()
        XCTAssertEqual(session.run.combat?.pet?.cooldownLeft ?? -1, 1)
    }

    // MARK: Check 4: potions (BALANCING §3.5, F4-33)

    func test_potionOutsideTheCapUpToMaxHPAndOnce() throws {
        let threshold = balance.combat.decisionHPThreshold
        // 1. Drinking with the round's heal cap used up: the full potion, and the cap bookkeeping does not change.
        let capped = try fight(hp: 5, hero: { $0.regenMilli = 100_000 })
        var s = try harness.session(capped)
        _ = try s.advance(until: .nextDecision, threshold: threshold)
        XCTAssertNotNil(s.pendingDecision)
        let healed = s.run.combat!.hero.healedThisRound
        XCTAssertEqual(healed, 18, "cap 15 % of 120 used by Regen")
        let hp = s.run.hero.hp
        _ = try s.decide("drink")
        XCTAssertEqual(s.run.hero.hp, hp + 36)
        XCTAssertEqual(s.run.combat!.hero.healedThisRound, healed)

        // 2. Never above max HP (a potion of 90 %).
        let big = try balance.with { $0.combat.potionHealPct = 0.9 }
        var b = try ResumeHarness(database: database, balance: big).session(try fight(hp: 50))
        _ = try b.advance(until: .nextDecision, threshold: threshold)
        let before = b.run.hero.hp, maxHP = b.run.combat!.hero.stats.maxHP, left = b.run.hero.potionCharges - 1
        XCTAssertTrue(try b.decide("drink").contains(.potion(healed: maxHP - before, chargesLeft: left)))
        XCTAssertEqual(b.run.hero.hp, maxHP)

        // 3. Drankzuiger: the enemy heals 10 % of its max HP on the potion, under its own heal cap.
        let leech = try fight(hp: 50, prepare: {
            $0.combat!.enemy.traits = ["trait.potion_leech"]
            $0.combat!.enemy.hp = $0.combat!.enemySide.stats.maxHP / 2
        })
        var l = try harness.session(leech)
        _ = try l.advance(until: .nextDecision, threshold: threshold)
        let enemyHP = l.run.combat!.enemy.hp, enemyHealed = l.run.combat!.enemySide.healedThisRound
        let enemyMax = l.run.combat!.enemySide.stats.maxHP
        let events = try l.decide("drink")
        let gain = l.run.combat!.enemy.hp - enemyHP
        XCTAssertGreaterThan(gain, 0)
        XCTAssertLessThanOrEqual(gain, Int((Double(enemyMax) * 0.1).rounded()))
        XCTAssertEqual(l.run.combat!.enemySide.healedThisRound, enemyHealed + gain, "under the cap")
        XCTAssertEqual(effects(events, source: "trait.potion_leech", trigger: "onPotionUsed").count, 1)

        // 4. Save and load at the decision and after it: one charge, one potion, no second drink.
        let manager = SaveManager(directory: dir.appendingPathComponent("potion"), appVersion: "test", clock: { Date(timeIntervalSince1970: 0) })
        var d = try harness.session(try fight(hp: 50))
        _ = try d.advance(until: .nextDecision, threshold: threshold)
        let charges = d.run.hero.potionCharges, round = d.run.combat!.round
        try d.save(to: manager)
        var atDecision = try XCTUnwrap(try CombatSession.resume(from: manager, database: database, balance: balance,
                                                                rules: CombatEngine(audit: true))).0
        XCTAssertEqual(atDecision.run, d.run)
        let drunk = try atDecision.decide("drink")
        XCTAssertEqual(drunk.filter { if case .potion = $0 { return true }; return false }.count, 1)
        XCTAssertEqual(atDecision.run.hero.potionCharges, charges - 1)
        try atDecision.save(to: manager)
        var after = try XCTUnwrap(try CombatSession.resume(from: manager, database: database, balance: balance,
                                                           rules: CombatEngine(audit: true))).0
        XCTAssertEqual(after.run, atDecision.run)
        XCTAssertNil(after.pendingDecision)
        XCTAssertEqual(after.cursor, .roundStart(round + 1))
        XCTAssertThrowsError(try after.decide("drink"))
        let next = try after.step()
        XCTAssertFalse(next.contains { if case .potion = $0 { return true }; return false })
        XCTAssertEqual(after.run.hero.potionCharges, charges - 1)
    }

    // MARK: Check 6: one fight broken off at every save point in a row

    func test_chainedSaveAndLoadGivesTheSameFight() throws {
        var fights = try randomFights(6)
        fights.append(try fight(hp: 50, dice: ["die.twin", "die.gold", "die.blood"], pet: "pet.grave_hound",
                                hero: { $0.speedMilli = 1500; $0.counterMilli = 200 }))
        var decisions = 0, total = 0
        for (i, run) in fights.enumerated() {
            let (problems, saves) = try harness.chained(run, directory: dir.appendingPathComponent("chain\(i)"))
            XCTAssertEqual(problems, [], "fight \(i)")
            XCTAssertGreaterThan(saves, 0, "fight \(i)")
            total += saves
            decisions += try play(run).events.filter { if case .decision = $0 { return true }; return false }.count
        }
        XCTAssertGreaterThan(decisions, 0, "decision save points were part of it")
        XCTAssertGreaterThan(total, fights.count * 2, "several save points per fight")
    }

    // MARK: Check 7: sudden death on every damage source (F4-11)

    func test_suddenDeathOnEverySource() throws {
        let run = try fight(dice: ["die.blood", "die.bone", "die.bone"], pet: "pet.ash_raven",
                            hero: { $0.atkMilli = 1000; $0.maxHP = 2000; $0.counterMilli = 400; $0.speedMilli = 1500; $0.regenMilli = 0 })
        let all = rounds(try play(run).events)
        XCTAssertGreaterThan(all.count, 13)
        var late = Set<String>()
        var selfDamage = Set<String>()
        for (n, round) in all.enumerated() {
            let factor = CombatEngine.suddenDeathFactor(round: n + 1, boss: false, balance)
            for t in traces(round) where t.hitReason != .noStrike {
                XCTAssertEqual(t.damageFactor, factor, "round \(n + 1) \(t.kind)")
                if factor > 1 { late.insert(t.kind.rawValue) }
            }
            for l in effects(round, source: "die.blood", trigger: "onCombatRoll") { selfDamage.insert(l.detail) }
        }
        XCTAssertEqual(late, ["normal", "echo", "counter", "direct"], "every source seen under sudden death")
        // Self-damage is not scaled: 2 % of 2000 in every round.
        XCTAssertEqual(selfDamage, ["−40 HP"])
    }

    // MARK: Check 5: an audit violation says where it happened

    func test_auditViolationLocatesTheFault() throws {
        let run = try fight(prepare: { $0.counters.resources.lastWakeUsed = 2 })
        var copy = run
        let ctx = CombatContext(database: database, balance: balance, ruleset: run.ruleset)
        XCTAssertThrowsError(try CombatEngine(audit: true).playRound(&copy, ctx)) { error in
            guard case CombatEngine.Error.auditFailed(let event, let round, let cursor, let last, let problems)? = error as? CombatEngine.Error else {
                return XCTFail("\(error)")
            }
            XCTAssertEqual(event, 0)
            XCTAssertEqual(round, 1)
            XCTAssertTrue(cursor.contains("roundStart"), cursor)
            XCTAssertTrue(last.contains("roundStarted"), last)
            XCTAssertTrue(problems.contains("A8 Laatste Wake 2 > 1"), "\(problems)")
            XCTAssertTrue("\(error)".hasPrefix("round 1 ("), "\(error)")
        }
        // Without audit the same step plays on (the check is a test and simulator aid, not a game rule).
        var plain = run
        XCTAssertNoThrow(try CombatEngine().playRound(&plain, ctx))
    }

    // MARK: PT-07 / PT-08: random fights end, invariants after every event

    func randomFights(_ count: Int) throws -> [RunState] {
        var rng = SeededRNG(seed: 0xC0B7)
        let dice: [ContentID] = ["die.bone", "die.iron", "die.broken", "die.gold", "die.blood", "die.blessed", "die.crown",
                                 "die.mirror", "die.twin", "die.thorn", "die.echo", "die.lead", "die.prism", "die.cursed",
                                 "die.soul", "die.ash"]
        let enemies: [ContentID] = ["enemy.ash_wraith", "enemy.chain_knight", "enemy.grave_crawler", "enemy.mourning_wolf"]
        let pets: [ContentID?] = [nil, "pet.ash_raven", "pet.grave_hound"]
        var runs: [RunState] = []
        for _ in 0..<count {
            let seed = RunSeed(UInt64(rng.nextInt(upperBound: Int(Int32.max))))
            let row = (0..<rng.nextInt(in: 0...5)).map { _ in dice[rng.nextInt(upperBound: dice.count)] }
            let speed = rng.nextInt(in: 500...2000), counter = rng.nextInt(in: 0...400), steal = rng.nextInt(in: 0...300)
            let regen = rng.nextInt(in: 0...10_000), atk = rng.nextInt(in: 1000...25_000), hp = rng.nextInt(in: 1...120)
            let charges = rng.nextInt(in: 0...2)
            let relics = rng.nextInt(upperBound: 2) == 0 ? [] : [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)]
            runs.append(try fight(seed: seed.code, enemy: enemies[rng.nextInt(upperBound: enemies.count)], hp: hp, dice: row,
                                  relics: relics, pet: pets[rng.nextInt(upperBound: pets.count)], hero: {
                                      $0.speedMilli = speed; $0.counterMilli = counter; $0.lifestealMilli = steal
                                      $0.regenMilli = regen; $0.atkMilli = atk
                                  }, prepare: { $0.hero.potionCharges = charges }))
        }
        return runs
    }

    func test_PT_07_08_randomFightsEndAndKeepTheInvariants() throws {
        var longest = 0
        for run in try randomFights(80) {
            // The harness plays with `CombatEngine(audit: true)`: any PT-08 violation throws.
            let (events, final) = try play(run)
            XCTAssertNotNil(outcome(final))
            longest = max(longest, final.combat!.round)
            let t = traces(events)
            for (a, b) in zip(t, t.dropFirst()) where b.kind == .counter { XCTAssertNotEqual(a.kind, .counter) }
            for x in t { XCTAssertLessThanOrEqual(x.mult, balance.caps.multCap) }
        }
        print("PT-07: 80 random fights, longest \(longest) rounds")
        // Sudden death bounds the length far below the safety limit.
        XCTAssertLessThan(longest, CombatEngine.roundLimit / 2)
    }

    // MARK: DT-09 / DT-11 on varied real fights

    func test_DT_09_11_resumeOnVariedFights() throws {
        let threshold = balance.combat.decisionHPThreshold
        for (i, run) in try randomFights(12).enumerated() {
            XCTAssertEqual(try harness.verify(run, directory: dir.appendingPathComponent("\(i)")), [], "fight \(i)")
            var direct = try harness.session(run)
            let all = try direct.advance(until: .end, threshold: threshold)
            var stepwise = try harness.session(run)
            var collected: [CombatEvent] = []
            while !stepwise.isEnded {
                collected += try stepwise.advance(until: .nextDecision, threshold: threshold)
                if let choice = stepwise.automaticChoice(threshold: threshold) { collected += try stepwise.decide(choice) }
            }
            XCTAssertEqual(collected, all, "fight \(i)")
            XCTAssertEqual(stepwise.run, direct.run, "fight \(i)")
            // The engine's own entry point gives the same.
            var viaEngine = run
            let engineEvents = try CombatEngine(audit: true).advance(&viaEngine, until: .end, threshold: threshold,
                                                                     context: CombatContext(database: database, balance: balance, ruleset: run.ruleset))
            XCTAssertEqual(engineEvents, all)
            XCTAssertEqual(viaEngine, direct.run)
        }
    }
}

private extension StrikeTrace {
    /// The rite mult part of the multiplier for a strike without additive effects.
    func riteMult() -> Double { multRaw }
}
