import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.5-4b (issue #35, F5-73, direction 1): a change of `structure.boardSize` makes a running run with a
/// generated board incompatible on purpose, with one specific message, checked before `BoardGenerator.validate`. The
/// save and its backup are kept (P-1). Movement, RNG, board generation and refresh are not changed. SV-29.
/// Everything is written in temporary directories only.
final class BoardSizeChangeTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }
    let saveName = "active_run.json"
    static let otherSizes = [20, 28, 32]

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-board-size-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func bundled(_ path: String) throws -> Data {
        try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/\(path)", withExtension: nil), path))
    }

    func sized(_ size: Int) throws -> BalanceConfig { try balance.with { $0.structure.boardSize = size } }

    /// The exact message of F5-73.
    func message(saved: Int, now: Int) -> String {
        "board: saved with \(saved) tiles, but boardSize is now \(now); a run cannot continue after a change of boardSize (F5-73)"
    }

    /// A run with a generated board after `beginRun` and one movement step, so the save has a backup as well.
    func boardRun(seed: UInt64 = 0x55_04B1) throws -> (before: RunState, after: RunState) {
        var m = try RunManager(run: try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                                          stage: "stage.gravefields", meta: .empty, database: db, balance: balance),
                               database: db, balance: balance)
        _ = try m.apply(.beginRun)
        let before = m.run
        _ = try m.apply(.rollMovement)
        XCTAssertEqual(before.board.tiles.count, balance.structure.boardSize)
        return (before, m.run)
    }

    // MARK: 1. A different board size gives exactly the message of F5-73

    func test_SV_29_aChangedBoardSizeGivesOnlyTheSpecificMessage() throws {
        let (run, _) = try boardRun()
        let saved = run.board.tiles.count
        for size in Self.otherSizes {
            let changed = try sized(size)
            let expected = message(saved: saved, now: size)
            XCTAssertEqual(run.contentViolations(database: db, balance: changed), [expected], "\(size): only the specific message")
            XCTAssertEqual(run.invariantViolations(), [], "\(size): the run itself is valid")
            XCTAssertThrowsError(try RunManager(run: run, database: db, balance: changed), "\(size)") {
                XCTAssertEqual($0 as? RunManager.Error, .invalidRun([expected]), "\(size)")
            }
            let m = manager("s\(size)")
            try m.save(run, as: saveName)
            XCTAssertThrowsError(try m.load(RunState.self, from: saveName, database: db, balance: changed), "\(size)") { error in
                guard case .incompatible(_, let reasons, _)? = error as? SaveManager.Error else { return XCTFail("\(error)") }
                XCTAssertTrue(reasons.contains { $0.contains(expected) }, "\(size): \(reasons)")
                XCTAssertFalse(reasons.contains { $0.contains("invalid board layout") }, "\(size): no general validation error: \(reasons)")
            }
            XCTAssertThrowsError(try RunManager.resume(from: m, database: db, balance: changed), "\(size)")
        }
    }

    // MARK: 2. The save and its backup are kept (P-1)

    func test_SV_29_theSaveAndItsBackupAreKept() throws {
        let (first, second) = try boardRun()
        for size in Self.otherSizes {
            let m = manager("keep\(size)")
            try m.save(first, as: saveName)
            try m.save(second, as: saveName)   // primary = second, backup = first
            let primary = try Data(contentsOf: m.url(saveName))
            let backup = try Data(contentsOf: m.backupURL(saveName))
            XCTAssertThrowsError(try m.load(RunState.self, from: saveName, database: db, balance: try sized(size))) { error in
                guard case .incompatible(_, let reasons, let copies)? = error as? SaveManager.Error else { return XCTFail("\(error)") }
                XCTAssertTrue(reasons.allSatisfy { $0.contains(self.message(saved: first.board.tiles.count, now: size)) }, "\(size): \(reasons)")
                XCTAssertFalse(copies.isEmpty, "\(size)")
            }
            XCTAssertEqual(try Data(contentsOf: m.url(saveName)), primary, "\(size): the primary file is kept byte for byte")
            XCTAssertEqual(try Data(contentsOf: m.backupURL(saveName)), backup, "\(size): the backup is kept byte for byte")
            let quarantine = try FileManager.default.contentsOfDirectory(atPath: m.quarantineDirectory.path)
            let copies = quarantine.filter { !$0.hasSuffix(".reason.txt") }
            XCTAssertFalse(copies.isEmpty, "\(size)")
            XCTAssertEqual(quarantine.filter { $0.hasSuffix(".reason.txt") }.count, copies.count, "\(size): every copy has its reason")
            let copied = Set(try copies.map { try Data(contentsOf: m.quarantineDirectory.appendingPathComponent($0)) })
            XCTAssertTrue(copied.isSubset(of: [primary, backup]), "\(size): the copies hold the saved bytes")
            XCTAssertTrue(copied.contains(primary), "\(size)")
            // With the original balance the same files still load unchanged.
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance))
            XCTAssertEqual(loaded.document, second, "\(size)")
            XCTAssertEqual(loaded.source, .primary, "\(size)")
        }
    }

    // MARK: 3. The same board size: nothing changes

    func test_SV_29_theSameBoardSizeAndOtherBalanceChangesRefuseNothing() throws {
        let (run, _) = try boardRun()
        let m = manager()
        try m.save(run, as: saveName)
        let bytes = try Data(contentsOf: m.url(saveName))
        let same = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance))
        XCTAssertEqual(same.document, run)
        XCTAssertEqual(same.notes, [])
        try m.save(same.document, as: saveName)
        XCTAssertEqual(try Data(contentsOf: m.url(saveName)), bytes, "load → save gives the same bytes")

        let other = try balance.with { s in
            for key in s.tileWeights.expanded.keys.sorted() { s.tileWeights.expanded[key]! *= 2 }
            s.structure.sideTileRefreshPct = s.structure.sideTileRefreshPct / 2
        }
        XCTAssertNotEqual(other.hash, balance.hash)
        XCTAssertEqual(run.contentViolations(database: db, balance: other), [])
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: other))
        XCTAssertEqual(loaded.document, run)
        XCTAssertEqual(loaded.notes, [.balanceHashChanged(saved: balance.hash, current: other.hash)])
    }

    // MARK: 4. The existing validation is unchanged at the same size

    func test_SV_29_theExistingBoardValidationIsUnchanged() throws {
        let (run, _) = try boardRun()
        let generator = try BoardGenerator(database: db, balance: balance, ruleset: run.ruleset)
        var corner = run
        corner.board.tiles[generator.cornerIndices[1]] = "tile.quiet_road"
        XCTAssertEqual(corner.contentViolations(database: db, balance: balance),
                       ["board: invalid board layout: corner \(generator.cornerIndices[1]) holds tile.quiet_road, expected tile.builder_field"])
        var twoShops = run
        let other = try XCTUnwrap(generator.sideIndices.first { $0 != run.board.shopIndex })
        twoShops.board.tiles[other] = BoardGenerator.shopTile
        XCTAssertEqual(twoShops.contentViolations(database: db, balance: balance),
                       ["board: invalid board layout: Smous at \([run.board.shopIndex!, other].sorted()), expected only \(run.board.shopIndex!)"])
        var notATile = run
        notATile.board.tiles[other] = "die.bone"
        XCTAssertTrue(notATile.contentViolations(database: db, balance: balance).contains("board tile \(other): die.bone is not a tile"))
        // At another size the size message replaces the general one, and a non-tile is still named.
        XCTAssertEqual(corner.contentViolations(database: db, balance: try sized(28)), [message(saved: 24, now: 28)])
        XCTAssertTrue(notATile.contentViolations(database: db, balance: try sized(28)).contains("board tile \(other): die.bone is not a tile"))
    }

    // MARK: 5. A v2 board (before `beginRun`) is not checked (F5-16)

    func test_SV_29_aV2BoardIsNotRefusedByAChangedBoardSize() throws {
        let data = try bundled("saves/run_v2.json")
        for size in Self.otherSizes {
            let m = manager("v2-\(size)")
            try FileManager.default.createDirectory(at: m.directory, withIntermediateDirectories: true)
            try data.write(to: m.url(saveName))
            let changed = try sized(size)
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: changed), "\(size)")
            XCTAssertFalse(loaded.document.board.isGenerated, "\(size)")
            XCTAssertFalse(loaded.notes.contains { if case .incompatible = $0 { return true }; return false }, "\(size): \(loaded.notes)")
        }
    }

    // MARK: 6. A new run under the new size gets a valid board of that size

    func test_SV_29_aNewRunGetsABoardOfTheNewSize() throws {
        for size in Self.otherSizes {
            let changed = try sized(size)
            var m = try RunManager(run: try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(0x55_04B2), ruleset: .expanded,
                                                              stage: "stage.gravefields", meta: .empty, database: db, balance: changed),
                                   database: db, balance: changed)
            _ = try m.apply(.beginRun)
            XCTAssertEqual(m.run.board.tiles.count, size)
            XCTAssertEqual(m.run.invariantViolations() + m.run.contentViolations(database: db, balance: changed), [], "\(size)")
            let s = manager("new\(size)")
            try m.persist(to: s)
            XCTAssertEqual(try XCTUnwrap(try s.load(RunState.self, from: saveName, database: db, balance: changed)).document, m.run)
            // ... and that run in turn cannot continue under the original size.
            XCTAssertEqual(m.run.contentViolations(database: db, balance: balance), [message(saved: size, now: balance.structure.boardSize)])
        }
    }
}
