import Foundation
import XCTest
@testable import CinderCore

/// Content loading and validation of the real packs.
final class ContentPackTests: XCTestCase {
    static func catalogIDs() throws -> Set<ContentID> {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/catalog_ids", withExtension: "txt"))
        let text = try String(contentsOf: url, encoding: .utf8)
        return Set(text.split(whereSeparator: \.isNewline).map { ContentID(String($0)) })
    }

    /// CV-01..12, 14 on all packs: no loader or validator errors.
    func test_CV_allPacksValid() throws {
        let result = try PackLoader.load(profile: .lab)
        XCTAssertEqual(result.diagnostics.errors, [], result.diagnostics.errors.map(\.description).joined(separator: "\n"))
        let diags = ContentValidator(result.database).validate()
        XCTAssertEqual(diags.errors, [], diags.errors.map(\.description).joined(separator: "\n"))
    }

    /// CV-12 / D36: every one of the 391 catalog IDs (387 + the four enemies of F6-7) has a record, and no record is missing from the catalog.
    func test_CV_12_catalogIDsPreserved() throws {
        let expected = try Self.catalogIDs()
        XCTAssertEqual(expected.count, 391)
        let db = try PackLoader.load(profile: .lab).database
        XCTAssertEqual(db.definitions.count, 391)
        XCTAssertEqual(ContentValidator(db).compare(withExpected: expected), [])
    }

    /// Profiles load exactly their packs (TECH §4.1).
    func test_profilesLoadTheirPacks() throws {
        let core = try PackLoader.load(profile: .core).database
        let expanded = try PackLoader.load(profile: .expanded).database
        let lab = try PackLoader.load(profile: .lab).database
        XCTAssertEqual(Set(core.definitions.values.map(\.pack)), [.core])
        XCTAssertEqual(Set(expanded.definitions.values.map(\.pack)), [.core, .expansion])
        XCTAssertEqual(lab.definitions.count, 391)
        XCTAssertEqual(core.definitions.count + expanded.definitions.values.filter { $0.pack == .expansion }.count
                       + lab.definitions.values.filter { $0.pack == .lab }.count, 391)
        XCTAssertNil(core["boss.sixless_king"], "expansion content must not load in the core profile")
        XCTAssertNotNil(expanded["boss.sixless_king"])
        XCTAssertNil(expanded["lab.endless"])
        // A core-only database must also validate on its own (no references into other packs).
        XCTAssertEqual(ContentValidator(core).validate().errors, [])
    }

    /// The content hash is deterministic and changes with the loaded content.
    func test_contentHashStable() throws {
        let a = try PackLoader.load(profile: .expanded).database.contentHash
        let b = try PackLoader.load(profile: .expanded).database.contentHash
        let c = try PackLoader.load(profile: .core).database.contentHash
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
        XCTAssertEqual(a.count, 64)
    }

    /// The Fase 2 ready subset (Stage 1, Bone Die, three enemies) is fully specified; Fase 4 step 1 adds the fourth
    /// Stage 1 enemy and the combat reference set (CombatSchemaTests).
    func test_readySubset() throws {
        let db = try PackLoader.load(profile: .core).database
        let bone = try XCTUnwrap(db["die.bone"]?.dieData)
        XCTAssertEqual(bone.faces.map(\.value), [1, 2, 3, 4, 5, 6])
        XCTAssertEqual(bone.contexts, .both)
        XCTAssertEqual(db.text(try XCTUnwrap(db["die.bone"]?.name), .nl), "Benen Steen")
        XCTAssertEqual(db.text(try XCTUnwrap(db["die.bone"]?.name), .en), "Bone Die")
        let pool = db.enemyPool(of: "stage.gravefields").map(\.id)
        XCTAssertEqual(pool, ["enemy.ash_wraith", "enemy.chain_knight", "enemy.cleaver_knight", "enemy.grave_crawler", "enemy.mourning_wolf"],
                       "Kliefridder since F6-7")
        XCTAssertEqual(db["enemy.chain_knight"]?.enemyData?.stats.def, 4)
        XCTAssertEqual(db.ready(.stage).map(\.id), ["stage.drowned_abbey", "stage.gravefields", "stage.star_crater"], "Stage 2–3 since step 5.10 (F5-127)")
        XCTAssertEqual(db.ready(.relic).count, 16, "the five relics of the Fase 4 reference set (F4-5) + Tweelingmunt and Zevenster (issue #54, F5-136) + 9 in Fase 6 (F6-1, F6-2)")
        XCTAssertEqual(db.counts.ready, 144, "10 from Fase 2 + 23 core dice, faces and Slagrites (Fase 3) + 29 (Fase 4 step 1) + 5 tiles (Fase 5 step 5.3) + 8 gear bases (step 5.4-2) + 2 shop tiles (step 5.5-5) + 12 events and 2 event tiles (step 5.6-4) + 3 minigame tiles (step 5.7, F5-99) + Schaduw Groeit (step 5.8, F5-126) + 8 enemies, 2 stages and 9 blessings (step 5.10, F5-127) + 5 blessings and 2 talismans (issue #54, F5-136) + Fase 6 (F6-1..F6-7): 9 relics, 7 uniques, Kaarsmot, Torenschild and Kliefschild, 4 enemies")
        XCTAssertEqual(db.ready(.tile).map(\.id), ["tile.blessing_shrine", "tile.blood_path", "tile.builder_field", "tile.crucible",
                                                    "tile.doom", "tile.fortune_wheel", "tile.gamblers_crypt", "tile.gate",
                                                    "tile.night_market", "tile.omen", "tile.quiet_road", "tile.shop"])
    }

