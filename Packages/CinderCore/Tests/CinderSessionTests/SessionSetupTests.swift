import Foundation
import XCTest
@testable import CinderCore
@testable import CinderSession

/// UT-SES-07 (P2-3, F5-109): SessionSetup gives the app its save folder, its language, a resumed session and the seed
/// and id of a new run, without starting or changing a run by itself.
final class SessionSetupTests: SessionTestCase, @unchecked Sendable {

    // MARK: Save folder

    func test_UT_SES_07_theSaveFolderIsCreatedOnceAndKeepsItsFiles() throws {
        let base = dir.appendingPathComponent("Application Support")
        let folder = try SessionSetup.saveDirectory(in: base)
        XCTAssertEqual(folder.lastPathComponent, "Cinderdice")
        XCTAssertEqual(folder.deletingLastPathComponent().standardizedFileURL.path, base.standardizedFileURL.path)
        var isDirectory: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory))
        XCTAssertTrue(isDirectory.boolValue, "base and folder were created")

        let file = folder.appendingPathComponent("active_run.json")
        try Data("keep".utf8).write(to: file)
        XCTAssertEqual(try SessionSetup.saveDirectory(in: base).path, folder.path, "a second start finds the same folder")
        XCTAssertEqual(try Data(contentsOf: file), Data("keep".utf8), "and leaves its files alone")
    }

    func test_UT_SES_07_aFileInPlaceOfTheSaveFolderIsReported() throws {
        try Data("not a folder".utf8).write(to: dir.appendingPathComponent("Cinderdice"))
        XCTAssertThrowsError(try SessionSetup.saveDirectory(in: dir)) {
            guard case .folderUnavailable = $0 as? SessionSetup.Failure else { return XCTFail("\($0)") }
        }
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("Cinderdice")), Data("not a folder".utf8))
    }

    // MARK: Language (T-5, T-6)

    func test_UT_SES_07_theSystemLanguageIsDutchOnlyForADutchSystem() {
        for preferred in [["nl"], ["nl-NL"], ["nl_BE", "en"], ["NL-nl"], ["nl-NL", "en-US"]] {
            XCTAssertEqual(SessionSetup.systemLanguage(preferred: preferred), .nl, "\(preferred)")
        }
        for preferred in [[], ["en"], ["en-US", "nl-NL"], ["de-DE"], ["fr"], ["nld"], ["nn-NO"]] {
            XCTAssertEqual(SessionSetup.systemLanguage(preferred: preferred), .en, "\(preferred)")
        }
    }

    func test_UT_SES_07_theChosenLanguageIsRememberedAndAnUnknownOneIgnored() throws {
        let suite = "cinderdice-test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(SessionSetup.language(defaults: defaults, preferred: ["nl-NL"]), .nl, "nothing chosen: the system's")
        XCTAssertEqual(SessionSetup.language(defaults: defaults, preferred: ["en-GB"]), .en)
        SessionSetup.store(.en, in: defaults)
        XCTAssertEqual(defaults.string(forKey: SessionSetup.languageKey), "en")
        XCTAssertEqual(SessionSetup.language(defaults: defaults, preferred: ["nl-NL"]), .en, "the choice wins")
        SessionSetup.store(.nl, in: defaults)
        XCTAssertEqual(SessionSetup.language(defaults: defaults, preferred: ["en-GB"]), .nl)
        defaults.set("de", forKey: SessionSetup.languageKey)
        XCTAssertEqual(SessionSetup.language(defaults: defaults, preferred: ["en-GB"]), .en, "unknown: the system's")
        XCTAssertEqual(SessionSetup.language(defaults: defaults, preferred: ["nl"]), .nl)
    }

    // MARK: New run

    func test_UT_SES_07_aNewRunsSeedAndIdComeFromTheGenerator() throws {
        var generator = SeededRNG(seed: 0x5E5_0701)
        var copy = generator
        let first = SessionSetup.newRun(using: &generator)
        XCTAssertEqual(first.seed, RunSeed(copy.next()), "the seed is the generator's first number")
        // The id is the next two numbers, little-endian, with the version and variant bits set.
        var expected = [UInt8]()
        for word in [copy.next(), copy.next()] { for i in 0..<8 { expected.append(UInt8(truncatingIfNeeded: word >> (UInt64(i) * 8))) } }
        expected[6] = (expected[6] & 0x0F) | 0x40
        expected[8] = (expected[8] & 0x3F) | 0x80
        XCTAssertEqual(withUnsafeBytes(of: first.runID.uuid) { Array($0) }, expected)
        let second = SessionSetup.newRun(using: &generator)
        XCTAssertNotEqual(first.seed, second.seed)
        XCTAssertNotEqual(first.runID, second.runID)

        var again = SeededRNG(seed: 0x5E5_0701)
        let repeated = SessionSetup.newRun(using: &again)
        XCTAssertEqual(repeated.seed, first.seed, "the same generator gives the same run")
        XCTAssertEqual(repeated.runID, first.runID)

        var seen = Set<UUID>()
        var seeds = Set<RunSeed>()
        for _ in 0..<200 {
            let (seed, id) = SessionSetup.newRun()
            seen.insert(id)
            seeds.insert(seed)
            let u = id.uuid
            XCTAssertEqual(u.6 >> 4, 4, "version 4: \(id)")
            XCTAssertEqual(u.8 >> 6, 2, "RFC 4122 variant: \(id)")
            XCTAssertEqual(RunSeed(code: seed.code), seed)
        }
        XCTAssertEqual(seen.count, 200, "the system source gives every run its own id")
        XCTAssertEqual(seeds.count, 200, "and its own seed")
        XCTAssertEqual(first.runID.uuid.6 >> 4, 4)
        XCTAssertEqual(first.runID.uuid.8 >> 6, 2)
    }

    // MARK: Session

    @MainActor
    func test_UT_SES_07_theSessionResumesTheSavedRunAndNeverStartsOne() async throws {
        let w = try world()
        let content = SessionSetup.Content(database: w.db, balance: w.balance, texts: w.texts, diagnostics: [])
        let folder = try SessionSetup.saveDirectory(in: dir)

        let empty = SessionSetup.makeSession(content: content, directory: folder, language: .en)
        XCTAssertNil(empty.run, "no saved run: nothing is started (S-6)")
        XCTAssertEqual(empty.legalActions, [])
        XCTAssertNil(empty.problem)
        XCTAssertEqual(empty.language, .en)
        XCTAssertEqual(empty.player.speed, .x1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent(GameSession.saveName).path))

        var generator = SeededRNG(seed: 0x5E5_0702)
        let (seed, id) = SessionSetup.newRun(using: &generator)
        try empty.startNewRun(seed: seed, runID: id)
        for step in 0..<25 {
            guard let action = SessionPolicy.mixed.pick(empty.legalActions, step: step) else { break }
            empty.perform(action)
            XCTAssertNil(empty.problem)
        }
        let file = folder.appendingPathComponent(GameSession.saveName)
        let saved = try Data(contentsOf: file)

        let resumed = SessionSetup.makeSession(content: content, directory: folder, language: .nl, speed: .x4)
        XCTAssertEqual(resumed.run, empty.run, "the saved run, as it was")
        XCTAssertEqual(resumed.run?.seed, seed)
        XCTAssertEqual(resumed.run?.runID, id)
        XCTAssertEqual(resumed.legalActions, empty.legalActions)
        XCTAssertNil(resumed.problem)
        XCTAssertEqual(resumed.language, .nl)
        XCTAssertEqual(resumed.player.speed, .x4)
        XCTAssertEqual(try Data(contentsOf: file), saved, "resuming writes nothing")

        let loaded = try XCTUnwrap(resumed.saves.load(RunState.self, from: GameSession.saveName, database: w.db, balance: w.balance))
        XCTAssertEqual(loaded.envelope.appVersion, "0.2.0", "T-7")
        XCTAssertEqual(resumed.saves.directory.standardizedFileURL, folder.standardizedFileURL)
    }

    @MainActor
    func test_UT_SES_07_aDamagedSaveIsReportedAndKeptInQuarantine() async throws {
        let w = try world()
        let content = SessionSetup.Content(database: w.db, balance: w.balance, texts: w.texts, diagnostics: [])
        let folder = try SessionSetup.saveDirectory(in: dir)
        let file = folder.appendingPathComponent(GameSession.saveName)
        try Data("{ not a save".utf8).write(to: file)
        let session = SessionSetup.makeSession(content: content, directory: folder, language: .nl)
        XCTAssertNil(session.run)
        XCTAssertEqual(session.legalActions, [])
        guard case .loadFailed = session.problem else { return XCTFail("\(String(describing: session.problem))") }
        // SaveManager moves a damaged file to corrupt/ (SV-03): its bytes are kept, and there is no run any more.
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        let quarantine = folder.appendingPathComponent("corrupt")
        let kept = try FileManager.default.contentsOfDirectory(at: quarantine, includingPropertiesForKeys: nil)
        XCTAssertEqual(kept.count, 1)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(kept.first)), Data("{ not a save".utf8))
        // So a new run needs no confirmation, and it does not touch the quarantined copy.
        try session.startNewRun(seed: RunSeed(1), runID: Self.runID)
        XCTAssertNotNil(session.run)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(at: quarantine, includingPropertiesForKeys: nil).count, 1)
    }

    func test_UT_SES_07_theBundledContentLoads() throws {
        let content = try SessionSetup.Content.load()
        let w = try world()
        XCTAssertEqual(content.database.contentHash, w.db.contentHash)
        XCTAssertEqual(content.balance.hash, w.balance.hash)
        XCTAssertEqual(content.texts.tables, w.texts.tables)
        XCTAssertEqual(content.diagnostics.filter { $0.severity == .error }.count, 0)
    }
}
