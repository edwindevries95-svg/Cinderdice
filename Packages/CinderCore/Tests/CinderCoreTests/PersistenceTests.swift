import Foundation
import XCTest
@testable import CinderCore

/// A small document with three schema versions, to test the migration chain (SV-06) independently of the real
/// schemas, whose production chain is still empty.
struct NoteDoc: SaveDocument, Equatable {
    static let saveKind: SaveKind = "test.note"
    static let currentSchemaVersion = 3
    var schemaVersion: Int
    var title: String
    var tags: [String]
    var priority: Int

    static var migrations: MigrationRegistry { MigrationRegistry(steps) }
    static let steps: [SaveMigration] = [
        // v1 → v2: `name` is renamed to `title`; `tags` is new.
        SaveMigration(kind: saveKind, from: 1) { v in
            var out = v
            guard let name = v["name"] else { throw MigrationFailure() }
            out["title"] = name
            out["name"] = nil
            out["tags"] = []
            return out
        },
        // v2 → v3: `priority` is new, derived from the data.
        SaveMigration(kind: saveKind, from: 2) { v in
            var out = v
            out["priority"] = .int(Int64(v["tags"]?.arrayValue?.count ?? 0))
            return out
        },
    ]
    struct MigrationFailure: Error {}
}

final class PersistenceTests: XCTestCase {
    var dir: URL!
    static let fixedDate = Date(timeIntervalSince1970: 1_796_126_400) // 2026-12-01T12:00:00Z

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-saves-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ migrations: MigrationRegistry = .production) -> SaveManager {
        SaveManager(directory: dir, appVersion: "test", migrations: migrations, clock: { Self.fixedDate })
    }

    func makeRun(_ hp: Int? = nil) throws -> RunState {
        var run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: SaveSchemaTests.seed, ruleset: .expanded,
                                        stage: "stage.gravefields", meta: .empty,
                                        database: try PackLoader.load(profile: .expanded).database,
                                        balance: try BalanceConfig.load(profile: .expanded))
        if let hp { run.hero.hp = hp }
        return run
    }

    func files() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()
    }

    func quarantined() throws -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("corrupt").path).sorted()) ?? []
    }

    func corrupt(_ name: String) throws {
        let url = dir.appendingPathComponent(name)
        var text = try String(contentsOf: url, encoding: .utf8)
        text = text.replacingOccurrences(of: "\"turn\":0", with: "\"turn\":1") // valid JSON, wrong checksum
        try Data(text.utf8).write(to: url)
    }

    // MARK: SV-01 via disk

    func test_SV_01_saveAndLoad() throws {
        let m = manager()
        let run = try makeRun()
        try m.save(run, as: "active_run.json")
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json"))
        XCTAssertEqual(loaded.document, run)
        XCTAssertEqual(loaded.source, .primary)
        XCTAssertEqual(loaded.notes, [])
        XCTAssertEqual(loaded.envelope.kind, .run)
        XCTAssertEqual(loaded.envelope.schemaVersion, RunState.currentSchemaVersion)
        XCTAssertEqual(loaded.envelope.contentHash, run.contentHash)
        XCTAssertEqual(loaded.envelope.savedAt, "2026-12-01T12:00:00Z")
        XCTAssertEqual(try files(), ["active_run.json"])

        // Saving the same state twice gives byte-identical files (deterministic).
        let first = try Data(contentsOf: m.url("active_run.json"))
        try m.save(run, as: "active_run.json")
        XCTAssertEqual(try Data(contentsOf: m.url("active_run.json")), first)
        XCTAssertEqual(try files(), ["active_run.json", "active_run.json.bak"])
    }

    // MARK: SV-02 / SV-03

    func test_SV_02_checksumErrorLoadsBackup() throws {
        let m = manager()
        try m.save(try makeRun(10), as: "active_run.json")
        try m.save(try makeRun(20), as: "active_run.json")
        try corrupt("active_run.json")
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json"))
        XCTAssertEqual(loaded.source, .backup)
        XCTAssertEqual(loaded.document.hero.hp, 10, "the previous save")
        XCTAssertTrue(loaded.notes.contains { if case .loadedFromBackup = $0 { return true }; return false })
        XCTAssertEqual(try quarantined().count, 1, "the broken primary is kept in quarantine")
        XCTAssertEqual(try quarantined().first?.hasSuffix("-active_run.json"), true)
    }

    func test_SV_03_bothBrokenQuarantinedProfileUntouched() throws {
        let m = manager()
        let db = try PackLoader.load(profile: .expanded).database
        let profile = ProfileState.new(profileID: SaveSchemaTests.profileID, database: db)
        try m.save(profile, as: "profile.json")
        let profileBytes = try Data(contentsOf: m.url("profile.json"))

        try m.save(try makeRun(10), as: "active_run.json")
        try m.save(try makeRun(20), as: "active_run.json")
        try corrupt("active_run.json")
        try Data("{ not json".utf8).write(to: dir.appendingPathComponent("active_run.json.bak"))

        XCTAssertThrowsError(try m.load(RunState.self, from: "active_run.json")) { error in
            guard case .unreadable(_, let reasons, let q)? = error as? SaveManager.Error else { return XCTFail("\(error)") }
            XCTAssertEqual(reasons.count, 2)
            XCTAssertEqual(q.count, 2)
        }
        XCTAssertEqual(try quarantined().count, 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: m.url("active_run.json").path))
        XCTAssertEqual(try Data(contentsOf: m.url("profile.json")), profileBytes, "a broken run never touches the profile")
        XCTAssertEqual(try m.load(ProfileState.self, from: "profile.json")?.document, profile)
        XCTAssertNil(try m.load(RunState.self, from: "active_run.json"), "after quarantine the run is simply gone")
    }

    func test_invariantViolationCountsAsCorrupt() throws {
        let m = manager()
        try m.save(try makeRun(10), as: "active_run.json")
        try m.save(try makeRun(-5), as: "active_run.json") // the save itself does not judge
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json"))
        XCTAssertEqual(loaded.source, .backup)
        XCTAssertEqual(loaded.document.hero.hp, 10)
    }

    // MARK: SV-04

    func test_SV_04_atomicWrite() throws {
        let old = try makeRun(10), new = try makeRun(20)
        try manager().save(old, as: "active_run.json")
        try manager().save(old, as: "active_run.json")

        // Crash after writing .tmp: the old file is untouched.
        var m = manager()
        m.faultInjection = { if $0 == .wroteTemporary { throw CocoaError(.fileWriteUnknown) } }
        XCTAssertThrowsError(try m.save(new, as: "active_run.json"))
        XCTAssertEqual(try manager().load(RunState.self, from: "active_run.json")?.document.hero.hp, 10)
        XCTAssertEqual(try manager().load(RunState.self, from: "active_run.json")?.source, .primary)

        // Crash after moving the old file to .bak: the new save is complete in .tmp and is recovered (P-3).
        m.faultInjection = { if $0 == .movedPreviousToBackup { throw CocoaError(.fileWriteUnknown) } }
        XCTAssertThrowsError(try m.save(new, as: "active_run.json"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: m.url("active_run.json").path))
        let recovered = try XCTUnwrap(try manager().load(RunState.self, from: "active_run.json"))
        XCTAssertEqual(recovered.source, .temporary)
        XCTAssertEqual(recovered.document.hero.hp, 20)
        XCTAssertTrue(recovered.notes.contains(.recoveredTemporary))
        XCTAssertEqual(try files(), ["active_run.json", "active_run.json.bak"], "promoted: .tmp is now the primary")

        // A crash after writing .tmp leaves a leftover .tmp; the next normal save works and cleans it up.
        m.faultInjection = { if $0 == .wroteTemporary { throw CocoaError(.fileWriteUnknown) } }
        XCTAssertThrowsError(try m.save(old, as: "active_run.json"))
        XCTAssertTrue(try files().contains("active_run.json.tmp"))
        try manager().save(new, as: "active_run.json")
        XCTAssertEqual(try manager().load(RunState.self, from: "active_run.json")?.document.hero.hp, 20)
        XCTAssertFalse(try files().contains("active_run.json.tmp"))
    }

    // MARK: SV-05

    func test_SV_05_newerSchemaNotLoadedNotOverwritten() throws {
        let m = manager()
        let run = try makeRun()
        var payload = try JSONValue.encode(run)
        let newer = RunState.currentSchemaVersion + 1
        payload["schemaVersion"] = .int(Int64(newer))
        payload["futureField"] = "x"
        let future = SaveEnvelope(kind: .run, schemaVersion: newer, appVersion: "9.0", contentHash: nil, savedAt: "2030-01-01T00:00:00Z", payload: payload)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try future.data.write(to: m.url("active_run.json"))

        XCTAssertThrowsError(try m.load(RunState.self, from: "active_run.json")) {
            XCTAssertEqual($0 as? SaveManager.Error, .newerSchema(file: "active_run.json", found: newer, supported: RunState.currentSchemaVersion))
        }
        XCTAssertThrowsError(try m.save(run, as: "active_run.json")) {
            XCTAssertEqual($0 as? SaveManager.Error, .newerSchema(file: "active_run.json", found: newer, supported: RunState.currentSchemaVersion))
        }
        XCTAssertEqual(try Data(contentsOf: m.url("active_run.json")), future.data, "file untouched")
        XCTAssertEqual(try quarantined(), [], "a newer save is never quarantined")
    }

    // MARK: SV-06

    func test_SV_06_migrationChain() throws {
        let m = manager(NoteDoc.migrations)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let v1 = SaveEnvelope(kind: NoteDoc.saveKind, schemaVersion: 1, appVersion: "0.1", contentHash: nil,
                              savedAt: "2026-01-01T00:00:00Z", payload: ["schemaVersion": 1, "name": "eerste"])
        try v1.data.write(to: m.url("note.json"))
        let loaded = try XCTUnwrap(try m.load(NoteDoc.self, from: "note.json"))
        XCTAssertEqual(loaded.document, NoteDoc(schemaVersion: 3, title: "eerste", tags: [], priority: 0))
        XCTAssertEqual(loaded.notes, [.migrated(from: 1, to: 3)])

        // v2 starts halfway along the chain.
        let v2 = SaveEnvelope(kind: NoteDoc.saveKind, schemaVersion: 2, appVersion: "0.2", contentHash: nil,
                              savedAt: "2026-01-01T00:00:00Z", payload: ["schemaVersion": 2, "title": "tweede", "tags": ["a", "b"]])
        XCTAssertEqual(try m.decode(NoteDoc.self, data: v2.data).0, NoteDoc(schemaVersion: 3, title: "tweede", tags: ["a", "b"], priority: 2))

        // Saving writes the current version; the migrated file is not rewritten until then.
        try m.save(loaded.document, as: "note.json")
        XCTAssertEqual(try m.load(NoteDoc.self, from: "note.json")?.envelope.schemaVersion, 3)

        // A gap in the chain is an error, not a silent skip.
        let gappy = SaveManager(directory: dir, appVersion: "t", migrations: MigrationRegistry([NoteDoc.steps[0]]))
        XCTAssertThrowsError(try gappy.decode(NoteDoc.self, data: v2.data)) {
            XCTAssertEqual($0 as? MigrationRegistry.Error, .missingStep(kind: NoteDoc.saveKind, from: 2))
        }
        // A failing step reports where.
        let bad = SaveEnvelope(kind: NoteDoc.saveKind, schemaVersion: 1, appVersion: "0.1", contentHash: nil,
                               savedAt: "2026-01-01T00:00:00Z", payload: ["schemaVersion": 1])
        XCTAssertThrowsError(try m.decode(NoteDoc.self, data: bad.data)) {
            guard case .stepFailed(_, 1, _)? = $0 as? MigrationRegistry.Error else { return XCTFail("\($0)") }
        }
    }

    /// SV-06 with the committed fixtures: every released schema version still loads with the production chain.
    func test_SV_06_fixturesLoad() throws {
        let db = try PackLoader.load(profile: .expanded).database
        let m = manager()
        func fixture(_ name: String) throws -> Data {
            try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/saves/\(name)", withExtension: "json")))
        }
        let (run, runEnvelope, runNotes) = try m.decode(RunState.self, data: try fixture("run_v1"), database: db)
        XCTAssertEqual(runEnvelope.schemaVersion, 1)
        XCTAssertEqual(run.runID, SaveFixtures.runID)
        XCTAssertEqual(run.seed, SaveFixtures.seed)
        XCTAssertEqual(run.hero.dice.first?.origin, .heirloom)
        XCTAssertEqual(run.turn, 3)
        XCTAssertTrue(runNotes.contains(.migrated(from: 1, to: RunState.currentSchemaVersion)), "\(runNotes)")
        XCTAssertFalse(runNotes.contains { if case .unknownID = $0 { return true }; return false }, "\(runNotes)")
        // v1 → v2 adds empty v2 fields and keeps everything else.
        XCTAssertEqual(run.counters.resources, .zero)
        XCTAssertEqual(run.hero.statGainsMilli, [:])

        // The frozen v2 fixture migrates to v3 (F5-05, SV-26).
        let (run2, run2Envelope, run2Notes) = try m.decode(RunState.self, data: try fixture("run_v2"), database: db)
        XCTAssertEqual(run2Envelope.schemaVersion, 2)
        XCTAssertTrue(run2Notes.contains(.migrated(from: 2, to: 3)), "\(run2Notes)")
        XCTAssertEqual(run2.runID, SaveFixtures.runID)

        let (profile, _, _) = try m.decode(ProfileState.self, data: try fixture("profile_v1"), database: db)
        XCTAssertEqual(profile.profileID, SaveFixtures.profileID)
        XCTAssertEqual(profile.activeRunID, SaveFixtures.runID)
        XCTAssertEqual(profile.embers, 40)

        let (settings, _, _) = try m.decode(Settings.self, data: try fixture("settings_v1"))
        XCTAssertEqual(settings.language, .nl)

        // The fixtures are exactly what the generator writes, apart from the hashes of content that may have changed.
        // A frozen fixture (F4-80) is pinned by its bytes instead: its recipe follows the current balance and may give
        // another file after a balance change (O-16, F5-141: the boss fight of run_v2 ends at another seed).
        for (name, data) in try SaveFixtures.files(appVersion: "0.2.0") {
            if let pinned = SaveFixtures.frozen[name] {
                XCTAssertEqual(SHA256.hex(try fixture(String(name.dropLast(5)))), pinned, name)
                continue
            }
            func stripped(_ d: Data) throws -> String {
                var v = try JSONValue.parse(d)
                for key in ["contentHash", "sha256"] { v[key] = nil }
                for key in ["contentHash", "balanceHash"] { v["payload"]?[key] = nil }
                if name.hasPrefix("profile") { v["payload"]?["unlocks"] = nil } // grows as content becomes ready
                return v.canonicalString()
            }
            XCTAssertEqual(try stripped(data), try stripped(try fixture(String(name.dropLast(5)))), name)
        }
    }

    // MARK: SV-07

    func test_SV_07_deprecatedIDsRemapped() throws {
        // A copy of the real packs with one deprecated entry.
        let packs = dir.appendingPathComponent("packs")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: try PackLoader.bundledPacksURL, to: packs)
        try Data(#"{"entries":[{"old":"die.old_bone","replacement":"die.bone","since":"0.3.0"}]}"#.utf8)
            .write(to: packs.appendingPathComponent("deprecated.json"))
        let db = try PackLoader.load(profile: .expanded, from: packs).database

        var payload = try JSONValue.encode(try makeRun())
        guard case .array(var dice)? = payload["hero"]?["dice"] else { return XCTFail() }
        dice[0]["defID"] = "die.old_bone"
        dice[1]["defID"] = "die.vanished"
        payload["hero"]?["dice"] = .array(dice)
        payload["counters"]?["resources"]?["statStepsThisFloor"] = ["die.old_bone": 2]
        let envelope = SaveEnvelope(kind: .run, schemaVersion: 2, appVersion: "0.2", contentHash: "old", savedAt: "x", payload: payload)

        // The remapper keeps an unknown ID and reports it, it never drops one …
        let (mapped, mapNotes) = IDRemapper(database: db).remap(payload)
        XCTAssertEqual(mapped["hero"]?["dice"]?.arrayValue?[1]["defID"], "die.vanished", "unknown IDs are kept, never dropped")
        XCTAssertTrue(mapNotes.contains(.unknownID("die.vanished")))
        // … but a run that still refers to it does not fit this content (step 9.2): incompatible, never played on.
        let data = envelope.data
        XCTAssertThrowsError(try manager().decode(RunState.self, data: data, database: db)) {
            XCTAssertTrue("\($0)".contains("hero die d2: unknown content ID die.vanished"), "\($0)")
        }
        // Without the unknown ID the deprecated one is remapped and the run loads.
        var known = payload
        dice[1]["defID"] = "die.bone"
        known["hero"]?["dice"] = .array(dice)
        let knownEnvelope = SaveEnvelope(kind: .run, schemaVersion: 2, appVersion: "0.2", contentHash: "old", savedAt: "x", payload: known)
        let (run, _, notes) = try manager().decode(RunState.self, data: knownEnvelope.data, database: db)
        XCTAssertEqual(run.hero.dice[0].defID, "die.bone")
        XCTAssertEqual(run.counters.resources.statStepsThisFloor, ["die.bone": 2], "object keys are mapped too")
        XCTAssertTrue(notes.contains(.remappedID(old: "die.old_bone", new: "die.bone")))
        XCTAssertTrue(notes.contains(.contentHashChanged(saved: "old", current: db.contentHash)))
        XCTAssertEqual(notes.filter { $0 == .remappedID(old: "die.old_bone", new: "die.bone") }.count, 1, "logged once")

        // An effect path (`ScheduledEffect.path`, e.g. `pet.ability`) is not an ID: kept and not reported (step 7).
        let remapped = IDRemapper(database: db).remap(["scheduled": [["path": "pet.ability", "source": ["id": "pet.grave_hound"]]]])
        XCTAssertEqual(remapped.0["scheduled"]?.arrayValue?.first?["path"], "pet.ability")
        XCTAssertEqual(remapped.1, [])
    }

    // MARK: SV-08

    func test_SV_08_missingOrEmptyGivesNewProfile() throws {
        let db = try PackLoader.load(profile: .expanded).database
        let m = manager()
        XCTAssertNil(try m.load(ProfileState.self, from: "profile.json"))
        guard case .created(let fresh, let notes) = try m.loadOrCreateProfile(profileID: SaveSchemaTests.profileID, database: db) else { return XCTFail() }
        XCTAssertEqual(fresh, ProfileState.new(profileID: SaveSchemaTests.profileID, database: db))
        XCTAssertEqual(notes, [])

        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data().write(to: m.url("profile.json"))
        guard case .created(_, let notes2) = try m.loadOrCreateProfile(profileID: SaveSchemaTests.profileID, database: db) else { return XCTFail() }
        XCTAssertEqual(notes2.count, 1, "the empty file is quarantined, not silently deleted")
        XCTAssertEqual(try quarantined().count, 1)

        try m.save(fresh, as: "profile.json")
        guard case .loaded(let loaded) = try m.loadOrCreateProfile(profileID: UUID(), database: db) else { return XCTFail() }
        XCTAssertEqual(loaded.document, fresh)
    }

    // MARK: SV-12

    func test_SV_12_missingExtensionsLoadAsDefault() throws {
        var payload = try JSONValue.encode(try makeRun())
        payload["extensions"] = nil
        let envelope = SaveEnvelope(kind: .run, schemaVersion: 2, appVersion: "0.2", contentHash: nil, savedAt: "x", payload: payload)
        XCTAssertEqual(try manager().decode(RunState.self, data: envelope.data).0.extensions, [:])

        // Unknown blobs from a module this build does not know are kept as they are.
        payload["extensions"] = ["ext.future": ["level": 3]]
        let withBlob = SaveEnvelope(kind: .run, schemaVersion: 2, appVersion: "0.2", contentHash: nil, savedAt: "x", payload: payload)
        XCTAssertEqual(try manager().decode(RunState.self, data: withBlob.data).0.extensions, ["ext.future": ["level": 3]])
    }

    // MARK: Envelope

    func test_envelopeRejectsForeignFiles() throws {
        let m = manager()
        XCTAssertThrowsError(try SaveEnvelope.parse(Data(#"{"format":"other"}"#.utf8))) {
            XCTAssertEqual($0 as? SaveEnvelope.ParseError, .notACinderdiceSave)
        }
        XCTAssertThrowsError(try SaveEnvelope.parse(Data("[1,2".utf8))) {
            guard case .notJSON? = $0 as? SaveEnvelope.ParseError else { return XCTFail("\($0)") }
        }
        let settings = Settings.defaults(balance: try BalanceConfig.load(profile: .expanded))
        try m.save(settings, as: "settings.json")
        XCTAssertThrowsError(try m.decode(RunState.self, data: try Data(contentsOf: m.url("settings.json")))) {
            XCTAssertEqual($0 as? SaveManager.Error, .wrongKind(file: "<data>", expected: .run, found: .settings))
        }
        // The checksum covers the canonical payload, so re-formatting the file keeps it valid.
        let text = try String(contentsOf: m.url("settings.json"), encoding: .utf8)
        let pretty = Data(text.replacingOccurrences(of: ",", with: ",\n  ").replacingOccurrences(of: "{", with: "{ ").utf8)
        XCTAssertEqual(try m.decode(Settings.self, data: pretty).0, settings)
    }
}
