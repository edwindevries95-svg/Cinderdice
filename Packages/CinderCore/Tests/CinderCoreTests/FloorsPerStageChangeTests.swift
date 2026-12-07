import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.5-4c (issue #36, F5-74, direction 1, layer a): a run on a floor above the current
/// `structure.floorsPerStage` is incompatible on loading, with its own message, so it never reaches a movement roll
/// without a legal action. A run on the last floor stays playable and a raise is allowed. MovementResolver,
/// ScalingTable and the RunManager actions are not changed. SV-29. Everything is written in temporary directories only.
final class FloorsPerStageChangeTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }
    let saveName = "active_run.json"

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-floors-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func bundled(_ path: String) throws -> Data {
        try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/\(path)", withExtension: nil), path))
    }

    func floors(_ n: Int) throws -> BalanceConfig { try balance.with { $0.structure.floorsPerStage = n } }

    /// The exact message of F5-74.
    func message(floor: Int, now: Int) -> String {
        "floor: saved on floor \(floor), but floorsPerStage is now \(now); a run cannot continue beyond the last floor of its Stage (F5-74)"
    }

    /// A run with a generated board on `floor`, at position 0 (phase `awaitingRoll`).
    func run(floor: Int, seed: UInt64 = 0x55_04C1) throws -> RunState {
        var m = try RunManager(run: try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                                          stage: "stage.gravefields", meta: .empty, database: db, balance: balance),
                               database: db, balance: balance)
        _ = try m.apply(.beginRun)
        var r = m.run
        r.floor = floor
        XCTAssertEqual(r.invariantViolations() + r.contentViolations(database: db, balance: balance), [])
        return r
    }

    /// `run` after its movement roll (phase `movementPreview`), with the current balance.
    func rolled(_ run: RunState) throws -> RunState {
        var m = try RunManager(run: run, database: db, balance: balance)
        _ = try m.apply(.rollMovement)
        return m.run
    }

    func incompatibleReasons(_ error: Error) -> [String]? {
        guard case .incompatible(_, let reasons, _)? = error as? SaveManager.Error else { return nil }
        return reasons
    }

    // MARK: 1. A floor above the new last floor gives exactly the message of F5-74

    func test_SV_29_aFloorAboveFloorsPerStageGivesOnlyTheSpecificMessage() throws {
        for (floor, last) in [(9, 8), (10, 8), (10, 9), (3, 2)] {
            let changed = try floors(last)
            let expected = message(floor: floor, now: last)
            let waiting = try run(floor: floor)
            for (phase, r) in [("awaitingRoll", waiting), ("movementPreview", try rolled(waiting))] {
                let label = "floor \(floor), floorsPerStage \(last), \(phase)"
                XCTAssertEqual(r.contentViolations(database: db, balance: changed), [expected], label)
                XCTAssertEqual(r.invariantViolations(), [], "\(label): the run itself is valid")
                XCTAssertThrowsError(try RunManager(run: r, database: db, balance: changed), label) {
                    XCTAssertEqual($0 as? RunManager.Error, .invalidRun([expected]), label)
                }
                let m = manager("\(floor)-\(last)-\(phase)")
                try m.save(r, as: saveName)
                XCTAssertThrowsError(try m.load(RunState.self, from: saveName, database: db, balance: changed), label) {
                    let reasons = self.incompatibleReasons($0)
                    XCTAssertEqual(reasons?.count, 1, "\(label): \(String(describing: reasons))")
                    XCTAssertTrue(reasons?.first?.hasSuffix(expected) == true, "\(label): \(String(describing: reasons))")
                }
                // So the run never reaches a movement roll (or a confirmation) without a legal action.
                XCTAssertThrowsError(try RunManager.resume(from: m, database: db, balance: changed), label)
            }
        }
    }

    // MARK: 2. The save and its backup are kept (P-1)

    func test_SV_29_theSaveAndItsBackupAreKept() throws {
        let first = try run(floor: 9)
        let second = try rolled(first)
        let m = manager()
        try m.save(first, as: saveName)
        try m.save(second, as: saveName)   // primary = second, backup = first
        let primary = try Data(contentsOf: m.url(saveName))
        let backup = try Data(contentsOf: m.backupURL(saveName))
        XCTAssertThrowsError(try m.load(RunState.self, from: saveName, database: db, balance: try floors(8))) {
            let reasons = self.incompatibleReasons($0)
            XCTAssertEqual(reasons?.count, 2, "primary and backup: \(String(describing: reasons))")
            XCTAssertTrue(reasons?.allSatisfy { $0.hasSuffix(self.message(floor: 9, now: 8)) } == true, "\(String(describing: reasons))")
        }
        XCTAssertEqual(try Data(contentsOf: m.url(saveName)), primary, "the primary file is kept byte for byte")
        XCTAssertEqual(try Data(contentsOf: m.backupURL(saveName)), backup, "the backup is kept byte for byte")
        let quarantine = try FileManager.default.contentsOfDirectory(atPath: m.quarantineDirectory.path)
        let copies = quarantine.filter { !$0.hasSuffix(".reason.txt") }
        XCTAssertEqual(quarantine.filter { $0.hasSuffix(".reason.txt") }.count, copies.count, "every copy has its reason")
        let copied = Set(try copies.map { try Data(contentsOf: m.quarantineDirectory.appendingPathComponent($0)) })
        XCTAssertEqual(copied, [primary, backup], "the copies hold the saved bytes")
        // With the original balance the same files still load unchanged.
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance))
        XCTAssertEqual(loaded.document, second)
        XCTAssertEqual(loaded.source, .primary)
    }

    // MARK: 3. A run on the new last floor stays playable

    func test_SV_29_aRunOnTheLastFloorStaysPlayable() throws {
        for last in [8, 5] {
            let changed = try floors(last)
            let r = try run(floor: last)
            XCTAssertEqual(r.contentViolations(database: db, balance: changed), [], "\(last)")
            let m = manager("last\(last)")
            try m.save(r, as: saveName)
            var (resumed, notes) = try XCTUnwrap(try RunManager.resume(from: m, database: db, balance: changed))
            XCTAssertEqual(resumed.run, r, "\(last): loaded as saved, nothing drawn")
            XCTAssertEqual(notes, [.balanceHashChanged(saved: balance.hash, current: changed.hash)], "\(last)")
            XCTAssertEqual(resumed.legalActions(), [.rollMovement], "\(last)")
            _ = try resumed.apply(.rollMovement)
            let steps = try XCTUnwrap(resumed.run.pendingMove).roll.movementTotal
            XCTAssertLessThan(steps, r.board.tiles.count, "\(last): this roll does not reach de Poort")
            XCTAssertEqual(resumed.legalActions(), [.confirmMovement], "\(last): a legal action after the roll")
            _ = try resumed.apply(.confirmMovement)
            XCTAssertEqual(resumed.run.floor, last, "\(last)")
        }
    }

    // MARK: 4. A raise is allowed; the run plays on

    func test_SV_29_aRaiseOfFloorsPerStageIsAllowed() throws {
        let changed = try floors(12)
        var r = try run(floor: 10)
        XCTAssertEqual(r.contentViolations(database: db, balance: changed), [])
        r.board.position = r.board.tiles.count - 1   // the next step passes de Poort
        let m = manager()
        try m.save(r, as: saveName)
        var (resumed, notes) = try XCTUnwrap(try RunManager.resume(from: m, database: db, balance: changed))
        XCTAssertEqual(resumed.run, r)
        XCTAssertEqual(notes, [.balanceHashChanged(saved: balance.hash, current: changed.hash)])
        _ = try resumed.apply(.rollMovement)
        XCTAssertEqual(resumed.legalActions(), [.confirmMovement], "floor 10 is no longer the last floor")
        _ = try resumed.apply(.confirmMovement)
        XCTAssertEqual(resumed.run.floor, 11)
    }

    // MARK: 5. Unchanged or lower-than-floor cases refuse nothing; loading draws nothing

    func test_SV_29_floorsAtOrBelowTheLastFloorRefuseNothing() throws {
        for (floor, last) in [(1, 10), (10, 10), (5, 8), (8, 9)] {
            let changed = try floors(last)
            let r = try run(floor: floor)
            XCTAssertEqual(r.contentViolations(database: db, balance: changed), [], "floor \(floor), \(last)")
            let m = manager("ok\(floor)-\(last)")
            try m.save(r, as: saveName)
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: changed))
            XCTAssertEqual(loaded.document, r)
            XCTAssertEqual(loaded.document.rng, r.rng, "loading draws nothing")
        }
    }

    // MARK: 6. The frozen v2 run (floor 10) follows the same rule

    func test_SV_29_theV2RunFollowsTheSameRule() throws {
        let data = try bundled("saves/run_v2.json")
        for (last, refused) in [(8, true), (9, true), (10, false), (12, false)] {
            let m = manager("v2-\(last)")
            try FileManager.default.createDirectory(at: m.directory, withIntermediateDirectories: true)
            try data.write(to: m.url(saveName))
            if refused {
                XCTAssertThrowsError(try m.load(RunState.self, from: saveName, database: db, balance: try floors(last)), "\(last)") {
                    XCTAssertTrue(self.incompatibleReasons($0)?.contains { $0.hasSuffix(self.message(floor: 10, now: last)) } == true, "\(last): \($0)")
                }
                XCTAssertEqual(try Data(contentsOf: m.url(saveName)), data, "\(last): the v2 file is kept")
            } else {
                let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: try floors(last)), "\(last)")
                XCTAssertEqual(loaded.document.floor, 10)
            }
        }
    }

    // MARK: 7. The message is separate from the board-size message (F5-73)

    func test_SV_29_theFloorMessageIsSeparateFromTheBoardMessage() throws {
        let r = try run(floor: 10)
        let both = try balance.with { $0.structure.floorsPerStage = 8; $0.structure.boardSize = 28 }
        XCTAssertEqual(Set(r.contentViolations(database: db, balance: both)), [
            message(floor: 10, now: 8),
            "board: saved with 24 tiles, but boardSize is now 28; a run cannot continue after a change of boardSize (F5-73)",
        ])
        XCTAssertEqual(r.contentViolations(database: db, balance: both).count, 2)
    }
}
