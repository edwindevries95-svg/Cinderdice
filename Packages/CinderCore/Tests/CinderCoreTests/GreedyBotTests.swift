import Foundation
import XCTest
@testable import CinderCore

/// Issue #18 (F5-137): the bot `greedy` next to `random`.
/// SIM-RUN-07 whole runs with the bot: the same checks as the CI sample (after every action: legal actions, an illegal
/// probe, PT-05, saving and loading) and determinism. UT-BOT-01 the bot's choices in whole runs (always legal, always
/// drinks when asked, never skips a blessing or a takeable die, never rerolls, melts or rearranges, equips only gear
/// that raises the power score). UT-BOT-02 the event table. UT-BOT-03 the power score. UT-BOT-04 `random` is unchanged.
final class GreedyBotTests: XCTestCase {
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .core).database,
                                                                        try! BalanceConfig.load(profile: .core))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }

    // MARK: SIM-RUN-07 — whole runs

    func test_SIM_RUN_07_greedyRunsEndWithoutAViolationAndAreDeterministic() throws {
        let seeds = RunSimulator.seeds(base: RunSimulationSeeds.ciSample ^ 0x0518, count: 24)
        let checked = RunSimulator.playAll(seeds: seeds, database: db, balance: balance, options: .init(bot: .greedy))
        let violations = checked.flatMap(\.violations)
        XCTAssertEqual(violations.count, 0, violations.prefix(20).map(\.description).joined(separator: "\n"))
        XCTAssertEqual(checked.filter { $0.outcome == nil }.map { RunSeed($0.seed).code }, [], "every run ends")

        let straight = RunSimulator.playAll(seeds: seeds, database: db, balance: balance,
                                            options: .init(roundTrip: false, probeIllegal: false, bot: .greedy))
        let again = RunSimulator.playAll(seeds: seeds, database: db, balance: balance,
                                         options: .init(roundTrip: false, probeIllegal: false, bot: .greedy))
        XCTAssertEqual(checked, straight, "saving, loading and probing change nothing for the bot either")
        XCTAssertEqual(straight, again, "the same seed gives a byte-identical greedy run")

        let random = RunSimulator.playAll(seeds: seeds, database: db, balance: balance,
                                          options: .init(roundTrip: false, probeIllegal: false))
        XCTAssertNotEqual(random.map(\.finalSHA256), straight.map(\.finalSHA256), "the bots play differently")
        print("SIM-RUN-07: greedy \(straight.filter { $0.outcome == .victory }.count) victories, "
              + "\(straight.filter(\.reachedBoss).count) at the boss; random \(random.filter { $0.outcome == .victory }.count), "
              + "\(random.filter(\.reachedBoss).count)")
    }

    // MARK: UT-BOT-01 — the choices in whole runs

    func test_UT_BOT_01_theBotsChoicesFollowItsRules() throws {
        var counts: [String: Int] = [:]
        for seed in RunSimulator.seeds(base: RunSimulationSeeds.ciSample ^ 0x0B07, count: 12) {
            let run = try RunFactory.newRun(runID: RunSimulator.runID(for: seed), seed: RunSeed(seed), ruleset: .core,
                                            stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
            var m = try RunManager(run: run, database: db, balance: balance)
            var bot = GreedyBot(seed: seed)
            var steps = 0
            while !m.run.isEnded, steps < RunSimulator.Options().maxActions {
                let legal = m.legalActions()
                let action = try XCTUnwrap(bot.pick(legal, m), "seed \(RunSeed(seed).code) step \(steps)")
                let at = "seed \(RunSeed(seed).code) step \(steps) \(action)"
                XCTAssertTrue(legal.contains(action), at)
                if legal.contains(.combatDecide(option: "drink")) {
                    XCTAssertEqual(action, .combatDecide(option: "drink"), at); counts["drink", default: 0] += 1
                }
                if legal.contains(where: { if case .choose = $0 { return true }; return false }) {
                    guard case .choose = action else { return XCTFail("a blessing is skipped: \(at)") }
                    counts["blessing", default: 0] += 1
                }
                if legal.contains(where: { if case .takeDie = $0 { return true }; return false }) {
                    XCTAssertNotEqual(action, .skipDie, at); counts["die", default: 0] += 1
                }
                switch action {
                case .rerollShop, .melt, .rearrange: XCTFail("never: \(at)")
                case .equipGear:
                    XCTAssertGreaterThan(bot.gain(.equipGear, m), 0, at); counts["equip", default: 0] += 1
                case .discardGear:
                    XCTAssertLessThanOrEqual(bot.gain(.equipGear, m), 0, at); counts["discard", default: 0] += 1
                default: break
                }
                _ = try m.apply(action)
                steps += 1
            }
            XCTAssertTrue(m.run.isEnded, "seed \(RunSeed(seed).code)")
        }
        for key in ["drink", "blessing", "die", "equip", "discard"] {
            XCTAssertGreaterThan(counts[key] ?? 0, 0, "the sample reaches the choice \(key)")
        }
    }

    // MARK: UT-BOT-02 — the event table

    func test_UT_BOT_02_eventChoicesReadOnlyTheHPAndWhatTheHeroHas() throws {
        var hero = try RunFactory.newRun(runID: RunSimulator.runID(for: 1), seed: RunSeed(1), ruleset: .core,
                                         stage: "stage.gravefields", meta: .empty, database: db, balance: balance).hero
        let low = GreedyBot.safeHPFraction / 2, high = (1 + GreedyBot.safeHPFraction) / 2
        XCTAssertEqual(GreedyBot.eventPreference("event.thief", hpFraction: low, hero: hero).first, "a", "no fight when low")
        XCTAssertEqual(GreedyBot.eventPreference("event.thief", hpFraction: high, hero: hero).first, "b")
        XCTAssertEqual(GreedyBot.eventPreference("event.lost_pilgrim", hpFraction: low, hero: hero).first, "a", "the heal")
        XCTAssertEqual(GreedyBot.eventPreference("event.lost_pilgrim", hpFraction: high, hero: hero).first, "b", "the gold")
        XCTAssertEqual(GreedyBot.eventPreference("event.withered_blessing", hpFraction: low, hero: hero).first, "a")
        XCTAssertEqual(GreedyBot.eventPreference("event.withered_blessing", hpFraction: high, hero: hero).first, "b")
        XCTAssertEqual(GreedyBot.eventPreference("event.toll_gate", hpFraction: low, hero: hero).first, "a", "pay gold")
        XCTAssertEqual(GreedyBot.eventPreference("event.chain_curse", hpFraction: high, hero: hero).first, "b", "pay gold")
        XCTAssertEqual(GreedyBot.eventPreference("event.crooked_dice", hpFraction: high, hero: hero).first, "b", "pay gold")
        XCTAssertGreaterThan(hero.potionCapacity, 0)
        hero.potionCharges = 0
        XCTAssertEqual(GreedyBot.eventPreference("event.singing_well", hpFraction: high, hero: hero).first, "a")
        hero.potionCharges = hero.potionCapacity
        XCTAssertEqual(GreedyBot.eventPreference("event.singing_well", hpFraction: high, hero: hero).first, "b")
        // Every handled event has a preference whose keys are real option keys.
        for (event, keys) in EventRules.handlers {
            let preferred = GreedyBot.eventPreference(event, hpFraction: high, hero: hero)
            XCTAssertTrue(preferred.contains(where: keys.contains), "\(event): a preferred key exists")
        }
    }

    // MARK: UT-BOT-03 — the power score

    func test_UT_BOT_03_morePowerForMoreAttackHPAndDefence() throws {
        let run = try RunFactory.newRun(runID: RunSimulator.runID(for: 2), seed: RunSeed(2), ruleset: .core,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        let m = try RunManager(run: run, database: db, balance: balance)
        let base = GreedyBot.power(run, m)
        XCTAssertGreaterThan(base, 0)
        for stat in ["atk", "maxHP", "def"] {
            var stronger = run
            stronger.hero.statGainsMilli[stat, default: 0] += Milli.scale
            XCTAssertGreaterThan(GreedyBot.power(stronger, m), base, stat)
        }
    }

    // MARK: UT-BOT-04 — `random` is unchanged

    func test_UT_BOT_04_theRandomBotIsStillTheDefault() throws {
        XCTAssertEqual(RunSimulator.Options().bot, .random)
        let seed: UInt64 = 0x0518
        var wrapped = RunBot(.random, seed: seed)
        var plain = RandomBot(seed: seed)
        let run = try RunFactory.newRun(runID: RunSimulator.runID(for: seed), seed: RunSeed(seed), ruleset: .core,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        let m = try RunManager(run: run, database: db, balance: balance)
        let legal: [GameAction] = [.skipDie, .discardGear, .leaveShop, .rollMovement, .combatStep]
        for _ in 0..<32 { XCTAssertEqual(wrapped.pick(legal, m), plain.pick(legal)) }
    }
}
