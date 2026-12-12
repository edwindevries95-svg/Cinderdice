import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.11 (F5-125): the CI sample of PHASE5_PLAN §6 and the checks of the run simulator.
/// SIM-RUN-01 the sample (200 runs, `CINDER_RUN_SAMPLE` overrides the number for a timing measurement): every run of the
/// bot `random` ends without a crash, an illegal state, a failing legal action, a refused action that changes the run,
/// a broken cap (PT-05) or a difference after saving and loading, after every action. SIM-RUN-02 determinism, SIM-RUN-03
/// the bot, SIM-RUN-04 the checks themselves (they must see a broken cap). SIM-RUN-05 (step 5.10, F5-127) whole runs in
/// Stage 2 and 3.
final class RunSimulationTests: XCTestCase {
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .core).database,
                                                                        try! BalanceConfig.load(profile: .core))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }

    static var sampleSize: Int {
        ProcessInfo.processInfo.environment["CINDER_RUN_SAMPLE"].flatMap(Int.init) ?? 200
    }

    // MARK: SIM-RUN-01 — the CI sample

    func test_SIM_RUN_01_theCISampleEndsWithoutAViolation() throws {
        let seeds = RunSimulator.seeds(base: RunSimulationSeeds.ciSample, count: Self.sampleSize)
        let started = Date()
        let results = RunSimulator.playAll(seeds: seeds, database: db, balance: balance)
        let seconds = Date().timeIntervalSince(started)
        XCTAssertEqual(results.map(\.seed), seeds, "one result per seed, in seed order")

        let violations = results.flatMap(\.violations)
        XCTAssertEqual(violations.count, 0, violations.prefix(20).map(\.description).joined(separator: "\n"))
        XCTAssertEqual(results.filter { $0.outcome == nil }.map { RunSeed($0.seed).code }, [], "every run ends")
        for r in results {
            XCTAssertNotEqual(r.outcome, .abandoned, "the bot never gives up (abandon is not a legal action)")
            XCTAssertEqual(r.reachedBoss, r.floorsCleared == balance.structure.floorsPerStage, RunSeed(r.seed).code)
            if r.outcome == .victory { XCTAssertTrue(r.reachedBoss, RunSeed(r.seed).code) }
            XCTAssertGreaterThan(r.actions, 0)
        }
        let actions = results.map(\.actions).reduce(0, +)
        print("SIM-RUN-01: \(results.count) runs, \(actions) actions, \(results.filter(\.reachedBoss).count) at the boss, "
              + "\(results.filter { $0.outcome == .victory }.count) victories, "
              + String(format: "%.1f s (%.1f ms per run)", seconds, 1000 * seconds / Double(max(1, results.count))))
    }

    // MARK: SIM-RUN-05 — whole runs in Stage 2 and 3 (step 5.10, F5-127)

    /// The Stage 2–3 content in whole runs: the same checks as the sample (after every action: legal actions, an illegal
    /// probe, PT-05, saving and loading), for runs that start in `stage.drowned_abbey` and `stage.star_crater`.
    func test_SIM_RUN_05_wholeRunsInStage2And3EndWithoutAViolation() throws {
        for (index, stage) in [ContentID("stage.drowned_abbey"), "stage.star_crater"].enumerated() {
            let seeds = RunSimulator.seeds(base: RunSimulationSeeds.ciSample ^ (0x0510 + UInt64(index)), count: 24)
            let results = RunSimulator.playAll(seeds: seeds, database: db, balance: balance,
                                               options: RunSimulator.Options(stage: stage))
            let violations = results.flatMap(\.violations)
            XCTAssertEqual(violations.count, 0, "\(stage): " + violations.prefix(20).map(\.description).joined(separator: "\n"))
            XCTAssertEqual(results.filter { $0.outcome == nil }.map { RunSeed($0.seed).code }, [], "\(stage): every run ends")
            for r in results {
                XCTAssertEqual(r.reachedBoss, r.floorsCleared == balance.structure.floorsPerStage, "\(stage) \(RunSeed(r.seed).code)")
                if r.outcome == .victory { XCTAssertTrue(r.reachedBoss, "\(stage) \(RunSeed(r.seed).code)") }
            }
            print("SIM-RUN-05 \(stage): \(results.count) runs, \(results.filter(\.reachedBoss).count) at the boss, "
                  + "\(results.filter { $0.outcome == .victory }.count) victories")
        }
    }

    // MARK: SIM-RUN-02 — determinism

    func test_SIM_RUN_02_theSameSeedGivesTheSameRunWithAndWithoutSaving() throws {
        let seeds = RunSimulator.seeds(base: RunSimulationSeeds.ciSample ^ 0x02, count: 8)
        let saved = RunSimulator.playAll(seeds: seeds, database: db, balance: balance,
                                         options: RunSimulator.Options(roundTrip: true, probeIllegal: true))
        let straight = RunSimulator.playAll(seeds: seeds, database: db, balance: balance,
                                            options: RunSimulator.Options(roundTrip: false, probeIllegal: false))
        let again = RunSimulator.playAll(seeds: seeds, database: db, balance: balance,
                                         options: RunSimulator.Options(roundTrip: false, probeIllegal: false))
        XCTAssertEqual(saved, straight, "saving and loading after every action and probing illegal actions change nothing")
        XCTAssertEqual(straight, again, "the same seed gives a byte-identical run")
        XCTAssertEqual(Set(straight.map(\.finalSHA256)).count, seeds.count, "other seeds give other runs")
        XCTAssertTrue(straight.allSatisfy { !$0.finalSHA256.isEmpty })
    }

    // MARK: SIM-RUN-03 — the bot

    func test_SIM_RUN_03_theBotIsUniformFixedAndOwnsItsRNG() throws {
        let legal: [GameAction] = [.combatStep, .finishCombat, .equipGear, .discardGear, .skipDie, .leaveShop]
        var bot = RandomBot(seed: 0x5_1103)
        var counts = [GameAction: Int]()
        let n = 60_000
        for _ in 0..<n { counts[try XCTUnwrap(bot.pick(legal)), default: 0] += 1 }
        let expected = Double(n) / Double(legal.count)
        let sigma = (Double(n) * (1.0 / 6) * (5.0 / 6)).squareRoot()
        for action in legal {
            XCTAssertLessThan(abs(Double(counts[action] ?? 0) - expected), 4 * sigma, "\(action)")
        }
        XCTAssertNil(bot.pick([]))

        var a = RandomBot(seed: 7), b = RandomBot(seed: 7), c = RandomBot(seed: 8)
        let picksA = (0..<50).map { _ in a.pick(legal) }, picksB = (0..<50).map { _ in b.pick(legal) }
        let picksC = (0..<50).map { _ in c.pick(legal) }
        XCTAssertEqual(picksA, picksB, "the bot is a fixed function of the seed")
        XCTAssertNotEqual(picksA, picksC)

        // The bot's RNG is not one of the run's streams: no stream of a new run starts in the bot's state.
        let run = try RunFactory.newRun(runID: RunSimulator.runID(for: 7), seed: RunSeed(7), ruleset: .core,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        let bot7 = RandomBot(seed: 7).rng
        for stream in RNGStream.allCases { XCTAssertNotEqual(run.rng.state(of: stream), bot7, "\(stream)") }

        XCTAssertEqual(RunSimulator.seeds(base: 1, count: 5), RunSimulator.seeds(base: 1, count: 5))
        XCTAssertEqual(Set(RunSimulator.seeds(base: 1, count: 1000)).count, 1000)
        XCTAssertEqual(RunSimulator.runID(for: 42), RunSimulator.runID(for: 42))
        XCTAssertNotEqual(RunSimulator.runID(for: 42), RunSimulator.runID(for: 43))
    }

    // MARK: SIM-RUN-04 — the checks see a violation

    func test_SIM_RUN_04_theChecksReportEveryBrokenCap() throws {
        let run = try RunFactory.newRun(runID: RunSimulator.runID(for: 9), seed: RunSeed(9), ruleset: .core,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        XCTAssertEqual(RunSimulator.capViolations(run, before: run, balance: balance), [], "a new run breaks no cap")
        let caps = balance.caps
        let cases: [(String, (inout RunState) -> Void)] = [
            ("gold", { $0.hero.gold = -1 }),
            ("slots", { $0.hero.combatSlots = caps.combatSlotsMax + 1 }),
            ("Graveertekens", { $0.hero.engravingTokens = caps.engravingTokensMax + 1 }),
            ("beacons", { $0.board.beacons = Array(0...caps.beaconsMax) }),
            ("shadows", { $0.board.shadows = Array(0...caps.shadowsTotalMax) }),
            ("potions", { $0.hero.potionCharges = $0.hero.potionCapacity + 1 }),
            ("gold from triggers", { $0.counters.resources.goldFromTriggersThisFloor = self.balance.economy.goldFromTriggersPerFloor + 1 }),
        ]
        for (name, breakIt) in cases {
            var broken = run
            breakIt(&broken)
            let found = RunSimulator.capViolations(broken, before: run, balance: balance)
            XCTAssertEqual(found.count, 1, "\(name): \(found)")
            XCTAssertTrue(found.first?.hasPrefix(name) == true, "\(name): \(found)")
        }
        var earned = run
        earned.stats.goldEarned = 10
        XCTAssertEqual(RunSimulator.capViolations(run, before: earned, balance: balance), ["goldEarned went down"])

        // The probe always offers an action that is not legal, and the RunManager refuses it.
        var m = try RunManager(run: run, database: db, balance: balance)
        for step in 0..<RunSimulator.probes.count {
            let probe = try XCTUnwrap(RunSimulator.probe(step: step, legal: m.legalActions()))
            XCTAssertFalse(m.legalActions().contains(probe))
            XCTAssertThrowsError(try m.apply(probe)) { error in
                guard case RunManager.Error.illegalAction = error else { return XCTFail("\(error)") }
            }
            XCTAssertEqual(m.run, run)
        }
    }
}
