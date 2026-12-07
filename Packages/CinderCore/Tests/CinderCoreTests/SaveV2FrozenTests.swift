import Foundation
import XCTest
@testable import CinderCore

/// Step 9.5b (F4-80): savegame v2 is frozen.
/// - SV-06: every save fixture is pinned by its SHA-256 in `SaveFixtures.frozen` and keeps those bytes; the generator
///   never overwrites a frozen fixture, not even with `--force` (user decision 2).
/// - SV-25: the schema fingerprint of RunState v2 (every field path with its JSON kinds, from a run with every field
///   filled) equals `Fixtures/schema/run_v2_fields.txt`. A renamed, removed, retyped or added field changes it; an
///   added optional field with a safe default is allowed within v2, but only with a deliberate update of the file and
///   a DECISION_LOG entry (user decision 1). Everything is written in temporary directories only.
/// Since step 5.2 (F5-05, F5-14): `run_v2_fields.txt` itself is pinned and stays as it is; the current schema v3 has its
/// own fingerprint `run_v3_fields.txt`, which may only grow (additive) until v3 is frozen in step 5.11, and which holds
/// every line of v2 plus only the fields the migration v2 → v3 lists.
final class SaveV2FrozenTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-frozen-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func bundled(_ path: String) throws -> Data {
        try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/\(path)", withExtension: nil), path))
    }

    /// The committed fixtures (the source tree, not the bundle copy).
    var source: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/saves") }

    /// A copy of every committed fixture in a fresh temporary directory.
    func copyOfTheFixtures() throws -> URL {
        let folder = dir.appendingPathComponent("saves-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in SaveFixtures.frozen.keys { try bundled("saves/\(name)").write(to: folder.appendingPathComponent(name)) }
        return folder
    }

    func hashes(_ folder: URL) throws -> [String: String] {
        var out: [String: String] = [:]
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
            out[name] = SHA256.hex(try Data(contentsOf: folder.appendingPathComponent(name)))
        }
        return out
    }

    // MARK: SV-06: pinned bytes

    /// Every fixture is frozen and byte-identical to its pin, in the source tree and in the test bundle; no fixture
    /// exists without a pin.
    func test_SV_06_everyFixtureKeepsItsPinnedBytes() throws {
        // The frozen ones plus the golden migration v2 → v3 (SV-26; pinned when v3 is frozen in step 5.11, F5-14).
        var committed = try hashes(source)
        XCTAssertNotNil(committed.removeValue(forKey: "run_v2_migrated_v3.json"))
        XCTAssertEqual(committed, SaveFixtures.frozen, "the committed fixtures are exactly the frozen ones")
        for (name, pinned) in SaveFixtures.frozen {
            XCTAssertEqual(SHA256.hex(try bundled("saves/\(name)")), pinned, name)
        }
        XCTAssertEqual(Set(SaveFixtures.frozen.keys), ["run_v1.json", "run_v1_migrated_v2.json", "run_v2.json", "profile_v1.json", "settings_v1.json"])
    }

    // MARK: SV-06: the generator refuses frozen fixtures

    /// `make-fixtures` with `--force` naming every fixture changes no byte: every frozen file is kept and the force
    /// is reported as refused.
    func test_SV_06_makeFixturesRefusesFrozenFilesEvenWithForce() throws {
        let folder = try copyOfTheFixtures()
        let before = try hashes(folder)
        let generated = try SaveFixtures.files()
        let outcomes = try SaveFixtures.write(generated, to: folder, force: Set(SaveFixtures.frozen.keys))
        XCTAssertEqual(try hashes(folder), before, "no frozen byte changed")
        XCTAssertEqual(outcomes.count, generated.count)
        for o in outcomes {
            switch o {
            case .unchanged, .frozen: break
            default: XCTFail("a frozen fixture was touched or reported wrongly: \(o)")
            }
            if case .frozen(_, _, let forced) = o { XCTAssertTrue(forced, "the refused --force is reported") }
        }
        // profile_v1.json differs from today's recipe (the content grew): exactly the case --force used to overwrite.
        XCTAssertTrue(outcomes.contains { if case .frozen("profile_v1.json", _, true) = $0 { return true }; return false }, "\(outcomes)")
    }

    /// A frozen fixture with other bytes is reported and left alone; a missing one is restored only with exactly its
    /// pinned bytes, otherwise reported and not written.
    func test_SV_06_aChangedOrMissingFrozenFixtureIsReportedNotWritten() throws {
        let folder = try copyOfTheFixtures()
        let tampered = Data("{}".utf8)
        try tampered.write(to: folder.appendingPathComponent("settings_v1.json"))
        try FileManager.default.removeItem(at: folder.appendingPathComponent("profile_v1.json"))
        try FileManager.default.removeItem(at: folder.appendingPathComponent("run_v2.json"))
        let outcomes = try SaveFixtures.write(try SaveFixtures.files(), to: folder, force: Set(SaveFixtures.frozen.keys))
        XCTAssertTrue(outcomes.contains(.frozenChanged("settings_v1.json", actual: SHA256.hex(tampered), pinned: SaveFixtures.frozen["settings_v1.json"]!)))
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("settings_v1.json")), tampered, "a changed frozen file is not overwritten")
        XCTAssertTrue(outcomes.contains { if case .frozenMissing("profile_v1.json", _, _) = $0 { return true }; return false }, "\(outcomes)")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("profile_v1.json").path))
        // run_v2.json: the recipe gives its pinned bytes while content and balance are unchanged, so it is restored;
        // after a content change (step 5.3: ready tiles) it is reported as missing and not written.
        let restored = folder.appendingPathComponent("run_v2.json")
        let wasRestored = outcomes.contains(.wrote("run_v2.json", sha: SaveFixtures.frozen["run_v2.json"]!))
        XCTAssertEqual(outcomes.filter(\.isError).count, wasRestored ? 2 : 3, "\(outcomes)")
        if wasRestored {
            XCTAssertEqual(SHA256.hex(try Data(contentsOf: restored)), SaveFixtures.frozen["run_v2.json"])
        } else {
            XCTAssertTrue(outcomes.contains { if case .frozenMissing("run_v2.json", _, _) = $0 { return true }; return false }, "\(outcomes)")
            XCTAssertFalse(FileManager.default.fileExists(atPath: restored.path))
        }
    }

    /// Files that are not frozen keep the old rule: written when missing, kept when different, replaced only when
    /// `--force` names them.
    func test_aFileThatIsNotFrozenKeepsTheForceRule() throws {
        let folder = dir.appendingPathComponent("other")
        let a = Data("a".utf8), b = Data("b".utf8)
        XCTAssertEqual(try SaveFixtures.write([("extra.json", a)], to: folder, force: []), [.wrote("extra.json", sha: SHA256.hex(a))])
        XCTAssertEqual(try SaveFixtures.write([("extra.json", b)], to: folder, force: []), [.kept("extra.json", old: SHA256.hex(a), new: SHA256.hex(b))])
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("extra.json")), a)
        XCTAssertEqual(try SaveFixtures.write([("extra.json", b)], to: folder, force: ["extra.json"]), [.overwrote("extra.json", old: SHA256.hex(a), new: SHA256.hex(b))])
    }

    // MARK: SV-25: schema fingerprint

    func committedFingerprint(_ version: Int) throws -> [String] {
        String(decoding: try bundled("schema/run_v\(version)_fields.txt"), as: UTF8.self).split(separator: "\n").map(String.init)
            .filter { !$0.hasPrefix("#") && !$0.isEmpty }
    }

    /// The v2 fingerprint is frozen byte for byte (F4-80, F5-05).
    static let runV2FieldsSHA256 = "c84cbda9fcd7badd511fe40ff8451f926ac56c1661fb41c0b9b5ca61d513ac6d"

    /// The v3 fingerprint holds the whole v2 fingerprint; what it adds belongs to a field the migration v2 → v3 lists.
    func test_SV_25_theV2FingerprintIsFrozenAndV3OnlyAddsListedFields() throws {
        XCTAssertEqual(SHA256.hex(try bundled("schema/run_v2_fields.txt")), Self.runV2FieldsSHA256)
        let v2 = Set(try committedFingerprint(2)), v3 = Set(try committedFingerprint(3))
        XCTAssertEqual(v2.subtracting(v3).sorted(), [], "v3 removes or retypes nothing of v2")
        let listed = RunMigrations.v2ToV3Changes.map(\.path)
        let added = v3.subtracting(v2).sorted()
        XCTAssertFalse(added.isEmpty)
        for line in added {
            let path = String(line.prefix { $0 != ":" })
            XCTAssertTrue(listed.contains { path == $0 || path.hasPrefix($0 + ".") || path.hasPrefix($0 + "[") },   // `curses[]` (5.6-3)
                          "\(line) is not listed in v2ToV3Changes")
        }
    }

    func test_SV_25_theSchemaFingerprintOfRunStateV3IsCommitted() throws {
        // The fixture loaded as after a restart, with every exception filled too (SaveV2FreezeTests.filled).
        try bundled("saves/run_v2.json").write(to: dir.appendingPathComponent("active_run.json"))
        let loaded = try XCTUnwrap(try SaveManager(directory: dir, appVersion: "test").load(
            RunState.self, from: "active_run.json", database: try PackLoader.load(profile: .expanded).database,
            balance: try BalanceConfig.load(profile: .expanded)))
        let run = SaveV2FreezeTests.filled(loaded.document)
        XCTAssertEqual(try FieldCoverage.report(run).unused, [:], "every field is filled")
        // `extensions` is free-form JSON by design (TECH §9): only the field itself belongs to the schema.
        let actual = try FieldCoverage.fingerprint(run, opaque: ["extensions"])
        let expected = try committedFingerprint(RunState.currentSchemaVersion)
        let (removed, added) = FieldCoverage.diff(expected: expected, actual: actual)
        if !removed.isEmpty || !added.isEmpty {
            let out = dir.deletingLastPathComponent().appendingPathComponent("run_v3_fields.actual.txt")
            try (actual.joined(separator: "\n") + "\n").write(to: out, atomically: true, encoding: .utf8)
            XCTFail("""
            The RunState v3 schema changed (SV-25, F5-14).
            Removed or changed: \(removed)
            Added or changed: \(added)
            Until step 5.11 v3 may only grow: an added field with its v2 → v3 migration entry (v2ToV3Changes). Review
            \(out.path), copy its lines into Fixtures/schema/run_v3_fields.txt and register the change in DECISION_LOG.
            Removing, renaming or retyping a field is not allowed (run_v2_fields.txt stays frozen).
            """)
        }
        // Every line names a kind: no field is seen without a value.
        for line in actual { XCTAssertFalse(line.hasSuffix(": "), line) }
        XCTAssertGreaterThan(actual.count, 100)
    }

    /// The fingerprint sees a renamed, a removed, a retyped and an added field (the four changes the freeze must catch).
    func test_SV_25_aRenamedRemovedRetypedOrAddedFieldChangesTheFingerprint() throws {
        struct Inner: Codable { var hp: Int; var tags: [String] }
        struct Base: Codable { var round: Int; var name: String; var inner: Inner; var map: [String: Int] }
        struct Renamed: Codable { var turn: Int; var name: String; var inner: Inner; var map: [String: Int] }
        struct Removed: Codable { var round: Int; var inner: Inner; var map: [String: Int] }
        struct Retyped: Codable { var round: String; var name: String; var inner: Inner; var map: [String: Int] }
        struct InnerRenamed: Codable { var health: Int; var tags: [String] }
        struct Deep: Codable { var round: Int; var name: String; var inner: InnerRenamed; var map: [String: Int] }
        struct Added: Codable { var round: Int; var name: String; var inner: Inner; var map: [String: Int]; var extra: Int? = nil }
        let inner = Inner(hp: 3, tags: ["a"]), map = ["k": 1]
        let base = try FieldCoverage.fingerprint(Base(round: 1, name: "x", inner: inner, map: map))
        XCTAssertEqual(base, ["inner: object", "inner.hp: int", "inner.tags: array", "inner.tags[]: string", "map: map", "map{}: int", "name: string", "round: int"])
        func diff<T: Encodable>(_ v: T) throws -> (removed: [String], added: [String]) { FieldCoverage.diff(expected: base, actual: try FieldCoverage.fingerprint(v)) }
        let renamed = try diff(Renamed(turn: 1, name: "x", inner: inner, map: map))
        XCTAssertEqual(renamed.removed, ["round: int"]); XCTAssertEqual(renamed.added, ["turn: int"])
        let removed = try diff(Removed(round: 1, inner: inner, map: map))
        XCTAssertEqual(removed.removed, ["name: string"]); XCTAssertEqual(removed.added, [])
        let retyped = try diff(Retyped(round: "1", name: "x", inner: inner, map: map))
        XCTAssertEqual(retyped.removed, ["round: int"]); XCTAssertEqual(retyped.added, ["round: string"])
        let deep = try diff(Deep(round: 1, name: "x", inner: InnerRenamed(health: 3, tags: ["a"]), map: map))
        XCTAssertEqual(deep.removed, ["inner.hp: int"]); XCTAssertEqual(deep.added, ["inner.health: int"])
        // An added optional field shows up too (also while nil), so even an allowed addition is a deliberate update.
        let added = try diff(Added(round: 1, name: "x", inner: inner, map: map))
        XCTAssertEqual(added.removed, []); XCTAssertEqual(added.added, ["extra: "])
    }
}
