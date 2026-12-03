import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 9.1: exact resumption (DT-09, PT-09, INT-06) on scenarios that are guaranteed to put every kind of
/// fight state into a save point: boss phases and a pending phase, scheduled effects, statuses and modifiers, Echo and
/// counters, pet damage and cooldown, potions (both options), sudden death, Laatste Wake, budgets and the three
/// outcomes. Each scenario first proves that its feature really is in a saved state (or event), then that saving and
/// loading at every save point (and in a chain) changes nothing at any later save point.
final class ResumeCoverageTests: XCTestCase {
    var dir: URL!
    var database: ContentDatabase!
    var balance: BalanceConfig!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-coverage-\(UUID().uuidString)")
        database = try PackLoader.load(profile: .expanded).database
        balance = try BalanceConfig.load(profile: .expanded)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    var harness: ResumeHarness { ResumeHarness(database: database, balance: balance) }

    func fight(_ enemy: ContentID = "enemy.chain_knight", encounter: CombatState.Encounter = .normal,
               seed: String = CombatResumeTests.seeds[0], relics: [RelicLoadoutEntry] = [], pet: ContentID? = nil,
               ascension: Int = 0, hp: Int? = nil, hero: ((inout CombatStats) -> Void)? = nil,
               prepare: ((inout RunState) -> Void)? = nil) throws -> RunState {
        var meta = MetaLoadout.empty
        meta.relics = relics
        meta.pet = pet.map { .init(defID: $0, level: 1) }
        let stage: ContentID = "stage.gravefields"
        var run = try RunFactory.newRun(runID: CombatScenario.runID, seed: try XCTUnwrap(RunSeed(code: seed)), ruleset: .expanded,
                                        stage: stage, meta: meta, database: database, balance: balance)
        run.ruleset.ascension = ascension
        var stats = StatModifierStack(database: database, balance: balance).hero(run).combatStats
        hero?(&stats)
        run.hero.hp = hp ?? stats.maxHP
        try EnemyFactory(database: database, balance: balance).start(&run, enemy: enemy, encounter: encounter, heroStats: stats)
        prepare?(&run)
        return run
    }

    /// What the save points (and the events) of a fight contain.
    func features(_ p: ResumeHarness.Playthrough) -> Set<String> {
        var f = Set<String>()
        let start = p.checkpoints[0].run
        for cp in p.checkpoints {
            let r = cp.run, c = r.combat!
            switch c.cursor {
            case .roundStart: f.insert("roundStart")
            case .decision: f.insert("decision")
            case .ended(let o): f.insert(o.rawValue)
            }
            if c.encounter == .boss { f.insert("boss") }
            if c.enemy.pendingPhase != nil { f.insert("pendingPhase") }
            if c.enemy.phase >= 2 { f.insert("phase\(c.enemy.phase)") }
            if !c.scheduled.isEmpty { f.insert("scheduled") }
            if !c.hero.statuses.isEmpty || !c.enemySide.statuses.isEmpty { f.insert("status") }
            if c.hero.modifiers.contains(where: { $0.roundsLeft != nil }) || c.enemySide.modifiers.contains(where: { $0.roundsLeft != nil }) {
                f.insert("timedModifier")
            }
            if c.enemySide.modifiers.contains(where: { $0.roundsLeft == nil }) { f.insert("permanentModifier") }
            if c.hero.echoAccMilli > 0 || c.enemySide.echoAccMilli > 0 { f.insert("echoAccumulator") }
            if (c.pet?.cooldownLeft ?? 0) > 0 { f.insert("petCooldown") }
            if r.hero.potionCharges < start.hero.potionCharges { f.insert("potionUsed") }
            if r.counters.resources.lastWakeUsed > 0 { f.insert("lastWake") }
            if !r.budget.counts.isEmpty { f.insert("budget") }
            let suddenDeath = c.encounter == .boss ? balance.suddenDeath.bossStartRound : balance.suddenDeath.startRound
            if c.round >= suddenDeath { f.insert("suddenDeath") }
        }
        for e in p.events {
            guard case .strike(let t) = e else { continue }
            switch t.kind {
            case .echo: f.insert("echo")
            case .counter: f.insert("counter")
            case .direct: f.insert("petDamage")
            default: break
            }
        }
        return f
    }

