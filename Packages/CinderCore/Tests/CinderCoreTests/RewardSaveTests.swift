import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.4-5: savegame v3 with `pendingReward` and the phase `reward` (F5-31, F5-34). SV-30 (persistence,
/// invariants, content checks, manipulation), with SV-25 (fingerprint) and SV-26 (migration) extended in
/// `SaveV2FrozenTests` and `RunManagerTests`. Everything is written in temporary directories only.
final class RewardSaveTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }
    let saveName = "active_run.json"

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-reward-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func bundled(_ path: String) throws -> Data {
        try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/\(path)", withExtension: nil), path))
    }

    /// A run in phase `reward` with a reward drawn by the RewardGenerator: gear and two die options (both drops).
    func rewardRun(seed: UInt64 = 0x54_0501) throws -> RunState {
        var run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        let generator = RewardGenerator(database: db, balance: balance)
        var reward: RewardGenerator.CombatReward
        repeat {
            run.floor = run.floor % 10 + 1
            reward = try XCTUnwrap(try generator.generate(encounter: .normal, &run))
        } while reward.gear == nil || reward.dieOptions.isEmpty
        run.phase = .reward
        run.pendingReward = PendingReward(gear: reward.gear, dieOptions: reward.dieOptions)
        XCTAssertEqual(run.invariantViolations() + run.contentViolations(database: db, balance: balance), [])
        return run
    }

    func violations(_ run: RunState) -> [String] {
        run.invariantViolations() + run.contentViolations(database: db, balance: balance)
    }

    // MARK: Round trip and canonical JSON

    /// A pending reward survives saving and loading exactly; load → save gives the same bytes; loading draws and
    /// computes nothing (every RNG stream and every value as saved, F5-34).
    func test_SV_30_aPendingRewardRoundTripsByteForByte() throws {
        for seed: UInt64 in [0x54_0501, 0x54_0502, 0x54_0503] {
            let run = try rewardRun(seed: seed)
            let m = manager("s\(seed)")
            try m.save(run, as: saveName)
            let bytes = try Data(contentsOf: m.url(saveName))
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance))
            XCTAssertEqual(loaded.document, run)
            XCTAssertEqual(loaded.document.rng, run.rng, "loading draws nothing")
            XCTAssertEqual(loaded.notes, [], "same content and balance: no note")
            try m.save(loaded.document, as: saveName)
            XCTAssertEqual(try Data(contentsOf: m.url(saveName)), bytes, "load → save gives the same bytes")
            // Taking it into a RunManager changes nothing either; the gear choice comes first (5.4-6, F5-43).
            let (resumed, _) = try XCTUnwrap(try RunManager.resume(from: m, database: db, balance: balance))
            XCTAssertEqual(resumed.run, run)
            XCTAssertEqual(resumed.legalActions(), [.equipGear, .discardGear])
        }
    }

    /// Absent optional fields stay absent in the canonical JSON: no `pendingReward` outside phase `reward`, no `gear`
    /// without a gear offer, no `dieOptions` without die options. No gold is ever stored in the reward (F5-31).
    func test_SV_30_canonicalJSONLeavesAbsentFieldsOut() throws {
        let run = try rewardRun()
        let full = try JSONValue.encode(run)
        XCTAssertEqual(Set(try XCTUnwrap(full["pendingReward"]?.objectValue).keys), ["gear", "dieOptions"], "no gold in the reward")

        var none = run
        none.phase = .awaitingRoll; none.pendingReward = nil
        XCTAssertNil(try JSONValue.encode(none)["pendingReward"])
        XCTAssertFalse(try JSONValue.encode(none).canonicalString().contains("pendingReward"))

        var gearOnly = run
        gearOnly.pendingReward!.dieOptions = nil
        XCTAssertEqual(Set(try XCTUnwrap(try JSONValue.encode(gearOnly)["pendingReward"]?.objectValue).keys), ["gear"])
        var diceOnly = run
        diceOnly.pendingReward!.gear = nil
        XCTAssertEqual(Set(try XCTUnwrap(try JSONValue.encode(diceOnly)["pendingReward"]?.objectValue).keys), ["dieOptions"])
        for r in [gearOnly, diceOnly] {
            XCTAssertEqual(violations(r), [])
            XCTAssertEqual(try JSONValue.encode(r).decode(RunState.self), r)
        }

        // The die options keep their draw order (never sorted), and encoding is deterministic.
        var reversed = run
        reversed.pendingReward!.dieOptions!.reverse()
        XCTAssertEqual(try JSONValue.encode(reversed).decode(RunState.self).pendingReward?.dieOptions, run.pendingReward!.dieOptions!.reversed())
        XCTAssertEqual(try JSONValue.encode(run).canonicalString(), try JSONValue.encode(run).canonicalString())
    }

    // MARK: Balance and content changes (F5-34)

    /// A changed BalanceConfig never recomputes or refuses a saved reward: the values stay as saved and the only
    /// effect is the existing note.
    func test_SV_30_aBalanceChangeKeepsTheSavedValues() throws {
        let run = try rewardRun()
        let m = manager()
        try m.save(run, as: saveName)
        let changed = try balance.with { s in
            for key in s.gear.base.keys.sorted() { s.gear.base[key]! *= 2 }
            s.gear.growthPerFloor *= 2
            s.drops.normalGearChance = 0.5
            s.drops.normalDieChance = 0.5
        }
        XCTAssertNotEqual(changed.hash, balance.hash)
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: changed))
        XCTAssertEqual(loaded.document, run, "nothing recomputed")
        XCTAssertEqual(loaded.document.pendingReward, run.pendingReward)
        XCTAssertEqual(loaded.notes, [.balanceHashChanged(saved: balance.hash, current: changed.hash)])
        XCTAssertEqual(loaded.source, .primary)
    }

    /// A changed content hash only gives its note, as long as every offered record is still ready.
    func test_SV_30_aContentHashChangeKeepsTheSavedValues() throws {
        var run = try rewardRun()
        run.contentHash = String(repeating: "0", count: 64)
        let m = manager()
        try m.save(run, as: saveName)
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance))
        XCTAssertEqual(loaded.document, run)
        XCTAssertEqual(loaded.notes, [.contentHashChanged(saved: run.contentHash, current: db.contentHash)])
    }

    /// The bundled packs copied to `packs`, with `ids` set to stub: content that changed after the save.
    func packs(stubbing ids: Set<String>) throws -> ContentDatabase {
        let packs = dir.appendingPathComponent("packs-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: try PackLoader.bundledPacksURL, to: packs)
        var changed = Set<String>()
        for pack in ["core", "expansion"] {
            for file in ["die.json", "gearBase.json"] {
                let url = packs.appendingPathComponent(pack).appendingPathComponent(file)
                guard FileManager.default.fileExists(atPath: url.path) else { continue }
                guard case .array(var records) = try JSONValue.parse(try Data(contentsOf: url)) else { return try XCTUnwrap(nil) }
                for i in records.indices {
                    if let id = records[i]["id"]?.stringValue, ids.contains(id) { records[i]["status"] = "stub"; changed.insert(id) }
                }
                try Data(JSONValue.array(records).canonicalString().utf8).write(to: url)
            }
        }
        XCTAssertEqual(changed, ids)
        return try PackLoader.load(profile: .expanded, from: packs).database
    }

    /// A reward that offers a record that is no longer ready is incompatible (P-1, F5-34 K2): the file stays, a copy
    /// with the reason goes to `corrupt/`, nothing is removed, replaced or repaired.
    func test_SV_30_anOfferedRecordThatIsNoLongerReadyIsIncompatible() throws {
        let run = try rewardRun()
        let gearID = run.pendingReward!.gear!.defID.rawValue, dieID = run.pendingReward!.dieOptions![0].rawValue
        for (label, ids, reason) in [("gear", [gearID], "reward gear: \(gearID) is not ready"),
                                     ("die", [dieID], "reward die option: \(dieID) is not ready")] {
            let changed = try packs(stubbing: Set(ids))
            let m = manager(label)
            try m.save(run, as: saveName)
            let before = try Data(contentsOf: m.url(saveName))
            XCTAssertThrowsError(try m.load(RunState.self, from: saveName, database: changed, balance: balance)) { error in
                guard case .incompatible(_, let reasons, let copies)? = error as? SaveManager.Error else { return XCTFail("\(error)") }
                XCTAssertTrue(reasons.contains { $0.contains(reason) }, "\(label): \(reasons)")
                XCTAssertFalse(copies.isEmpty)
            }
            XCTAssertEqual(try Data(contentsOf: m.url(saveName)), before, "\(label): the file is kept as it was")
            // The same save with the original content still loads unchanged.
            XCTAssertEqual(try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance)).document, run)
        }
    }

    // MARK: Invariants and content checks

    func test_SV_30_invariantsOfThePendingReward() throws {
        let ok = try rewardRun()
        let cases: [(String, (inout RunState) -> Void, String)] = [
            ("phase without reward", { $0.pendingReward = nil }, "phase reward without a pending reward"),
            ("reward outside its phase", { $0.phase = .awaitingRoll }, "phase awaitingRoll with a pending reward"),
            ("empty reward", { $0.pendingReward = PendingReward() }, "without gear or die options"),
            ("empty options", { $0.pendingReward!.dieOptions = [] }, "empty list of die options"),
            ("three options", { $0.pendingReward!.dieOptions = ["die.bone", "die.iron", "die.mirror"] }, "3 die options > 2"),
            ("repeated option", { $0.pendingReward!.dieOptions = ["die.bone", "die.bone"] }, "repeated die option"),
            ("repeated stat", { $0.pendingReward!.gear!.lines += [$0.pendingReward!.gear!.lines[0]] }, "names a stat twice"),
            ("zero line", { $0.pendingReward!.gear!.lines[0].amountMilli = 0 }, "is not positive"),
            ("negative line", { $0.pendingReward!.gear!.lines[0].amountMilli = -1200 }, "is not positive"),
            ("repeated affix", { $0.pendingReward!.gear!.affixes = ["affix.a", "affix.a"] }, "repeated affix"),
            ("reward during a fight", { $0.phase = .combat }, "phase combat with a pending reward"),
        ]
        for (label, change, expected) in cases {
            var bad = ok
            change(&bad)
            let v = bad.invariantViolations()
            XCTAssertTrue(v.contains { $0.contains(expected) }, "\(label): \(v)")
        }
    }

    func test_SV_30_contentChecksOfThePendingReward() throws {
        let ok = try rewardRun()
        var core = ok
        core.ruleset.flags.remove(.elements)
        let cases: [(String, RunState, (inout RunState) -> Void, String)] = [
            ("unknown gear", ok, { $0.pendingReward!.gear!.defID = "gearBase.nothing" }, "unknown content ID gearBase.nothing"),
            ("stub gear base", ok, { $0.pendingReward!.gear!.defID = "gearBase.gone" }, "unknown content ID gearBase.gone"),   // no gear base is a stub since F6-2 (Torenschild, Kliefschild ready)
            ("not a gear base", ok, { $0.pendingReward!.gear!.defID = "die.bone" }, "die.bone is a die"),
            ("mythic gear", ok, { $0.pendingReward!.gear!.rarity = .mythic }, "rarity mythic cannot drop"),
            ("unknown stat", ok, { $0.pendingReward!.gear!.lines[0].stat = "luck" }, "unknown stat 'luck'"),
            ("primary not first", ok, { r in
                r.pendingReward!.gear = GearInstance(defID: "gearBase.spear", rarity: .uncommon,
                                                     lines: [GearLine(stat: "atk", amountMilli: 1000), GearLine(stat: "speed", amountMilli: 1000)])
            }, "does not start with its primary stat speed"),
            ("unknown affix", ok, { $0.pendingReward!.gear!.affixes = ["affix.nothing"] }, "affix: unknown content ID affix.nothing"),
            ("unknown die", ok, { $0.pendingReward!.dieOptions = ["die.nothing"] }, "unknown content ID die.nothing"),
            ("not a die", ok, { $0.pendingReward!.dieOptions = ["gearBase.spear"] }, "gearBase.spear is a gearBase"),
            ("enemy die", ok, { $0.pendingReward!.dieOptions = ["die.enemy.chain"] }, "die.enemy.chain is not a hero die"),
            ("system die", ok, { $0.pendingReward!.dieOptions = ["die.system.fate"] }, "die.system.fate is not a hero die"),
            ("ruleset", core, { $0.pendingReward!.dieOptions = ["die.ember"] }, "die.ember is not allowed by the ruleset"),
        ]
        for (label, base, change, expected) in cases {
            var bad = base
            change(&bad)
            let v = bad.contentViolations(database: db, balance: balance)
            XCTAssertTrue(v.contains { $0.contains(expected) }, "\(label): \(v)")
        }
        // The checks need no BalanceConfig (F5-34: nothing is recomputed); without one they say the same.
        var unknown = ok
        unknown.pendingReward!.dieOptions = ["die.nothing"]
        XCTAssertEqual(unknown.contentViolations(database: db, balance: nil).filter { $0.contains("reward") },
                       unknown.contentViolations(database: db, balance: balance).filter { $0.contains("reward") })
        XCTAssertEqual(ok.contentViolations(database: db, balance: nil), [])
    }

    // MARK: Manipulation of the save file

    /// A byte changed in the reward without a matching checksum is corrupt (SV-03: moved to `corrupt/`); a reward
    /// changed with a valid checksum is caught by the invariants or the content checks (P-1). Neither is loaded.
    func test_SV_30_aManipulatedRewardIsRejected() throws {
        let run = try rewardRun()
        let option = run.pendingReward!.dieOptions![0].rawValue

        // 1. Changed bytes, old checksum.
        let m = manager("bytes")
        try m.save(run, as: saveName)
        let data = try Data(contentsOf: m.url(saveName))
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains(option))
        try Data(text.replacingOccurrences(of: option, with: "die.crown").utf8).write(to: m.url(saveName))
        XCTAssertThrowsError(try m.load(RunState.self, from: saveName, database: db, balance: balance)) { error in
            guard case .unreadable? = error as? SaveManager.Error else { return XCTFail("\(error)") }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: m.url(saveName).path), "a corrupt file goes to corrupt/")

        // 2. Changed values with a valid checksum: the good backup is loaded, the bad primary is kept and copied.
        let changes: [(String, (inout JSONValue) -> Void, String)] = [
            ("negative line", { $0["pendingReward"]?["gear"]?["lines"] = [["stat": "atk", "amountMilli": -5000]] }, "is not positive"),
            ("third option", { $0["pendingReward"]?["dieOptions"] = ["die.bone", "die.iron", "die.mirror"] }, "die options > 2"),
            ("not ready option", { $0["pendingReward"]?["dieOptions"] = ["die.enemy.chain"] }, "not a hero die"),
            ("phase without reward", { $0["pendingReward"] = nil }, "without a pending reward"),
            ("mythic gear", { $0["pendingReward"]?["gear"]?["rarity"] = "mythic" }, "cannot drop"),
        ]
        for (label, change, reason) in changes {
            let m = manager(label.replacingOccurrences(of: " ", with: "-"))
            try m.save(run, as: saveName)
            try m.save(run, as: saveName)   // primary and backup
            var payload = try JSONValue.encode(run)
            change(&payload)
            let bad = SaveEnvelope(kind: .run, schemaVersion: RunState.currentSchemaVersion, appVersion: "test",
                                   contentHash: run.contentHash, savedAt: SaveManager.timestamp(SaveFixtures.savedAt), payload: payload)
            try bad.data.write(to: m.url(saveName))
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance), label)
            XCTAssertEqual(loaded.source, .backup, label)
            XCTAssertEqual(loaded.document, run, "\(label): the backup is loaded as saved")
            let incompatible = loaded.notes.compactMap { n -> String? in if case .incompatible(_, let r, _) = n { return r }; return nil }
            XCTAssertEqual(incompatible.count, 1, "\(label): \(loaded.notes)")
            XCTAssertTrue(incompatible.allSatisfy { $0.contains(reason) }, "\(label): \(incompatible)")
            XCTAssertEqual(try Data(contentsOf: m.url(saveName)), bad.data, "\(label): the bad primary is kept")
        }
    }

    /// F5-55 (1): an unknown key anywhere in `pendingReward` makes the save incompatible (P-1); it is never ignored
    /// or dropped. The good backup is loaded, the bad primary is kept and copied to `corrupt/` with the reason.
    func test_SV_30_anUnknownKeyInTheRewardIsIncompatible() throws {
        let run = try rewardRun()
        let cases: [(String, (inout JSONValue) -> Void)] = [
            ("gold", { $0["pendingReward"]?["gold"] = 999 }),
            ("gear.bonus", { $0["pendingReward"]?["gear"]?["bonus"] = true }),
            ("gear.lines[0].crit", { p in
                guard case .array(var lines)? = p["pendingReward"]?["gear"]?["lines"] else { return }
                lines[0]["crit"] = 1
                p["pendingReward"]?["gear"]?["lines"] = .array(lines)
            }),
        ]
        for (path, change) in cases {
            var payload = try JSONValue.encode(run)
            change(&payload)
            XCTAssertThrowsError(try payload.decode(RunState.self), path) { XCTAssertTrue("\($0)".contains("unknown keys in pendingReward: \(path)"), "\($0)") }
            let m = manager(path.replacingOccurrences(of: "[", with: "_").replacingOccurrences(of: "]", with: "_"))
            try m.save(run, as: saveName)
            try m.save(run, as: saveName)   // primary and backup
            let bad = SaveEnvelope(kind: .run, schemaVersion: RunState.currentSchemaVersion, appVersion: "test", contentHash: run.contentHash,
                                   savedAt: SaveManager.timestamp(SaveFixtures.savedAt), payload: payload)
            try bad.data.write(to: m.url(saveName))
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance), path)
            XCTAssertEqual(loaded.source, .backup, path)
            XCTAssertEqual(loaded.document, run, path)
            let incompatible = loaded.notes.compactMap { n -> String? in if case .incompatible(_, let r, _) = n { return r }; return nil }
            XCTAssertTrue(incompatible.contains { $0.contains("unknown keys in pendingReward: \(path)") }, "\(path): \(incompatible)")
            XCTAssertEqual(try Data(contentsOf: m.url(saveName)), bad.data, "\(path): the bad primary is kept as it was")
            XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: m.quarantineDirectory.path).isEmpty, path)
        }
    }

    /// The allowed keys are exactly the keys a full reward is saved with (so a new field cannot be refused by mistake),
    /// and `null` stays absent as with the synthesized decoding.
    func test_SV_30_theAllowedKeysAreTheSavedKeys() throws {
        let run = try rewardRun()
        let reward = try JSONValue.encode(run.pendingReward!)
        XCTAssertEqual(Set(try XCTUnwrap(reward.objectValue).keys), PendingReward.keys)
        XCTAssertEqual(Set(try XCTUnwrap(reward["gear"]?.objectValue).keys), PendingReward.gearKeys)
        XCTAssertEqual(Set(try XCTUnwrap(reward["gear"]?["lines"]?.arrayValue?.first?.objectValue).keys), PendingReward.lineKeys)
        var payload = try JSONValue.encode(run)
        payload["pendingReward"]?["dieOptions"] = .null
        var gearOnly = run
        gearOnly.pendingReward!.dieOptions = nil
        XCTAssertEqual(try payload.decode(RunState.self), gearOnly)
        var notAnObject = try JSONValue.encode(run)
        notAnObject["pendingReward"] = ["die.bone"]
        XCTAssertThrowsError(try notAnObject.decode(RunState.self))
    }

    /// F5-55 (1) holds for `pendingReward` only: the other load rules are unchanged, so an unknown key elsewhere in the
    /// save (the run itself, a hero gear piece) is still decoded as before.
    func test_SV_30_unknownKeysOutsideTheRewardKeepTheirRules() throws {
        var run = try rewardRun()
        run.hero.gear["weapon"] = GearInstance(defID: "gearBase.spear", rarity: .common, lines: [GearLine(stat: "speed", amountMilli: 1000)])
        var payload = try JSONValue.encode(run)
        payload["somethingNew"] = 1
        payload["hero"]?["gear"]?["weapon"]?["bonus"] = true
        XCTAssertEqual(try payload.decode(RunState.self), run)
    }

    // MARK: F5-55 (2) — no legendary gear before Fase 7

    func test_SV_30_legendaryGearIsRefused() throws {
        let ok = try rewardRun()
        for rarity in [Rarity.common, .uncommon, .rare] {
            var r = ok
            r.pendingReward!.gear!.rarity = rarity
            XCTAssertEqual(violations(r), [], "\(rarity)")
        }
        var legendary = ok
        legendary.pendingReward!.gear!.rarity = .legendary
        let expected = "reward gear rarity legendary cannot be offered before Fase 7 (F5-41)"
        XCTAssertEqual(legendary.invariantViolations(), [])
        XCTAssertTrue(legendary.contentViolations(database: db, balance: balance).contains(expected))
        XCTAssertTrue(legendary.contentViolations(database: db, balance: nil).contains(expected), "no BalanceConfig needed")
        // Through the save: the backup is loaded, the legendary primary is kept (P-1).
        let m = manager("legendary")
        try m.save(ok, as: saveName)
        try m.save(ok, as: saveName)
        let bad = SaveEnvelope(kind: .run, schemaVersion: RunState.currentSchemaVersion, appVersion: "test", contentHash: ok.contentHash,
                               savedAt: SaveManager.timestamp(SaveFixtures.savedAt), payload: try JSONValue.encode(legendary))
        try bad.data.write(to: m.url(saveName))
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance))
        XCTAssertEqual(loaded.source, .backup)
        XCTAssertEqual(loaded.document, ok)
        XCTAssertTrue(loaded.notes.contains { if case .incompatible(_, let r, _) = $0 { return r.contains(expected) }; return false })
        // A legendary piece the hero already wears is not part of the reward and keeps its rules.
        var worn = ok
        worn.hero.gear["weapon"] = GearInstance(defID: "gearBase.spear", rarity: .legendary, lines: [GearLine(stat: "speed", amountMilli: 1000)])
        XCTAssertFalse(worn.contentViolations(database: db, balance: balance).contains { $0.contains("legendary") })
    }

    // MARK: SV-26 — the golden migration stays byte-identical

    /// Pinned at step 5.4-5: `run_v2_migrated_v3.json` is not changed by the new optional field (absent after the
    /// migration), and the migration still gives exactly these bytes.
    static let migratedV3SHA256 = "66931d73c9d35156213bd0f687704ea05ba07d0a12bc58a3ca6a38c0da140d11"

    func test_SV_26_theGoldenMigrationIsByteIdentical() throws {
        let golden = try bundled("saves/run_v2_migrated_v3.json")
        XCTAssertEqual(SHA256.hex(golden), Self.migratedV3SHA256)
        let v2 = try SaveEnvelope.parse(try bundled("saves/run_v2.json")).payload
        let migrated = try MigrationRegistry.production.migrate(v2, kind: .run, from: 2, to: 3)
        XCTAssertEqual(Data((migrated.canonicalString() + "\n").utf8), golden)
        XCTAssertNil(migrated["pendingReward"], "the migration sets nothing")
        let run = try migrated.decode(RunState.self)
        XCTAssertNil(run.pendingReward)
        XCTAssertEqual(try JSONValue.encode(run).canonicalString(), migrated.canonicalString(), "absent stays absent")
    }
}
