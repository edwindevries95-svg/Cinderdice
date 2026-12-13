import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.6-4: the event content (F5-78 E1, F5-92). CV-20 (records and handlers in line), the `event` payload
/// parser, the texts and specs of the twelve CORE events and the two event tiles, `scaling.thief` (F5-82 as read in
/// F5-92 T1) and the Thief as a stub outside every Stage pool. Expected values are written out here, independent of the
/// content files.
final class EventContentTests: XCTestCase {
    static let profiles: [RulesetProfile] = [.core, .expanded, .lab]
    static let worlds: [(profile: RulesetProfile, db: ContentDatabase, balance: BalanceConfig)] = profiles.map {
        ($0, try! PackLoader.load(profile: $0).database, try! BalanceConfig.load(profile: $0))
    }

    struct Row {
        let id: ContentID
        let spec: EventSpec
        let en: (name: String, desc: String)
        let nl: (name: String, desc: String)
    }

    static func spec(_ id: ContentID, _ pool: EventPool, _ options: [(String, Int)], _ numbers: [String: Double]) -> EventSpec {
        EventSpec(id: id, pool: pool, options: options.map { EventSpec.Option(key: $0.0, goldCost: $0.1) }, numbers: numbers)
    }

    /// One row per event: the spec and the English and Dutch texts belong together (F5-92 T5: literal numbers in the
    /// texts, so a number or price can only change together with its texts).
    static let rows: [Row] = [
        Row(id: "event.lost_pilgrim", spec: spec("event.lost_pilgrim", .good, [("a", 0), ("b", 0)], ["healPct": 0.2, "gold": 30]),
            en: ("The Lost Pilgrim", "A: heal 20% · B: 30 gold."),
            nl: ("De Verdwaalde Pelgrim", "A: heal 20% · B: 30 goud")),
        Row(id: "event.candle_window", spec: spec("event.candle_window", .good, [("a", 0)], ["blessings": 2]),
            en: ("Candle in the Window", "A: choose 1 of 2 blessings."),
            nl: ("Kaars in het Raam", "A: zegen (1 uit 2)")),
        Row(id: "event.forgotten_grave", spec: spec("event.forgotten_grave", .good, [("a", 0), ("b", 0)], ["dieChance": 0.5, "hpLossPct": 0.15]),
            en: ("Forgotten Grave", "A: gear (uncommon+) · B: dig (50%: a rare die · 50%: −15% HP)."),
            nl: ("Vergeten Graf", "A: gear (ongewoon+) · B: graven (50%: zeldzame steen · 50%: −15% HP)")),
        Row(id: "event.singing_well", spec: spec("event.singing_well", .good, [("a", 0), ("b", 0)], ["potionCharges": 1, "tokens": 1]),
            en: ("The Singing Well", "A: +1 potion charge · B: +1 Engraving Token."),
            nl: ("De Zingende Put", "A: +1 drankjeslading · B: +1 Graveerteken")),
        Row(id: "event.old_smith", spec: spec("event.old_smith", .good, [("a", 0), ("b", 0)], [:]),
            en: ("Old Smith", "A: gear rarity +1 · B: rearrange and engrave one Strike die."),
            nl: ("Oude Smid", "A: gear-zeldzaamheid +1 · B: één Slagsteen herschikken + graveren")),
        Row(id: "event.raven_gift", spec: spec("event.raven_gift", .good, [("a", 0)], ["gold": 25]),
            en: ("Raven's Gift", "A: 25 gold."),
            nl: ("Kraaiengift", "A: 25 goud")),
        Row(id: "event.toll_gate", spec: spec("event.toll_gate", .bad, [("a", 30), ("b", 0)], ["hpLossPct": 0.15]),
            en: ("Toll Gate", "A: pay 30 gold · B: −15% HP."),
            nl: ("Tolpoort", "A: betaal 30 goud · B: −15% HP")),
        Row(id: "event.chain_curse", spec: spec("event.chain_curse", .bad, [("a", 0), ("b", 50)], ["floors": 2]),
            en: ("Chain Curse", "A: cursed for 2 floors (Speed −0.2) · B: pay 50 gold."),
            nl: ("Ketenvloek", "A: 2 verdiepingen vervloekt (Speed −0,2) · B: betaal 50 goud")),
        Row(id: "event.ash_rain", spec: spec("event.ash_rain", .bad, [("a", 0)], ["hpLossPct": 0.1]),
            en: ("Ash Rain", "−10% HP."),
            nl: ("Asregen", "−10% HP")),
        Row(id: "event.thief", spec: spec("event.thief", .bad, [("a", 0), ("b", 0)], ["goldLossPct": 0.25, "winBonus": 20]),
            en: ("Theft", "A: lose 25% of your gold · B: fight the Thief (win: your gold back + 20)."),
            nl: ("Diefstal", "A: verlies 25% goud · B: gevecht tegen de Dief (winst: je goud terug + 20)")),
        Row(id: "event.withered_blessing", spec: spec("event.withered_blessing", .bad, [("a", 0), ("b", 0)], ["hpLossPct": 0.2]),
            en: ("Withered Blessing", "A: lose a random blessing · B: −20% HP."),
            nl: ("Verdorde Zegen", "A: verlies een willekeurige zegen · B: −20% HP")),
        Row(id: "event.crooked_dice", spec: spec("event.crooked_dice", .bad, [("a", 0), ("b", 40)], [:]),
            en: ("The Crooked Die", "A: a random Strike die loses 1 on its highest face · B: pay 40 gold."),
            nl: ("De Scheve Teerling", "A: een willekeurige Slagsteen: hoogste vlak −1 · B: betaal 40 goud")),
        // Step 5.8 (F5-126): ready with its English text; the Dutch text is the catalog's, unchanged.
        Row(id: "event.shadow_grows", spec: spec("event.shadow_grows", .bad, [("a", 0)], ["fromFloor": 3, "hpLossPct": 0.1]),
            en: ("The Shadow Grows", "+1 shadow (from floor 3, may be the 5th); otherwise −10% HP."),
            nl: ("Schaduw Groeit", "+1 schaduw (verdieping ≥ 3, mag de 5e zijn); anders −10% HP")),
    ]

