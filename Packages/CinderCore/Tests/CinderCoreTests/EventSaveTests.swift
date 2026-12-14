import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.6-3: savegame v3 with the phase `event`, `pendingEvent`, `eventCycles`, `curses` and the Thief fight
/// (`encounter` thief, `combat.stolenGold`) (F5-78 E2, F5-81, F5-85, F5-91). SV-32: round trip and canonical JSON, the
/// existing saves unchanged, invariants (directly and through the SaveManager), content checks with the executable-option
/// rule (V2), strict keys (V4), loading draws and changes nothing, a crash at every write step, and the phases `event`
/// (played since 5.6-5) and the Thief fight (played since 5.6-6, against the stub `enemy.thief` only, F5-96 D-2). SV-25 and SV-26 are extended in `SaveV2FrozenTests`, `SaveV2FreezeTests` and
/// `RunManagerTests`. Everything is written in temporary directories only.
final class EventSaveTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }
    let saveName = "active_run.json"

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-event-save-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func bundled(_ path: String) throws -> Data {
        try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/\(path)", withExtension: nil), path))
    }

    func envelope(_ payload: JSONValue, _ run: RunState) -> SaveEnvelope {
        SaveEnvelope(kind: .run, schemaVersion: RunState.currentSchemaVersion, appVersion: "test", contentHash: run.contentHash,
                     savedAt: SaveManager.timestamp(SaveFixtures.savedAt), payload: payload)
    }

    func incompatibleReasons(_ notes: [SaveManager.Note]) -> [String] {
        notes.compactMap { n -> String? in if case .incompatible(_, let r, _) = n { return r }; return nil }
    }

    // MARK: States

    /// A run with a generated board (phase `awaitingRoll`).
    func boardRun(seed: UInt64 = 0x56_0301) throws -> RunState {
        var m = try RunManager(run: try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                                          stage: "stage.gravefields", meta: .empty, database: db, balance: balance),
                               database: db, balance: balance)
        _ = try m.apply(.beginRun)
        return m.run
    }

    func rowDie(_ run: RunState) -> DieIID { run.hero.dice.first { $0.location.area == .row }!.iid }

    /// `run` on the Voorteken (good) or Onheil (bad) tile in phase `event`.
    func eventRun(_ pool: EventPool = .bad, _ event: ContentID = "event.ash_rain", engrave: Bool = false,
                  seed: UInt64 = 0x56_0301) throws -> RunState {
        var run = try boardRun(seed: seed)
        let tile = try XCTUnwrap(run.board.tiles.firstIndex(of: PendingEvent.tile(of: pool)), "\(pool) tile on the board")
        run.board.position = tile
        run.phase = .event
        run.pendingEvent = PendingEvent(event: event, tile: tile, pool: pool, node: engrave ? .engrave(die: rowDie(run)) : .options)
        XCTAssertEqual(run.invariantViolations(), [])
        return run
    }

    /// The content with `events` back as stubs (no event spec, F5-91), the hash unchanged: the real content is not touched.
    func stubbed(_ events: [ContentID]) -> ContentDatabase {
        var defs = db.definitions
        for id in events { defs[id]!.status = .stub }
        return ContentDatabase(profile: db.profile, packs: db.packs, definitions: defs, localization: db.localization,
                               locOrigin: db.locOrigin, tags: db.tags, deprecated: db.deprecated, contentHash: db.contentHash)
    }

    /// A board run with both cycles and a curse: valid with the content (no event is pending).
    func cycledRun() throws -> RunState {
        var run = try boardRun()
        run.setEventCycle(.good, EventCycleState(used: ["event.lost_pilgrim", "event.old_smith"], last: "event.old_smith"))
        run.setEventCycle(.bad, EventCycleState(used: ["event.ash_rain"], last: "event.ash_rain"))
        run.curses = [RunCurse(modifier: "modifier.curse_slow", floorsLeft: 1)]
        XCTAssertEqual(violations(run), [])
        return run
    }

    /// A Thief fight in progress on the board (encounter thief with `stolenGold`); since 5.6-6 against the Thief itself,
    /// the stub `enemy.thief` built from `scaling.thief` (F5-92 T1, F5-96 D-2).
    func thiefRun(stolen: Int) throws -> RunState {
        var run = try boardRun()
        try EnemyFactory(database: db, balance: balance).start(&run, enemy: nil, encounter: .thief)
        run.combat!.stolenGold = stolen
        run.phase = .combat
        XCTAssertEqual(violations(run), [])
        return run
    }

    func violations(_ run: RunState) -> [String] {
        run.invariantViolations() + run.contentViolations(database: db, balance: balance)
    }

    // MARK: SV-32 — round trip and canonical JSON

    /// Every new field survives encoding, the envelope, the SaveManager and decoding byte for byte; saving the loaded
    /// state again gives the same bytes.
    func test_SV_32_theEventFieldsRoundTripByteForByte() throws {
        let states: [(String, RunState)] = [
            ("bad event", try eventRun(.bad, "event.ash_rain")),
            ("good event", try eventRun(.good, "event.lost_pilgrim")),
            ("engraving node", try eventRun(.good, "event.old_smith", engrave: true)),
            ("cycles and curse", try cycledRun()),
            ("thief without gold", try thiefRun(stolen: 0)),
            ("thief with gold", try thiefRun(stolen: 37)),
        ]
        for (label, run) in states {
            let json = try JSONValue.encode(run)
            let decoded = try json.decode(RunState.self)
            XCTAssertEqual(decoded, run, label)
            XCTAssertEqual(try JSONValue.encode(decoded).canonicalString(), json.canonicalString(), label)

            // A pending event is loaded without content here (written in 5.6-3, when it had no event spec yet; the content
            // check of a pending event has its own tests); the other states with it.
            let content = run.pendingEvent == nil
            let m = manager(label.replacingOccurrences(of: " ", with: "-"))
            try m.save(run, as: saveName)
            let bytes = try Data(contentsOf: m.url(saveName))
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: content ? db : nil,
                                                  balance: content ? balance : nil), label)
            XCTAssertEqual(loaded.document, run, label)
            XCTAssertEqual(loaded.source, .primary, label)
            XCTAssertTrue(incompatibleReasons(loaded.notes).isEmpty, "\(label): \(loaded.notes)")
            try m.save(loaded.document, as: saveName)
            XCTAssertEqual(try Data(contentsOf: m.url(saveName)), bytes, "\(label): load → save gives the same bytes")
        }
    }

    /// The canonical form: the node as `{kind}` or `{kind, die}`; no empty pool, no empty `eventCycles`, no empty list of
    /// curses and no `stolenGold` outside a Thief fight; a run without events holds none of the new keys.
    func test_SV_32_canonicalJSON() throws {
        let plain = try boardRun()
        let json = try JSONValue.encode(plain)
        for key in ["pendingEvent", "eventCycles", "curses"] { XCTAssertNil(json[key], key) }

        let options = try JSONValue.encode(try eventRun())
        XCTAssertEqual(options["pendingEvent"]?["node"], ["kind": "options"])
        XCTAssertEqual(Set(try XCTUnwrap(options["pendingEvent"]?.objectValue).keys), PendingEvent.keys)
        let engraving = try eventRun(.good, "event.old_smith", engrave: true)
        XCTAssertEqual(try JSONValue.encode(engraving)["pendingEvent"]?["node"],
                       ["kind": "engrave", "die": try JSONValue.encode(rowDie(engraving))])

        // An empty pool is removed, and the field with the last pool; a filled pool comes back.
        var run = try cycledRun()
        let cycles = try JSONValue.encode(run)["eventCycles"]
        XCTAssertEqual(Set(try XCTUnwrap(cycles?.objectValue).keys), EventCycles.keys)
        XCTAssertEqual(Set(try XCTUnwrap(cycles?["good"]?.objectValue).keys), EventCycleState.keys)
        XCTAssertEqual(Set(try XCTUnwrap(JSONValue.encode(run)["curses"]?.arrayValue?.first?.objectValue).keys), RunCurse.keys)
        run.setEventCycle(.good, EventCycleState())
        XCTAssertNil(try JSONValue.encode(run)["eventCycles"]?["good"])
        XCTAssertNotNil(run.eventCycles)
        run.setEventCycle(.bad, EventCycleState())
        XCTAssertNil(run.eventCycles)
        XCTAssertNil(try JSONValue.encode(run)["eventCycles"])
        run.setEventCycle(.bad, EventCycleState(used: ["event.toll_gate"], last: "event.toll_gate"))
        XCTAssertEqual(run.eventCycle(.bad).last, "event.toll_gate")
        XCTAssertEqual(run.eventCycle(.good), EventCycleState())

        // A normal fight has no stolenGold key.
        var fight = try boardRun()
        try EnemyFactory(database: db, balance: balance).start(&fight, enemy: "enemy.ash_wraith", encounter: .normal)
        fight.phase = .combat
        XCTAssertNotNil(try JSONValue.encode(fight)["combat"])
        XCTAssertNil(try JSONValue.encode(fight)["combat"]?["stolenGold"])
        XCTAssertEqual(try JSONValue.encode(try thiefRun(stolen: 0))["combat"]?["stolenGold"], 0)
    }

    /// The cycle that `EventCycle.draw` leaves, saved with `setEventCycle`, always meets the invariants (`last` in
    /// `used`, never an empty pool), across cycle ends, for both pools and many seeds.
    func test_SV_32_everyDrawnCycleIsAValidSave() throws {
        let base = try boardRun()
        let pools: [EventPool: [ContentID]] = [.good: ["event.lost_pilgrim", "event.old_smith", "event.raven_gift"],
                                               .bad: ["event.ash_rain", "event.toll_gate"]]
        for seed in UInt64(1)...60 {
            var run = base
            run.rng = RNGStreams(seed: seed)
            for step in 0..<9 {
                let pool: EventPool = step % 2 == 0 ? .good : .bad
                var cycle = run.eventCycle(pool)
                _ = EventCycle.draw(from: pools[pool]!, cycle: &cycle, rng: &run.rng)
                run.setEventCycle(pool, cycle)
                XCTAssertEqual(violations(run), [], "seed \(seed) step \(step)")
                XCTAssertEqual(try JSONValue.encode(run).decode(RunState.self), run)
            }
        }
    }

    // MARK: SV-32 — the existing saves stay as they are

    /// Condition 1: every save fixture and golden file keeps its bytes (SHA-256 taken at 6b6e6d2, before step 5.6-3; the
    /// golden files regenerated after the outcome comparison in step 5.6-4, issue #44 and step 5.6-6 (new content hash:
    /// `winBonus` and the English name of the Thief), F5-11: only hashes and state SHAs differ; again in step 5.8,
    /// F5-126: Schaduw Groeit ready and the DT-12 shadow fight added, the other lines equal apart from hashes; again in
    /// step 5.10, F5-127: Stage 2–3 content ready and two DT-12 lines for Stage 2 and 3 added, the other lines equal
    /// apart from hashes; again for issue #13 and #44, F5-129 and F5-131: four DT-12 lines for the Stage 2–3 champion
    /// and boss added and seven Dutch texts rewritten, the other lines equal apart from hashes; again for issue #19,
    /// F5-134: Asgeest 48 and Rouwwolf 54 HP, only the fights against these two changed, the boss continuation equal
    /// apart from hashes; again for issue #54, F5-136: five blessings and two talismans ready, every file equal apart
    /// from hashes; again for O-16, F5-141: boss HP × 16 and ATK × 0,7, only the boss fights changed; again for O-23,
    /// F5-144: Schaduwwacht × 1,2 and the Poort heals 20 %, only the DT-12 shadow fight changed; again for the Poort text
    /// (20 %, F5-145), every file equal apart from hashes; again for the gear chance of a normal fight, 0,3 → 0,45
    /// (F5-149), every file equal apart from hashes; again for Fase 6, F6-4: relics, uniques, shield bases, four
    /// enemies and group fights, every file equal apart from hashes; again for IJzeren Zegel +2 Def, F6-10, every file
    /// equal apart from hashes; again for the Grafhond cooldown 3 → 4, F6-11, only fights with the Grafhond changed in HP
    /// and events, no outcome), and
    /// the v2 fixtures load without any of the new fields; the migrated golden encodes to its own bytes again.
    func test_SV_32_existingFixturesAndGoldensAreByteIdentical() throws {
        let pinned: [String: String] = [
            "saves/profile_v1.json": "1b03a9c07025d60b8e5137e5c5fbecf8ced336b283a68938ec68fd9b077284d6",
            "saves/run_v1.json": "c92198402a996ee326340046d03949f521771326dcfcb605e70b3b229688f532",
            "saves/run_v1_migrated_v2.json": "4e322a5ba01294c47cfde77d76187352193976faab5bcaa9011cbe3af7f763f5",
            "saves/run_v2.json": "a673da2eb1a5ae16a5b7b4be1c68f0b8ed72296fa7891cc0d850bd218a680ee7",
            "saves/run_v2_migrated_v3.json": "66931d73c9d35156213bd0f687704ea05ba07d0a12bc58a3ca6a38c0da140d11",
            "saves/settings_v1.json": "782ea2c97e5247cf2199ef5d3909673409fa187dd292f28a5d5ab5289ca72fc0",
            "golden/dt12_fights.json": "978da449f114b76d41fb15853fb75a5882bd91dedd1bad87f4b1158e50099cfb",
            "golden/int05_matrix.json": "206806d249eb38032dd7dd8dbea6873a9cbc19d345a9cb09d95c18e7a4e0dfd0",
            "golden/run_v2_continuation.json": "c667450346510bde2b3acc35325da1a42765886fdf3c70f8a8164ba7884bc430",
        ]
        for (path, sha) in pinned { XCTAssertEqual(SHA256.hex(try bundled(path)), sha, path) }
        for (name, sha) in SaveFixtures.frozen { XCTAssertEqual(pinned["saves/\(name)"], sha, name) }

        let golden = try bundled("saves/run_v2_migrated_v3.json")
        let migrated = try JSONValue.parse(golden).decode(RunState.self)
        XCTAssertNil(migrated.pendingEvent)
        XCTAssertNil(migrated.eventCycles)
        XCTAssertNil(migrated.curses)
        XCTAssertNil(migrated.combat?.stolenGold)
        XCTAssertNotEqual(migrated.combat?.encounter, .thief)
        XCTAssertEqual(Data((try JSONValue.encode(migrated).canonicalString() + "\n").utf8), golden)

        try bundled("saves/run_v2.json").write(to: dir.appendingPathComponent(saveName))
        let loaded = try XCTUnwrap(try SaveManager(directory: dir, appVersion: "test").load(RunState.self, from: saveName,
                                                                                            database: db, balance: balance))
        XCTAssertNil(loaded.document.pendingEvent)
        XCTAssertNil(loaded.document.eventCycles)
        XCTAssertNil(loaded.document.curses)
        XCTAssertTrue(incompatibleReasons(loaded.notes).isEmpty, "\(loaded.notes)")
    }

    // MARK: SV-32 — invariants, directly and through the SaveManager

    /// Every invariant of the new fields: the state is refused by `invariantViolations` with its message, and a saved
    /// file with it is incompatible through the SaveManager (the backup is loaded, the bad primary is kept as it was).
    func test_SV_32_theInvariantsOfTheEventFields() throws {
        let event = try eventRun()
        let smith = try eventRun(.good, "event.old_smith", engrave: true)
        let cycled = try cycledRun()
        let thief = try thiefRun(stolen: 12)
        var normal = try boardRun()
        try EnemyFactory(database: db, balance: balance).start(&normal, enemy: "enemy.ash_wraith", encounter: .normal)
        normal.phase = .combat
        let reserve = event.hero.dice.first { $0.location.area != .row }?.iid
        let cases: [(String, RunState, (inout RunState) -> Void, String)] = [
            ("phase without event", event, { $0.pendingEvent = nil }, "phase event without a pending event"),
            ("event outside phase", event, { $0.phase = .awaitingRoll }, "phase awaitingRoll with a pending event"),
            ("event without board", event, { $0.board = BoardState(tiles: [], position: 0, beacons: [], shadows: []) },
             "a pending event without a generated board"),
            ("tile outside board", event, { $0.pendingEvent!.tile = 999 }, "pending event on tile 999 outside the board"),
            ("good event on Onheil", event, { $0.pendingEvent!.pool = .good }, "and not tile.omen"),
            ("bad event on Voorteken", smith, { $0.pendingEvent!.pool = .bad }, "and not tile.doom"),
            ("engraving in another event", smith, { $0.pendingEvent!.event = "event.lost_pilgrim" }, "an engraving node in event.lost_pilgrim"),
            ("engraving an unknown die", smith, { $0.pendingEvent!.node = .engrave(die: DieIID(999)) }, "d999, which is not a die in the Slagrij"),
            ("cycles without a pool", cycled, { $0.eventCycles = EventCycles() }, "eventCycles without a pool"),
            ("an empty pool", cycled, { $0.eventCycles!.good = EventCycleState() }, "eventCycles.good with an empty cycle"),
            ("a pool without last", cycled, { $0.eventCycles!.bad = EventCycleState(used: ["event.ash_rain"]) }, "eventCycles.bad without last"),
            ("last not in used", cycled, { $0.eventCycles!.bad = EventCycleState(used: ["event.ash_rain"], last: "event.toll_gate") },
             "eventCycles.bad.last event.toll_gate is not in used"),
            ("no curse", cycled, { $0.curses = [] }, "an empty list of curses"),
            ("a curse at 0", cycled, { $0.curses![0].floorsLeft = 0 }, "with 0 floors left"),
            ("a curse at 3", cycled, { $0.curses![0].floorsLeft = 3 }, "with 3 floors left"),
            ("a curse twice", cycled, { $0.curses = [RunCurse(modifier: "modifier.curse_slow", floorsLeft: 1),
                                                     RunCurse(modifier: "modifier.curse_slow", floorsLeft: 2)] }, "a curse twice"),
            ("curses out of order", cycled, { $0.curses = [RunCurse(modifier: "modifier.z", floorsLeft: 1),
                                                           RunCurse(modifier: "modifier.curse_slow", floorsLeft: 2)] },
             "curses not in modifier order"),
            ("thief without stolenGold", thief, { $0.combat!.stolenGold = nil }, "a thief fight without stolenGold"),
            ("stolenGold in a normal fight", normal, { $0.combat!.stolenGold = 5 }, "stolenGold in a normal fight"),
            ("negative stolenGold", thief, { $0.combat!.stolenGold = -1 }, "stolenGold -1 < 0"),
        ] + (reserve.map { iid in [("engraving a reserve die", smith, { (r: inout RunState) in r.pendingEvent!.node = .engrave(die: iid) },
                                    "\(iid), which is not a die in the Slagrij")] } ?? [])
        for (label, ok, change, expected) in cases {
            var bad = ok
            change(&bad)
            let direct = bad.invariantViolations()
            XCTAssertTrue(direct.contains { $0.contains(expected) }, "\(label): \(direct)")

            // Through the SaveManager: without content for a pending event (as written in 5.6-3), else with it.
            let content = ok.pendingEvent == nil
            let m = manager(label.replacingOccurrences(of: " ", with: "-"))
            try m.save(ok, as: saveName)
            try m.save(ok, as: saveName)   // primary and backup
            let file = envelope(try JSONValue.encode(bad), bad)
            try file.data.write(to: m.url(saveName))
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: content ? db : nil,
                                                  balance: content ? balance : nil), label)
            XCTAssertEqual(loaded.source, .backup, label)
            XCTAssertEqual(loaded.document, ok, "\(label): the backup is loaded as saved")
            XCTAssertTrue(incompatibleReasons(loaded.notes).contains { $0.contains(expected) }, "\(label): \(loaded.notes)")
            XCTAssertEqual(try Data(contentsOf: m.url(saveName)), file.data, "\(label): the bad primary is kept")
        }
    }

    // MARK: SV-32 — content checks and the executable option (V2)

    /// A pending event whose record has no spec (here: a content variant with the event as a stub again): every handled
    /// event in both pools and both nodes is incompatible through the SaveManager and refused by the RunManager, so a run
    /// can never get stuck in it (F5-91 V2). With the real content (since 5.6-4) the same event is valid.
    func test_SV_32_aPendingEventWithoutAnExecutableOptionIsIncompatible() throws {
        let events = EventRules.handlers.keys.sorted()
        XCTAssertEqual(events.count, 13, "twelve events and, since step 5.8, Schaduw Groeit")
        for id in events {
            for node in [false, true] where !node || id == PendingEvent.engravingEvent {
                let pool: EventPool = ["event.lost_pilgrim", "event.candle_window", "event.forgotten_grave", "event.singing_well",
                                       "event.old_smith", "event.raven_gift"].contains(id) ? .good : .bad
                let run = try eventRun(pool, id, engrave: node)
                // Since step 5.6-4 the real content can execute it; a content in which it is a stub again cannot.
                XCTAssertEqual(run.contentViolations(database: db, balance: balance), [], "\(id): valid with the real content")
                let stub = stubbed([id])
                let content = run.contentViolations(database: stub, balance: balance)
                XCTAssertTrue(content.contains { $0.contains("\(id) has no event spec in the content, so no option can be executed (F5-91)") },
                              "\(id): \(content)")
                XCTAssertThrowsError(try RunManager(run: run, database: stub, balance: balance), "\(id)") { error in
                    guard case .invalidRun(let problems)? = error as? RunManager.Error else { return XCTFail("\(error)") }
                    XCTAssertTrue(problems.contains { $0.contains("F5-91") }, "\(problems)")
                }
                let m = manager("\(id)-\(node)")
                try m.save(run, as: saveName)
                // Only this file: no valid backup, so loading refuses the save as incompatible; the file is kept.
                XCTAssertThrowsError(try m.load(RunState.self, from: saveName, database: stub, balance: balance), "\(id)") {
                    XCTAssertTrue("\($0)".contains("is intact but cannot be read by this version"), "\($0)")
                    XCTAssertTrue("\($0)".contains("F5-91"), "\($0)")
                }
                XCTAssertTrue(FileManager.default.fileExists(atPath: m.url(saveName).path), "\(id): the primary is kept")
                XCTAssertThrowsError(try RunManager.resume(from: m, database: stub, balance: balance), "\(id)")
            }
        }
    }

    /// The rule of V2 with an event spec (as 5.6-4 parses it from the content; here given by the test): a pending event is
    /// valid only when it can still be executed with the current content and BalanceConfig. A content change that leaves
    /// no legal option, a spec of the other pool or with other options, a record that is not ready, unknown or not an
    /// event: incompatible. Nothing is chosen in its place, and the check changes nothing in the run.
    func test_SV_32_theExecutableOptionRuleWithAnEventSpec() throws {
        let crooked = EventSpec(id: "event.crooked_dice", pool: .bad, options: [.init(key: "a", goldCost: 0), .init(key: "b", goldCost: 40)], numbers: [:])
        var ready = db.definitions
        for id in EventRules.handlers.keys { ready[id]!.status = .ready }
        let readyDB = ContentDatabase(profile: db.profile, packs: db.packs, definitions: ready, localization: db.localization,
                                      locOrigin: db.locOrigin, tags: db.tags, deprecated: db.deprecated, contentHash: db.contentHash)
        var run = try eventRun(.bad, "event.crooked_dice")
        run.hero.gold = 45
        for i in run.hero.dice.indices { run.hero.dice[i].location = .reserve(i) }   // no die for option A
        XCTAssertEqual(run.invariantViolations(), [])
        func check(_ run: RunState, _ spec: EventSpec?, _ database: ContentDatabase) -> [String] {
            run.eventContentViolations(database: database, balance: balance) { $0 == spec?.id ? spec : nil }
        }
        let before = try JSONValue.encode(run).canonicalString()
        let rng = run.rng
        XCTAssertEqual(check(run, crooked, readyDB), [], "option B (40 gold) can be executed")
        XCTAssertEqual(try JSONValue.encode(run).canonicalString(), before, "the check changes nothing")
        XCTAssertEqual(run.rng, rng)

        // A content change after saving: B now costs 50 and the hero has 45 → no legal option → incompatible.
        let dearer = EventSpec(id: crooked.id, pool: .bad, options: [.init(key: "a", goldCost: 0), .init(key: "b", goldCost: 50)], numbers: [:])
        XCTAssertEqual(check(run, dearer, readyDB), ["pending event: event.crooked_dice has no legal option with the current content (F5-91)"])
        var poor = run
        poor.hero.gold = 39
        XCTAssertEqual(check(poor, crooked, readyDB), ["pending event: event.crooked_dice has no legal option with the current content (F5-91)"])

        // The spec belongs to the other pool, or its options do not match the handler.
        let otherPool = EventSpec(id: crooked.id, pool: .good, options: crooked.options, numbers: [:])
        XCTAssertEqual(check(run, otherPool, readyDB), ["pending event: event.crooked_dice is a good event, saved as bad"])
        let otherOptions = EventSpec(id: crooked.id, pool: .bad, options: [.init(key: "a", goldCost: 0)], numbers: [:])
        XCTAssertTrue(check(run, otherOptions, readyDB).contains { $0.contains("cannot be executed with the current content") })

        // The record: not ready (a content variant with the event as a stub; the real content is ready since 5.6-4),
        // unknown, not an event.
        XCTAssertTrue(check(run, crooked, stubbed(["event.crooked_dice"])).contains("pending event: event.crooked_dice is not ready (stub)"))
        var unknown = run
        unknown.pendingEvent!.event = "event.nowhere"
        XCTAssertTrue(check(unknown, nil, readyDB).contains("pending event: unknown content ID event.nowhere"))
        XCTAssertTrue(check(unknown, nil, readyDB).contains("pending event: event.nowhere has no handler"))
        var notAnEvent = run
        notAnEvent.pendingEvent!.event = "die.bone"
        XCTAssertTrue(check(notAnEvent, nil, readyDB).contains { $0.contains("die.bone is a die") })

        // The engraving node of De Oude Smid: executable while the die can be engraved or the engraving skipped.
        let smithSpec = EventSpec(id: "event.old_smith", pool: .good, options: [.init(key: "a", goldCost: 0), .init(key: "b", goldCost: 0)], numbers: [:])
        let smith = try eventRun(.good, "event.old_smith", engrave: true)
        XCTAssertEqual(check(smith, smithSpec, readyDB), [])
    }

    /// The IDs of the cycles exist and are events (they need not be ready: a stub is skipped when drawing, F5-83); with a
    /// spec they belong to their pool. A curse names an existing modifier.
    func test_SV_32_contentChecksOfCyclesAndCurses() throws {
        let run = try cycledRun()
        let cases: [(String, (inout RunState) -> Void, String)] = [
            ("unknown event", { $0.eventCycles!.bad = EventCycleState(used: ["event.gone"], last: "event.gone") }, "eventCycles.bad: unknown content ID event.gone"),
            ("not an event", { $0.eventCycles!.good = EventCycleState(used: ["die.bone"], last: "die.bone") }, "eventCycles.good: die.bone is a die"),
            ("unknown modifier", { $0.curses = [RunCurse(modifier: "modifier.gone", floorsLeft: 1)] }, "curse: unknown content ID modifier.gone"),
            ("not a modifier", { $0.curses = [RunCurse(modifier: "die.bone", floorsLeft: 1)] }, "curse: die.bone is a die"),
        ]
        for (label, change, expected) in cases {
            var bad = run
            change(&bad)
            XCTAssertEqual(bad.invariantViolations(), [], label)
            XCTAssertTrue(bad.contentViolations(database: db, balance: balance).contains(expected), label)
            let m = manager(label.replacingOccurrences(of: " ", with: "-"))
            try m.save(run, as: saveName)
            try m.save(run, as: saveName)
            try envelope(try JSONValue.encode(bad), bad).data.write(to: m.url(saveName))
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance), label)
            XCTAssertEqual(loaded.source, .backup, label)
            XCTAssertTrue(incompatibleReasons(loaded.notes).contains { $0.contains(expected) }, "\(label): \(loaded.notes)")
        }
        // With a spec: an event in the wrong pool.
        let spec = EventSpec(id: "event.ash_rain", pool: .bad, options: [.init(key: "a", goldCost: 0)], numbers: [:])
        var wrong = run
        wrong.eventCycles!.good = EventCycleState(used: ["event.ash_rain"], last: "event.ash_rain")
        XCTAssertEqual(wrong.eventContentViolations(database: db, balance: balance) { $0 == spec.id ? spec : nil },
                       ["eventCycles.good: event.ash_rain is a bad event"])
        XCTAssertEqual(run.eventContentViolations(database: db, balance: balance) { $0 == spec.id ? spec : nil }, [])
    }

    // MARK: SV-32 — strict keys (V4)

    /// An unknown key anywhere in the new fields is a decoding error and makes the save incompatible (P-1): the good
    /// backup is loaded, the bad primary is kept as it was and copied to `corrupt/`. So is an unknown node kind.
    func test_SV_32_anUnknownKeyIsIncompatible() throws {
        let event = try eventRun(.good, "event.old_smith", engrave: true)
        let options = try eventRun()
        let cycled = try cycledRun()
        let thief = try thiefRun(stolen: 3)
        func curse(_ edit: @escaping (inout JSONValue) -> Void) -> (inout JSONValue) -> Void {
            { p in
                guard case .array(var items)? = p["curses"] else { return }
                edit(&items[0])
                p["curses"] = .array(items)
            }
        }
        let cases: [(String, RunState, (inout JSONValue) -> Void, String)] = [
            ("pendingEvent.cost", event, { $0["pendingEvent"]?["cost"] = 30 }, "unknown keys in pendingEvent: cost"),
            ("pendingEvent.options", options, { $0["pendingEvent"]?["options"] = ["a"] }, "unknown keys in pendingEvent: options"),
            ("node engrave.face", event, { $0["pendingEvent"]?["node"]?["face"] = 2 }, "unknown keys in pendingEvent.node: face"),
            ("node options.die", options, { $0["pendingEvent"]?["node"]?["die"] = 1 }, "unknown keys in pendingEvent.node: die"),
            ("node kind", options, { $0["pendingEvent"]?["node"]?["kind"] = "reroll" }, "pendingEvent.node has an unknown kind: reroll"),
            ("node without kind", options, { $0["pendingEvent"]?["node"] = [:] }, "pendingEvent.node without a kind"),
            ("eventCycles.extra", cycled, { $0["eventCycles"]?["neutral"] = [:] }, "unknown keys in eventCycles: neutral"),
            ("eventCycles.good.count", cycled, { $0["eventCycles"]?["good"]?["count"] = 2 }, "unknown keys in eventCycles.good: count"),
            ("eventCycles.bad.next", cycled, { $0["eventCycles"]?["bad"]?["next"] = "event.toll_gate" }, "unknown keys in eventCycles.bad: next"),
            ("curses[0].stacks", cycled, curse { $0["stacks"] = 1 }, "unknown keys in curses[0]: stacks"),
        ]
        for (label, run, change, expected) in cases {
            var payload = try JSONValue.encode(run)
            change(&payload)
            XCTAssertThrowsError(try payload.decode(RunState.self), label) {
                XCTAssertTrue("\($0)".contains(expected), "\(label): \($0)")
            }
            let m = manager(label.replacingOccurrences(of: "[", with: "_").replacingOccurrences(of: "]", with: "_"))
            try m.save(run, as: saveName)
            try m.save(run, as: saveName)   // primary and backup
            let bad = envelope(payload, run)
            try bad.data.write(to: m.url(saveName))
            let content = run.pendingEvent == nil
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: content ? db : nil,
                                                  balance: content ? balance : nil), label)
            XCTAssertEqual(loaded.source, .backup, label)
            XCTAssertEqual(loaded.document, run, label)
            XCTAssertTrue(incompatibleReasons(loaded.notes).contains { $0.contains(expected) }, "\(label): \(incompatibleReasons(loaded.notes))")
            XCTAssertEqual(try Data(contentsOf: m.url(saveName)), bad.data, "\(label): the bad primary is kept as it was")
            XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: m.quarantineDirectory.path).isEmpty, label)
        }
        // `stolenGold` lives in the CombatState, which keeps its own rules: the strict rule is only for the new objects.
        var payload = try JSONValue.encode(thief)
        payload["combat"]?["somethingNew"] = 1
        XCTAssertEqual(try payload.decode(RunState.self), thief)
        // Required keys: a missing one is an error; `null` is absent.
        for key in PendingEvent.keys.sorted() {
            var missing = try JSONValue.encode(event)
            missing["pendingEvent"]?[key] = nil
            XCTAssertThrowsError(try missing.decode(RunState.self), "missing \(key)")
        }
        var engraveWithoutDie = try JSONValue.encode(event)
        engraveWithoutDie["pendingEvent"]?["node"]?["die"] = nil
        XCTAssertThrowsError(try engraveWithoutDie.decode(RunState.self))
        var nullCycles = try JSONValue.encode(cycled)
        nullCycles["eventCycles"] = .null
        nullCycles["curses"] = .null
        var expected = cycled
        expected.eventCycles = nil
        expected.curses = nil
        XCTAssertEqual(try nullCycles.decode(RunState.self), expected)
        var notAnObject = try JSONValue.encode(cycled)
        notAnObject["eventCycles"] = ["event.ash_rain"]
        XCTAssertThrowsError(try notAnObject.decode(RunState.self))
    }

    // MARK: SV-32 — loading draws and changes nothing (condition 2)

    /// Loading, migrating and validating a save with the new fields draws from no stream and changes no value: the
    /// loaded state equals the saved one, every stream included; the content check (also with a spec, which evaluates
    /// the legal options on copies) leaves the run as it was.
    func test_SV_32_loadingDrawsAndChangesNothing() throws {
        for (label, run) in [("cycles", try cycledRun()), ("thief", try thiefRun(stolen: 9))] {
            let m = manager(label)
            try m.save(run, as: saveName)
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db, balance: balance))
            XCTAssertEqual(loaded.document, run, label)
            XCTAssertEqual(loaded.document.rng, run.rng, label)
            let (resumed, _) = try XCTUnwrap(try RunManager.resume(from: m, database: db, balance: balance))
            XCTAssertEqual(resumed.run, run, label)
        }
        // The candle (blessing options on a copy) and the crooked dice (the curse probed on a copy) under the content
        // check with a spec: no stream moves, nothing changes.
        for (id, pool, spec) in [("event.candle_window", EventPool.good,
                                  EventSpec(id: "event.candle_window", pool: .good, options: [.init(key: "a", goldCost: 0)], numbers: ["blessings": 2])),
                                 ("event.crooked_dice", .bad,
                                  EventSpec(id: "event.crooked_dice", pool: .bad, options: [.init(key: "a", goldCost: 0), .init(key: "b", goldCost: 40)], numbers: [:]))] {
            let run = try eventRun(pool, ContentID(id))
            let before = try JSONValue.encode(run).canonicalString()
            _ = run.eventContentViolations(database: db, balance: balance) { $0 == spec.id ? spec : nil }
            XCTAssertEqual(try JSONValue.encode(run).canonicalString(), before, id)
        }
        // The v2 → v3 migration of the fixture draws nothing and sets none of the new fields.
        let v2 = try SaveEnvelope.parse(try bundled("saves/run_v2.json")).payload
        let migrated = try MigrationRegistry.production.migrate(v2, kind: .run, from: 2, to: 3)
        XCTAssertEqual(migrated["rng"], v2["rng"])
        for key in ["pendingEvent", "eventCycles", "curses"] { XCTAssertNil(migrated[key], key) }
    }

    // MARK: SV-32 — atomic saving (condition 3)

    /// A crash at every write step while saving a state with the new fields: the save holds the old or the new state,
    /// never a half one, and nothing is quarantined; a failed save leaves the run in memory as it was.
    func test_SV_32_aCrashAtEveryWriteStepKeepsAWholeState() throws {
        let plain = try boardRun()
        let cycled = try cycledRun()
        var more = cycled
        more.curses = [RunCurse(modifier: "modifier.curse_slow", floorsLeft: 2)]
        more.setEventCycle(.bad, EventCycleState(used: ["event.ash_rain", "event.toll_gate"], last: "event.toll_gate"))
        let pairs: [(String, RunState, RunState, Bool)] = [
            ("onto cycles", plain, cycled, true),
            ("changed cycles", cycled, more, true),
            ("onto a thief fight", plain, try thiefRun(stolen: 21), true),
            ("onto an event", plain, try eventRun(), false),
            ("between nodes", try eventRun(.good, "event.old_smith"), try eventRun(.good, "event.old_smith", engrave: true), false),
        ]
        for (label, old, new, content) in pairs {
            for step in SaveManager.WriteStep.allCases {
                let sub = "\(label)-\(step)".replacingOccurrences(of: " ", with: "-")
                try manager(sub).save(old, as: saveName)
                var failing = manager(sub)
                failing.faultInjection = { if $0 == step { throw CocoaError(.fileWriteUnknown) } }
                let inMemory = new
                XCTAssertThrowsError(try failing.save(new, as: saveName), "\(label) \(step)")
                XCTAssertEqual(new, inMemory, "\(label) \(step): the run in memory is unchanged")
                let loaded = try XCTUnwrap(try manager(sub).load(RunState.self, from: saveName, database: content ? db : nil,
                                                                 balance: content ? balance : nil), "\(label) \(step)")
                XCTAssertTrue(loaded.document == old || loaded.document == new, "\(label) \(step): neither the old nor the new state")
                XCTAssertTrue(incompatibleReasons(loaded.notes).isEmpty, "\(label) \(step): \(loaded.notes)")
                let quarantine = manager(sub).quarantineDirectory.path
                XCTAssertEqual((try? FileManager.default.contentsOfDirectory(atPath: quarantine)) ?? [], [], "\(label) \(step)")
            }
        }
    }

    // MARK: The Thief fight (step 5.6-6)

    /// Since 5.6-6 the Thief fight is built and played (replaces the temporary path of 5.6-3..5.6-5): the EnemyFactory
    /// builds the Thief, a saved Thief fight loads and has its combat actions. The load check accepts the stub
    /// `enemy.thief` only in a Thief fight and a Thief fight only against it (F5-96 D-2); everything else stays as F4-74.
    func test_SV_32_theThiefFightIsPlayableSince5_6_6() throws {
        let thief = try thiefRun(stolen: 15)
        XCTAssertEqual(thief.combat?.enemy.id, EnemyFactory.thiefID)
        XCTAssertEqual(thief.combat?.enemy.traits, ["trait.flee"])
        let m = try RunManager(run: thief, database: db, balance: balance)
        XCTAssertEqual(m.legalActions(), [.combatStep])
        let saves = manager("thief-playable")
        try saves.save(thief, as: saveName)
        let loaded = try XCTUnwrap(try saves.load(RunState.self, from: saveName, database: db, balance: balance))
        XCTAssertEqual(loaded.document, thief)
        XCTAssertTrue(incompatibleReasons(loaded.notes).isEmpty, "\(loaded.notes)")
        XCTAssertEqual(try RunManager(run: loaded.document, database: db, balance: balance).legalActions(), [.combatStep])

        // A Thief fight against another enemy is incompatible.
        var other = thief
        other.combat!.enemy.id = "enemy.ash_wraith"
        XCTAssertEqual(violations(other), ["a thief fight against enemy.ash_wraith, not enemy.thief"])
        // The stub `enemy.thief` in any other fight stays refused (F4-74).
        for encounter in [CombatState.Encounter.normal, .champion, .shadow] {
            var stub = thief
            stub.combat!.encounter = encounter
            stub.combat!.stolenGold = nil
            XCTAssertEqual(violations(stub), ["enemy: enemy.thief is not ready (stub)"], "\(encounter)")
        }
        // The run phase after the fight is the board, as for every non-boss fight; a defeat ends the run.
        XCTAssertEqual(try RunState.phase(after: .victory, encounter: .thief), .awaitingRoll)
        XCTAssertEqual(try RunState.phase(after: .fled, encounter: .thief), .awaitingRoll)
        XCTAssertEqual(try RunState.phase(after: .defeat, encounter: .thief), .defeat)
    }

    /// Since 5.6-5 the phase `event` is played (before: loaded but without a legal action, step 5.6-4). A pending event of
    /// the real content loads, directly and through the SaveManager, and offers the same legal choices before and after
    /// the save (the options are not saved, F5-91 V1); the choice brings the run back to the board. Board steps now lead
    /// into the phase `event`, always with a pending event and its cycle.
    func test_SV_32_thePhaseEventLoadsAndIsPlayableSince5_6_5() throws {
        let run = try eventRun()
        let direct = try RunManager(run: run, database: db, balance: balance)
        XCTAssertEqual(direct.legalActions(), [.resolveEvent(.option(0))], "Aschregen has one option")
        let saved = manager("phase-event")
        try saved.save(run, as: saveName)
        let loaded = try XCTUnwrap(try saved.load(RunState.self, from: saveName, database: db, balance: balance))
        XCTAssertEqual(loaded.document, run)
        var resumed = try RunManager(run: loaded.document, database: db, balance: balance)
        XCTAssertEqual(resumed.legalActions(), direct.legalActions())
        _ = try resumed.apply(.resolveEvent(.option(0)))
        XCTAssertEqual(resumed.run.phase, .awaitingRoll)
        XCTAssertNil(resumed.run.pendingEvent)
        // Board steps lead into the phase `event`: only with a pending event, and the drawn event is the cycle's last.
        var m = try RunManager(run: try boardRun(seed: 0x56_0399), database: db, balance: balance)
        var reached = 0
        for _ in 0..<40 {
            guard let action = m.legalActions().first(where: { $0 != .skipChoice && $0 != .leaveShop }) ?? m.legalActions().first else { break }
            _ = try m.apply(action)
            XCTAssertEqual(m.run.phase == .event, m.run.pendingEvent != nil)
            if let pending = m.run.pendingEvent, pending.node == .options {
                XCTAssertEqual(m.run.eventCycle(pending.pool).last, pending.event)
                reached += 1
            }
        }
        XCTAssertGreaterThan(reached, 0, "the phase event was reached")
    }
}