    /// DT-09 (every save point, then every later save point) and the chain (every save point in a row).
    func assertResumable(_ run: RunState, _ label: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let sub = dir.appendingPathComponent(UUID().uuidString)
        XCTAssertEqual(try harness.verify(run, directory: sub.appendingPathComponent("v")), [], label, file: file, line: line)
        let (problems, saves) = try harness.chained(run, directory: sub.appendingPathComponent("c"))
        XCTAssertEqual(problems, [], label, file: file, line: line)
        XCTAssertGreaterThan(saves, 0, label, file: file, line: line)
    }

    /// Plays the scenario, checks that it holds `required`, then that it resumes exactly.
    @discardableResult
    func check(_ run: RunState, _ label: String, requires required: Set<String>, file: StaticString = #filePath,
               line: UInt = #line) throws -> Set<String> {
        let f = features(try harness.uninterrupted(run))
        XCTAssertTrue(required.isSubset(of: f), "\(label): missing \(required.subtracting(f).sorted()) in \(f.sorted())",
                      file: file, line: line)
        try assertResumable(run, label, file: file, line: line)
        return f
    }

    // MARK: Scenarios

    func test_normalFightsWithEchoCountersAndBothOutcomes() throws {
        var seen = Set<String>()
        for code in CombatResumeTests.seeds.prefix(3) {
            // bless.ember (perCombat) and die.thorn (perRound) leave budget counts in the save points.
            seen.formUnion(try check(try fight(seed: code, hero: { $0.counterMilli = 300; $0.speedMilli = 2200 }) {
                $0.hero.blessings = ["bless.ember"]
                if let i = $0.hero.dice.firstIndex(where: { $0.location == .row(0) }) { $0.hero.dice[i].defID = "die.thorn" }
            }, "victory \(code)", requires: ["roundStart", "victory"]))
            seen.formUnion(try check(try fight("enemy.mourning_wolf", seed: code, hp: 40, hero: { $0.atkMilli = 400 }) {
                $0.hero.potionCharges = 0
            }, "defeat \(code)", requires: ["defeat"]))
        }
        XCTAssertTrue(["echo", "counter", "echoAccumulator", "budget"].allSatisfy(seen.contains), "\(seen.sorted())")
    }

    func test_bossWithTwoTransitionsAndAPendingPhase() throws {
        // Ascension 6: phase 2 and the generic phase 3; a save point between marking and entering a phase.
        for (boss, code) in [("boss.extinguished_star", CombatResumeTests.seeds[1]), ("boss.pale_toll", CombatResumeTests.seeds[2]),
                             ("boss.mother_of_chains", CombatResumeTests.seeds[3])] as [(ContentID, String)] {
            let run = try fight(boss, encounter: .boss, seed: code, ascension: balance.scaling.boss.phase3FromAscension,
                                hero: { $0.atkMilli = 20_000; $0.maxHP = 6000; $0.defMilli = 8000 })
            try check(run, "\(boss)", requires: ["boss", "pendingPhase", "phase2", "phase3", "permanentModifier"])
        }
    }

    func test_scheduledEffectsAndBossImmunity() throws {
        try check(try fight(pet: "pet.grave_hound", hero: { $0.atkMilli = 1500 }), "grave hound, normal", requires: ["scheduled", "petCooldown"])
        try check(try fight("boss.pale_toll", encounter: .boss, pet: "pet.grave_hound", hero: { $0.atkMilli = 4000 }),
                  "grave hound, boss", requires: ["scheduled", "boss"])
    }

    func test_petDamageAndCooldown() throws {
        var seen = Set<String>()
        for code in CombatResumeTests.seeds.prefix(3) {
            seen.formUnion(try check(try fight(seed: code, pet: "pet.ash_raven", hero: { $0.atkMilli = 1500 }), "ash raven \(code)",
                                     requires: ["roundStart"]))
        }
        XCTAssertTrue(seen.isSuperset(of: ["petDamage", "petCooldown"]), "\(seen.sorted())")
    }

