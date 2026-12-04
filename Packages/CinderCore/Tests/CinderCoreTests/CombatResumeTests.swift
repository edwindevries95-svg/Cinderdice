import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 2a: CombatSession, the resume contract (F4-34) and DT-09..11, since step 7 with the real rules (CombatEngine).
final class CombatResumeTests: XCTestCase {
    var dir: URL!
    var database: ContentDatabase!
    var balance: BalanceConfig!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-resume-\(UUID().uuidString)")
        database = try PackLoader.load(profile: .expanded).database
        balance = try BalanceConfig.load(profile: .expanded)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    var harness: ResumeHarness { ResumeHarness(database: database, balance: balance) }

    func probe(_ code: String, enemy: ContentID = "enemy.chain_knight", hp: Int = 60, potions: Int? = nil) throws -> RunState {
        var run = try CombatScenario.probe(seed: try XCTUnwrap(RunSeed(code: code)), enemy: enemy, hp: hp,
                                           database: database, balance: balance)
        if let potions { run.hero.potionCharges = potions }
        return run
    }

    static let seeds = ["7ZK3-M9QW-1XHT-R", "0000-0000-0000-1", "ABCD-EFGH-JKMN-P", "A3D3-X8Q2-B0NC-P", "9999-8888-7777-6"]

    // MARK: Scenario builder

    func test_scenarioStartsAtRoundOne() throws {
        let run = try probe("7ZK3-M9QW-1XHT-R")
        let combat = try XCTUnwrap(run.combat)
        XCTAssertEqual(combat.cursor, .roundStart(1))
        XCTAssertEqual(combat.round, 0)
        XCTAssertEqual(combat.enemy.id, "enemy.chain_knight")
        XCTAssertEqual(combat.enemy.hp, 65)
        XCTAssertEqual(combat.enemy.dice.map(\.defID), ["die.enemy.chain", "die.enemy.chain"])
        XCTAssertEqual(combat.enemy.traits, ["trait.armored"])
        XCTAssertEqual(combat.enemySide.stats, CombatStats(maxHP: 65, atkMilli: 5000, defMilli: 4000, speedMilli: 800))
        XCTAssertEqual(run.phase, .combat)
        XCTAssertEqual(run.invariantViolations(), [])
        var bad = run
        bad.combat = nil
        XCTAssertThrowsError(try CombatScenario.start(&bad, enemy: "die.bone", database: database, balance: balance)) {
            XCTAssertEqual($0 as? EnemyFactory.Error, .notAnEnemy("die.bone"))
        }
    }

    // MARK: DT-09

    func test_DT_09_resumeEqualsUninterruptedAtEverySavePoint() throws {
        var kinds = Set<String>()
        for (i, code) in Self.seeds.enumerated() {
            for (enemy, hp, potions) in [("enemy.chain_knight", 60, 2), ("enemy.ash_wraith", 45, 1), ("enemy.mourning_wolf", 14, 0)] as [(ContentID, Int, Int)] {
                let run = try probe(code, enemy: enemy, hp: hp, potions: potions)
                let label = "\(code) \(enemy) hp \(hp)"
                XCTAssertEqual(try harness.verify(run, directory: dir.appendingPathComponent("\(i)-\(enemy)")), [], label)
                for cp in try harness.uninterrupted(run).checkpoints {
                    switch cp.run.combat!.cursor {
                    case .roundStart: kinds.insert("roundStart")
                    case .decision: kinds.insert("decision")
                    case .ended(let o): kinds.insert(o.rawValue)
                    }
                }
            }
        }
        // Every kind of save point and both outcomes were covered.
        XCTAssertEqual(kinds, ["roundStart", "decision", "victory", "defeat"])
    }

