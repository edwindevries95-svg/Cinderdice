import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 9.4: statistics and finishing a fight (F4-76, O-9). The statistics are counted inside the rule steps
/// (saved with their save point: never lost, never twice after a resume); `finishCombat` removes the fight and sets
/// the run phase in one change, is idempotent and is saved atomically. Victory, defeat and fleeing are distinct;
/// fleeing is never a win.
final class RunFinishTests: XCTestCase {
    var dir: URL!
    var database: ContentDatabase!
    var balance: BalanceConfig!
    var freshDatabase: ContentDatabase!
    var freshBalance: BalanceConfig!
    let saveName = "active_run.json"

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-finish-\(UUID().uuidString)")
        database = try PackLoader.load(profile: .expanded).database
        balance = try BalanceConfig.load(profile: .expanded)
        freshDatabase = try PackLoader.load(profile: .expanded).database
        freshBalance = try BalanceConfig.load(profile: .expanded)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    var harness: ResumeHarness { ResumeHarness(database: database, balance: balance) }
    struct Crash: Error {}

    func manager(_ sub: String, failAt step: SaveManager.WriteStep? = nil) -> SaveManager {
        var m = SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { Date(timeIntervalSince1970: 0) })
        if let step { m.faultInjection = { s in if s == step { throw Crash() } } }
        return m
    }

    func loadRun(_ m: SaveManager) throws -> SaveManager.Loaded<RunState>? {
        let fresh = SaveManager(directory: m.directory, appVersion: "test", clock: { Date(timeIntervalSince1970: 0) })
        return try fresh.load(RunState.self, from: saveName, database: freshDatabase, balance: freshBalance)
    }

    func fight(_ enemy: ContentID = "enemy.chain_knight", encounter: CombatState.Encounter = .normal,
               seed: String = CombatResumeTests.seeds[0], hp: Int? = nil, hero: ((inout CombatStats) -> Void)? = nil,
               prepare: ((inout RunState) -> Void)? = nil) throws -> RunState {
        var run = try RunFactory.newRun(runID: CombatScenario.runID, seed: try XCTUnwrap(RunSeed(code: seed)), ruleset: .expanded,
                                        stage: "stage.gravefields", meta: .empty, database: database, balance: balance)
        var stats = StatModifierStack(database: database, balance: balance).hero(run).combatStats
        hero?(&stats)
        run.hero.hp = hp ?? stats.maxHP
        try EnemyFactory(database: database, balance: balance).start(&run, enemy: enemy, encounter: encounter, heroStats: stats)
        prepare?(&run)
        return run
    }

    /// A won fight with gold: every row die is the Goudsteen (gold on a kill, budget once per fight).
    func goldVictory(_ seed: String = CombatResumeTests.seeds[0]) throws -> RunState {
        try fight(seed: seed, hero: { $0.atkMilli = 8000; $0.maxHP = 3000; $0.defMilli = 3000 }) { run in
            for i in run.hero.dice.indices where run.hero.dice[i].location.area == .row { run.hero.dice[i].defID = "die.gold" }
        }
    }
    func defeat() throws -> RunState {
        try fight("enemy.mourning_wolf", hp: 40, hero: { $0.atkMilli = 400 }) { $0.hero.potionCharges = 0 }
    }
    func fled() throws -> RunState {
        try fight(hero: { $0.atkMilli = 300; $0.maxHP = 3000 }) { $0.combat!.enemy.traits = ["trait.flee"] }
    }
    func bossVictory() throws -> RunState {
        try fight("boss.pale_toll", encounter: .boss, seed: CombatResumeTests.seeds[2],
                  hero: { $0.atkMilli = 20_000; $0.maxHP = 6000; $0.defMilli = 8000 })
    }

    /// The highest strike, recounted from the events: damage of a hero strike (shield + HP), pet damage excluded.
    func highestStrike(_ events: [CombatEvent]) -> Int {
        events.reduce(0) { best, e in
            guard case .strike(let t) = e, t.attacker == .hero, t.kind != .direct else { return best }
            return max(best, t.absorbed + t.hpDamage)
        }
    }

    // MARK: Outcomes

    func test_victoryCountsTheWinTheStrikeAndTheGoldAndGoesBackToTheBoard() throws {
        let start = try goldVictory()
        let p = try harness.uninterrupted(start)
        var end = p.final
        XCTAssertEqual(end.combat?.cursor, .ended(.victory))
        XCTAssertEqual(end.stats.combatsWon, start.stats.combatsWon + 1)
        XCTAssertEqual(end.stats.highestStrike, highestStrike(p.events))
        XCTAssertGreaterThan(end.stats.highestStrike, 0)
        XCTAssertEqual(end.stats.goldEarned - start.stats.goldEarned, end.hero.gold - start.hero.gold)
        XCTAssertGreaterThan(end.stats.goldEarned, 0, "the Goudsteen gives gold on the kill")
        XCTAssertEqual(end.stats.floorsCleared, start.stats.floorsCleared, "floors are the board's (Fase 5)")
        let stats = end.stats
        XCTAssertEqual(try end.finishCombat(), .victory)
        XCTAssertNil(end.combat)
        XCTAssertEqual(end.phase, .awaitingRoll)
        XCTAssertEqual(end.stats, stats, "finishing counts nothing")
        XCTAssertEqual(end.invariantViolations(), [])
    }

    func test_defeatEndsTheRunWithoutAWin() throws {
        let start = try defeat()
        let p = try harness.uninterrupted(start)
        var end = p.final
        XCTAssertEqual(end.combat?.cursor, .ended(.defeat))
        XCTAssertEqual(end.stats.combatsWon, start.stats.combatsWon)
        XCTAssertEqual(end.stats.highestStrike, highestStrike(p.events))
        XCTAssertEqual(try end.finishCombat(), .defeat)
        XCTAssertEqual(end.phase, .defeat)
        XCTAssertNil(end.combat)
        XCTAssertEqual(end.hero.hp, 0)
    }

    func test_fleeingIsNeverAWin() throws {
        let start = try fled()
        let p = try harness.uninterrupted(start)
        var end = p.final
        XCTAssertEqual(end.combat?.cursor, .ended(.fled))
        XCTAssertEqual(end.stats.combatsWon, start.stats.combatsWon, "fleeing is never counted as a win")
        XCTAssertEqual(end.stats.highestStrike, highestStrike(p.events))
        XCTAssertEqual(try end.finishCombat(), .fled)
        XCTAssertEqual(end.phase, .awaitingRoll)
        XCTAssertNotEqual(end.phase, .victory)
        XCTAssertNil(end.combat)
    }

    func test_beatingTheBossWinsTheRun() throws {
        let start = try bossVictory()
        var end = try harness.uninterrupted(start).final
        XCTAssertEqual(end.combat?.cursor, .ended(.victory))
        XCTAssertEqual(end.stats.combatsWon, start.stats.combatsWon + 1)
        XCTAssertEqual(try end.finishCombat(), .victory)
        XCTAssertEqual(end.phase, .victory)
    }

    func test_thePhaseTableAndAFleeingBoss() throws {
        for e in [CombatState.Encounter.normal, .shadow, .champion, .elite, .boss] {
            XCTAssertEqual(try RunState.phase(after: .defeat, encounter: e), .defeat)
            XCTAssertEqual(try RunState.phase(after: .victory, encounter: e), e == .boss ? .victory : .awaitingRoll)
            if e != .boss { XCTAssertEqual(try RunState.phase(after: .fled, encounter: e), .awaitingRoll) }
        }
        // A boss cannot flee (F4-77): content validation forbids it; finishing refuses it as a safety net, nothing changes.
        var run = try harness.uninterrupted(try bossVictory()).final
        run.combat!.cursor = .ended(.fled)
        let before = run
        XCTAssertThrowsError(try run.finishCombat()) { XCTAssertEqual($0 as? CombatFinishError, .bossFled) }
        XCTAssertEqual(run, before)
    }

    /// F4-77 at load: a boss fight in which the boss would flee is never played on (CombatSession refuses it, and
    /// loading it is a content error → `.bak`).
    func test_aSaveWithAFleeingBossIsRefused() throws {
        var run = try bossVictory()
        run.combat!.enemy.traits = ["trait.flee"]
        XCTAssertTrue(run.contentViolations(database: database, balance: balance).contains("a boss cannot flee (trait.flee, F4-77)"))
        XCTAssertThrowsError(try harness.session(run)) {
            guard case .invalidState(let v)? = $0 as? CombatSession.Error else { return XCTFail("\($0)") }
            XCTAssertTrue(v.contains("a boss cannot flee (trait.flee, F4-77)"), "\(v)")
        }
        let good = try bossVictory()
        let m = manager("boss-flee")
        try m.save(good, as: saveName)
        try m.save(good, as: saveName)
        try m.save(run, as: saveName)
        let loaded = try XCTUnwrap(try loadRun(m))
        XCTAssertEqual(loaded.document, good)
        XCTAssertEqual(loaded.source, .backup)
    }

    // MARK: Idempotence

    func test_finishIsIdempotentAndRefusesARunningFight() throws {
        var running = try goldVictory()
        let before = running
        XCTAssertThrowsError(try running.finishCombat()) { XCTAssertEqual($0 as? CombatFinishError, .notEnded(.roundStart(1))) }
        XCTAssertEqual(running, before, "a refused finish changes nothing")

        var run = try harness.uninterrupted(try goldVictory()).final
        XCTAssertEqual(try run.finishCombat(), .victory)
        let once = run
        XCTAssertNil(try run.finishCombat(), "nothing left to finish")
        XCTAssertNil(try run.finishCombat())
        XCTAssertEqual(run, once)

        // Through the session: finishing twice writes the same bytes, and the session keeps the ended fight.
        var s = try harness.session(try goldVictory())
        _ = try s.advance(until: .end, threshold: balance.combat.decisionHPThreshold)
        let m = manager("twice")
        let first = try s.finish(savingTo: m, as: saveName)
        let bytes = FileManager.default.contents(atPath: m.url(saveName).path)
        let second = try s.finish(savingTo: m, as: saveName)
        XCTAssertEqual(first, second)
        XCTAssertEqual(FileManager.default.contents(atPath: m.url(saveName).path), bytes)
        XCTAssertEqual(s.cursor, .ended(.victory))
        // Finishing the loaded, finished run again changes nothing.
        var loaded = try XCTUnwrap(try loadRun(m)).document
        XCTAssertEqual(loaded, first)
        XCTAssertNil(try loaded.finishCombat())
        XCTAssertEqual(loaded, first)
        // A finished run is not a fight: a session refuses it.
        XCTAssertThrowsError(try harness.session(loaded)) { XCTAssertEqual($0 as? CombatSession.Error, .noCombat) }
    }

    // MARK: Resume

    func test_statisticsSurviveEveryResumeAndAreCountedOnce() throws {
        // The harness compares the whole RunState (statistics included) at every later save point; here also the
        // finished run after a resume at every save point is the uninterrupted finished run.
        for (label, start) in [("victory", try goldVictory()), ("defeat", try defeat()), ("fled", try fled())] {
            let reference = try harness.uninterrupted(start)
            var expected = reference.final
            try expected.finishCombat()
            XCTAssertEqual(try harness.verify(start, directory: dir.appendingPathComponent("v-\(label)")), [], label)
            for (i, cp) in reference.checkpoints.enumerated() {
                let m = manager("\(label)-\(i)")
                try m.save(cp.run, as: saveName)
                let loaded = try XCTUnwrap(try loadRun(m)).document
                var s = try CombatSession(run: loaded, rules: CombatEngine(audit: true),
                                          context: CombatContext(database: freshDatabase, balance: freshBalance, ruleset: loaded.ruleset))
                _ = try s.advance(until: .end, threshold: balance.combat.decisionHPThreshold, savingTo: m, as: saveName)
                let finished = try s.finish(savingTo: m, as: saveName)
                XCTAssertEqual(ResumeHarness.diff(finished, expected), [], "\(label) from save point \(i)")
                XCTAssertEqual(try loadRun(m)?.document, expected, "\(label) from save point \(i): on disk")
            }
        }
    }

    // MARK: Crashes and failed saves

    func test_aCrashWhileFinishingNeverLeavesAHalfFinishedRunOrDoubleStatistics() throws {
        for (label, start) in [("victory", try goldVictory()), ("defeat", try defeat()), ("fled", try fled()), ("boss", try bossVictory())] {
            let reference = try harness.uninterrupted(start)
            var expected = reference.final
            try expected.finishCombat()
            for step in SaveManager.WriteStep.allCases {
                let sub = "\(label)-\(step)"
                // The ended fight is on disk; finishing crashes at `step`.
                let healthy = manager(sub)
                try healthy.save(reference.final, as: saveName)
                let s = try harness.session(reference.final)
                XCTAssertThrowsError(try s.finish(savingTo: manager(sub, failAt: step), as: saveName), sub) {
                    XCTAssertTrue($0 is CombatSession.SaveFailed, "\(sub): \($0)")
                }
                XCTAssertEqual(s.run, reference.final, "\(sub): the session keeps the ended fight")
                // After a restart: either the ended fight or the finished run, never anything in between.
                var loaded = try XCTUnwrap(try loadRun(healthy), sub).document
                XCTAssertEqual(loaded.invariantViolations(), [], sub)
                if loaded.combat != nil {
                    XCTAssertEqual(loaded, reference.final, "\(sub): the ended fight")
                    XCTAssertTrue(step == .wroteTemporary, "\(sub): the ended fight after the rename")
                } else {
                    XCTAssertEqual(loaded, expected, "\(sub): the finished run")
                }
                // Finishing again (or not at all, when already finished) gives the same run with the same statistics.
                try loaded.finishCombat()
                XCTAssertEqual(loaded, expected, sub)
                XCTAssertEqual(loaded.stats, reference.final.stats, sub)
            }
        }
    }

    func test_aCrashWhileSavingTheLastRoundCountsTheStatisticsOnce() throws {
        let start = try goldVictory()
        let reference = try harness.uninterrupted(start)
        var expected = reference.final
        try expected.finishCombat()
        let last = reference.checkpoints.count - 2
        for step in SaveManager.WriteStep.allCases where step != .syncedDirectory {
            let sub = "last-\(step)"
            let m = manager(sub)
            try m.save(reference.checkpoints[last].run, as: saveName)
            // The round that wins the fight is played and committed, but saving it crashes.
            var s = try harness.session(reference.checkpoints[last].run)
            XCTAssertThrowsError(try s.step(savingTo: manager(sub, failAt: step), as: saveName)) {
                XCTAssertTrue($0 is CombatSession.SaveFailed, "\(sub)")
            }
            let loaded = try XCTUnwrap(try loadRun(m), sub).document
            // From whatever is on disk, play on and finish: the win, the strike and the gold count once.
            var resumed = try CombatSession(run: loaded, rules: CombatEngine(audit: true),
                                            context: CombatContext(database: freshDatabase, balance: freshBalance, ruleset: loaded.ruleset))
            _ = try resumed.advance(until: .end, threshold: balance.combat.decisionHPThreshold, savingTo: m, as: saveName)
            let finished = try resumed.finish(savingTo: m, as: saveName)
            XCTAssertEqual(ResumeHarness.diff(finished, expected), [], sub)
            XCTAssertEqual(finished.stats.combatsWon, start.stats.combatsWon + 1, sub)
        }
    }

    func test_aFailedFinishSaveIsReportedAndCanBeRetried() throws {
        let reference = try harness.uninterrupted(try goldVictory())
        var expected = reference.final
        try expected.finishCombat()
        let m = manager("retry")
        try m.save(reference.final, as: saveName)
        let s = try harness.session(reference.final)
        var reported: CombatSession.SaveFailed?
        do { _ = try s.finish(savingTo: manager("retry", failAt: .wroteTemporary), as: saveName); XCTFail("a failed save returned a run") }
        catch let e as CombatSession.SaveFailed { reported = e }
        XCTAssertEqual(try XCTUnwrap(reported).cursor, .ended(.victory))
        XCTAssertEqual(try loadRun(m)?.document, reference.final, "the ended fight is still on disk")
        XCTAssertEqual(try s.finish(savingTo: m, as: saveName), expected)
        XCTAssertEqual(try loadRun(m)?.document, expected)
    }

    // MARK: Loading

    func test_aHalfFinishedSaveIsRefused() throws {
        let ended = try harness.uninterrupted(try goldVictory()).final
        var half = ended
        half.phase = .awaitingRoll   // phase moved on, fight still there
        XCTAssertTrue(half.invariantViolations().contains("combat state in phase awaitingRoll"))
        var other = ended
        other.combat = nil           // fight removed, phase still combat
        XCTAssertTrue(other.invariantViolations().contains("phase combat without combat state"))
        var negative = ended
        negative.stats.goldEarned = -1
        XCTAssertTrue(negative.invariantViolations().contains("negative statistic"))
        XCTAssertThrowsError(try half.finishCombat()) { XCTAssertTrue($0 is CombatFinishError) }
        XCTAssertThrowsError(try other.finishCombat()) { XCTAssertTrue($0 is CombatFinishError) }
        // On disk: the half-finished primary is incompatible and the backup (the ended fight) is loaded.
        let m = manager("half")
        try m.save(ended, as: saveName)
        try m.save(ended, as: saveName)
        try m.save(half, as: saveName)
        let loaded = try XCTUnwrap(try loadRun(m))
        XCTAssertEqual(loaded.document, ended)
        XCTAssertEqual(loaded.source, .backup)
    }
}