    func test_statusesModifiersAndCounters() throws {
        // No ready content keeps a timed modifier over a round end yet (triggered stat effects last their round), so
        // one is put in: the engine counts it down like any other.
        let run = try fight(hero: { $0.atkMilli = 1500 }) {
            $0.combat!.enemy.traits = ["trait.scorch", "trait.chill", "trait.riposte"]
            $0.combat!.hero.modifiers = [TimedModifier(source: EffectSource("bless.ember"), stat: "atk", mode: .pct, amountMilli: 100, roundsLeft: 3)]
            $0.combat!.enemySide.modifiers = [TimedModifier(source: EffectSource("trait.savage"), stat: "def", mode: .flat, amountMilli: -1000, roundsLeft: 2)]
        }
        try check(run, "scorch + chill + riposte", requires: ["status", "timedModifier"])
    }

    func test_potionDecisionsWithEveryOption() throws {
        var decisions = 0
        for code in CombatResumeTests.seeds.prefix(3) {
            let run = try fight("enemy.ash_wraith", seed: code, hp: 45, hero: { $0.atkMilli = 1200 }) { $0.hero.potionCapacity = 2; $0.hero.potionCharges = 2 }
            try check(run, "potion \(code)", requires: ["decision"])
            let (problems, n) = try harness.verifyDecisions(run, directory: dir.appendingPathComponent("dec-\(code)"))
            XCTAssertEqual(problems, [], code)
            decisions += n
        }
        XCTAssertGreaterThan(decisions, 2)
        // The Tollenaar's potion rule (read before the heal) after a resume.
        let toll = try fight("boss.pale_toll", encounter: .boss, hp: 100, hero: { $0.atkMilli = 3000; $0.maxHP = 900 }) {
            $0.hero.potionCapacity = 3; $0.hero.potionCharges = 3
        }
        try check(toll, "pale toll potion", requires: ["decision", "potionUsed"])
        XCTAssertEqual(try harness.verifyDecisions(toll, directory: dir.appendingPathComponent("toll")).problems, [])
    }

    func test_suddenDeath() throws {
        let run = try fight(hero: { $0.atkMilli = 300; $0.maxHP = 4000; $0.defMilli = 4000 }) {
            $0.combat!.enemy.traits = ["trait.regenerate"]
        }
        try check(run, "long fight", requires: ["suddenDeath"])
    }

    func test_lastWakeAndFleeing() throws {
        var seen = Set<String>()
        for code in CombatResumeTests.seeds {
            seen.formUnion(try check(try fight(seed: code, relics: [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)], hp: 4,
                                               hero: { $0.atkMilli = 2500; $0.regenMilli = 30 }), "last stand \(code)", requires: []))
        }
        XCTAssertTrue(seen.contains("lastWake"), "\(seen.sorted())")
        try check(try fight(hero: { $0.atkMilli = 300; $0.maxHP = 3000 }) { $0.combat!.enemy.traits = ["trait.flee"] },
                  "flee", requires: ["fled"])
    }

    /// The harness itself: a field that differs is named with both values; equal states give nothing.
    func test_diffNamesTheField() throws {
        let run = try fight()
        XCTAssertEqual(ResumeHarness.diff(run, run), [])
        var other = run
        other.combat!.enemy.pendingPhase = 2
        other.hero.potionCharges -= 1
        let d = ResumeHarness.diff(run, other)
        XCTAssertTrue(d.contains { $0.hasPrefix("combat.enemy.pendingPhase: absent ≠ 2") }, "\(d)")
        XCTAssertTrue(d.contains { $0.hasPrefix("hero.potionCharges:") }, "\(d)")
        var rng = run
        _ = rng.rng.with(.combat) { $0.next() }
        XCTAssertTrue(ResumeHarness.diff(run, rng).allSatisfy { $0.hasPrefix("rng.streams.combat") }, "\(ResumeHarness.diff(run, rng))")
    }
}
