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
        var off = balance!
        off.suddenDeath.enabled = false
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
        // Round 1 end: the ability fires (scheduled); round 2: the enemy rolls one die less; cooldown 3 → again at round 4.
        let fired = all.indices.filter { n in all[n].contains { if case .effect(let l) = $0 { return l.trigger == "pet.ability" }; return false } }
        XCTAssertEqual(Array(fired.prefix(2)), [0, 3])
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