    /// Every stub has at least a Dutch name or description taken over from the catalog.
    func test_stubsHaveDutchText() throws {
        let db = try PackLoader.load(profile: .lab).database
        for def in db.definitions.values where !def.isReady {
            let name = def.name.flatMap { db.text($0, .nl) }
            let desc = def.description.flatMap { db.text($0, .nl) }
            XCTAssert(name != nil || desc != nil, "\(def.id)")
        }
    }
}

/// Every validator rule must catch a deliberately broken fixture (DEVELOPMENT_ROADMAP Fase 2 acceptance).
final class ContentValidatorRuleTests: XCTestCase {
    var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-packs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try write("tags.json", #"{"tags":["atk","risk","combo"],"resonanceTags":["combo"]}"#)
        try write("deprecated.json", #"{"entries":[]}"#)
        for pack in PackID.allCases { try FileManager.default.createDirectory(at: root.appendingPathComponent("\(pack.rawValue)/loc"), withIntermediateDirectories: true) }
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    func write(_ path: String, _ text: String) throws {
        try Data(text.utf8).write(to: root.appendingPathComponent(path))
    }

    /// Writes records plus EN/NL loc for every `loc:` key they mention, then loads and validates.
    func run(_ files: [String: String], loc: Bool = true, profile: RulesetProfile = .lab) throws -> [ContentDiagnostic] {
        var keys: [String: Set<String>] = [:]
        for (path, text) in files {
            try write(path, text)
            let pack = String(path.split(separator: "/")[0])
            for m in text.matches(of: /"loc:([a-z0-9_.A-Z]+)"/) { keys[pack, default: []].insert(String(m.1)) }
        }
        if loc {
            for (pack, ks) in keys {
                let obj = "{" + ks.sorted().map { "\"\($0)\":\"text {x}\"".replacingOccurrences(of: " {x}", with: "") }.joined(separator: ",") + "}"
                try write("\(pack)/loc/en.json", obj)
                try write("\(pack)/loc/nl.json", obj)
            }
        }
        let result = try PackLoader.load(packs: profile.packs, profile: profile, from: root)
        return result.diagnostics + ContentValidator(result.database).validate()
    }

    static let bone = #"{"id":"die.bone","pack":"core","status":"ready","origin":"X","name":"loc:die.bone.name","description":"loc:die.bone.desc","rarity":"common","tags":[],"balance":{"price":25},"die":{"faces":[{"value":1},{"value":2},{"value":3},{"value":4},{"value":5},{"value":6}],"contexts":"both","rerollable":true,"slotCost":1,"identity":{"role":"loc:r","advantage":"loc:a","drawback":"loc:d"}}}"#

    func ready(_ id: String, pack: String = "core", extra: String = "") -> String {
        #"{"id":"\#(id)","pack":"\#(pack)","status":"ready","origin":"X","name":"loc:\#(id).name","description":"loc:\#(id).desc","tags":[]\#(extra)}"#
    }

    func rules(_ d: [ContentDiagnostic]) -> Set<String> { Set(d.errors.map(\.rule)) }

    func test_baselineFixtureIsValid() throws {
        let d = try run(["core/die.json": "[\(Self.bone)]"])
        XCTAssertEqual(d.errorsBesidesCV19, [])
    }

    func test_CV_01_duplicateMalformedAndWrongFile() throws {
        let d = try run([
            "core/die.json": "[\(Self.bone)]",
            "expansion/die.json": "[\(Self.bone.replacingOccurrences(of: #""pack":"core""#, with: #""pack":"expansion""#))]",
            "core/tile.json": "[\(ready("tile.Bad"))]",
            "core/bless.json": "[\(ready("tile.gate"))]",
        ])
        XCTAssertEqual(d.errors.filter { $0.rule == "CV-01" }.count, 3, d.map(\.description).joined(separator: "\n"))
    }

    func test_CV_02_unknownReference() throws {
        let stage = ready("stage.test", extra: #","stage":{"order":1,"boss":"boss.nobody"}"#)
        XCTAssertTrue(rules(try run(["core/stage.json": "[\(stage)]"])).contains("CV-02"))
    }

    func test_CV_03_requiredAndUnknownFields() throws {
        let missing = #"{"id":"tile.a","pack":"core","status":"ready","name":"loc:tile.a.name","tags":[]}"#
        let unknown = ready("tile.b", extra: #","colour":"red""#)
        let badPack = ready("tile.c", pack: "expansion")
        let d = try run(["core/tile.json": "[\(missing),\(unknown),\(badPack)]"])
        let messages = d.errors.filter { $0.rule == "CV-03" }.map(\.message).joined(separator: "|")
        XCTAssert(messages.contains("missing 'origin'"), messages)
        XCTAssert(messages.contains("missing 'description'"), messages)
        XCTAssert(messages.contains("unknown field 'colour'"), messages)
        XCTAssert(messages.contains("'pack' is 'expansion'"), messages)
    }

    func test_CV_04_closedVocabulary() throws {
        let effects = #","effects":[{"trigger":"onSneeze","effect":{"statAdd":{"stat":"atk","amount":1}}},{"trigger":"passive","effect":{"explode":1}},{"trigger":"passive","effect":{"statAdd":{"stat":"luck","amount":1}}},{"trigger":"passive","condition":{"moonIsFull":true},"effect":{"heal":1}}]"#
        let d = try run(["core/bless.json": "[\(ready("bless.x", extra: #","rarity":"common""# + effects))]"])
        XCTAssertEqual(d.errors.filter { $0.rule == "CV-04" }.count, 4, d.map(\.description).joined(separator: "\n"))
    }

    func test_CV_05_placeholders() throws {
        let effects = #","rarity":"common","balance":{"unused":3},"effects":[{"trigger":"passive","effect":{"statAdd":{"stat":"atk","amount":"{atkBonus}"}}}]"#
        let d = try run(["core/bless.json": "[\(ready("bless.x", extra: effects))]"])
        XCTAssertTrue(d.errors.contains { $0.rule == "CV-05" && $0.message.contains("{atkBonus}") })
        XCTAssertTrue(d.warnings.contains { $0.rule == "CV-05" && $0.message.contains("unused") })
    }

    func test_CV_06_expansionVocabularyNeedsFlagOrFallback() throws {
        let noFlag = ready("bless.a", pack: "expansion", extra: #","rarity":"common","effects":[{"trigger":"passive","effect":{"gainEmber":1}}]"#)
        let noFallback = ready("bless.b", pack: "expansion", extra: #","rarity":"common","effects":[{"trigger":"passive","requires":["emberRerolls"],"effect":{"gainEmber":1}}]"#)
        let ok = ready("bless.c", pack: "expansion", extra: #","rarity":"common","effects":[{"trigger":"passive","requires":["emberRerolls"],"effect":{"gainEmber":1},"fallback":{"gainGold":10}}]"#)
        let unknownFlag = ready("bless.d", pack: "expansion", extra: #","rarity":"common","requires":["timeTravel"]"#)
        let d = try run(["expansion/bless.json": "[\(noFlag),\(noFallback),\(ok),\(unknownFlag)]"])
        let ids = Set(d.errors.filter { $0.rule == "CV-06" }.compactMap(\.id))
        XCTAssertEqual(ids, ["bless.a", "bless.b", "bless.d"], d.map(\.description).joined(separator: "\n"))
    }

    func test_CV_07_packDirection() throws {
        let coreWithFlag = ready("bless.a", extra: #","rarity":"common","requires":["elements"]"#)
        let expBoss = ready("boss.exp_boss", pack: "expansion")
        let coreStage = ready("stage.s", extra: #","stage":{"order":1,"boss":"boss.exp_boss"}"#)
        let labInCore = ready("lab.thing")
        let d = try run(["core/bless.json": "[\(coreWithFlag)]", "expansion/boss.json": "[\(expBoss)]",
                         "core/stage.json": "[\(coreStage)]", "core/lab.json": "[\(labInCore)]"])
        let ids = Set(d.errors.filter { $0.rule == "CV-07" }.compactMap(\.id))
        XCTAssertEqual(ids, ["bless.a", "stage.s", "lab.thing"], d.map(\.description).joined(separator: "\n"))
    }

    func test_CV_08_tags() throws {
        let badTag = ready("bless.a", extra: #","rarity":"common""#).replacingOccurrences(of: #""tags":[]"#, with: #""tags":["swagger"]"#)
        let resonanceOnBless = ready("bless.b", extra: #","rarity":"common","resonance":["combo"]"#)
        let d = try run(["core/bless.json": "[\(badTag),\(resonanceOnBless)]"])
        XCTAssertEqual(Set(d.errors.filter { $0.rule == "CV-08" }.compactMap(\.id)), ["bless.a", "bless.b"])
    }

    func test_CV_09_diceIdentityAndDominance() throws {
        let dominant = Self.bone.replacingOccurrences(of: "die.bone", with: "die.better")
            .replacingOccurrences(of: #"{"value":1}"#, with: #"{"value":2}"#)
        let noIdentity = Self.bone.replacingOccurrences(of: "die.bone", with: "die.plain2")
            .replacingOccurrences(of: #","identity":{"role":"loc:r","advantage":"loc:a","drawback":"loc:d"}"#, with: "")
        let fiveFaces = Self.bone.replacingOccurrences(of: "die.bone", with: "die.five")
            .replacingOccurrences(of: #"{"value":1},"#, with: "")
        let d = try run(["core/die.json": "[\(Self.bone),\(dominant),\(noIdentity),\(fiveFaces)]"])
        XCTAssertEqual(Set(d.errors.filter { $0.rule == "CV-09" }.compactMap(\.id)), ["die.better", "die.plain2", "die.five"],
                       d.map(\.description).joined(separator: "\n"))
    }

    func test_CV_10_contextsMatchTriggers() throws {
        let pathDie = Self.bone.replacingOccurrences(of: "die.bone", with: "die.walker")
            .replacingOccurrences(of: #""contexts":"both""#, with: #""contexts":"path""#)
            .replacingOccurrences(of: #""balance":{"price":25}"#, with: #""balance":{"price":25},"effects":[{"trigger":"onCombo","effect":{"heal":1}}]"#)
        let d = try run(["core/die.json": "[\(Self.bone),\(pathDie)]"])
        XCTAssertTrue(d.errors.contains { $0.rule == "CV-10" && $0.id == "die.walker" }, d.map(\.description).joined(separator: "\n"))
    }

    func test_CV_11_localisation() throws {
        try write("core/loc/nl.json", #"{"tile.a.name":"Een","tile.a.desc":"Twee"}"#)
        let stubWithoutText = #"{"id":"tile.b","pack":"core","status":"stub","name":"loc:tile.b.name"}"#
        let d = try run(["core/tile.json": "[\(ready("tile.a")),\(stubWithoutText)]"], loc: false)
        let cv11 = d.errors.filter { $0.rule == "CV-11" }
        XCTAssertTrue(cv11.contains { $0.id == "tile.a" && $0.message.contains("missing en") }, cv11.map(\.description).joined(separator: "\n"))
        XCTAssertTrue(cv11.contains { $0.id == "tile.b" })
    }

    func test_CV_12_deprecated() throws {
        try write("deprecated.json", #"{"entries":[{"old":"die.bone","replacement":"die.bone","since":"1.0"},{"old":"die.gone","replacement":"die.nowhere","since":"1.0"},{"old":"die.old","replacement":"die.bone","since":"1.0"}]}"#)
        let result = try run(["core/die.json": "[\(Self.bone)]"])
        XCTAssertEqual(Set(result.errors.filter { $0.rule == "CV-12" }.compactMap(\.id)), ["die.bone", "die.gone"])
        let db = try PackLoader.load(packs: [.core], profile: .core, from: root).database
        XCTAssertEqual(db.resolve("die.old"), "die.bone")
        XCTAssertNil(db.resolve("die.gone"))
    }

    func test_CV_14_noRelicAsRunReward() throws {
        let relic = ready("relic.lucky", extra: #","rarity":"rare""#)
        let tile = ready("tile.relic_altar", extra: #","effects":[{"trigger":"onLandTile","effect":{"custom":{"id":"grant","item":"relic.lucky"}}}]"#)
        let d = try run(["core/relic.json": "[\(relic)]", "core/tile.json": "[\(tile)]"])
        XCTAssertTrue(d.errors.contains { $0.rule == "CV-14" && $0.id == "tile.relic_altar" }, d.map(\.description).joined(separator: "\n"))
    }

    func test_LOAD_invalidJSONAndDuplicateKeys() throws {
        try write("core/tile.json", #"[{"id":"tile.a","id":"tile.b"}]"#)
        try write("core/bless.json", "[ not json")
        let result = try PackLoader.load(packs: [.core], profile: .core, from: root)
        XCTAssertEqual(result.diagnostics.errors.filter { $0.rule == "LOAD" }.count, 2, result.diagnostics.map(\.description).joined(separator: "\n"))
    }
}
