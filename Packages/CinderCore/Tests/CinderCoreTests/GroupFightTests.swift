import Foundation
import XCTest
@testable import CinderCore

/// Group fights (F6-8; user 2026-12-13): UT-GRP-01..08. Two or three enemies stand together; the hero strikes the front,
/// the ones behind strike the hero every round, the next steps forward when the front falls, the reward is larger.
final class GroupFightTests: XCTestCase {
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .core).database,
                                                                        try! BalanceConfig.load(profile: .core))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }
    var group: BalanceConfig.Scaling.Group { balance.scaling.group }

    func newRun(seed: UInt64 = 0x6_0801, floor: Int = 3) throws -> RunState {
        var run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .core,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        run.floor = floor
        return run
    }

    func groupFight(_ companions: [ContentID], seed: UInt64 = 0x6_0801, floor: Int = 3) throws -> RunState {
        var run = try newRun(seed: seed, floor: floor)
        try EnemyFactory(database: db, balance: balance).start(&run, enemy: "enemy.chain_knight", encounter: .normal,
                                                               companions: companions)
        return run
    }

    func play(_ run: inout RunState) throws -> [CombatEvent] {
        try CombatEngine(audit: true).advance(&run, until: .end, threshold: 0, context:
            CombatContext(database: db, balance: balance, ruleset: run.ruleset))
    }

    // MARK: UT-GRP-01: when a fight is a group

    func test_UT_GRP_01_groupsFromFloorThreeAboutOneInFiveThreesFromFloorSeven() throws {
        XCTAssertEqual(group.fromFloor, 3); XCTAssertEqual(group.chance, 0.2); XCTAssertEqual(group.threeFromFloor, 7)
        let pool = Set(db.enemyPool(of: "stage.gravefields").map(\.id))
        for (floor, expectGroups, expectThrees) in [(2, false, false), (3, true, false), (6, true, false), (7, true, true)] {
            var run = try newRun(floor: floor)
            var groups = 0, threes = 0
            let n = 4_000
            for i in 0..<n {
                run.stats.combatsWon = i
                let rngBefore = run.rng
                let c = GroupRules.companions(run, tile: i % 24, database: db, balance: balance)
                XCTAssertEqual(run.rng, rngBefore, "no game stream draws")
                XCTAssertEqual(c, GroupRules.companions(run, tile: i % 24, database: db, balance: balance), "a fixed function")
                XCTAssertTrue(c.allSatisfy(pool.contains), "companions come from the Stage pool")
                if !c.isEmpty { groups += 1 }
                if c.count == 2 { threes += 1 }
                XCTAssertLessThanOrEqual(c.count, 2)
            }
            if expectGroups {
                // 20 % within 4 σ.
                let p = group.chance, sigma = (Double(n) * p * (1 - p)).squareRoot()
                XCTAssertEqual(Double(groups), Double(n) * p, accuracy: 4 * sigma, "floor \(floor)")
            } else {
                XCTAssertEqual(groups, 0, "floor \(floor)")
            }
            XCTAssertEqual(threes > 0, expectThrees, "floor \(floor): three only from floor 7")
        }
    }

    // MARK: UT-GRP-02: the start of a group fight

    func test_UT_GRP_02_aGroupStartsWithItsMembersBuiltLikeTheFront() throws {
        let run = try groupFight(["enemy.mourning_wolf", "enemy.ash_wraith"], floor: 7)
        let combat = try XCTUnwrap(run.combat)
        let g = try XCTUnwrap(combat.group)
        XCTAssertEqual(g.size, 3); XCTAssertEqual(combat.enemyCount, 3)
        XCTAssertEqual(g.waiting.map(\.enemy.id), ["enemy.mourning_wolf", "enemy.ash_wraith"])
        XCTAssertEqual(g.fallen, [])
        let factory = EnemyFactory(database: db, balance: balance)
        for m in g.waiting {
            let b = try factory.make(m.enemy.id, encounter: .normal, floor: 7, stage: run.stageID, ruleset: run.ruleset)
            XCTAssertEqual(m.side.stats, b.stats)
            XCTAssertEqual(m.enemy.hp, b.stats.maxHP)
            XCTAssertEqual(m.enemy.dice.map(\.defID), b.dice)
        }
        XCTAssertEqual(run.invariantViolations(), [])
        // Only a normal fight takes companions.
        var duel = try newRun()
        try factory.start(&duel, enemy: "enemy.chain_knight", encounter: .duel, companions: ["enemy.ash_wraith"])
        XCTAssertNil(duel.combat?.group)
        // A fight without a group saves without the key, exactly as before.
        var single = try newRun()
        try factory.start(&single, enemy: "enemy.chain_knight", encounter: .normal)
        let json = String(decoding: try JSONEncoder().encode(single.combat!), as: UTF8.self)
        XCTAssertFalse(json.contains("\"group\""))
    }

    // MARK: UT-GRP-03/04: playing a group fight

    func test_UT_GRP_03_theNextStepsForwardAndTheFightEndsWithTheLast() throws {
        var won = 0
        for seed in 0..<20 as Range<UInt64> {
            var run = try groupFight(["enemy.grave_crawler"], seed: 0x6_0900 + seed)
            run.hero.hp = run.combat!.hero.stats.maxHP
            let events = try play(&run)
            let advanced = events.compactMap { e -> (ContentID, ContentID)? in
                if case .enemyAdvanced(let from, _, let to, _, _) = e { return (from, to) }
                return nil
            }
            guard case .ended(let outcome) = run.combat!.cursor else { return XCTFail("not ended") }
            XCTAssertEqual(run.invariantViolations(), [], "seed \(seed)")
            if outcome == .victory {
                won += 1
                XCTAssertEqual(advanced.map(\.0), ["enemy.chain_knight"], "seed \(seed)")
                XCTAssertEqual(advanced.map(\.1), ["enemy.grave_crawler"], "seed \(seed)")
                XCTAssertEqual(run.combat!.group?.fallen, ["enemy.chain_knight"])
                XCTAssertEqual(run.combat!.enemy.id, "enemy.grave_crawler")
                XCTAssertEqual(run.combat!.enemy.hp, 0)
                XCTAssertEqual(run.stats.combatsWon, 1, "a group counts as one won fight")
            }
            // After the advance no strike of the fallen front's roll follows in that round.
            if let at = events.firstIndex(where: { if case .enemyAdvanced = $0 { return true }; return false }) {
                let rest = events[(at + 1)...].prefix { if case .roundEnded = $0 { return false }; return true }
                let enemyDieStrikes = rest.filter { if case .strike(let t) = $0 { return t.attacker == .enemy && t.kind != .direct }; return false }
                XCTAssertTrue(enemyDieStrikes.isEmpty, "seed \(seed): the new front strikes from the next round")
            }
        }
        XCTAssertGreaterThan(won, 10, "the hero wins most early group fights")
    }

    func test_UT_GRP_04_theOnesBehindStrikeEveryRound() throws {
        var run = try groupFight(["enemy.grave_crawler", "enemy.ash_wraith"], floor: 7)
        run.hero.hp = run.combat!.hero.stats.maxHP
        let events = try play(&run)
        var round = 0, waiting = 2, flanksThisRound = 0
        for e in events {
            switch e {
            case .roundStarted(let n): round = n; flanksThisRound = 0
            case .enemyAdvanced: waiting -= 1
            case .strike(let t) where t.attacker == .enemy && t.kind == .direct:
                flanksThisRound += 1
                XCTAssertEqual(t.lifestealHeal, 0)
                XCTAssertFalse(t.counter)
            case .roundEnded:
                XCTAssertEqual(flanksThisRound, waiting, "round \(round): one flank strike per waiting enemy")
            default: break
            }
        }
        XCTAssertGreaterThan(round, 0)
    }

    // MARK: UT-GRP-05/06: the reward

    func test_UT_GRP_05_goldPerEnemy() throws {
        var run = try newRun(floor: 5)
        let gen = RewardGenerator(database: db, balance: balance)
        var copy = run
        let one = try XCTUnwrap(try gen.generate(encounter: .normal, &copy)).gold
        for (size, mult) in [(2, 1.5), (3, 2.0)] {
            copy = run
            let gold = try XCTUnwrap(try gen.generate(encounter: .normal, enemies: size, &copy)).gold
            let expected = try RewardRules.combatGold(floor: 5, stage: 1, multiplier: mult, balance: balance)
            XCTAssertEqual(gold, expected, "size \(size)")
            XCTAssertGreaterThan(gold, one)
        }
        // One enemy draws exactly as before.
        copy = run
        _ = try gen.generate(encounter: .normal, enemies: 1, &copy)
        _ = try gen.generate(encounter: .normal, &run)
        XCTAssertEqual(copy, run)
    }

    func test_UT_GRP_06_moreGearAndDiceAndNeverCommonGear() throws {
        var run = try newRun(floor: 2)
        let gen = RewardGenerator(database: db, balance: balance)
        let n = 3_000
        var gear = 0, dice = 0
        for _ in 0..<n {
            let r = try XCTUnwrap(try gen.generate(encounter: .normal, enemies: 2, &run))
            if let g = r.gear { gear += 1; XCTAssertGreaterThanOrEqual(g.rarity, .uncommon) }
            if !r.dieOptions.isEmpty { dice += 1 }
        }
        for (count, p) in [(gear, group.gearChance), (dice, group.dieChance)] {
            let sigma = (Double(n) * p * (1 - p)).squareRoot()
            XCTAssertEqual(Double(count), Double(n) * p, accuracy: 4 * sigma)
        }
        XCTAssertEqual(group.gearChance, 0.7); XCTAssertEqual(group.dieChance, 0.2); XCTAssertEqual(group.minGearRarity, "uncommon")
        XCTAssertEqual(group.goldMult, [1.5, 2.0])
    }

    // MARK: UT-GRP-07: savegame

    func test_UT_GRP_07_aGroupFightSavesAndResumesExactly() throws {
        var run = try groupFight(["enemy.mourning_wolf", "enemy.ash_wraith"], floor: 7)
        let data = try JSONEncoder().encode(run)
        let loaded = try JSONDecoder().decode(RunState.self, from: data)
        XCTAssertEqual(loaded, run)
        var a = run, b = loaded
        XCTAssertEqual(try play(&a), try play(&b))
        XCTAssertEqual(a, b)
        // A broken group is caught by the invariants.
        run.combat!.group!.size = 4
        XCTAssertTrue(run.invariantViolations().contains { $0.contains("group") })
    }

    // MARK: UT-GRP-08: whole runs

    func test_UT_GRP_08_wholeRunsMeetGroupsAndKeepEveryRule() throws {
        var groupsSeen = 0
        for seed in 0..<12 as Range<UInt64> {
            var m = try RunManager(run: try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(0x6_0A00 + seed),
                                                               ruleset: .core, stage: "stage.gravefields", meta: .empty,
                                                               database: db, balance: balance),
                                   database: db, balance: balance)
            var bot = GreedyBot(seed: seed)
            for _ in 0..<20_000 {
                if m.run.isEnded { break }
                if let c = m.run.combat, c.group != nil, c.round == 0 { groupsSeen += 1 }
                let action = try XCTUnwrap(bot.pick(m.legalActions(), m))
                _ = try m.apply(action)
                XCTAssertEqual(m.run.invariantViolations(), [], "seed \(seed)")
            }
        }
        XCTAssertGreaterThan(groupsSeen, 0, "group fights happen in whole runs")
    }
}