    func test_DT_09_budgetsAndAllStreamsSurvive() throws {
        var run = try probe("7ZK3-M9QW-1XHT-R")
        // Budgets of real budgeted effects (since step 9.2 a save is checked against them).
        run.budget.consume(EffectSource("relic.last_stand"), effectIndex: 0, budget: .init(scope: "perRun", max: 1))
        run.budget.consume(EffectSource("bless.ember"), effectIndex: 0, budget: .init(scope: "perCombat", max: 1))
        _ = run.rng.with(.shop) { $0.next() }
        XCTAssertEqual(try harness.verify(run, directory: dir), [])
        let final = try harness.uninterrupted(run).final
        // The closing ends the combat scope; wider scopes stay.
        XCTAssertEqual(final.budget.counts, ["perRun|relic.last_stand|0": 1])
        // Only stream `combat` moved.
        for stream in RNGStream.allCases where stream != .combat {
            XCTAssertEqual(final.rng.state(of: stream), run.rng.state(of: stream), "\(stream)")
        }
        XCTAssertNotEqual(final.rng.state(of: .combat), run.rng.state(of: .combat))
    }

    // MARK: DT-10

    /// The cinder-tool of the build that runs these tests (F5-29): the build directory holding the test bundle, where
    /// `swift build --build-tests` also puts the cinder-tool. `CINDER_TOOL` overrides the path on purpose. A missing
    /// tool fails the test instead of skipping it.
    func cinderTool() throws -> URL {
        let tool: URL
        if let path = ProcessInfo.processInfo.environment["CINDER_TOOL"], !path.isEmpty {
            tool = URL(fileURLWithPath: path)
        } else {
            tool = Self.testBundleDirectory().appendingPathComponent("cinder-tool")
        }
        guard FileManager.default.isExecutableFile(atPath: tool.path) else {
            XCTFail("cinder-tool not found at \(tool.path); build it together with the tests (swift build --build-tests) or set CINDER_TOOL")
            throw CocoaError(.fileNoSuchFile)
        }
        return tool
    }

    /// The directory that contains the running test bundle: on macOS the parent of the .xctest bundle, on Linux the
    /// parent of the .xctest executable.
    static func testBundleDirectory() -> URL {
        #if os(macOS)
        return Bundle(for: CombatResumeTests.self).bundleURL.deletingLastPathComponent()
        #else
        return URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
        #endif
    }

