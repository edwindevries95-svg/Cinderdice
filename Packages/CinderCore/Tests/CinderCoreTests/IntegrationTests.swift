import Foundation
import XCTest
@testable import CinderCore

/// Fase 2 integration (INT-01..03): the whole foundation chain with the real packs and balance files.
final class IntegrationTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-int-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    /// Content → validate → balance → run → profile/settings → save → load.
    func pipeline(_ ruleset: Ruleset, in folder: URL) throws -> (RunState, ProfileState, Settings, SaveManager, ContentDatabase) {
        let content = try PackLoader.load(profile: ruleset.profile)
        XCTAssertEqual(content.diagnostics.errors, [])
        XCTAssertEqual(ContentValidator(content.database).validate().errors, [])
        let balance = try BalanceConfig.load(profile: ruleset.profile)
        let db = content.database
        let run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: SaveSchemaTests.seed, ruleset: ruleset,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        var profile = ProfileState.new(profileID: SaveSchemaTests.profileID, database: db)
        profile.activeRunID = run.runID
        let settings = Settings.defaults(balance: balance)
        let m = SaveManager(directory: folder, appVersion: "int", clock: { PersistenceTests.fixedDate })
        try m.save(profile, as: "profile.json")
        try m.save(run, as: "active_run.json")
        try m.save(settings, as: "settings.json")
        return (run, profile, settings, m, db)
    }

    /// INT-01: Expanded (the release direction) end to end; the loaded state is identical and carries no notes.
    func test_INT_01_expandedRoundTrip() throws {
        let (run, profile, settings, m, db) = try pipeline(.expanded, in: dir)
        let loadedRun = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json", database: db))
        XCTAssertEqual(loadedRun.document, run)
        XCTAssertEqual(loadedRun.notes, [])
        XCTAssertEqual(loadedRun.document.contentHash, db.contentHash)
        guard case .loaded(let p) = try m.loadOrCreateProfile(profileID: UUID(), database: db) else { return XCTFail() }
        XCTAssertEqual(p.document, profile)
        XCTAssertEqual(p.document.activeRunID, loadedRun.document.runID)
        XCTAssertEqual(try m.load(Settings.self, from: "settings.json")?.document, settings)
    }

    /// INT-02: every profile (core baseline, expanded, lab) goes through the same chain; profiles stay apart.
    func test_INT_02_allProfiles() throws {
        var content: [RulesetProfile: String] = [:], balance: [RulesetProfile: String] = [:]
        for ruleset in [Ruleset.core, .expanded, .lab([])] {
            let folder = dir.appendingPathComponent(ruleset.profile.rawValue)
            let (run, _, _, m, db) = try pipeline(ruleset, in: folder)
            XCTAssertEqual(try m.load(RunState.self, from: "active_run.json", database: db)?.document, run, ruleset.profile.rawValue)
            XCTAssertEqual(run.ruleset.profile, ruleset.profile)
            content[ruleset.profile] = run.contentHash
            balance[ruleset.profile] = run.balanceHash
        }
        XCTAssertEqual(Set(content.values).count, 3, "each profile loads different content")
        XCTAssertNotEqual(balance[.core], balance[.expanded], "the expanded overlay changes caps")
        // balance.lab.json has no changes yet (only comment keys), so lab balances exactly like expanded.
        XCTAssertEqual(balance[.lab], balance[.expanded])
    }

    /// INT-03: determinism across the whole chain. Two independent pipelines write byte-identical files, and the
    /// RNG of a loaded run continues exactly as the RNG of the run that never left memory.
    func test_INT_03_deterministicEndToEnd() throws {
        let a = try pipeline(.expanded, in: dir.appendingPathComponent("a"))
        _ = try pipeline(.expanded, in: dir.appendingPathComponent("b"))
        for name in ["profile.json", "active_run.json", "settings.json"] {
            XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("a/\(name)")),
                           try Data(contentsOf: dir.appendingPathComponent("b/\(name)")), name)
        }
        var inMemory = a.0
        var reloaded = try XCTUnwrap(try a.3.load(RunState.self, from: "active_run.json", database: a.4)).document
        for stream in RNGStream.allCases {
            let x = inMemory.rng.with(stream) { rng in (0..<50).map { _ in rng.nextInt(upperBound: 6) + 1 } }
            let y = reloaded.rng.with(stream) { rng in (0..<50).map { _ in rng.nextInt(upperBound: 6) + 1 } }
            XCTAssertEqual(x, y, stream.rawValue)
        }
        // Save mid-sequence and continue from disk: still identical.
        try a.3.save(reloaded, as: "active_run.json")
        var again = try XCTUnwrap(try a.3.load(RunState.self, from: "active_run.json", database: a.4)).document
        XCTAssertEqual(inMemory.rng.with(.combat) { $0.next() }, again.rng.with(.combat) { $0.next() })
    }
}