    static let tiles: [(id: ContentID, en: (String, String), nl: (String, String))] = [
        ("tile.omen", ("Omen", "A random good event."), ("Voorteken", "Een willekeurig goed event.")),
        ("tile.doom", ("Doom", "A random bad event."), ("Onheil", "Een willekeurig slecht event.")),
    ]

    func text(_ db: ContentDatabase, _ key: LocKey?, _ language: Language) -> String? { key.flatMap { db.text($0, language) } }

    // MARK: Records, specs and texts

    /// The twelve events are ready with exactly the specs of 5.6-2 (`EventRulesTests`), in every profile, and with the
    /// English texts of F5-92 next to the Dutch ones (unchanged in 5.6-4; two cleaned up in issue #44, F5-94).
    func test_CV_20_theEventRecordsGiveTheSpecsAndTexts() throws {
        XCTAssertEqual(Set(Self.rows.map(\.id)), Set(EventRules.handlers.keys))
        XCTAssertEqual(Self.rows.map(\.spec), EventRulesTests.good + EventRulesTests.bad, "the same specs as step 5.6-2")
        for world in Self.worlds {
            for row in Self.rows {
                let def = try XCTUnwrap(world.db[row.id], "\(world.profile) \(row.id)")
                XCTAssertTrue(def.isReady, "\(row.id)")
                XCTAssertEqual(def.origin, .cinderdice, "\(row.id)")
                XCTAssertNil(def.design, "\(row.id): no design notes once ready")
                XCTAssertEqual(EventRules.contentSpec(row.id, in: world.db), row.spec, "\(world.profile) \(row.id)")
                XCTAssertEqual(text(world.db, def.name, .en), row.en.name, "\(row.id)")
                XCTAssertEqual(text(world.db, def.description, .en), row.en.desc, "\(row.id)")
                XCTAssertEqual(text(world.db, def.name, .nl), row.nl.name, "\(row.id)")
                XCTAssertEqual(text(world.db, def.description, .nl), row.nl.desc, "\(row.id)")
            }
            for tile in Self.tiles {
                let def = try XCTUnwrap(world.db[tile.id])
                XCTAssertTrue(def.isReady, "\(tile.id)")
                XCTAssertEqual(text(world.db, def.name, .en), tile.en.0)
                XCTAssertEqual(text(world.db, def.description, .en), tile.en.1)
                XCTAssertEqual(text(world.db, def.name, .nl), tile.nl.0)
                XCTAssertEqual(text(world.db, def.description, .nl), tile.nl.1)
            }
            // Still stubs: the curse modifier, without English texts (Schaduw Groeit is ready since 5.8, F5-126). The
            // Thief stays a stub (F5-92 T1); it has its English name since 5.6-6 (T4, F5-96 D-6) and, since the second
            // clean-up of issue #44 (F5-131), an English description and a Dutch name without design notation.
            for id: ContentID in ["enemy.thief", "modifier.curse_slow"] {
                let def = try XCTUnwrap(world.db[id])
                XCTAssertFalse(def.isReady, "\(id)")
                XCTAssertNil(EventRules.contentSpec(id, in: world.db), "\(id)")
                XCTAssertEqual(text(world.db, def.name, .en), id == "enemy.thief" ? "Thief" : nil, "\(id)")
                XCTAssertEqual(text(world.db, def.description, .en),
                               id == "enemy.thief" ? "A quick thief. Defeat him within four rounds, or he flees with your reward." : nil,
                               "\(id)")
            }
            let thief = try XCTUnwrap(world.db["enemy.thief"])
            XCTAssertEqual(text(world.db, thief.name, .nl), "Dief")
        }
    }

