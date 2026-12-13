import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.5-4: savegame v3 with `pendingShop` and the phase `shop` (F5-63, W13, W14). SV-31 (persistence,
/// canonical JSON, invariants, content checks, manipulation, unknown keys, crash recovery), with SV-25 (fingerprint) and
/// SV-26 (migration) extended in `SaveV2FrozenTests` and `RunManagerTests`. Everything is written in temporary
/// directories only.
final class ShopSaveTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }
    let saveName = "active_run.json"

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-shop-save-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func bundled(_ path: String) throws -> Data {
        try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/\(path)", withExtension: nil), path))
    }

    /// A run with a generated board, before any shop visit (phase `awaitingRoll`).
    func boardRun(seed: UInt64) throws -> RunState {
        var m = try RunManager(run: try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                                          stage: "stage.gravefields", meta: .empty, database: db, balance: balance),
                               database: db, balance: balance)
        _ = try m.apply(.beginRun)
        return m.run
    }

    /// `run` standing on the shop tile of `kind` in phase `shop`, with an offer drawn by the ShopGenerator.
    func shopRun(_ kind: ShopKind = .peddler, seed: UInt64 = 0x55_0401, from base: RunState? = nil) throws -> RunState {
        var run = try base ?? boardRun(seed: seed)
        let tile = try XCTUnwrap(run.board.tiles.firstIndex(of: kind.tile), "\(kind) on the board")
        let offer = try ShopGenerator(database: db, balance: balance).open(kind, &run)
        run.board.position = tile
        run.phase = .shop
        run.pendingShop = PendingShop(offer: offer, tile: tile)
        XCTAssertEqual(violations(run), [], "\(kind)")
        return run
    }

    /// A visit with something sold and rerolled, so every field holds a non-default value.
    func busyShopRun() throws -> RunState {
        var run = try shopRun()
        run.pendingShop!.dice[0].sold = true
        run.pendingShop!.gear[1].sold = true
        run.pendingShop!.potionSold = true
        run.pendingShop!.purchases = 4
        run.pendingShop!.rerolls = 2
        XCTAssertEqual(violations(run), [])
        return run
    }

    func violations(_ run: RunState) -> [String] {
        run.invariantViolations() + run.contentViolations(database: db, balance: balance)
    }

    func envelope(_ payload: JSONValue, _ run: RunState) -> SaveEnvelope {
        SaveEnvelope(kind: .run, schemaVersion: RunState.currentSchemaVersion, appVersion: "test", contentHash: run.contentHash,
                     savedAt: SaveManager.timestamp(SaveFixtures.savedAt), payload: payload)
    }

    func incompatibleReasons(_ notes: [SaveManager.Note]) -> [String] {
        notes.compactMap { n -> String? in if case .incompatible(_, let r, _) = n { return r }; return nil }
    }

    // MARK: The visit from the ShopGenerator

    /// A visit built from `ShopGenerator.open` on a generated board is valid for both kinds and several seeds: the
    /// slot counts of its kind, nothing sold, k = r = 0, the factors of the BalanceConfig.
    func test_SV_31_aGeneratedVisitIsValid() throws {
        for seed: UInt64 in [0x55_0401, 0x55_0402, 0x55_0403, 7] {
            for kind in ShopKind.allCases {
                let run = try shopRun(kind, seed: seed)
                let shop = try XCTUnwrap(run.pendingShop)
                XCTAssertEqual(shop.kind, kind)
                XCTAssertEqual(run.board.tiles[shop.tile], kind.tile)
                XCTAssertEqual(shop.dice.count, ShopGenerator.dieSlots(kind))
                XCTAssertEqual(shop.gear.count, ShopGenerator.gearSlots)
                XCTAssertEqual(shop.potion, kind == .peddler)
                XCTAssertFalse(shop.potionSold || shop.dice.contains(where: \.sold) || shop.gear.contains(where: \.sold))
                XCTAssertEqual([shop.purchases, shop.rerolls], [0, 0])
                XCTAssertEqual(shop.factors, ShopPricing.factors(for: kind, balance: balance))
                XCTAssertEqual(shop.offer.dice, shop.dice)
                XCTAssertEqual(shop.offer.gear, shop.gear)
            }
        }
    }

    // MARK: Round trip and canonical JSON

    /// A visit survives saving and loading exactly; load → save gives the same bytes; loading draws and computes
    /// nothing (every RNG stream and every value as saved, F5-63). Resumed, phase `shop` offers the actions of the
    /// saved visit (step 5.5-6), with leaving last.
    func test_SV_31_aPendingShopRoundTripsByteForByte() throws {
        var runs = [try busyShopRun()]
        for seed: UInt64 in [0x55_0401, 0x55_0402] { for kind in ShopKind.allCases { runs.append(try shopRun(kind, seed: seed)) } }
        for (i, run) in runs.enumerated() {
            let m = manager("s\(i)")
            try m.save(run, as: saveName)
            let bytes = try Data(contentsOf: m.url(saveName))
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance))
            XCTAssertEqual(loaded.document, run, "\(i)")
            XCTAssertEqual(loaded.document.rng, run.rng, "\(i): loading draws nothing")
            XCTAssertEqual(loaded.notes, [], "\(i): same content and balance: no note")
            try m.save(loaded.document, as: saveName)
            XCTAssertEqual(try Data(contentsOf: m.url(saveName)), bytes, "\(i): load → save gives the same bytes")
            let (resumed, _) = try XCTUnwrap(try RunManager.resume(from: m, database: db, balance: balance))
            XCTAssertEqual(resumed.run, run, "\(i)")
            // Since step 5.5-6 the resumed visit offers exactly the actions of the saved visit, leaving last.
            XCTAssertEqual(resumed.legalActions(), try RunManager(run: run, database: db, balance: balance).legalActions(), "\(i)")
            XCTAssertEqual(resumed.legalActions().last, .leaveShop, "\(i)")
        }
    }

    /// The canonical JSON: no `pendingShop` outside phase `shop`; an empty die slot has no `die` key; the slots keep their
    /// order (never sorted); encoding is deterministic. A visit stores no gold and no computed price.
    func test_SV_31_canonicalJSON() throws {
        let run = try busyShopRun()
        let full = try JSONValue.encode(run)
        XCTAssertEqual(Set(try XCTUnwrap(full["pendingShop"]?.objectValue).keys), PendingShop.keys)

        var none = run
        none.phase = .awaitingRoll; none.pendingShop = nil
        XCTAssertNil(try JSONValue.encode(none)["pendingShop"])
        XCTAssertFalse(try JSONValue.encode(none).canonicalString().contains("pendingShop"))

        var empty = run
        empty.pendingShop!.dice[1] = ShopDieSlot(die: nil, basePrice: 0, sold: false)
        XCTAssertEqual(violations(empty), [])
        let slot = try XCTUnwrap(try JSONValue.encode(empty)["pendingShop"]?["dice"]?.arrayValue?[1].objectValue)
        XCTAssertEqual(Set(slot.keys), ["basePrice", "sold"], "an empty slot has no die key")
        XCTAssertEqual(try JSONValue.encode(empty).decode(RunState.self), empty)

        var reversed = run
        reversed.pendingShop!.gear.reverse()
        reversed.pendingShop!.dice.reverse()
        let decoded = try JSONValue.encode(reversed).decode(RunState.self).pendingShop
        XCTAssertEqual(decoded?.gear, run.pendingShop!.gear.reversed())
        XCTAssertEqual(decoded?.dice, run.pendingShop!.dice.reversed())
        XCTAssertEqual(try JSONValue.encode(run).canonicalString(), try JSONValue.encode(run).canonicalString())
    }

    // MARK: Balance and content changes (F5-63)

    /// A changed BalanceConfig never recomputes or refuses a saved visit: the factors and base prices stay as saved and
    /// the only effect is the existing note.
    func test_SV_31_aBalanceChangeKeepsTheSavedValues() throws {
        let run = try busyShopRun()
        let m = manager()
        try m.save(run, as: saveName)
        let changed = try balance.with { s in
            for key in s.gear.base.keys.sorted() { s.gear.base[key]! *= 2 }
            s.gear.growthPerFloor *= 2
        }
        XCTAssertNotEqual(changed.hash, balance.hash)
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: changed))
        XCTAssertEqual(loaded.document, run, "nothing recomputed")
        XCTAssertEqual(loaded.document.pendingShop, run.pendingShop)
        XCTAssertEqual(loaded.notes, [.balanceHashChanged(saved: balance.hash, current: changed.hash)])
        XCTAssertEqual(loaded.source, .primary)
    }

    /// A changed content hash only gives its note, as long as every offered record is still ready.
    func test_SV_31_aContentHashChangeKeepsTheSavedValues() throws {
        var run = try busyShopRun()
        run.contentHash = String(repeating: "0", count: 64)
        let m = manager()
        try m.save(run, as: saveName)
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance))
        XCTAssertEqual(loaded.document, run)
        XCTAssertEqual(loaded.notes, [.contentHashChanged(saved: run.contentHash, current: db.contentHash)])
    }

    /// The bundled packs copied, with `ids` set to stub: content that changed after the save.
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

    /// A visit that offers a record that is no longer ready is incompatible (P-1): the file stays, a copy with the
    /// reason goes to `corrupt/`, nothing is removed, replaced or repaired. A sold slot counts too: the record is part
    /// of the saved visit.
    func test_SV_31_anOfferedRecordThatIsNoLongerReadyIsIncompatible() throws {
        let run = try busyShopRun()
        let shop = run.pendingShop!
        let gearID = shop.gear[0].gear.defID.rawValue
        let dieID = try XCTUnwrap(shop.dice[1].die).rawValue, soldID = try XCTUnwrap(shop.dice[0].die).rawValue
        for (label, id, reason) in [("gear", gearID, "shop gear: \(gearID) is not ready"),
                                    ("die", dieID, "shop die: \(dieID) is not ready"),
                                    ("sold die", soldID, "shop die: \(soldID) is not ready")] {
            let changed = try packs(stubbing: [id])
            let m = manager(label.replacingOccurrences(of: " ", with: "-"))
            try m.save(run, as: saveName)
            let before = try Data(contentsOf: m.url(saveName))
            XCTAssertThrowsError(try m.load(RunState.self, from: saveName, database: changed, balance: balance)) { error in
                guard case .incompatible(_, let reasons, let copies)? = error as? SaveManager.Error else { return XCTFail("\(error)") }
                XCTAssertTrue(reasons.contains { $0.contains(reason) }, "\(label): \(reasons)")
                XCTAssertFalse(copies.isEmpty)
            }
            XCTAssertEqual(try Data(contentsOf: m.url(saveName)), before, "\(label): the file is kept as it was")
            XCTAssertEqual(try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance)).document, run)
        }
    }

    // MARK: Invariants and content checks

    func test_SV_31_invariantsOfThePendingShop() throws {
        let ok = try busyShopRun()
        let night = try shopRun(.nightMarket)
        let empty = ShopDieSlot(die: nil, basePrice: 0, sold: false)
        let cases: [(String, RunState, (inout RunState) -> Void, String)] = [
            ("phase without shop", ok, { $0.pendingShop = nil }, "phase shop without a pending shop"),
            ("shop outside its phase", ok, { $0.phase = .awaitingRoll }, "phase awaitingRoll with a pending shop"),
            ("shop during a fight", ok, { $0.phase = .combat }, "phase combat with a pending shop"),
            ("no board", ok, { $0.board.tiles = []; $0.board.position = 0; $0.board.shopIndex = nil }, "without a generated board"),
            ("tile outside", ok, { $0.pendingShop!.tile = 999 }, "tile 999 outside the board"),
            ("wrong tile", ok, { $0.pendingShop!.tile = $0.board.tiles.firstIndex(of: ShopKind.nightMarket.tile)! },
             "which holds tile.night_market and not tile.shop"),
            ("wrong kind", ok, { $0.pendingShop!.kind = .nightMarket }, "pending shop nightMarket on tile"),
            ("die slots", ok, { $0.pendingShop!.dice.append(empty) }, "3 die slots ≠ 2 for peddler"),
            ("night die slots", night, { $0.pendingShop!.dice.removeLast() }, "2 die slots ≠ 3 for nightMarket"),
            ("gear slots", ok, { $0.pendingShop!.gear.removeLast() }, "2 gear slots ≠ 3"),
            ("stone twice", ok, { $0.pendingShop!.dice[1].die = $0.pendingShop!.dice[0].die }, "offers a stone twice"),
            ("negative die price", ok, { $0.pendingShop!.dice[1].basePrice = -1 }, "die slot 1 has a negative price"),
            ("priced empty slot", ok, { $0.pendingShop!.dice[1] = ShopDieSlot(die: nil, basePrice: 5, sold: false) }, "empty shop die slot 1 is priced or sold"),
            ("sold empty slot", ok, { $0.pendingShop!.dice[1] = ShopDieSlot(die: nil, basePrice: 0, sold: true) }, "empty shop die slot 1 is priced or sold"),
            ("negative gear price", ok, { $0.pendingShop!.gear[0].basePrice = -1 }, "gear slot 0 has a negative price"),
            ("repeated stat", ok, { $0.pendingShop!.gear[0].gear.lines += [$0.pendingShop!.gear[0].gear.lines[0]] }, "gear slot 0 names a stat twice"),
            ("zero line", ok, { $0.pendingShop!.gear[0].gear.lines[0].amountMilli = 0 }, "is not positive"),
            ("repeated affix", ok, { $0.pendingShop!.gear[0].gear.affixes = ["affix.a", "affix.a"] }, "gear slot 0 has a repeated affix"),
            ("common at night", night, { $0.pendingShop!.gear[2].gear.rarity = .common }, "gear slot 2 is common at the nightMarket (uncommon+)"),
            ("no potion at the Peddler", ok, { $0.pendingShop!.potion = false }, "a potion offer at the peddler must be true"),
            ("potion at night", night, { $0.pendingShop!.potion = true }, "a potion offer at the nightMarket must be false"),
            ("potion sold without offer", night, { $0.pendingShop!.potionSold = true }, "a potion sold without a potion offer"),
            ("negative purchases", ok, { $0.pendingShop!.purchases = -1 }, "negative shop purchases or rerolls"),
            ("negative rerolls", ok, { $0.pendingShop!.rerolls = -1 }, "negative shop purchases or rerolls"),
            ("reroll at night", night, { $0.pendingShop!.rerolls = 1 }, "1 rerolls at the Night Market"),
            ("too few purchases", ok, { $0.pendingShop!.purchases = 2 }, "2 shop purchases < 3 sold items"),
            ("zero market", night, { $0.pendingShop!.factors.marketMilli = 0 }, "shop market factor 0 is not positive"),
            ("Peddler market", ok, { $0.pendingShop!.factors.marketMilli = 1500 }, "the Peddler's market factor 1500 ≠ 1000"),
            ("negative factor", ok, { $0.pendingShop!.factors.rerollStep = -5 }, "a negative shop factor"),
        ]
        for (label, base, change, expected) in cases {
            var bad = base
            change(&bad)
            let v = bad.invariantViolations()
            XCTAssertTrue(v.contains { $0.contains(expected) }, "\(label): \(v)")
        }
        // The edges that stay valid: an emptied last slot, more purchases than sold items (engravings, F5-61), a price 0.
        var edges = ok
        edges.pendingShop!.dice[1] = empty
        edges.pendingShop!.purchases = 9
        edges.pendingShop!.gear[2].basePrice = 0
        XCTAssertEqual(violations(edges), [])
    }

    func test_SV_31_contentChecksOfThePendingShop() throws {
        let ok = try busyShopRun()
        var core = ok
        core.ruleset.flags.remove(.elements)
        let cases: [(String, RunState, (inout RunState) -> Void, String)] = [
            ("unknown gear", ok, { $0.pendingShop!.gear[0].gear.defID = "gearBase.nothing" }, "unknown content ID gearBase.nothing"),
            ("stub gear base", ok, { $0.pendingShop!.gear[0].gear.defID = "gearBase.gone" }, "unknown content ID gearBase.gone"),   // no gear base is a stub since F6-2
            ("not a gear base", ok, { $0.pendingShop!.gear[0].gear.defID = "die.bone" }, "die.bone is a die"),
            ("mythic gear", ok, { $0.pendingShop!.gear[0].gear.rarity = .mythic }, "shop gear rarity mythic cannot drop"),
            ("unknown stat", ok, { $0.pendingShop!.gear[0].gear.lines[0].stat = "luck" }, "shop gear line of unknown stat 'luck'"),
            ("primary not first", ok, { r in
                r.pendingShop!.gear[0].gear = GearInstance(defID: "gearBase.spear", rarity: .uncommon,
                                                           lines: [GearLine(stat: "atk", amountMilli: 1000), GearLine(stat: "speed", amountMilli: 1000)])
            }, "does not start with its primary stat speed"),
            ("unknown affix", ok, { $0.pendingShop!.gear[0].gear.affixes = ["affix.nothing"] }, "shop gear affix: unknown content ID affix.nothing"),
            ("unknown die", ok, { $0.pendingShop!.dice[1].die = "die.nothing" }, "unknown content ID die.nothing"),
            ("not a die", ok, { $0.pendingShop!.dice[1].die = "gearBase.spear" }, "gearBase.spear is a gearBase"),
            ("enemy die", ok, { $0.pendingShop!.dice[1].die = "die.enemy.chain" }, "shop die die.enemy.chain is not a hero die"),
            ("system die", ok, { $0.pendingShop!.dice[1].die = "die.system.fate" }, "shop die die.system.fate is not a hero die"),
            ("ruleset", core, { $0.pendingShop!.dice[1].die = "die.ember" }, "shop die die.ember is not allowed by the ruleset"),
        ]
        for (label, base, change, expected) in cases {
            var bad = base
            change(&bad)
            let v = bad.contentViolations(database: db, balance: balance)
            XCTAssertTrue(v.contains { $0.contains(expected) }, "\(label): \(v)")
        }
        // The checks need no BalanceConfig (F5-63: nothing is recomputed); without one they say the same.
        var unknown = ok
        unknown.pendingShop!.dice[1].die = "die.nothing"
        XCTAssertEqual(unknown.contentViolations(database: db, balance: nil).filter { $0.contains("shop") },
                       unknown.contentViolations(database: db, balance: balance).filter { $0.contains("shop") })
        XCTAssertEqual(ok.contentViolations(database: db, balance: nil), [])
    }

    /// F5-55 (2) holds for the shop as well: no legendary gear before Fase 7, checked on the saved value alone.
    func test_SV_31_legendaryGearIsRefused() throws {
        let ok = try busyShopRun()
        for rarity in [Rarity.common, .uncommon, .rare] {
            var r = ok
            r.pendingShop!.gear[0].gear.rarity = rarity
            XCTAssertEqual(violations(r), [], "\(rarity)")
        }
        var legendary = ok
        legendary.pendingShop!.gear[0].gear.rarity = .legendary
        let expected = "shop gear rarity legendary cannot be offered before Fase 7 (F5-41)"
        XCTAssertEqual(legendary.invariantViolations(), [])
        XCTAssertTrue(legendary.contentViolations(database: db, balance: balance).contains(expected))
        XCTAssertTrue(legendary.contentViolations(database: db, balance: nil).contains(expected), "no BalanceConfig needed")
    }

    // MARK: Manipulation of the save file

    /// A byte changed in the visit without a matching checksum is corrupt (SV-03: moved to `corrupt/`); a visit changed
    /// with a valid checksum is caught by the invariants or the content checks (P-1). Neither is loaded.
    func test_SV_31_aManipulatedShopIsRejected() throws {
        let run = try busyShopRun()
        let die = try XCTUnwrap(run.pendingShop!.dice[1].die).rawValue

        // 1. Changed bytes, old checksum.
        let m = manager("bytes")
        try m.save(run, as: saveName)
        let text = String(decoding: try Data(contentsOf: m.url(saveName)), as: UTF8.self)
        XCTAssertTrue(text.contains(die))
        try Data(text.replacingOccurrences(of: die, with: "die.crown").utf8).write(to: m.url(saveName))
        XCTAssertThrowsError(try m.load(RunState.self, from: saveName, database: db, balance: balance)) { error in
            guard case .unreadable? = error as? SaveManager.Error else { return XCTFail("\(error)") }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: m.url(saveName).path), "a corrupt file goes to corrupt/")

        // 2. Changed values with a valid checksum: the good backup is loaded, the bad primary is kept and copied.
        let changes: [(String, (inout JSONValue) -> Void, String)] = [
            ("negative price", { p in
                guard case .array(var dice)? = p["pendingShop"]?["dice"] else { return }
                dice[1]["basePrice"] = -10
                p["pendingShop"]?["dice"] = .array(dice)
            }, "has a negative price"),
            ("wrong kind", { $0["pendingShop"]?["kind"] = "nightMarket" }, "pending shop nightMarket on tile"),
            ("too few purchases", { $0["pendingShop"]?["purchases"] = 0 }, "shop purchases < 3 sold items"),
            ("not ready die", { p in
                guard case .array(var dice)? = p["pendingShop"]?["dice"] else { return }
                dice[1]["die"] = "die.enemy.chain"
                p["pendingShop"]?["dice"] = .array(dice)
            }, "not a hero die"),
            ("phase without shop", { $0["pendingShop"] = nil }, "without a pending shop"),
            ("shop outside phase", { $0["phase"] = "awaitingRoll" }, "with a pending shop"),
        ]
        for (label, change, reason) in changes {
            let m = manager(label.replacingOccurrences(of: " ", with: "-"))
            try m.save(run, as: saveName)
            try m.save(run, as: saveName)   // primary and backup
            var payload = try JSONValue.encode(run)
            change(&payload)
            let bad = envelope(payload, run)
            try bad.data.write(to: m.url(saveName))
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance), label)
            XCTAssertEqual(loaded.source, .backup, label)
            XCTAssertEqual(loaded.document, run, "\(label): the backup is loaded as saved")
            let incompatible = incompatibleReasons(loaded.notes)
            XCTAssertEqual(incompatible.count, 1, "\(label): \(loaded.notes)")
            XCTAssertTrue(incompatible.allSatisfy { $0.contains(reason) }, "\(label): \(incompatible)")
            XCTAssertEqual(try Data(contentsOf: m.url(saveName)), bad.data, "\(label): the bad primary is kept")
        }
    }

    /// F5-63 (W14): an unknown key anywhere in `pendingShop` makes the save incompatible (P-1); it is never ignored or
    /// dropped. The good backup is loaded, the bad primary is kept and copied to `corrupt/` with the reason.
    func test_SV_31_anUnknownKeyInTheShopIsIncompatible() throws {
        let run = try busyShopRun()
        func inArray(_ key: String, _ i: Int, _ edit: @escaping (inout JSONValue) -> Void) -> (inout JSONValue) -> Void {
            { p in
                guard case .array(var items)? = p["pendingShop"]?[key] else { return }
                edit(&items[i])
                p["pendingShop"]?[key] = .array(items)
            }
        }
        let cases: [(String, (inout JSONValue) -> Void)] = [
            ("gold", { $0["pendingShop"]?["gold"] = 999 }),
            ("price", { $0["pendingShop"]?["price"] = 10 }),
            ("factors.discount", { $0["pendingShop"]?["factors"]?["discount"] = 500 }),
            ("dice[0].price", inArray("dice", 0) { $0["price"] = 25 }),
            ("dice[1].x", inArray("dice", 1) { $0["x"] = .null }),
            ("gear[2].price", inArray("gear", 2) { $0["price"] = 60 }),
            ("gear[0].gear.bonus", inArray("gear", 0) { $0["gear"]?["bonus"] = true }),
            ("gear[1].gear.lines[0].crit", inArray("gear", 1) { slot in
                guard case .array(var lines)? = slot["gear"]?["lines"] else { return }
                lines[0]["crit"] = 1
                slot["gear"]?["lines"] = .array(lines)
            }),
        ]
        for (path, change) in cases {
            var payload = try JSONValue.encode(run)
            change(&payload)
            XCTAssertThrowsError(try payload.decode(RunState.self), path) {
                XCTAssertTrue("\($0)".contains("unknown keys in pendingShop: \(path)"), "\($0)")
            }
            let m = manager(path.replacingOccurrences(of: "[", with: "_").replacingOccurrences(of: "]", with: "_"))
            try m.save(run, as: saveName)
            try m.save(run, as: saveName)   // primary and backup
            let bad = envelope(payload, run)
            try bad.data.write(to: m.url(saveName))
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance), path)
            XCTAssertEqual(loaded.source, .backup, path)
            XCTAssertEqual(loaded.document, run, path)
            let incompatible = incompatibleReasons(loaded.notes)
            XCTAssertTrue(incompatible.contains { $0.contains("unknown keys in pendingShop: \(path)") }, "\(path): \(incompatible)")
            XCTAssertEqual(try Data(contentsOf: m.url(saveName)), bad.data, "\(path): the bad primary is kept as it was")
            XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: m.quarantineDirectory.path).isEmpty, path)
        }
        // Several unknown keys are all named, in a stable order.
        var several = try JSONValue.encode(run)
        several["pendingShop"]?["zeta"] = 1
        several["pendingShop"]?["alpha"] = 1
        several["pendingShop"]?["factors"]?["beta"] = 1
        XCTAssertThrowsError(try several.decode(RunState.self)) {
            XCTAssertTrue("\($0)".contains("unknown keys in pendingShop: alpha, zeta, factors.beta"), "\($0)")
        }
    }

    /// The allowed keys are exactly the keys a full visit is saved with (so a new field cannot be refused by mistake);
    /// a `null` die stays absent as with the synthesized decoding; a missing required key or a wrong type is an error.
    func test_SV_31_theAllowedKeysAreTheSavedKeys() throws {
        let run = try busyShopRun()
        let shop = try JSONValue.encode(run.pendingShop!)
        XCTAssertEqual(Set(try XCTUnwrap(shop.objectValue).keys), PendingShop.keys)
        XCTAssertEqual(Set(try XCTUnwrap(shop["factors"]?.objectValue).keys), PendingShop.factorKeys)
        XCTAssertEqual(Set(try XCTUnwrap(shop["dice"]?.arrayValue?.first?.objectValue).keys), PendingShop.dieSlotKeys)
        XCTAssertEqual(Set(try XCTUnwrap(shop["gear"]?.arrayValue?.first?.objectValue).keys), PendingShop.gearSlotKeys)
        XCTAssertEqual(Set(try XCTUnwrap(shop["gear"]?.arrayValue?.first?["gear"]?.objectValue).keys), PendingReward.gearKeys)

        var payload = try JSONValue.encode(run)
        guard case .array(var dice)? = payload["pendingShop"]?["dice"] else { return XCTFail() }
        dice[1] = ["die": .null, "basePrice": 0, "sold": false]
        payload["pendingShop"]?["dice"] = .array(dice)
        var emptied = run
        emptied.pendingShop!.dice[1] = ShopDieSlot(die: nil, basePrice: 0, sold: false)
        XCTAssertEqual(try payload.decode(RunState.self), emptied)

        for key in PendingShop.keys.sorted() {
            var missing = try JSONValue.encode(run)
            missing["pendingShop"]?[key] = nil
            XCTAssertThrowsError(try missing.decode(RunState.self), "missing \(key)")
        }
        var notAnObject = try JSONValue.encode(run)
        notAnObject["pendingShop"] = ["die.bone"]
        XCTAssertThrowsError(try notAnObject.decode(RunState.self))
        var unknownKind = try JSONValue.encode(run)
        unknownKind["pendingShop"]?["kind"] = "bazaar"
        XCTAssertThrowsError(try unknownKind.decode(RunState.self))
    }

    /// The rule of F5-63 holds for `pendingShop` only: an unknown key elsewhere in the save is decoded as before, and
    /// `pendingReward` keeps its own rule (F5-55).
    func test_SV_31_unknownKeysOutsideTheShopKeepTheirRules() throws {
        var run = try busyShopRun()
        run.hero.gear["weapon"] = GearInstance(defID: "gearBase.spear", rarity: .common, lines: [GearLine(stat: "speed", amountMilli: 1000)])
        var payload = try JSONValue.encode(run)
        payload["somethingNew"] = 1
        payload["hero"]?["gear"]?["weapon"]?["bonus"] = true
        payload["board"]?["extra"] = "x"
        XCTAssertEqual(try payload.decode(RunState.self), run)
    }

    // MARK: Crash recovery (P-2)

    /// A crash at every write step while saving the step onto a shop visit (the board before, the visit after) and while
    /// saving a changed visit: the save holds the old or the new state, never a half one, and nothing is quarantined.
    func test_SV_31_aCrashAtEveryWriteStepKeepsAWholeState() throws {
        let before = try boardRun(seed: 0x55_0401)
        let opened = try shopRun(from: before)
        let busy = try busyShopRun()
        XCTAssertEqual(opened.pendingShop?.tile, busy.pendingShop?.tile, "the same visit, before and after purchases")
        for (label, old, new) in [("open", before, opened), ("buy", opened, busy), ("leave", busy, before)] {
            for step in SaveManager.WriteStep.allCases {
                let sub = "\(label)-\(step)"
                try manager(sub).save(old, as: saveName)
                var failing = manager(sub)
                failing.faultInjection = { if $0 == step { throw CocoaError(.fileWriteUnknown) } }
                XCTAssertThrowsError(try failing.save(new, as: saveName), "\(label) \(step)")
                let loaded = try XCTUnwrap(try manager(sub).load(RunState.self, from: saveName, database: db, balance: balance), "\(label) \(step)")
                XCTAssertTrue(loaded.document == old || loaded.document == new, "\(label) \(step): neither the old nor the new state")
                XCTAssertTrue(incompatibleReasons(loaded.notes).isEmpty, "\(label) \(step): \(loaded.notes)")
                let quarantine = manager(sub).quarantineDirectory.path
                XCTAssertEqual((try? FileManager.default.contentsOfDirectory(atPath: quarantine)) ?? [], [], "\(label) \(step): nothing was broken")
                // Resumed, the run is taken as it was saved; a visit keeps its offer exactly.
                let (resumed, _) = try XCTUnwrap(try RunManager.resume(from: manager(sub), database: db, balance: balance))
                XCTAssertEqual(resumed.run, loaded.document, "\(label) \(step)")
            }
        }
    }

    // MARK: SV-26 — migration and the golden SHA

    /// A v2 payload can never hold a shop visit: `pendingShop` or the phase `shop` is refused by the migration (both
    /// are new in v3). The golden migration stays byte-identical, with `pendingShop` absent.
    func test_SV_26_aV2RunWithAShopIsRefusedAndTheGoldenStays() throws {
        let golden = try bundled("saves/run_v2_migrated_v3.json")
        XCTAssertEqual(SHA256.hex(golden), RewardSaveTests.migratedV3SHA256)
        let v2 = try SaveEnvelope.parse(try bundled("saves/run_v2.json")).payload
        let migrated = try MigrationRegistry.production.migrate(v2, kind: .run, from: 2, to: 3)
        XCTAssertEqual(Data((migrated.canonicalString() + "\n").utf8), golden)
        XCTAssertNil(migrated["pendingShop"], "the migration sets nothing")
        XCTAssertNil(try migrated.decode(RunState.self).pendingShop)

        var withShop = v2
        withShop["pendingShop"] = ["kind": "peddler"]
        XCTAssertThrowsError(try MigrationRegistry.production.migrate(withShop, kind: .run, from: 2, to: 3)) {
            XCTAssertTrue("\($0)".contains("pendingShop"), "\($0)")
        }
        var shopPhase = v2
        shopPhase["phase"] = "shop"
        XCTAssertThrowsError(try MigrationRegistry.production.migrate(shopPhase, kind: .run, from: 2, to: 3))
    }
}