    func runTool(_ tool: URL, _ arguments: [String], cwd: URL) throws -> String {
        let p = Process()
        p.executableURL = tool
        p.arguments = arguments
        p.currentDirectoryURL = cwd
        let out = Pipe()
        p.standardOutput = out
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus, 0)
        return String(decoding: data, as: UTF8.self)
    }

    func test_DT_10_twoProcessesAreByteIdentical() throws {
        let tool = try cinderTool()
        for code in Self.seeds.prefix(3) {
            var outputs: [String] = []
            var saves: [Data] = []
            for n in 0..<2 {
                let cwd = dir.appendingPathComponent("\(code)-p\(n)")
                try FileManager.default.createDirectory(at: cwd, withIntermediateDirectories: true)
                let save = cwd.appendingPathComponent("end.json")
                outputs.append(try runTool(tool, ["simulate-combat", "--seed", code, "--save", save.path], cwd: cwd))
                saves.append(try Data(contentsOf: save))
            }
            XCTAssertEqual(outputs[0], outputs[1], code)
            XCTAssertEqual(saves[0], saves[1], code)
            // And the same as in this process.
            let (lines, final) = try CombatScenario.simulate(try probe(code), database: database, balance: balance)
            XCTAssertEqual(outputs[0], lines.joined(separator: "\n") + "\n", code)
            let loaded = try SaveManager(directory: dir, appVersion: "t").decode(RunState.self, data: saves[0]).0
            XCTAssertEqual(loaded, final, code)
        }
    }

    // MARK: DT-11

    func test_DT_11_advanceToEndEqualsStepwise() throws {
        let threshold = balance.combat.decisionHPThreshold
        for code in Self.seeds {
            let run = try probe(code, hp: 50)
            var direct = try harness.session(run)
            let all = try direct.advance(until: .end, threshold: threshold)

            var stepwise = try harness.session(run)
            var collected: [CombatEvent] = []
            var decisions = 0
            while !stepwise.isEnded {
                collected += try stepwise.advance(until: .nextDecision, threshold: threshold)
                if let choice = stepwise.automaticChoice(threshold: threshold) {
                    decisions += 1
                    collected += try stepwise.decide(choice)
                }
            }
            XCTAssertEqual(collected, all, code)
            XCTAssertEqual(stepwise.run, direct.run, code)
            XCTAssertEqual(try harness.uninterrupted(run).events, all, code)
            XCTAssertGreaterThanOrEqual(decisions, 0)
        }
        // At a decision `.nextDecision` stops at once; at the end `advance` does nothing.
        var s = try harness.session(try probe("7ZK3-M9QW-1XHT-R", hp: 50)) // reaches a potion decision after round 1
        _ = try s.advance(until: .nextDecision, threshold: threshold)
        XCTAssertNotNil(s.pendingDecision)
        XCTAssertEqual(try s.advance(until: .nextDecision, threshold: threshold), [])
        _ = try s.advance(until: .end, threshold: threshold)
        XCTAssertTrue(s.isEnded)
        XCTAssertEqual(try s.advance(until: .end, threshold: threshold), [])
    }

    /// F4-33: drink below the threshold with a charge; otherwise skip.
    func test_automaticChoice() throws {
        var run = try probe("7ZK3-M9QW-1XHT-R")
        run.combat!.cursor = .decision(.potion)
        run.combat!.round = 1
        run.combat!.pendingDecision = DecisionPoint(kind: .potion, options: ["drink", "skip"])
        run.hero.hp = 47 // < 40 % of 120
        XCTAssertEqual(try harness.session(run).automaticChoice(threshold: 0.4), "drink")
        run.hero.hp = 48 // exactly 40 %: not below
        XCTAssertEqual(try harness.session(run).automaticChoice(threshold: 0.4), "skip")
        run.hero.hp = 10; run.hero.potionCharges = 0
        XCTAssertEqual(try harness.session(run).automaticChoice(threshold: 0.4), "skip")
        run.hero.potionCharges = 1
        XCTAssertEqual(try harness.session(run).automaticChoice(threshold: 0.05), "skip")
    }

    // MARK: Contract (F4-34)

    func test_contract_illegalCalls() throws {
        var noFight = try probe("7ZK3-M9QW-1XHT-R")
        noFight.combat = nil
        XCTAssertThrowsError(try harness.session(noFight)) { XCTAssertEqual($0 as? CombatSession.Error, .noCombat) }

        var broken = try probe("7ZK3-M9QW-1XHT-R")
        broken.combat!.enemy.hp = 999
        XCTAssertThrowsError(try harness.session(broken)) {
            guard case .invalidState? = $0 as? CombatSession.Error else { return XCTFail("\($0)") }
        }

        var s = try harness.session(try probe("7ZK3-M9QW-1XHT-R", hp: 50))
        XCTAssertThrowsError(try s.decide("drink")) { XCTAssertEqual($0 as? CombatSession.Error, .notAtDecision(.roundStart(1))) }
        _ = try s.advance(until: .nextDecision, threshold: 0.4)
        let before = s.run
        XCTAssertThrowsError(try s.step()) { XCTAssertEqual($0 as? CombatSession.Error, .atDecision(.potion)) }
        XCTAssertThrowsError(try s.decide("flee")) {
            XCTAssertEqual($0 as? CombatSession.Error, .illegalOption("flee", options: ["drink", "skip"]))
        }
        XCTAssertEqual(s.run, before, "a refused call changes nothing")
        _ = try s.advance(until: .end, threshold: 0.4)
        guard case .ended(let outcome) = s.cursor else { return XCTFail() }
        XCTAssertThrowsError(try s.step()) { XCTAssertEqual($0 as? CombatSession.Error, .ended(outcome)) }
    }

    /// Rules that fail halfway or skip a save point never leave a half-applied state behind (no save mid-strike).
    func test_contract_ruleStepsAreAtomic() throws {
        struct FailHalfway: CombatRules {
            func playRound(_ run: inout RunState, _ ctx: CombatContext) throws -> [CombatEvent] {
                _ = try CombatEngine().playRound(&run, ctx) // state, HP and RNG already changed …
                throw CocoaError(.featureUnsupported)          // … then the step fails
            }
            func resolve(_ d: DecisionPoint, option: String, _ run: inout RunState, _ ctx: CombatContext) throws -> [CombatEvent] { [] }
        }
        struct SkipsARound: CombatRules {
            func playRound(_ run: inout RunState, _ ctx: CombatContext) throws -> [CombatEvent] {
                guard case .roundStart(let n) = run.combat!.cursor else { return [] }
                run.combat!.round = n + 1
                run.combat!.cursor = .roundStart(n + 2)
                return []
            }
            func resolve(_ d: DecisionPoint, option: String, _ run: inout RunState, _ ctx: CombatContext) throws -> [CombatEvent] { [] }
        }
        struct Overheals: CombatRules {
            func playRound(_ run: inout RunState, _ ctx: CombatContext) throws -> [CombatEvent] {
                _ = try CombatEngine().playRound(&run, ctx)
                run.hero.hp = 10_000
                return []
            }
            func resolve(_ d: DecisionPoint, option: String, _ run: inout RunState, _ ctx: CombatContext) throws -> [CombatEvent] { [] }
        }
        let run = try probe("7ZK3-M9QW-1XHT-R")
        let ctx = CombatContext(database: database, balance: balance, ruleset: run.ruleset)

        var a = try CombatSession(run: run, rules: FailHalfway(), context: ctx)
        XCTAssertThrowsError(try a.step())
        XCTAssertEqual(a.run, run)

        var b = try CombatSession(run: run, rules: SkipsARound(), context: ctx)
        XCTAssertThrowsError(try b.step()) {
            guard case .contractViolated(.roundStart(1), .roundStart(3), _)? = $0 as? CombatSession.Error else { return XCTFail("\($0)") }
        }
        XCTAssertEqual(b.run, run)

        var c = try CombatSession(run: run, rules: Overheals(), context: ctx)
        XCTAssertThrowsError(try c.step()) {
            guard case .contractViolated(_, _, let reason)? = $0 as? CombatSession.Error else { return XCTFail("\($0)") }
            XCTAssertTrue(reason.contains("hero HP"), reason)
        }
        XCTAssertEqual(c.run, run)
    }

    /// The harness has teeth: rules that keep state outside RunState (R-1) are caught at every later save point.
    func test_DT_09_harnessDetectsHiddenState() throws {
        final class Leaky: CombatRules, @unchecked Sendable {
            var roundsSeen = 0 // lives in memory only: lost on resume
            func playRound(_ run: inout RunState, _ ctx: CombatContext) throws -> [CombatEvent] {
                roundsSeen += 1
                var events = try CombatEngine().playRound(&run, ctx)
                if roundsSeen == 2, run.combat!.enemy.hp > 1 { run.combat!.enemy.hp -= 1; events.append(.suppressed(trigger: "leak")) }
                return events
            }
            func resolve(_ d: DecisionPoint, option: String, _ run: inout RunState, _ ctx: CombatContext) throws -> [CombatEvent] {
                try CombatEngine().resolve(d, option: option, &run, ctx)
            }
        }
        var h = harness
        h.rules = Leaky()
        let problems = try h.verify(try probe("7ZK3-M9QW-1XHT-R", hp: 120), directory: dir)
        XCTAssertFalse(problems.isEmpty)
        XCTAssertTrue(problems.contains { $0.contains("events differ") }, "\(problems)")
    }

    /// A fight saved at a decision resumes at that decision; the choice is not replayed or drawn again.
    func test_resumeAtDecisionKeepsTheChoiceOpen() throws {
        var s = try harness.session(try probe("7ZK3-M9QW-1XHT-R", hp: 50))
        _ = try s.advance(until: .nextDecision, threshold: 0.4)
        XCTAssertEqual(s.cursor, .decision(.potion))
        let manager = SaveManager(directory: dir, appVersion: "t")
        try s.save(to: manager)
        let (resumed, _) = try XCTUnwrap(try CombatSession.resume(from: manager, database: database, balance: balance, rules: CombatEngine()))
        XCTAssertEqual(resumed.pendingDecision, DecisionPoint(kind: .potion, options: ["drink", "skip"]))
        XCTAssertEqual(resumed.run, s.run)
        var x = resumed, y = s
        XCTAssertEqual(try x.decide("skip"), try y.decide("skip"))
        XCTAssertEqual(x.run, y.run)
    }
}