    /// Every Dutch table is pinned byte for byte: in step 5.6-4 the Dutch texts stayed unchanged (E15, F5-92); since the
    /// clean-up of issue #44 (F5-94) `core/loc/nl.json` holds six texts without design notation, nothing else changed.
    /// Step 5.10 (F5-127) gives the eight Stage 2–3 enemies, the two stages and nine blessings real Dutch texts and a
    /// flavor line in `core/loc/nl.json`; the expansion and lab tables are unchanged. The second clean-up of issue #44
    /// (F5-131) rewrites seven player texts (Dief, Schaduwwacht, Kampioen, Duelkring, Asvorst-schaduw) without design
    /// notation. Issue #54 (F5-136) gives the five blessings and two talismans it made ready a description without design
    /// notation and a flavor line. The Poort heals 20 % since O-23 (F5-144); its text says so since F5-145.
    func test_theDutchTablesArePinned() throws {
        let root = try PackLoader.bundledPacksURL
        let pinned: [String: String] = [
            "core/loc/nl.json": "522ef5589a6883106495c22c6282231b5fe2010bf190c7b60088a51f40c07de8",
            "expansion/loc/nl.json": "8c3dc09b14ed84699bf069e3cfcc03db367f7abf61cffe32aa07381247451e06",
            "lab/loc/nl.json": "8c2648251f846faa1a3ac097c620397ebee29d67201e96cdbed1ccc2fb94c444",
        ]
        for (path, sha) in pinned {
            let data = try XCTUnwrap(FileManager.default.contents(atPath: root.appendingPathComponent(path).path), path)
            XCTAssertEqual(SHA256.hex(data), sha, path)
        }
    }

    // MARK: CV-20

    func validate(_ def: ContentDefinition, in db: ContentDatabase) -> [String] {
        ContentValidator(db, balance: nil).validateEvent(def).map(\.message)
    }

    /// The real profiles pass CV-20 and give no CV-05 warning for the numbers the handlers read.
    func test_CV_20_theRealProfilesPass() throws {
        for world in Self.worlds {
            let diagnostics = ContentValidator(world.db, balance: world.balance).validate()
            XCTAssertEqual(diagnostics.filter { $0.rule == "CV-20" }.map(\.description), [], "\(world.profile)")
            XCTAssertEqual(diagnostics.filter { $0.rule == "CV-05" && $0.id?.kind == .event }.map(\.description), [], "\(world.profile)")
            XCTAssertEqual(diagnostics.filter { $0.severity == .error }.map(\.description), [], "\(world.profile)")
        }
    }

