import Foundation
import XCTest
@testable import CinderCore

/// F5-130 (user decision 2026-12-13): outside a fight the hero's HP never stays above max HP. UT-RUN-09: a step that
/// lowers max HP (other gear equipped) caps HP in that same step; a step never raises HP; the cap is the max HP of the
/// StatModifierStack, as at the start of a fight. Expected values are computed here from the stack, before and after.
final class HPCapTests: XCTestCase {
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }

    func maxHP(_ run: RunState) -> Int { StatModifierStack(database: db, balance: balance).hero(run).combatStats.maxHP }

    /// A run in phase `reward` with a gear offer (drawn by the RewardGenerator).
    func rewardRun(seed: UInt64 = 0x51_3009) throws -> RunState {
        var run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        let generator = RewardGenerator(database: db, balance: balance)
        var reward: RewardGenerator.CombatReward
        repeat {
            run.floor = run.floor % 10 + 1
            reward = try XCTUnwrap(try generator.generate(encounter: .normal, &run))
        } while reward.gear == nil
        run.phase = .reward
        run.pendingReward = PendingReward(gear: reward.gear, dieOptions: reward.dieOptions.isEmpty ? nil : reward.dieOptions)
        return run
    }

    // MARK: UT-RUN-09

    func test_UT_RUN_09_equippingGearThatLowersMaxHPCapsHPInTheSameStep() throws {
        for seed: UInt64 in [0x51_3009, 0x51_300A, 0x51_300B] {
            var run = try rewardRun(seed: seed)
            let offer = try XCTUnwrap(run.pendingReward?.gear)
            let slot = try XCTUnwrap(db[offer.defID]?.gearBaseData?.slot).rawValue
            // The piece it replaces carries +40 max HP; the hero stands at that higher max HP.
            run.hero.gear[slot] = GearInstance(defID: offer.defID, rarity: .rare,
                                               lines: offer.lines + [GearLine(stat: "maxHP", amountMilli: 40_000)])
            run.hero.hp = maxHP(run)
            XCTAssertEqual(run.invariantViolations() + run.contentViolations(database: db, balance: balance), [], "seed \(seed)")
            let before = run
            var m = try RunManager(run: run, database: db, balance: balance)
            let events = try m.apply(.equipGear)
            XCTAssertTrue(events.contains { if case .gearEquipped = $0 { return true }; return false })
            let newMax = maxHP(m.run)
            XCTAssertLessThan(newMax, maxHP(before), "seed \(seed): the new gear lowers max HP")
            XCTAssertEqual(m.run.hero.hp, newMax, "seed \(seed): HP capped at the new max HP in the same step")
            XCTAssertEqual(m.run.rng, before.rng, "seed \(seed): the cap draws nothing")
        }
    }

    func test_UT_RUN_09_anyStepOutsideAFightCapsHPAndNeverRaisesIt() throws {
        var start = try RunManager(run: try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(0x51_3010), ruleset: .expanded,
                                                              stage: "stage.gravefields", meta: .empty, database: db, balance: balance),
                                   database: db, balance: balance)
        _ = try start.apply(.beginRun)
        let max = maxHP(start.run)

        // Above max HP (an old save, or a state from before F5-130): the next step caps it.
        var above = start.run
        above.hero.hp = max + 25
        var high = try RunManager(run: above, database: db, balance: balance)
        _ = try high.apply(.rollMovement)
        XCTAssertEqual(high.run.hero.hp, max)

        // Below max HP: unchanged, and the step is otherwise the same as from the capped state.
        var below = start.run
        below.hero.hp = max - 7
        var low = try RunManager(run: below, database: db, balance: balance)
        _ = try low.apply(.rollMovement)
        XCTAssertEqual(low.run.hero.hp, max - 7, "the cap never raises HP")
        var capped = high.run
        capped.hero.hp = max - 7
        XCTAssertEqual(capped, low.run, "only HP differs")
    }
}
