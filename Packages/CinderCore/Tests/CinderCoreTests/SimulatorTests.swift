import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 10 (F4-87): the simulator basis. Small and fast: the big series run with `cinder-tool simulate-batch`,
/// outside the test suite.
final class SimulatorTests: XCTestCase {
    var db: ContentDatabase!
    var balance: BalanceConfig!

    override func setUpWithError() throws {
        db = try PackLoader.load(profile: CombatSimulator.profile).database
        balance = try BalanceConfig.load(profile: CombatSimulator.profile)
    }

    /// Requirement 1: the same commit, configuration and seeds give the same results.
    func test_SIM_theSameSeedsGiveTheSameResults() throws {
        for i in CombatSimulator.scenarios.indices {
            let a = try CombatSimulator.roundDamage(i, n: 2, database: db, balance: balance)
            let b = try CombatSimulator.roundDamage(i, n: 2, database: db, balance: balance)
            XCTAssertEqual(a.round, b.round, CombatSimulator.scenarios[i].id)
            XCTAssertEqual(a.parameters, b.parameters)
            XCTAssertEqual(a.rounds, 2 * CombatSimulator.measureRounds, "every measured round is complete")
        }
        let f = try CombatSimulator.fights(0, n: 20, database: db, balance: balance)
        let g = try CombatSimulator.fights(0, n: 20, database: db, balance: balance)
        XCTAssertEqual(f.rounds, g.rounds); XCTAssertEqual(f.wins, g.wins); XCTAssertEqual(f.hpLoss, g.hpLoss)
        XCTAssertEqual(f.roundsHistogram, g.roundsHistogram)
        XCTAssertEqual(f.wins.n, 20)
        // Other seeds give other fights.
        XCTAssertNotEqual(CombatSimulator.seed(scenario: 0, fight: 0), CombatSimulator.seed(scenario: 0, fight: 1))
        XCTAssertNotEqual(CombatSimulator.sim04Seed(rep: 0, cell: 1), CombatSimulator.sim04Seed(rep: 1, cell: 0))
    }

    /// The measurement fight: both sides ×1000 max HP, nobody dies in the window, every round complete.
    func test_SIM_measurementFightsAreNeverCutShort() throws {
        let sc = CombatSimulator.scenarios.firstIndex { $0.id == "S6" }!
        let run = try CombatSimulator.start(CombatSimulator.scenarios[sc], seed: 1, measurement: true, database: db,
                                            balance: CombatSimulator.suddenDeath(balance, enabled: false))
        XCTAssertEqual(run.combat!.hero.stats.maxHP, 170 * CombatSimulator.measureHPFactor)
        XCTAssertEqual(run.combat!.hero.stats.atkMilli, 18_000)
        XCTAssertEqual(run.hero.dice.filter { $0.location.area == .row }.count, 5)
        let (events, final) = try CombatSimulator.play(run, rounds: CombatSimulator.measureRounds, database: db,
                                                       balance: CombatSimulator.suddenDeath(balance, enabled: false))
        XCTAssertEqual(final.combat!.cursor, .roundStart(CombatSimulator.measureRounds + 1))
        XCTAssertEqual(events.filter { if case .roundEnded = $0 { return true }; return false }.count, CombatSimulator.measureRounds)
        for e in events { if case .strike(let t) = e { XCTAssertEqual(t.damageFactor, 1, "no sudden death in the window") } }
    }

    /// Requirement 3: every variant is a copy in memory; the loaded file and its hash do not change.
    func test_SIM_variantsStayInMemory() throws {
        let before = balance.hash, current = try CombatSimulator.configHash(balance)
        let vs = CombatSimulator.variants(balance)
        XCTAssertEqual(vs.map(\.name), ["uit", "10/18", "12/20 (huidig)", "14/22"])
        let hashes = try vs.map { try CombatSimulator.configHash(CombatSimulator.balance(balance, $0)) }
        XCTAssertEqual(Set(hashes).count, 4)
        XCTAssertEqual(hashes[2], current, "the current variant is the loaded configuration")
        XCTAssertFalse(try CombatSimulator.balance(balance, vs[0]).suddenDeath.enabled)
        XCTAssertEqual(balance.hash, before)
        XCTAssertEqual(try BalanceConfig.load(profile: CombatSimulator.profile), balance, "nothing written")
    }

    /// Requirement 2: the interval methods.
    func test_SIM_intervals() {
        var m = SimStatistics.Mean()
        for x in [2.0, 4, 4, 4, 5, 5, 7, 9] { m.add(x) }
        XCTAssertEqual(m.mean, 5, accuracy: 1e-12)
        XCTAssertEqual(m.sd, (32.0 / 7).squareRoot(), accuracy: 1e-12)
        XCTAssertEqual(m.halfWidth, 1.96 * (32.0 / 7).squareRoot() / 8.0.squareRoot(), accuracy: 1e-12)
        // Wilson: 0 of 10 → [0; 0.2775], 5 of 10 → [0.2366; 0.7634] (reference values).
        let zero = SimStatistics.Proportion(k: 0, n: 10).wilson, half = SimStatistics.Proportion(k: 5, n: 10).wilson
        XCTAssertEqual(zero.low, 0, accuracy: 1e-12); XCTAssertEqual(zero.high, 0.2775, accuracy: 1e-4)
        XCTAssertEqual(half.low, 0.2366, accuracy: 1e-4); XCTAssertEqual(half.high, 0.7634, accuracy: 1e-4)
    }
}