    func test_CV_20_brokenEventRecordsAreRejected() throws {
        let db = Self.worlds[0].db
        let toll = try XCTUnwrap(db["event.toll_gate"])
        XCTAssertEqual(validate(toll, in: db), [])

        // No handler: an event without one may not be ready (Schaduw Groeit was the example until 5.8; now an unknown ID).
        var unknown = toll
        unknown.id = "event.unknown"
        unknown.status = .stub
        XCTAssertEqual(validate(unknown, in: db), [], "a stub is not checked")
        unknown.status = .ready
        XCTAssertTrue(validate(unknown, in: db).contains { $0.contains("needs a handler in EventRules") })

        // Other option keys, or the right keys in another order.
        func options(_ keys: [String]) -> ContentDefinition {
            var def = toll
            def.data = .event(EventData(pool: .bad, options: keys.map { .init(key: $0, goldCost: 0) }))
            return def
        }
        XCTAssertTrue(validate(options(["b", "a"]), in: db).contains { $0.contains("the handler expects [\"a\", \"b\"] in this order") })
        XCTAssertTrue(validate(options(["a"]), in: db).contains { $0.contains("the handler expects") })
        XCTAssertTrue(validate(options(["a", "b", "c"]), in: db).contains { $0.contains("the handler expects") })

        // A number the handler reads is missing, a count is not whole, a fraction is outside 0–1.
        var missing = toll
        missing.balance["hpLossPct"] = nil
        XCTAssertEqual(validate(missing, in: db), ["the handler reads balance.hpLossPct, which is missing"])
        var tooMuch = toll
        tooMuch.balance["hpLossPct"] = .double(1.5)
        XCTAssertEqual(validate(tooMuch, in: db), ["balance.hpLossPct must be a fraction between 0 and 1"])
        var raven = try XCTUnwrap(db["event.raven_gift"])
        raven.balance["gold"] = .double(2.5)
        XCTAssertEqual(validate(raven, in: db), ["balance.gold must be a whole number ≥ 0"])
        raven.balance["gold"] = .int(-1)
        XCTAssertEqual(validate(raven, in: db), ["balance.gold must be a whole number ≥ 0"])

        // The full validation of a profile runs CV-20: a content with the options of Tolpoort swapped is rejected.
        var swapped = db.definitions
        swapped[toll.id] = options(["b", "a"])
        let swappedDB = ContentDatabase(profile: db.profile, packs: db.packs, definitions: swapped, localization: db.localization,
                                        locOrigin: db.locOrigin, tags: db.tags, deprecated: db.deprecated, contentHash: db.contentHash)
        XCTAssertEqual(ContentValidator(swappedDB, balance: nil).validate().errors.with(rule: "CV-20").map(\.id), [toll.id])

        // The Ketenvloek needs its modifier.
        let chain = try XCTUnwrap(db["event.chain_curse"])
        XCTAssertEqual(validate(chain, in: db), [])
        var defs = db.definitions
        defs[EventRules.chainCurseModifier] = nil
        let without = ContentDatabase(profile: db.profile, packs: db.packs, definitions: defs, localization: db.localization,
                                      locOrigin: db.locOrigin, tags: db.tags, deprecated: db.deprecated, contentHash: db.contentHash)
        XCTAssertEqual(validate(chain, in: without), ["the Ketenvloek needs 'modifier.curse_slow' as a modifier"])
    }

    // MARK: The `event` payload

    func parse(_ event: String) throws -> (ContentDefinition?, [String]) {
        let json = """
        {"id": "event.test", "pack": "core", "status": "ready", "name": "loc:event.test.name",
         "description": "loc:event.test.desc", "origin": "X", "tags": [], "event": \(event)}
        """
        var parser = RecordParser(pack: .core, file: "event.json", fileKind: .event)
        let def = parser.parse(try JSONValue.parse(Data(json.utf8)))
        return (def, parser.diagnostics.map(\.message))
    }

