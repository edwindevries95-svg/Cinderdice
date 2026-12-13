import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 9.5a: the v2 reference fixture (a boss run in progress), its golden continuation (both answers to its
/// potion decision), the DT-12 golden fights, DT-13 (byte-identical saves), PT-09 and the migration of old saves.
/// Not frozen yet (9.5b follows after INT-05 and the EX tests).
///
/// Isolation: fixtures and golden files are read from the test bundle (a copy) and every save goes to a fresh
/// temporary directory; `test_nothingIsWrittenNextToTheFixtures` checks that the committed files never change.
final class SaveV2FreezeTests: XCTestCase {
    var dir: URL!
    var database: ContentDatabase!
    var balance: BalanceConfig!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-freeze-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        database = try PackLoader.load(profile: .expanded).database
        balance = try BalanceConfig.load(profile: .expanded)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    var harness: ResumeHarness { ResumeHarness(database: database, balance: balance) }

    func bundled(_ path: String) throws -> Data {
        try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/\(path)", withExtension: nil), path))
    }

    /// The fixture, loaded as after a restart: a copy in a fresh directory, a new SaveManager, a freshly loaded
    /// ContentDatabase and BalanceConfig.
    func loadFixture(_ name: String = "run_v2.json") throws -> SaveManager.Loaded<RunState> {
        let sub = dir.appendingPathComponent("load-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        try bundled("saves/\(name)").write(to: sub.appendingPathComponent("active_run.json"))
        let manager = SaveManager(directory: sub, appVersion: "test")
        return try XCTUnwrap(try manager.load(RunState.self, from: "active_run.json", database: try PackLoader.load(profile: .expanded).database,
                                               balance: try BalanceConfig.load(profile: .expanded)))
    }

    // MARK: The fixture

    func test_theFixtureIsABossRunInProgressAndLoadsCleanly() throws {
        let loaded = try loadFixture()
        let run = loaded.document
        // Since step 5.2 the v2 file migrates to v3 and its original bytes are kept next to it (F5-05, F5-08).
        XCTAssertEqual(loaded.notes.withoutContentChanges, [.migrated(from: 2, to: 3), .preservedOriginal(file: "active_run.json.v2")])
        XCTAssertEqual(loaded.source, .primary)
        XCTAssertEqual(loaded.envelope.schemaVersion, 2)
        XCTAssertEqual(run.schemaVersion, RunState.currentSchemaVersion)
        XCTAssertTrue(SaveFixtures.isReferencePoint(run), "potion decision, boss phase ≥ 2 with a pending phase, scheduled effects, budgets, rites")
        let c = try XCTUnwrap(run.combat)
        XCTAssertEqual(c.encounter, .boss)
        XCTAssertEqual(c.enemy.id, "boss.pale_toll")
        XCTAssertEqual(run.ruleset.ascension, balance.scaling.boss.phase3FromAscension)
        XCTAssertEqual(run.floor, 10)
        XCTAssertEqual(c.pendingDecision?.options, ["drink", "skip"])
        XCTAssertEqual(run.invariantViolations() + run.contentViolations(database: database, balance: balance), [])
        // Every RNG stream has moved (nine floors of board play, then the fight).
        let fresh = RNGStreams(seed: run.seed.value)
        for stream in RNGStream.allCases {
            var a = run.rng, b = fresh
            XCTAssertNotEqual(a.with(stream) { $0.next() }, b.with(stream) { $0.next() }, "\(stream)")
        }
        // A fight session accepts it as it is.
        XCTAssertNoThrow(try harness.session(run))
    }

    /// Fields the fixture leaves empty, each with the reason. Every other saved field is filled by the fixture; the
    /// format of these is checked by `test_theExceptionsRoundTripWithValues`.
    static let exceptions: [String: String] = [
        "board.shopIndex": "a v2 run has no generated board; the first board step sets it (F5-10, F5-16, SV-27)",
        "pendingChoice": "a fight in progress has no tile choice; filled in phase choice (step 5.3, BoardTileTests)",
        "pendingMove": "a fight in progress has no movement preview; filled in phase movementPreview (UT-RUN-01, SV-29)",
        "pendingReward": "a fight in progress has no reward waiting for a choice; filled in phase reward (step 5.4-5, RewardSaveTests)",
        "pendingShop": "a fight in progress has no shop visit; filled in phase shop (step 5.5-4, ShopSaveTests)",
        "pendingEvent": "a fight in progress has no event; filled in phase event (step 5.6-3, EventSaveTests)",
        "pendingMinigame": "a fight in progress has no game of Eenentwintig; filled in phase minigame (step 5.7 block 2, TwentyOneTests)",
        "eventCycles": "a v2 run has drawn no event; filled once a Voorteken or Onheil is drawn (step 5.6-3, EventSaveTests)",
        "curses": "a v2 run has no Ketenvloek; filled by its option A (step 5.6-3, EventSaveTests)",
        "duelStreak": "a v2 run has won no duel; filled by a won duel on the Duelkring (step 5.8, F5-121, ShadowDuelTests)",
        "combat.stolenGold": "the fixture fights a boss; only a Thief fight holds stolen gold (step 5.6-3, F5-85, EventSaveTests)",
        "combat.enemy.traits": "bosses have no traits (F4-77, CV-03); [ContentID] as in hero.blessings",
        "combat.enemySide.modifiers[].roundsLeft": "a boss only has permanent phase modifiers; the same TimedModifier is timed in combat.hero.modifiers[]",
        "combat.enemySide.modifiers[].source.iid": "the source of a phase modifier is the boss record, not a die; iid is filled in combat.hero.modifiers[]",
        "combat.enemySide.statuses": "no ready content applies a status in a boss fight (bosses have no traits, element faces are Fase 8); StatusInstance is filled in hero.statuses",
        "combat.hero.statuses": "no ready content applies a status in a boss fight (bosses have no traits, element faces are Fase 8); StatusInstance is filled in hero.statuses",
        "combat.lastRolls.enemy.rite.filledGap": "only a ★ wildcard that fills a gap in a straight sets it",
        "combat.lastRolls.hero.rite.filledGap": "only a ★ wildcard that fills a gap in a straight sets it",
        "combat.lastRolls.enemy.roll.dice[].iid": "enemy dice are no hero die instances (always nil for the enemy)",
        "combat.lastRolls.enemy.roll.dice[].rule": "no ready enemy die has a die rule; filled for the hero",
        "combat.lastRolls.enemy.roll.dice[].special": "no ready enemy die has a special face; filled for the hero",
        "combat.lastRolls.enemy.roll.fist": "the Vuist is only rolled by a side without dice",
        "combat.lastRolls.hero.roll.fist": "the Vuist is only rolled by a side without dice",
        "combat.group": "only a group fight of 2 or 3 enemies fills it (F6-6); the fixture is a 1v1 boss fight",
        "combat.pet.flags": "no pet rule sets a flag yet",
        "combat.scheduled[].source.iid": "the scheduled effect comes from the pet, not a die; iid is filled in combat.hero.modifiers[]",
        "extensions": "no EXPANSION module writes run state before Fase 8 (SV-12 covers blobs)",
        "hero.archetype": "no ready archetype yet",
        "hero.gear{}.affixes": "there is no affix content yet (gear loot, Fase 7); nothing reads affixes",
        "hero.upgrades": "no ready Teken (upgrade) yet",
        "metaSnapshot.startOption": "no ready start option yet",
        "ruleset.lab": "lab features exist only in the lab profile, never in expanded",
    ]

    func test_everySavedFieldIsUsedOrAnExceptionWithAReason() throws {
        let report = try FieldCoverage.report(try loadFixture().document)
        XCTAssertGreaterThan(report.used.count, 250)
        let unexplained = Set(report.unused.keys).subtracting(Self.exceptions.keys).sorted()
        XCTAssertEqual(unexplained, [], "fields the fixture leaves empty without a documented reason: \(unexplained.map { "\($0) (\(report.unused[$0]!))" })")
        let stale = Set(Self.exceptions.keys).subtracting(report.unused.keys).sorted()
        XCTAssertEqual(stale, [], "exceptions for fields the fixture does fill: remove them")
        for (path, reason) in Self.exceptions { XCTAssertGreaterThan(reason.count, 20, path) }
    }

    /// The exceptions given a value in a copy: then every field is used, and the state survives encoding, the save
    /// envelope and decoding byte for byte. So the v2 format of every field is checked, filled by the fixture or here.
    func test_theExceptionsRoundTripWithValues() throws {
        let run = Self.filled(try loadFixture().document)
        XCTAssertEqual(try FieldCoverage.report(run).unused, [:])
        let json = try JSONValue.encode(run)
        let decoded = try json.decode(RunState.self)
        XCTAssertEqual(decoded, run)
        XCTAssertEqual(try JSONValue.encode(decoded).canonicalString(), json.canonicalString())
        let envelope = SaveEnvelope(kind: .run, schemaVersion: 3, appVersion: "test", contentHash: nil, savedAt: "2026-12-01T12:00:00Z", payload: json)
        let parsed = try SaveEnvelope.parse(envelope.data)
        XCTAssertEqual(parsed.data, envelope.data)
        XCTAssertEqual(try parsed.payload.decode(RunState.self), run)
    }

    /// The fixture with every exception filled too: every field of RunState v3 holds a value (also the base of the
    /// schema fingerprints, SV-25). Not a playable state: a board and a pending move next to a fight only fill the format.
    static func filled(_ fixture: RunState) -> RunState {
        var run = fixture
        let crown = run.hero.dice.first { $0.defID == "die.crown" }!.iid
        run.hero.archetype = "archetype.any"
        run.hero.upgrades = ["upgrade.any"]
        run.hero.gear["weapon"]!.affixes = ["affix.any"]
        run.metaSnapshot.startOption = "start.any"
        run.ruleset.lab = [LabFeature.allCases[0]]
        run.extensions["ext.omen"] = ["charge": 2, "faces": [1, 6]]
        run.combat!.enemy.traits = ["trait.savage"]
        run.combat!.enemySide.modifiers.append(TimedModifier(source: EffectSource("die.crown", iid: crown), stat: "def", mode: .flat, amountMilli: -500, roundsLeft: 1))
        run.combat!.hero.statuses = [StatusInstance(status: "scorch", stacks: 1, roundsLeft: 2)]
        run.combat!.enemySide.statuses = [StatusInstance(status: "curse_slow", stacks: 1, roundsLeft: 1)]
        run.combat!.scheduled[0].source.iid = crown
        run.combat!.pet!.flags = ["roared"]
        run.combat!.group = GroupFight(size: 3, waiting: [GroupMember(enemy: run.combat!.enemy, side: run.combat!.enemySide)],
                                       fallen: ["enemy.chain_knight"])
        run.combat!.lastRolls.hero!.rite!.filledGap = 3
        run.combat!.lastRolls.enemy!.rite!.filledGap = 2
        run.combat!.lastRolls.hero!.roll.fist = 1
        run.combat!.lastRolls.enemy!.roll.fist = 1
        run.combat!.lastRolls.enemy!.roll.dice[0].iid = DieIID(1)
        run.combat!.lastRolls.enemy!.roll.dice[0].rule = .twin
        run.combat!.lastRolls.enemy!.roll.dice[0].special = "face.crown"
        run.board.shopIndex = 3
        run.pendingMove = PendingMove(roll: run.combat!.lastRolls.hero!.roll)
        run.pendingChoice = PendingChoice(kind: .blessing, tile: 4, options: ["bless.sun"])
        run.pendingReward = PendingReward(gear: GearInstance(defID: "gearBase.spear", rarity: .uncommon, affixes: ["affix.any"],
                                                             lines: [GearLine(stat: "speed", amountMilli: 1200)]),
                                          dieOptions: ["die.bone", "die.mirror"])
        run.pendingShop = PendingShop(
            offer: ShopOffer(kind: .peddler,
                             factors: ShopPriceFactors(marketMilli: 1000, inflationMilli: 100, engravingBase: 30, engravingGrowthMilli: 1500,
                                                       potionPrice: 35, rerollBase: 10, rerollStep: 5),
                             dice: [ShopDieSlot(die: "die.bone", basePrice: 25, sold: true), ShopDieSlot(die: nil, basePrice: 0, sold: false)],
                             gear: [ShopGearSlot(gear: GearInstance(defID: "gearBase.spear", rarity: .uncommon, affixes: ["affix.any"],
                                                                    lines: [GearLine(stat: "speed", amountMilli: 1200)]),
                                                 basePrice: 50, sold: false)],
                             potion: true),
            tile: 5)
        run.pendingShop!.potionSold = true
        run.pendingShop!.purchases = 2
        run.pendingShop!.rerolls = 1
        run.pendingEvent = PendingEvent(event: "event.old_smith", tile: 6, pool: .good, node: .engrave(die: crown))
        run.eventCycles = EventCycles(good: EventCycleState(used: ["event.lost_pilgrim", "event.old_smith"], last: "event.old_smith"),
                                      bad: EventCycleState(used: ["event.ash_rain"], last: "event.ash_rain"))
        run.curses = [RunCurse(modifier: "modifier.curse_slow", floorsLeft: 2)]
        run.combat!.stolenGold = 17
        run.pendingMinigame = PendingMinigame(tile: 7, stage: .drawing, bet: 20, draws: [TwentyOneDraw(die: crown, value: 6)])
        run.duelStreak = 2
        return run
    }

    // MARK: DT-13

    /// Since step 5.2 (F5-05): the migrated fixture loses nothing (written back in the v2 format it gives the committed
    /// bytes), and a saved v3 file gives the same bytes again after load → save.
    func test_DT_13_savingTheLoadedFixtureAgainGivesTheSameBytes() throws {
        let committed = try bundled("saves/run_v2.json")
        let loaded = try loadFixture()
        XCTAssertEqual(try SaveFixtures.runV2Envelope(loaded.document, appVersion: loaded.envelope.appVersion), committed,
                       "the v2 → v3 migration keeps every byte of the v2 state")
        let manager = SaveManager(directory: dir.appendingPathComponent("resave"), appVersion: loaded.envelope.appVersion,
                                  clock: { SaveFixtures.savedAt })
        try manager.save(loaded.document, as: "a.json")
        let v3 = try Data(contentsOf: manager.url("a.json"))
        let again = try XCTUnwrap(try SaveManager(directory: manager.directory, appVersion: "test")
            .load(RunState.self, from: "a.json", database: database, balance: balance))
        XCTAssertEqual(again.notes.withoutContentChanges, [])
        try manager.save(again.document, as: "b.json")
        XCTAssertEqual(try Data(contentsOf: manager.url("b.json")), v3, "load → save of a v3 file gives the same bytes")
    }

    func test_DT_13_theRecipeWritesTheFixtureBytes() throws {
        let committed = try bundled("saves/run_v2.json")
        let fixture = try loadFixture().document
        guard fixture.contentHash == database.contentHash, fixture.balanceHash == balance.hash else {
            // The fixture is permanent; the recipe only reproduces it with the content and balance it was made with.
            print("note: content or balance changed since run_v2.json was made; the recipe check does not apply (the fixture stays as it is)")
            return
        }
        let generated = try XCTUnwrap(try SaveFixtures.files().first { $0.name == "run_v2.json" }).data
        XCTAssertEqual(SHA256.hex(generated), SHA256.hex(committed), "the recipe writes other bytes than the committed fixture")
    }

    // MARK: Golden continuation (drink and skip)

    func test_DT_13_theGoldenContinuationOfBothAnswers() throws {
        let fixtureData = try bundled("saves/run_v2.json")
        let committed = try GoldenRecords.parse(try bundled("golden/run_v2_continuation.json"))
        XCTAssertEqual(committed.fixtureSHA256, SHA256.hex(fixtureData))
        XCTAssertEqual(committed.lines.map(\.firstChoice), ["drink", "skip"])
        let fresh = try GoldenRecords.continuation(of: try loadFixture().document, fixtureData: fixtureData, database: database, balance: balance)
        XCTAssertEqual(GoldenRecords.compare(committed: committed, fresh: fresh), [])
        // The two answers lead to different fights.
        XCTAssertNotEqual(committed.lines[0].savePoints[1].saveSHA256, committed.lines[1].savePoints[1].saveSHA256)
        XCTAssertEqual(committed.lines[0].savePoints[1].potionCharges + 1, committed.lines[1].savePoints[1].potionCharges, "drink uses one charge")
    }

    func test_drinkAndSkipResumeExactly() throws {
        // The harness requires loads without notes; the frozen fixture keeps the content and balance hashes it was made
        // with, so it is stamped with today's first (since step 5.3 ready tiles changed the content hash, since step 5.6-4
        // `scaling.thief` the balance hash; nothing else differs, R-6, F5-87, issue #45).
        var run = try loadFixture().document
        run.contentHash = database.contentHash
        run.balanceHash = balance.hash
        let (problems, decisions) = try harness.verifyDecisions(run, directory: dir.appendingPathComponent("decisions"))
        XCTAssertEqual(problems, [])
        XCTAssertGreaterThanOrEqual(decisions, 1)
        XCTAssertEqual(try harness.verify(run, directory: dir.appendingPathComponent("verify")), [])
        let (chain, saves) = try harness.chained(run, directory: dir.appendingPathComponent("chain"))
        XCTAssertEqual(chain, [])
        XCTAssertGreaterThan(saves, 0)
    }

    // MARK: DT-12

    func test_DT_12_goldenFights() throws {
        let committed = try GoldenRecords.parse(try bundled("golden/dt12_fights.json"))
        XCTAssertEqual(committed.lines.map(\.name), ["normal floor 1", "normal floor 5", "champion floor 5",
                                                     "boss floor 10 ascension 0", "boss floor 10 ascension 6",
                                                     "shadow floor 5", "stage 2 floor 3", "stage 3 floor 6",
                                                     "champion stage 2 floor 5", "champion stage 3 floor 5",
                                                     "boss stage 2 floor 10", "boss stage 3 floor 10"],
                       "since step 5.8 with the shadow fight (F5-126, #13), since step 5.10 with Stage 2 and 3 (F5-127, #13), "
                       + "since F5-129 with the Stage 2–3 champion and boss (#13)")
        let fresh = try GoldenRecords.fights(database: database, balance: balance)
        XCTAssertEqual(GoldenRecords.compare(committed: committed, fresh: fresh), [])
        // What the fights are for: at least three rounds, the boss phases, victory and defeat, decisions.
        for line in committed.lines { XCTAssertGreaterThanOrEqual(line.savePoints.last!.round, 3, line.name) }
        XCTAssertTrue(committed.lines[4].savePoints.contains { $0.bossPhase == 3 }, "ascension 6 reaches phase 3")
        XCTAssertTrue(committed.lines[3].savePoints.contains { $0.bossPhase == 2 })
        XCTAssertEqual(Set(committed.lines.map(\.outcome)), ["victory", "defeat"])
        XCTAssertTrue(committed.lines.contains { $0.savePoints.contains { $0.cursor.hasPrefix("decision") } })
    }

    func test_aChangedHashOrStateIsReportedExplicitly() throws {
        let committed = try GoldenRecords.parse(try bundled("golden/dt12_fights.json"))
        var otherBalance = committed
        otherBalance.balanceHash = "0000"
        let hash = GoldenRecords.compare(committed: committed, fresh: otherBalance)
        XCTAssertEqual(hash.count, 1)
        XCTAssertTrue(hash[0].contains("content or balance changed") && hash[0].contains("make-golden --force") && hash[0].contains("DECISION_LOG"), hash[0])
        var otherState = committed
        otherState.lines[1].savePoints[2].heroHP += 1
        let state = GoldenRecords.compare(committed: committed, fresh: otherState)
        XCTAssertEqual(state.count, 1)
        XCTAssertTrue(state[0].hasPrefix("normal floor 5: save point 2 differs"), state[0])
    }

    // MARK: Isolation

    func test_nothingIsWrittenNextToTheFixtures() throws {
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")
        func snapshot() throws -> [String: String] {
            var out: [String: String] = [:]
            for sub in ["saves", "golden", "schema"] {
                let folder = source.appendingPathComponent(sub)
                for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
                    out["\(sub)/\(name)"] = SHA256.hex(try Data(contentsOf: folder.appendingPathComponent(name)))
                }
            }
            return out
        }
        // The recording works in a directory of this test only (F5-30), so other processes cannot disturb the count.
        let work = dir.appendingPathComponent("golden-work")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        func goldenTemporaries() throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: work.path).sorted()
        }
        let before = try snapshot()
        XCTAssertEqual(try goldenTemporaries(), [])
        let file = try GoldenRecords.continuation(of: try loadFixture().document, fixtureData: try bundled("saves/run_v2.json"),
                                                  database: database, balance: balance, workDirectory: work)
        XCTAssertFalse(file.lines.isEmpty, "the recording ran")
        XCTAssertEqual(try snapshot(), before, "a fixture or golden file changed")
        XCTAssertEqual(try goldenTemporaries(), [], "temporary golden directories are removed")
        XCTAssertEqual(Set(before.keys), ["saves/run_v1.json", "saves/run_v1_migrated_v2.json", "saves/run_v2.json", "saves/profile_v1.json",
                                          "saves/settings_v1.json", "golden/run_v2_continuation.json", "golden/dt12_fights.json",
                                          "golden/int05_matrix.json", "schema/run_v2_fields.txt",
                                          "saves/run_v2_migrated_v3.json", "schema/run_v3_fields.txt"])
    }

    // MARK: PT-09

    /// PT-09: fights drawn from a seeded generator, saved at a random save point and resumed after a restart, go on
    /// exactly as without the interruption.
    func test_PT_09_randomSavePointsResumeExactly() throws {
        var g = SplitMix64(seed: 0x9709)
        let enemies: [ContentID] = ["enemy.chain_knight", "enemy.ash_wraith", "enemy.mourning_wolf", "enemy.grave_crawler"]
        for i in 0..<12 {
            var run = try RunFactory.newRun(runID: CombatScenario.runID, seed: RunSeed(g.next()), ruleset: .expanded,
                                            stage: "stage.gravefields", meta: .empty, database: database, balance: balance)
            run.floor = 1 + Int(g.next() % 9)
            run.hero.potionCharges = Int(g.next() % 3)
            run.hero.potionCapacity = max(run.hero.potionCapacity, run.hero.potionCharges)
            var stats = StatModifierStack(database: database, balance: balance).hero(run).combatStats
            stats.atkMilli += Int(g.next() % 20) * 1000
            stats.maxHP += Int(g.next() % 200)
            run.hero.hp = stats.maxHP
            try EnemyFactory(database: database, balance: balance).start(&run, enemy: enemies[Int(g.next() % 4)],
                                                                         encounter: g.next() % 4 == 0 ? .champion : .normal, heroStats: stats)
            let reference = try harness.uninterrupted(run)
            let index = Int(g.next() % UInt64(reference.checkpoints.count))
            let label = "fight \(i) at save point \(index) (\(reference.checkpoints[index].run.combat!.cursor))"
            let (resumed, problems) = try harness.roundTrip(reference.checkpoints[index].run, directory: dir.appendingPathComponent("pt09-\(i)"),
                                                            profile: .expanded, label: label)
            XCTAssertEqual(problems, [], label)
            var s = try XCTUnwrap(resumed, label)
            let expected = (index + 1..<reference.checkpoints.count).map(reference.segment)
            XCTAssertEqual(ResumeHarness.compare(try harness.segments(&s), expected, label: label), [])
        }
    }

    // MARK: Migration (SV-06)

    /// Every committed fixture of every version loads with a new SaveManager and freshly loaded content and balance;
    /// run_v1 migrates to v3, passes every check, and once saved loads as v3 without migration, equal to the golden
    /// migrations of SV-19 (v1 → v2) and SV-26 (v2 → v3).
    func test_SV_06_everyFixtureLoadsAndMigratesWithFreshObjects() throws {
        let v1 = try loadFixture("run_v1.json")
        XCTAssertTrue(v1.notes.contains(.migrated(from: 1, to: 3)), "\(v1.notes)")
        XCTAssertFalse(v1.notes.contains { if case .unknownID = $0 { return true }; if case .incompatible = $0 { return true }; return false }, "\(v1.notes)")
        XCTAssertEqual(v1.envelope.schemaVersion, 1)
        XCTAssertEqual(v1.document.invariantViolations() + v1.document.contentViolations(database: database, balance: balance), [])
        let golden = try MigrationRegistry.production.migrate(try JSONValue.parse(try bundled("saves/run_v1_migrated_v2.json")),
                                                              kind: .run, from: 2, to: 3)
        XCTAssertEqual(try JSONValue.encode(v1.document).canonicalString(), golden.canonicalString(), "SV-19 golden through the SaveManager")
        // Saved as v3, it loads without migration and unchanged.
        let manager = SaveManager(directory: dir.appendingPathComponent("migrated"), appVersion: "test")
        try manager.save(v1.document, as: "active_run.json")
        let again = try XCTUnwrap(try SaveManager(directory: manager.directory, appVersion: "test")
            .load(RunState.self, from: "active_run.json", database: database, balance: balance))
        XCTAssertFalse(again.notes.contains { if case .migrated = $0 { return true }; return false })
        XCTAssertEqual(again.document, v1.document)
        XCTAssertEqual(again.envelope.schemaVersion, 3)

        // The v2 fixture migrates to v3 (SV-26); profile and settings (still v1) load as well.
        XCTAssertEqual(try loadFixture().notes.withoutContentChanges, [.migrated(from: 2, to: 3), .preservedOriginal(file: "active_run.json.v2")])
        for name in ["profile_v1.json", "settings_v1.json"] {
            let sub = dir.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
            try bundled("saves/\(name)").write(to: sub.appendingPathComponent(name))
            let m = SaveManager(directory: sub, appVersion: "test")
            if name.hasPrefix("profile") {
                XCTAssertNotNil(try m.load(ProfileState.self, from: name, database: database), name)
            } else {
                XCTAssertNotNil(try m.load(Settings.self, from: name), name)
            }
        }
    }
}
