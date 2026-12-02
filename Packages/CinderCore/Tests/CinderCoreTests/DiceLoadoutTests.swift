import Foundation
import XCTest
@testable import CinderCore

/// Fase 3 stap 4: Slagrij, reserve, Padslots, Voortekenslot and the Vuist (GAME_DESIGN §5.2, D19).
/// UT-DIE-01..03 and UT-DIE-08..10.
final class DiceLoadoutTests: XCTestCase {
    func setup(_ ruleset: Ruleset, meta: MetaLoadout = .empty) throws -> (RunState, DiceLoadout) {
        let db = try PackLoader.load(profile: ruleset.profile).database
        let balance = try BalanceConfig.load(profile: ruleset.profile)
        let run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: SaveSchemaTests.seed, ruleset: ruleset,
                                        stage: "stage.gravefields", meta: meta, database: db, balance: balance)
        return (run, DiceLoadout(database: db, balance: balance))
    }

    func assertRejected(_ run: inout RunState, _ expected: LoadoutError, file: StaticString = #filePath, line: UInt = #line,
                        _ op: (inout RunState) throws -> Void) {
        let before = run
        XCTAssertThrowsError(try op(&run), file: file, line: line) { XCTAssertEqual($0 as? LoadoutError, expected, file: file, line: line) }
        XCTAssertEqual(run, before, "a rejected move changes nothing", file: file, line: line)
    }

    func location(_ run: RunState, _ iid: DieIID) -> DieLocation? { run.hero.dice.first { $0.iid == iid }?.location }

    // MARK: UT-DIE-01 slot growth

    func test_UT_DIE_01_slotGrowthPerFloor() throws {
        var (run, loadout) = try setup(.core)
        XCTAssertEqual([1, 3, 4, 7, 8, 10, 30].map(loadout.combatSlots(onFloor:)), [3, 3, 4, 4, 5, 5, 5])
        XCTAssertEqual(run.hero.combatSlots, 3)
        run.floor = 4
        XCTAssertEqual(loadout.applySlotGrowth(in: &run), 1)
        XCTAssertEqual(loadout.applySlotGrowth(in: &run), 0, "idempotent")
        run.floor = 9
        XCTAssertEqual(loadout.applySlotGrowth(in: &run), 1)
        XCTAssertEqual(run.hero.combatSlots, loadout.balance.caps.combatSlotsMax)
        run.hero.combatSlots = 6                       // e.g. upgrade.sixth_finger later
        XCTAssertEqual(loadout.applySlotGrowth(in: &run), 0)
        XCTAssertEqual(run.hero.combatSlots, 6, "growth never lowers the slots")
    }

    // MARK: UT-DIE-02 reserve and acquiring

    func test_UT_DIE_02_acquireFillsRowThenReserve() throws {
        var (run, loadout) = try setup(.core)
        run.floor = 8; loadout.applySlotGrowth(in: &run)          // 5 slots, 3 used
        let a = try loadout.acquire("die.iron", in: &run)
        let b = try loadout.acquire("die.iron", in: &run)
        XCTAssertEqual([location(run, a), location(run, b)], [.row(3), .row(4)])
        let reserve = try (0..<3).map { _ in try loadout.acquire("die.gold", in: &run) }
        XCTAssertEqual(reserve.map { location(run, $0) }, [.reserve(0), .reserve(1), .reserve(2)])
        assertRejected(&run, .noRoom("die.iron")) { _ = try loadout.acquire("die.iron", in: &$0) }
        assertRejected(&run, .notAHeroDie("die.enemy.d6")) { _ = try loadout.acquire("die.enemy.d6", in: &$0) }
        XCTAssertEqual(run.hero.dice.map(\.iid.rawValue), Array(1...8), "iids stay sequential")
        XCTAssertEqual(loadout.violations(run), [])
        XCTAssertEqual(run.invariantViolations(), [])
    }

    // MARK: UT-DIE-03 slot cost

    func test_UT_DIE_03_twinCostsTwoSlots() throws {
        var (run, loadout) = try setup(.expanded)               // 3 slots, bones d1 d2 d3
        let twin = try loadout.acquire("die.twin", in: &run)
        XCTAssertEqual(location(run, twin), .reserve(0), "no room for 2 slots in the row")
        assertRejected(&run, .notEnoughSlots(used: 4, available: 3)) { try loadout.move(twin, to: .row(0), in: &$0) } // swap with d1
        assertRejected(&run, .invalidLocation(.row(3))) { try loadout.move(twin, to: .row(3), in: &$0) }

        try loadout.move(DieIID(2), to: .reserve(1), in: &run)
        assertRejected(&run, .notEnoughSlots(used: 4, available: 3)) { try loadout.move(twin, to: .row(1), in: &$0) }
        try loadout.move(DieIID(3), to: .reserve(2), in: &run)
        try loadout.move(twin, to: .row(1), in: &run)
        XCTAssertEqual(try loadout.usedCombatSlots(run), 3)
        XCTAssertEqual(loadout.combatDice(run).map(\.iid), [DieIID(1), twin])
        XCTAssertEqual(loadout.violations(run), [])
    }

    func test_UT_DIE_03_runFactoryCountsSlotCost() throws {
        let twin = MetaLoadout(training: [:], heirlooms: [HeirloomLoadout(slot: 0, defID: "die.twin", engravings: [])],
                               relics: [], pet: nil, startOption: nil)
        let (run, loadout) = try setup(.expanded, meta: twin)
        XCTAssertEqual(run.hero.dice.map(\.defID), ["die.twin", "die.bone"], "twin (2) + one bone fill the 3 starting slots")
        XCTAssertEqual(try loadout.usedCombatSlots(run), 3)
        XCTAssertEqual(loadout.violations(run), [])
    }

    // MARK: UT-DIE-08 Padslots and the movement roll

    func test_UT_DIE_08_pathSlots() throws {
        var (core, coreLoadout) = try setup(.core)
        XCTAssertEqual(coreLoadout.movementDice(core), [.virtual("die.bone"), .virtual("die.bone")], "F3-4: core uses defaultPathDice")
        assertRejected(&core, .flagMissing(.pathDice)) { try coreLoadout.move(DieIID(1), to: .path(0), in: &$0) }

        var (run, loadout) = try setup(.expanded)
        XCTAssertEqual(loadout.movementDice(run), [.virtual("die.bone"), .virtual("die.bone")], "F3-10: empty Padslots")
        let pilgrim = try loadout.acquire("die.pilgrim", in: &run)
        XCTAssertEqual(location(run, pilgrim), .path(0), "a path-only die goes to a free Padslot")
        XCTAssertEqual(loadout.movementDice(run), [.instance(pilgrim), .virtual("die.bone")])
        assertRejected(&run, .wrongContext("die.pilgrim", .row)) { try loadout.move(pilgrim, to: .row(0), in: &$0) }
        let iron = try loadout.acquire("die.iron", in: &run)
        assertRejected(&run, .wrongContext("die.iron", .path)) { try loadout.move(iron, to: .path(1), in: &$0) }
        assertRejected(&run, .invalidLocation(.path(2))) { try loadout.move(pilgrim, to: .path(2), in: &$0) }
        try loadout.move(DieIID(1), to: .path(1), in: &run)     // die.bone is `both`: one die, one place
        XCTAssertEqual(loadout.movementDice(run), [.instance(pilgrim), .instance(DieIID(1))])
        XCTAssertFalse(loadout.combatDice(run).contains { $0.iid == DieIID(1) }, "a Padsteen is not also a Slagsteen")
        XCTAssertEqual(loadout.violations(run), [])
    }

    // MARK: UT-DIE-09 Voortekenslot

    func test_UT_DIE_09_omenSlot() throws {
        var (noOmen, l1) = try setup(Ruleset(profile: .expanded, flags: Set(RulesetFlag.allCases).subtracting([.omenDie])))
        let p1 = try l1.acquire("die.pilgrim", in: &noOmen)
        assertRejected(&noOmen, .flagMissing(.omenDie)) { try l1.move(p1, to: .omen, in: &$0) }

        var (run, loadout) = try setup(.expanded)
        let omen = try loadout.acquire("die.omen", in: &run)
        try loadout.move(omen, to: .omen, in: &run)
        XCTAssertEqual(loadout.omenDie(run)?.iid, omen)
        XCTAssertFalse(loadout.movementDice(run).contains(.instance(omen)), "the omen die does not move the hero")
        let iron = try loadout.acquire("die.iron", in: &run)
        assertRejected(&run, .wrongContext("die.iron", .omen)) { try loadout.move(iron, to: .omen, in: &$0) }
    }

    // MARK: UT-DIE-10 moving outside combat, swaps and the Vuist

    func test_UT_DIE_10_movesSwapsAndFist() throws {
        var (run, loadout) = try setup(.core)
        let gold = try loadout.acquire("die.gold", in: &run)
        XCTAssertEqual(location(run, gold), .reserve(0))
        try loadout.move(gold, to: .row(1), in: &run)           // swap with d2
        XCTAssertEqual(location(run, gold), .row(1))
        XCTAssertEqual(location(run, DieIID(2)), .reserve(0))
        try loadout.move(DieIID(1), to: .row(2), in: &run)      // reorder inside the row
        XCTAssertEqual(loadout.combatDice(run).map(\.iid), [DieIID(3), gold, DieIID(1)], "row order = slot index")

        run.phase = .combat
        assertRejected(&run, .notOnBoard(.combat)) { try loadout.move(gold, to: .reserve(1), in: &$0) }
        run.phase = .awaitingRoll
        assertRejected(&run, .dieNotFound(DieIID(42))) { try loadout.move(DieIID(42), to: .reserve(1), in: &$0) }

        var (fresh, _) = try setup(.core)                        // 3 Slagstenen, empty reserve
        XCTAssertFalse(loadout.usesFist(fresh))
        for (i, die) in loadout.combatDice(fresh).enumerated() { try loadout.move(die.iid, to: .reserve(i), in: &fresh) }
        run = fresh
        XCTAssertEqual(loadout.combatDice(run), [])
        XCTAssertTrue(loadout.usesFist(run), "0 Slagstenen: the hero strikes with the Vuist")
        XCTAssertEqual(loadout.fistValue, loadout.balance.combat.fistValue)
        XCTAssertEqual(loadout.violations(run), [])
        XCTAssertEqual(run.invariantViolations(), [])
    }

    func test_violationsSeeWhatInvariantsCannot() throws {
        var (run, loadout) = try setup(.core)
        run.hero.dice[0].location = .path(0)                     // core has no Padslots
        run.hero.dice.append(DieInstance(iid: DieIID(run.nextDieIID), defID: "die.twin", origin: .run, location: .row(0)))
        run.nextDieIID += 1
        let v = loadout.violations(run)
        XCTAssertEqual(v.count, 2, v.joined(separator: "\n"))   // the path die, and the unknown twin in core
    }
}