    func test_CV_03_theEventPayloadIsParsedStrictly() throws {
        let (good, none) = try parse(#"{"pool": "bad", "options": [{"key": "a", "goldCost": 30}, {"key": "b"}]}"#)
        XCTAssertEqual(none, [])
        XCTAssertEqual(good?.eventData, EventData(pool: .bad, options: [.init(key: "a", goldCost: 30), .init(key: "b", goldCost: 0)]))

        // An unknown top-level key is a CV-03 error, as for every typed kind (the rest is still read; the error fails the
        // validation of the profile).
        let (extra, extraMessages) = try parse(#"{"pool": "bad", "options": [{"key": "a"}], "labels": []}"#)
        XCTAssertEqual(extraMessages, ["unknown field 'event.labels'"])
        XCTAssertNotNil(extra)

        // Everything else makes the payload unreadable: no event data, so no spec.
        let broken: [(String, String)] = [
            (#"{"pool": "bad", "options": [{"key": "a", "label": "A"}]}"#, "unknown field 'event.options[0].label'"),
            (#"{"pool": "neutral", "options": [{"key": "a"}]}"#, "'event.pool' must be one of"),
            (#"{"options": [{"key": "a"}]}"#, "missing 'event.pool'"),
            (#"{"pool": "bad", "options": []}"#, "'event.options' may not be empty"),
            (#"{"pool": "bad", "options": [{"goldCost": 5}]}"#, "'event.options[0].key' must be a non-empty string"),
            (#"{"pool": "bad", "options": [{"key": "a"}, {"key": "a"}]}"#, "'event.options[1].key' repeats 'a'"),
            (#"{"pool": "bad", "options": [{"key": "a", "goldCost": -5}]}"#, "'event.options[0].goldCost' must be a whole number ≥ 0"),
            (#"{"pool": "bad", "options": [{"key": "a", "goldCost": 2.5}]}"#, "'event.options[0].goldCost' must be a whole number ≥ 0"),
        ]
        for (payload, expected) in broken {
            let (def, messages) = try parse(payload)
            XCTAssertTrue(messages.contains { $0.contains(expected) }, "\(payload): \(messages)")
            XCTAssertNil(def?.eventData, payload)
            let db = Self.worlds[0].db
            if let def { XCTAssertNil(EventRules.contentSpec(def.id, in: db)) }
        }
    }

    // MARK: The Thief (F5-82, F5-92 T1)

    /// `scaling.thief` holds the stats of F5-82 and `trait.flee`, in every profile; its die and trait exist (the trait
    /// ready) in that profile's content.
    func test_scalingThiefInEveryProfile() throws {
        for world in Self.worlds {
            let thief = world.balance.scaling.thief
            XCTAssertEqual(thief, BalanceConfig.Scaling.Thief(statMult: 0.8, def: 0, evasion: 0.15, speed: 1.3, die: "die.enemy.d6",
                                                             dice: 2, traits: ["trait.flee"]), "\(world.profile)")
            XCTAssertEqual(world.db[ContentID(thief.die)]?.kind, .die, "\(world.profile)")
            for trait in thief.traits {
                let def = try XCTUnwrap(world.db[ContentID(trait)], "\(world.profile) \(trait)")
                XCTAssertEqual(def.kind, .trait)
                XCTAssertTrue(def.isReady, "\(world.profile) \(trait)")
            }
        }
    }

    /// `enemy.thief` stays a stub and is in no Stage pool of any profile; no ready enemy is the Thief (F5-82, F5-92 T1).
    func test_theThiefIsAStubInNoStagePool() throws {
        for world in Self.worlds {
            let thief = try XCTUnwrap(world.db["enemy.thief"])
            XCTAssertEqual(thief.status, .stub, "\(world.profile)")
            XCTAssertNil(thief.enemyData, "\(world.profile)")
            XCTAssertFalse(world.db.all(.stage).isEmpty)
            for stage in world.db.all(.stage) {
                XCTAssertFalse(world.db.enemyPool(of: stage.id).contains { $0.id == "enemy.thief" }, "\(world.profile) \(stage.id)")
            }
            XCTAssertFalse(world.db.ready(.enemy).contains { $0.id == "enemy.thief" }, "\(world.profile)")
        }
    }

    // MARK: The hash filter of F5-87

    /// The five assertions of F5-87 filter exactly the content- and balance-hash notes; every other note stays.
    func test_theHashFilterRemovesOnlyTheHashNotes() {
        let others: [SaveManager.Note] = [
            .loadedFromBackup(reason: "r"), .quarantined(file: "f", reason: "r"), .incompatible(file: "f", reason: "r", copy: "c"),
            .recoveredTemporary, .discardedTemporary(reason: "r"), .migrated(from: 2, to: 3), .remappedID(old: "die.a", new: "die.b"),
            .unknownID("die.c"), .preservedOriginal(file: "f.v2"), .originalAlreadyPreserved(file: "f.v2"),
        ]
        let hashes: [SaveManager.Note] = [.contentHashChanged(saved: "a", current: "b"), .balanceHashChanged(saved: "c", current: "d")]
        XCTAssertEqual((hashes + others + hashes).withoutContentChanges, others)
        XCTAssertEqual(hashes.withoutContentChanges, [])
    }
}
