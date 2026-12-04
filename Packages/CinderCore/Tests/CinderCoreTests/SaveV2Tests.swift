import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 2: savegame v2, the v1 → v2 migration and the persistence hardening P-1..P-3
/// (SV-18..24, PT-10, UT-JSON-05; TEST_STRATEGY §8, PHASE4_PLAN §5).
final class SaveV2Tests: XCTestCase {
    var dir: URL!
    static let fixedDate = Date(timeIntervalSince1970: 1_796_126_400) // 2026-12-01T12:00:00Z

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-v2-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ migrations: MigrationRegistry = .production, date: Date = SaveV2Tests.fixedDate) -> SaveManager {
        SaveManager(directory: dir, appVersion: "test", migrations: migrations, clock: { date })
    }

    func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/saves/\(name)", withExtension: "json")))
    }

    func files() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted() }
    func quarantined() -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("corrupt").path).sorted()) ?? []
    }

    func combatRun(hp: Int = 90) throws -> RunState {
        var run = try SaveSchemaTests.fullRun()
        run.hero.hp = hp
        run.combat = SaveSchemaTests.fullCombat(heroHP: hp)
        run.phase = .combat
        return run
    }

    /// Writes a checksum-valid envelope with this payload, bypassing `save` (so invariants are not involved).
    func writeEnvelope(_ payload: JSONValue, version: Int = RunState.currentSchemaVersion, savedAt: String = "2026-12-01T12:00:00Z",
                       as name: String) throws {
        let e = SaveEnvelope(kind: .run, schemaVersion: version, appVersion: "test", contentHash: nil, savedAt: savedAt, payload: payload)
        try e.data.write(to: dir.appendingPathComponent(name))
    }

    // MARK: SV-18

    func test_SV_18_combatStateRoundTripIsByteIdentical() throws {
        let run = try combatRun()
        XCTAssertEqual(run.invariantViolations(), [])
        let m = manager()
        try m.save(run, as: "a.json")
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: "a.json"))
        XCTAssertEqual(loaded.document, run)
        XCTAssertEqual(loaded.document.combat, run.combat)
        try m.save(loaded.document, as: "b.json")
        XCTAssertEqual(try Data(contentsOf: m.url("a.json")), try Data(contentsOf: m.url("b.json")))

        // Every cursor form survives; an unknown one does not decode.
        for cursor: CombatCursor in [.roundStart(1), .roundStart(7), .decision(.potion), .decision(.afterRoll), .ended(.victory), .ended(.defeat), .ended(.fled)] {
            XCTAssertEqual(try JSONValue.encode(cursor).decode(CombatCursor.self), cursor)
        }
        XCTAssertEqual(try JSONValue.encode(CombatCursor.roundStart(3)).canonicalString(), #"{"at":"roundStart","round":3}"#)
        XCTAssertThrowsError(try JSONValue.parse(#"{"at":"midRoll"}"#).decode(CombatCursor.self))
    }

    // MARK: SV-19

    /// The migrated v1 fixture, without the envelope.
    func migratedV1() throws -> JSONValue {
        let envelope = try SaveEnvelope.parse(try fixture("run_v1"))
        return try MigrationRegistry.production.migrate(envelope.payload, kind: .run, from: 1, to: 2)
    }

    func test_SV_19_goldenMigrationV1ToV2() throws {
        let migrated = try migratedV1()
        // Golden: written once with CINDER_WRITE_GOLDEN=1; a change here is a change of the released migration.
        let goldenURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/saves/run_v1_migrated_v2.json")
        if ProcessInfo.processInfo.environment["CINDER_WRITE_GOLDEN"] == "1" {
            try Data((migrated.canonicalString() + "\n").utf8).write(to: goldenURL)
        }
        let golden = try JSONValue.parse(try fixture("run_v1_migrated_v2"))
        XCTAssertEqual(migrated.canonicalString(), golden.canonicalString())

        // Pure: the same input gives the same output.
        XCTAssertEqual(try migratedV1(), migrated)

        // The result is a valid v2 RunState: taken on to the current schema (v2 → v3 adds fields only, SV-26) it passes
        // every invariant.
        XCTAssertEqual(migrated["schemaVersion"], 2)
        let run = try MigrationRegistry.production.migrate(migrated, kind: .run, from: 2, to: RunState.currentSchemaVersion)
            .decode(RunState.self)
        XCTAssertEqual(run.invariantViolations(), [])

        // No v1 field disappears without being listed in v1ToV2Changes.
        let v1 = try SaveEnvelope.parse(try fixture("run_v1")).payload
        let listed = Set(RunMigrations.v1ToV2Changes.map(\.path))
        func paths(_ v: JSONValue, _ prefix: String) -> [String] {
            guard let o = v.objectValue else { return [prefix] }
            if o.isEmpty { return [prefix] }
            return o.flatMap { k, c in paths(c, prefix.isEmpty ? k : prefix + "." + k) }
        }
        func lookup(_ v: JSONValue, _ path: String) -> JSONValue? {
            path.split(separator: ".").reduce(Optional(v)) { $0?[String($1)] }
        }
        for path in paths(v1, "") where lookup(migrated, path) == nil {
            XCTAssertTrue(listed.contains { path == $0 || path.hasPrefix($0 + ".") }, "v1 field \(path) vanished unmentioned")
        }
    }

    func test_SV_19_v1CombatAndMalformedCountersAreRejected() throws {
        var v1 = try SaveEnvelope.parse(try fixture("run_v1")).payload
        v1["counters"]?["perFloor"] = ["event.shrine": 2]
        v1["counters"]?["perRun"] = ["relic.x": 1]
        let migrated = try MigrationRegistry.production.migrate(v1, kind: .run, from: 1, to: 2)
        XCTAssertEqual(migrated["budget"]?["counts"], ["perFloor|event.shrine": 2, "perRun|relic.x": 1])
        XCTAssertNil(migrated["counters"]?["perFloor"])

        var withCombat = v1
        withCombat["combat"] = ["encounter": "elite", "enemyID": "enemy.x", "enemyHP": 3]
        XCTAssertThrowsError(try MigrationRegistry.production.migrate(withCombat, kind: .run, from: 1, to: 2)) {
            guard case .stepFailed(.run, 1, let reason)? = $0 as? MigrationRegistry.Error else { return XCTFail("\($0)") }
            XCTAssertTrue(reason.contains("combat"), reason)
        }
        var bad = v1
        bad["counters"]?["perRun"] = ["relic.x": "many"]
        XCTAssertThrowsError(try MigrationRegistry.production.migrate(bad, kind: .run, from: 1, to: 2))
    }

    // MARK: SV-20

    func test_SV_20_crashAtEveryStepWithV1Primary() throws {
        let v1Data = try fixture("run_v1")
        let old = try manager().decode(RunState.self, data: v1Data).0
        var new = try combatRun(hp: old.hero.hp + 7)
        new.runID = old.runID

        for step in SaveManager.WriteStep.allCases {
            try? FileManager.default.removeItem(at: dir)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try v1Data.write(to: dir.appendingPathComponent("active_run.json"))
            var m = manager()
            m.faultInjection = { if $0 == step { throw CocoaError(.fileWriteUnknown) } }
            XCTAssertThrowsError(try m.save(new, as: "active_run.json"), "\(step)")
            let loaded = try XCTUnwrap(try manager().load(RunState.self, from: "active_run.json"), "\(step)")
            if loaded.document == new {
                XCTAssertFalse(loaded.notes.contains(.migrated(from: 1, to: RunState.currentSchemaVersion)), "\(step)")
            } else {
                XCTAssertEqual(loaded.document, old, "\(step): neither the old nor the new state")
                XCTAssertTrue(loaded.notes.contains(.migrated(from: 1, to: RunState.currentSchemaVersion)), "\(step)")
            }
            XCTAssertEqual(quarantined(), [], "\(step): nothing was broken")
        }
    }

    /// P-2: the directory is flushed after the last rename, as the final step.
    func test_P2_writeStepOrder() throws {
        final class Recorder: @unchecked Sendable {
            private let lock = NSLock()
            private var steps: [SaveManager.WriteStep] = []
            func add(_ s: SaveManager.WriteStep) { lock.lock(); steps.append(s); lock.unlock() }
            func take() -> [SaveManager.WriteStep] { lock.lock(); defer { steps = []; lock.unlock() }; return steps }
        }
        let seen = Recorder()
        var m = manager()
        m.faultInjection = { seen.add($0) }
        let run = try SaveSchemaTests.fullRun()
        try m.save(run, as: "a.json")
        XCTAssertEqual(seen.take(), [.wroteTemporary, .movedTemporaryToPrimary, .syncedDirectory])
        try m.save(run, as: "a.json")
        XCTAssertEqual(seen.take(), [.wroteTemporary, .movedPreviousToBackup, .movedTemporaryToPrimary, .syncedDirectory])
        XCTAssertEqual(SaveManager.WriteStep.allCases.last, .syncedDirectory)
    }

    // MARK: SV-21

    func test_SV_21_brokenMigrationCopiesInsteadOfMoving() throws {
        struct Boom: Error {}
        let broken = MigrationRegistry([SaveMigration(kind: .run, from: 1) { _ in throw Boom() }])
        let v1Data = try fixture("run_v1")
        try v1Data.write(to: dir.appendingPathComponent("active_run.json"))

        XCTAssertThrowsError(try manager(broken).load(RunState.self, from: "active_run.json")) {
            guard case .incompatible(let file, _, let copies)? = $0 as? SaveManager.Error else { return XCTFail("\($0)") }
            XCTAssertEqual(file, "active_run.json")
            XCTAssertEqual(copies.count, 1)
        }
        // The original stays where it was, untouched; the copy and its reason are in corrupt/.
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("active_run.json")), v1Data)
        let q = quarantined()
        XCTAssertEqual(q.count, 2, "\(q)")
        let reasonFile = try XCTUnwrap(q.first { $0.hasSuffix(".reason.txt") })
        let reason = try String(contentsOf: dir.appendingPathComponent("corrupt/" + reasonFile), encoding: .utf8)
        XCTAssertTrue(reason.contains("migration run v1 → v2 failed"), reason)

        // With a v2 backup the load falls back to it and says why.
        let backup = try combatRun()
        try writeEnvelope(try JSONValue.encode(backup), as: "active_run.json.bak")
        let fallback = try XCTUnwrap(try manager(broken).load(RunState.self, from: "active_run.json"))
        XCTAssertEqual(fallback.source, .backup)
        XCTAssertEqual(fallback.document, backup)
        XCTAssertTrue(fallback.notes.contains { if case .incompatible(file: "active_run.json", _, _) = $0 { return true }; return false })

        // After the fix (the production chain) the same file loads.
        let fixed = try XCTUnwrap(try manager().load(RunState.self, from: "active_run.json"))
        XCTAssertEqual(fixed.source, .primary)
        XCTAssertEqual(fixed.notes.first, .migrated(from: 1, to: RunState.currentSchemaVersion))
    }

    // MARK: SV-22

    func test_SV_22_combatInvariantViolationsFallBackToBackup() throws {
        let good = try combatRun()
        let m = manager()
        try m.save(good, as: "active_run.json")
        try m.save(good, as: "active_run.json")
        let base = try JSONValue.encode(good)

        var overHP = base; overHP["combat"]?["enemy"]?["hp"] = 999
        var heroOverHP = base; heroOverHP["hero"]?["hp"] = 9999
        var negShield = base; negShield["combat"]?["hero"]?["shield"] = -1
        var badCursor = base; badCursor["combat"]?["cursor"] = ["at": "midRoll"]
        var cursorMismatch = base; cursorMismatch["combat"]?["cursor"] = ["at": "roundStart", "round": 9]
        var noDice = base; noDice["combat"]?["enemy"]?["dice"] = []
        var negBudget = base; negBudget["budget"]?["counts"] = ["perFloor|x|0": -1]
        let cases: [(String, JSONValue, String)] = [
            ("enemy HP > max", overHP, "enemy"), ("hero HP > max", heroOverHP, "hero HP"), ("shield < 0", negShield, "shield"),
            ("unknown cursor", badCursor, "midRoll"), ("cursor ≠ round", cursorMismatch, "cursor"),
            ("enemy without dice", noDice, "dice"), ("negative budget", negBudget, "budget"),
        ]
        for (label, payload, expected) in cases {
            try writeEnvelope(payload, as: "active_run.json")
            let loaded = try XCTUnwrap(try manager().load(RunState.self, from: "active_run.json"), label)
            XCTAssertEqual(loaded.source, .backup, label)
            XCTAssertEqual(loaded.document, good, label)
            let note = loaded.notes.first { if case .incompatible = $0 { return true }; return false }
            guard case .incompatible(_, let reason, _)? = note else { XCTFail("\(label): \(loaded.notes)"); continue }
            XCTAssertTrue(reason.contains(expected), "\(label): \(reason)")
        }
    }

    // MARK: SV-23

    func test_SV_23_balanceHashChangeIsNotedNotRefused() throws {
        let run = try SaveSchemaTests.fullRun()
        let m = manager()
        try m.save(run, as: "active_run.json")
        let expanded = try BalanceConfig.load(profile: .expanded)
        XCTAssertEqual(run.balanceHash, expanded.hash)
        let same = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json", balance: expanded))
        XCTAssertFalse(same.notes.contains { if case .balanceHashChanged = $0 { return true }; return false })

        let core = try BalanceConfig.load(profile: .core)
        XCTAssertNotEqual(core.hash, expanded.hash)
        let changed = try XCTUnwrap(try m.load(RunState.self, from: "active_run.json", balance: core))
        XCTAssertEqual(changed.source, .primary)
        XCTAssertEqual(changed.document, run)
        XCTAssertTrue(changed.notes.contains(.balanceHashChanged(saved: expanded.hash, current: core.hash)))
    }

    // MARK: SV-24

    func test_SV_24_temporaryRecovery() throws {
        let a = try combatRun(hp: 50), b = try combatRun(hp: 60), c = try combatRun(hp: 70)
        try manager().save(a, as: "s.json")
        try manager().save(b, as: "s.json") // primary b, .bak a
        try writeEnvelope(try JSONValue.encode(c), savedAt: "2026-12-01T12:05:00Z", as: "s.json.tmp")

        // Truncated primary + newer .tmp → .tmp is loaded and promoted; the truncated file is quarantined.
        let primary = dir.appendingPathComponent("s.json")
        let bytes = try Data(contentsOf: primary)
        try bytes.prefix(bytes.count / 2).write(to: primary)
        let loaded = try XCTUnwrap(try manager().load(RunState.self, from: "s.json"))
        XCTAssertEqual(loaded.source, .temporary)
        XCTAssertEqual(loaded.document, c)
        XCTAssertTrue(loaded.notes.contains(.recoveredTemporary))
        XCTAssertTrue(loaded.notes.contains { if case .quarantined(file: "s.json", _) = $0 { return true }; return false })
        XCTAssertEqual(try files(), ["corrupt", "s.json", "s.json.bak"])
        XCTAssertEqual(try XCTUnwrap(try manager().load(RunState.self, from: "s.json")).document, c)

        // Empty primary + unusable .tmp → .bak (still a: the promotion did not touch it), and the .tmp is deleted.
        try Data().write(to: primary)
        try Data("{\"format\":\"cinderdice\"".utf8).write(to: dir.appendingPathComponent("s.json.tmp"))
        let fallback = try XCTUnwrap(try manager().load(RunState.self, from: "s.json"))
        XCTAssertEqual(fallback.source, .backup)
        XCTAssertEqual(fallback.document, a)
        XCTAssertTrue(fallback.notes.contains { if case .discardedTemporary = $0 { return true }; return false })
        XCTAssertFalse(try files().contains("s.json.tmp"))

        // Missing primary + .tmp older than .bak → the .bak wins.
        XCTAssertFalse(FileManager.default.fileExists(atPath: primary.path), "the empty primary was quarantined")
        try writeEnvelope(try JSONValue.encode(c), savedAt: "2026-11-30T00:00:00Z", as: "s.json.tmp")
        let older = try XCTUnwrap(try manager().load(RunState.self, from: "s.json"))
        XCTAssertEqual(older.source, .backup)
        XCTAssertEqual(older.document, a)

        // An intact primary that this version cannot read leaves a .tmp alone (no guessing which is newer).
        try writeEnvelope(["schemaVersion": 2, "nonsense": true], as: "s.json")
        try writeEnvelope(try JSONValue.encode(c), savedAt: "2026-12-02T00:00:00Z", as: "s.json.tmp")
        let kept = try XCTUnwrap(try manager().load(RunState.self, from: "s.json"))
        XCTAssertEqual(kept.source, .backup)
        XCTAssertTrue(try files().contains("s.json.tmp"))
    }

    // MARK: PT-10

    func test_PT_10_randomV1StatesMigrate() throws {
        let base = try SaveEnvelope.parse(try fixture("run_v1")).payload
        var rng = SplitMix(seed: 0xC1DE_2002)
        let keys = ["event.shrine", "relic.twin_coin", "die.bone", "bless.anvil|0", "x"]
        for i in 0..<300 {
            var v1 = base
            v1["hero"]?["hp"] = .int(Int64(rng.next(in: 0...400)))
            v1["hero"]?["gold"] = .int(Int64(rng.next(in: 0...5000)))
            v1["turn"] = .int(Int64(rng.next(in: 0...200)))
            v1["counters"]?["pendingEmbers"] = .int(Int64(rng.next(in: 0...99)))
            var expected: [String: JSONValue] = [:]
            for scope in ["perFloor", "perRun"] {
                var o: [String: JSONValue] = [:]
                for key in keys where rng.next(in: 0...2) == 0 {
                    let n = JSONValue.int(Int64(rng.next(in: 0...9)))
                    o[key] = n; expected["\(scope)|\(key)"] = n
                }
                v1["counters"]?[scope] = .object(o)
            }
            if rng.next(in: 0...1) == 0 {
                v1["hero"]?["gear"] = ["weapon": ["defID": "gear.rusted_blade", "rarity": "rare", "affixes": []]]
            }
            let envelope = SaveEnvelope(kind: .run, schemaVersion: 1, appVersion: "0.2", contentHash: nil, savedAt: "x", payload: v1)
            let (run, _, notes) = try manager().decode(RunState.self, data: envelope.data)
            XCTAssertEqual(notes, [.migrated(from: 1, to: RunState.currentSchemaVersion)], "case \(i)")
            XCTAssertEqual(run.invariantViolations(), [], "case \(i)")
            XCTAssertEqual(run.budget.counts, expected.mapValues { $0.intValue! }, "case \(i)")
            XCTAssertEqual(run.counters.resources, .zero)
            XCTAssertTrue(run.hero.gear.values.allSatisfy { $0.lines.isEmpty })
            // And it saves and reloads in the current schema without notes.
            let resaved = SaveEnvelope(kind: .run, schemaVersion: RunState.currentSchemaVersion, appVersion: "t", contentHash: nil, savedAt: "x",
                                       payload: try JSONValue.encode(run))
            XCTAssertEqual(try manager().decode(RunState.self, data: resaved.data).0, run)
        }
    }

    // MARK: UT-JSON-05

    func test_UT_JSON_05_doublesAndFixedPoint() throws {
        struct Box: Codable, Equatable { var v: Double }
        let values: [Double] = [0, 1, -1, 0.1, 0.2, 0.3, 1.0 / 3, 2.0 / 3, 1e-7, 123_456.789, 1.5, 0.055, -0.0025,
                                1e15, 1e16, 5e300, .ulpOfOne, .leastNonzeroMagnitude, .greatestFiniteMagnitude]
        for value in values {
            let text = try JSONValue.encode(Box(v: value)).canonicalString()
            let back = try JSONValue.parse(text).decode(Box.self)
            XCTAssertEqual(back.v.bitPattern, value.bitPattern == (-0.0).bitPattern ? back.v.bitPattern : value.bitPattern, text)
            XCTAssertEqual(back.v, value, text)
        }
        // The canonical text is fixed (the same on Linux and macOS).
        let golden: [(Double, String)] = [(0.1, "0.1"), (1.0 / 3, "0.3333333333333333"), (1.5, "1.5"), (1, "1.0"),
                                          (1e-7, "1e-07"), (123_456.789, "123456.789"), (1e16, "1e+16"), (-0.0025, "-0.0025")]
        for (value, text) in golden {
            XCTAssertEqual(JSONValue.double(value).canonicalString(), text)
        }
        // Fixed point (R-2): half away from zero, exact back to the thousandth.
        XCTAssertEqual(Milli.from(0.0545), 55)
        XCTAssertEqual(Milli.from(-0.0025), -3)
        XCTAssertEqual(Milli.from(0.055), 55)
        XCTAssertEqual(Milli.from(1.5), 1500)
        XCTAssertEqual(Milli.toDouble(1500), 1.5)
        for m in [-5000, -1, 0, 1, 54, 999, 1001, 123_456] { XCTAssertEqual(Milli.from(Milli.toDouble(m)), m) }
    }
}

/// A tiny deterministic generator for property tests (independent of the game RNG).
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func next(in range: ClosedRange<Int>) -> Int {
        range.lowerBound + Int(next() % UInt64(range.count))
    }
}
