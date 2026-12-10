import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.8 (DECISION_LOG F5-121, ShadowDuelRules): the Asvorst-schaduwen and the Duelkring.
/// UT-BRD-09: shadows from floor 5, one per new floor on a free Bloedpad (stream `board`), at most 4 on the board, kept by
/// the refresh. UT-BRD-10: no free Bloedpad or a full board places nothing and draws nothing. UT-ENC-09: landing on a
/// shadow starts the Schaduwwacht fight and draws nothing. UT-ENC-10: a won shadow fight removes the shadow, gives the
/// shard, the gold × 1,5 and the shadow drops. UT-ENC-11: a duel has no potions and stops at 1 HP; the run goes on and the
/// streak is 0. UT-ENC-12: the streak rewards 1/2/3 and the embers; a saved duel loads with the same legal actions.
final class ShadowDuelTests: XCTestCase {
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }

    func runManager(_ run: RunState) throws -> RunManager { try RunManager(run: run, database: db, balance: balance) }

    func violations(_ run: RunState) -> [String] {
        run.invariantViolations() + run.contentViolations(database: db, balance: balance)
    }

    /// A run with a generated board in phase `awaitingRoll` on `floor`.
    func boardRun(floor: Int = 1, seed: UInt64 = 0x58_0001) throws -> RunState {
        var m = try runManager(try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                                     stage: "stage.gravefields", meta: .empty, database: db, balance: balance))
        _ = try m.apply(.beginRun)
        var run = m.run
        run.floor = floor
        run.stats.floorsCleared = floor - 1
        run.hero.combatSlots = DiceLoadout(database: db, balance: balance).combatSlots(onFloor: floor)
        XCTAssertEqual(violations(run), [])
        return run
    }

    /// Rolls and lands on side tile `target` (made `tile`) without passing de Poort; returns the manager after landing.
    func land(on tile: ContentID, _ base: RunState, shadow: Bool = false) throws -> (RunManager, [RunEvent], RunState) {
        var m = try runManager(base)
        _ = try m.apply(.rollMovement)
        var r = m.run
        let total = r.pendingMove!.roll.movementTotal
        let generator = try BoardGenerator(database: db, balance: balance, ruleset: r.ruleset)
        let target = try XCTUnwrap(generator.sideIndices.first { $0 >= total && $0 != r.board.shopIndex })
        r.board.position = target - total
        r.board.tiles[target] = tile
        if shadow { r.board.shadows = (r.board.shadows.filter { $0 != target } + [target]).sorted() }
        var landing = try runManager(r)
        let events = try landing.apply(.confirmMovement)
        return (landing, events, r)
    }

    /// Plays the fight to its end (every decision: the first option); returns the events of `finishCombat`.
    func playToTheEnd(_ m: inout RunManager, decisions: inout [String]) throws -> [RunEvent] {
        var guardSteps = 0
        while true {
            let actions = m.legalActions()
            if actions == [.finishCombat] { return try m.apply(.finishCombat) }
            guard let action = actions.first else { XCTFail("no legal action in \(m.run.phase)"); return [] }
            if case .combatDecide(let option) = action { decisions.append(option) }
            _ = try m.apply(action)
            guardSteps += 1
            if guardSteps > 400 { XCTFail("the fight does not end"); return [] }
        }
    }

    /// A hero who wins every fight on this floor.
    func strong(_ run: inout RunState) {
        run.hero.statGainsMilli["atk"] = 400_000
        run.hero.statGainsMilli["maxHP"] = 2_000_000
        run.hero.hp = StatModifierStack(database: db, balance: balance).hero(run).combatStats.maxHP
    }

    // MARK: UT-BRD-09 — placement

    func test_UT_BRD_09_shadowsFromFloorFiveOnABloodPathAtMostFour() throws {
        for seed: UInt64 in [0x58_0101, 0x58_0102, 0x58_0103, 0x58_0104] {
            var run = try boardRun(seed: seed)
            for _ in 1..<balance.structure.floorsPerStage {
                let before = run
                var m = try runManager(run)
                _ = try m.apply(.rollMovement)
                var r = m.run
                r.board.position = balance.structure.boardSize - r.pendingMove!.roll.movementTotal
                var crossing = try runManager(r)
                let events = try crossing.apply(.confirmMovement)
                run = crossing.run
                let placed = events.compactMap { e -> Int? in if case .shadowPlaced(let t) = e { return t }; return nil }
                // The shadow tiles kept their Bloedpad through the refresh.
                for tile in before.board.shadows { XCTAssertEqual(run.board.tiles[tile], TileRules.bloodPath, "seed \(seed)") }
                if run.floor < balance.structure.shadowsFromFloor {
                    XCTAssertEqual(placed, [], "no shadow before floor \(balance.structure.shadowsFromFloor)")
                    XCTAssertEqual(run.board.shadows, before.board.shadows)
                } else {
                    XCTAssertLessThanOrEqual(placed.count, 1)
                    if placed.isEmpty {
                        XCTAssertTrue(before.board.shadows.count >= balance.caps.shadowsOnBoardMax
                                      || ShadowDuelRules.freeBloodPaths(run).isEmpty, "seed \(seed) floor \(run.floor)")
                    }
                    XCTAssertEqual(run.board.shadows, (before.board.shadows + placed).sorted())
                }
                XCTAssertLessThanOrEqual(run.board.shadows.count, balance.caps.shadowsOnBoardMax)
                for tile in run.board.shadows { XCTAssertEqual(run.board.tiles[tile], TileRules.bloodPath) }
                // The shadow comes after the new floor and before de Poort's gains, in the same step.
                if let at = events.firstIndex(where: { if case .shadowPlaced = $0 { return true }; return false }) {
                    let floorAt = try XCTUnwrap(events.firstIndex(where: { if case .newFloor = $0 { return true }; return false }))
                    let gateAt = try XCTUnwrap(events.firstIndex(where: { if case .gatePassed = $0 { return true }; return false }))
                    XCTAssertTrue(floorAt < at && at < gateAt)
                }
                XCTAssertEqual(violations(run), [])
                XCTAssertEqual(run.phase, .awaitingRoll, "landing on de Poort")
            }
            XCTAssertEqual(run.floor, balance.structure.floorsPerStage)
            XCTAssertGreaterThan(run.board.shadows.count, 0, "seed \(seed): floors 5…10 placed shadows")
        }
    }

    /// The placement itself: uniform over the free Bloedpad tiles in index order, one draw from `board`.
    func test_UT_BRD_09_thePlacementDrawsOnceFromBoard() throws {
        var run = try boardRun(floor: 5)
        let free = ShadowDuelRules.freeBloodPaths(run)
        XCTAssertFalse(free.isEmpty)
        var predicted = run.rng
        let index = predicted.with(.board) { $0.nextInt(upperBound: free.count) }
        let tile = try XCTUnwrap(ShadowDuelRules.placeShadow(&run, balance: balance))
        XCTAssertEqual(tile, free[index])
        XCTAssertEqual(run.rng, predicted, "only the board stream, one draw")
        XCTAssertEqual(run.board.shadows, [tile])
    }

    // MARK: UT-BRD-10 — nothing to place

    func test_UT_BRD_10_noFreeBloodPathOrAFullBoardPlacesNothing() throws {
        var early = try boardRun(floor: balance.structure.shadowsFromFloor - 1)
        let earlyBefore = early
        XCTAssertNil(ShadowDuelRules.placeShadow(&early, balance: balance))
        XCTAssertEqual(early, earlyBefore)

        var none = try boardRun(floor: 6)
        for i in none.board.tiles.indices where none.board.tiles[i] == TileRules.bloodPath { none.board.tiles[i] = TileRules.quietRoad }
        let noneBefore = none
        XCTAssertNil(ShadowDuelRules.placeShadow(&none, balance: balance))
        XCTAssertEqual(none, noneBefore, "no draw")

        var full = try boardRun(floor: 7)
        let generator = try BoardGenerator(database: db, balance: balance, ruleset: full.ruleset)
        let sides = generator.sideIndices.filter { $0 != full.board.shopIndex }
        for i in sides.prefix(balance.caps.shadowsOnBoardMax + 2) { full.board.tiles[i] = TileRules.bloodPath }
        full.board.shadows = Array(sides.prefix(balance.caps.shadowsOnBoardMax))
        let fullBefore = full
        XCTAssertNil(ShadowDuelRules.placeShadow(&full, balance: balance))
        XCTAssertEqual(full, fullBefore, "board full: no draw")
    }

    // MARK: UT-ENC-09 — landing on a shadow

    func test_UT_ENC_09_aShadowStartsTheWardenFightAndDrawsNothing() throws {
        let base = try boardRun(floor: 6)
        let (m, events, before) = try land(on: TileRules.bloodPath, base, shadow: true)
        XCTAssertEqual(m.run.phase, .combat)
        XCTAssertEqual(m.run.combat?.encounter, .shadow)
        XCTAssertEqual(m.run.combat?.enemy.id, EnemyFactory.shadowID)
        XCTAssertEqual(events.last, .combatStarted(enemy: EnemyFactory.shadowID))
        XCTAssertEqual(m.run.rng, before.rng, "the landing draws nothing (a Bloedpad without a shadow draws its enemy)")
        XCTAssertEqual(violations(m.run), [])
        // The stub is accepted only in the shadow fight.
        var other = m.run
        other.combat!.encounter = .normal
        XCTAssertEqual(violations(other), ["enemy: enemy.shadow_warden is not ready (stub)"])
        var wrong = m.run
        wrong.combat!.enemy.id = "enemy.thief"
        XCTAssertEqual(violations(wrong), ["enemy: enemy.thief is not ready (stub)"], "another stub needs the normal check")
        // Passing a shadow does nothing.
        let (normal, _, _) = try land(on: TileRules.quietRoad, base)
        XCTAssertEqual(normal.run.phase, .awaitingRoll)
    }

    // MARK: UT-ENC-10 — a won shadow fight

    func test_UT_ENC_10_aWonShadowFightBanishesTheShadow() throws {
        var base = try boardRun(floor: 6)
        strong(&base)
        var (m, _, _) = try land(on: TileRules.bloodPath, base, shadow: true)
        let tile = m.run.board.position
        var decisions: [String] = []
        let fightOver = m.run
        let events = try playToTheEnd(&m, decisions: &decisions)
        XCTAssertEqual(events.first, .combatFinished(.victory))
        XCTAssertEqual(events.dropFirst().first, .shadowBanished(tile: tile, shards: balance.settlement.shadowShards))
        XCTAssertFalse(m.run.board.shadows.contains(tile))
        XCTAssertEqual(m.run.counters.pendingShards, fightOver.counters.pendingShards + 1)
        let gold = try RewardRules.shadowCombatGold(floor: 6, stage: 1, balance: balance)
        XCTAssertEqual(gold, Int((Double(8 + 2 * 6) * 1.5).rounded(.toNearestOrAwayFromZero)))
        XCTAssertTrue(events.contains(.combatGold(gold)))
        XCTAssertEqual(violations(m.run), [])
    }

    /// The shadow drop chances: the two draws of `rewards` with `shadowGearChance` and `shadowDieChance`.
    func test_UT_ENC_10_theShadowDropsUseTheShadowChances() throws {
        let run = try boardRun(floor: 6)
        var a = run, b = run
        let drops = RewardRules.shadowDropChances(&a, balance: balance)
        let expected = b.rng.with(.rewards) { r in (r.chance(balance.drops.shadowGearChance), r.chance(balance.drops.shadowDieChance)) }
        XCTAssertEqual(drops.gear, expected.0)
        XCTAssertEqual(drops.die, expected.1)
        XCTAssertEqual(a.rng, b.rng)
    }

    // MARK: UT-ENC-11 — a duel stops at 1 HP, without potions

    func test_UT_ENC_11_aLostDuelStopsAtOneHPWithoutPotions() throws {
        var base = try boardRun(floor: 9)
        base.hero.hp = 3
        base.hero.potionCharges = base.hero.potionCapacity
        base.duelStreak = 2
        var (m, events, before) = try land(on: ShadowDuelRules.duelRing, base)
        XCTAssertEqual(m.run.combat?.encounter, .duel)
        let enemy = try XCTUnwrap(m.run.combat?.enemy.id)
        XCTAssertEqual(events.last, .combatStarted(enemy: enemy))
        XCTAssertTrue(try XCTUnwrap(db[enemy]).isReady, "the champion is a ready Stage enemy")
        XCTAssertNotEqual(m.run.rng.state(of: .board), before.rng.state(of: .board), "the enemy is drawn from board")
        var decisions: [String] = []
        let end = try playToTheEnd(&m, decisions: &decisions)
        XCTAssertFalse(decisions.contains("drink"), "no potion decision in a duel")
        XCTAssertEqual(decisions, [])
        XCTAssertEqual(end, [.combatFinished(.defeat), .duelLost])
        XCTAssertEqual(m.run.hero.hp, 1)
        XCTAssertEqual(m.run.phase, .awaitingRoll)
        XCTAssertNil(m.run.duelStreak)
        XCTAssertEqual(m.run.hero.potionCharges, base.hero.potionCapacity)
        XCTAssertEqual(m.legalActions(), [.rollMovement])
        XCTAssertEqual(violations(m.run), [])
    }

    // MARK: UT-ENC-12 — the streak

    func test_UT_ENC_12_theStreakRewardsAndTheEmbers() throws {
        for streak in 0..<4 {
            var base = try boardRun(floor: 4)
            strong(&base)
            base.duelStreak = streak == 0 ? nil : streak
            var (m, _, _) = try land(on: ShadowDuelRules.duelRing, base)
            var decisions: [String] = []
            let embers = m.run.counters.pendingEmbers
            let events = try playToTheEnd(&m, decisions: &decisions)
            XCTAssertEqual(Array(events.prefix(2)), [.combatFinished(.victory), .duelWon(streak: streak + 1, embers: 10)])
            XCTAssertEqual(m.run.duelStreak, streak + 1)
            XCTAssertEqual(m.run.counters.pendingEmbers, embers + balance.settlement.duelEmbers)
            XCTAssertFalse(events.contains { if case .combatGold = $0 { return true }; return false }, "a duel gives no gold")
            let reward = try XCTUnwrap(m.run.pendingReward)
            XCTAssertEqual(m.run.phase, .reward)
            switch streak + 1 {
            case 1: XCTAssertEqual(reward.gear?.rarity, .uncommon); XCTAssertNil(reward.dieOptions)
            case 2: XCTAssertEqual(reward.gear?.rarity, .rare); XCTAssertNil(reward.dieOptions)
            default:
                XCTAssertNil(reward.gear)
                let die = try XCTUnwrap(reward.dieOptions?.first)
                XCTAssertEqual(reward.dieOptions?.count, 1)
                XCTAssertEqual(db[die]?.rarity, .rare)
            }
            XCTAssertEqual(violations(m.run), [])
        }
    }

    /// A duel in progress and a streak are saved and load with the same legal actions; the field is new in v3.
    func test_UT_ENC_12_aDuelAndAStreakAreSaved() throws {
        var base = try boardRun(floor: 4)
        base.duelStreak = 1
        let (m, _, _) = try land(on: ShadowDuelRules.duelRing, base)
        let data = try JSONValue.encode(m.run)
        XCTAssertEqual(data["duelStreak"]?.intValue, 1)
        let loaded = try data.decode(RunState.self)
        XCTAssertEqual(loaded, m.run)
        XCTAssertEqual(try runManager(loaded).legalActions(), m.legalActions())
        var zero = m.run
        zero.duelStreak = 0
        XCTAssertEqual(zero.invariantViolations(), ["duelStreak 0 < 1"])
        XCTAssertTrue(RunMigrations.v2ToV3Changes.contains { $0.path == "duelStreak" })
    }
}
