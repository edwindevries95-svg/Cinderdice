import Foundation
import XCTest
@testable import CinderCore

/// Savegame schema v1 (Fase 2 stap 5): RunFactory, Codable round-trips (SV-01) and deterministic encoding.
final class SaveSchemaTests: XCTestCase {
    static let runID = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!
    static let profileID = UUID(uuidString: "00000000-0000-4000-8000-000000000002")!
    static let seed = RunSeed(code: "7ZK3-M9QW-1XHT-R")!

    static func makeRun(_ ruleset: Ruleset = .core, meta: MetaLoadout = .empty, stage: ContentID = "stage.gravefields") throws -> (RunState, BalanceConfig) {
        let db = try PackLoader.load(profile: ruleset.profile).database
        let balance = try BalanceConfig.load(profile: ruleset.profile)
        let run = try RunFactory.newRun(runID: Self.runID, seed: Self.seed, ruleset: ruleset, stage: stage, meta: meta,
                                        database: db, balance: balance)
        return (run, balance)
    }

    // MARK: RunFactory

    func test_runFactory_valuesComeFromBalanceAndContent() throws {
        let (run, balance) = try Self.makeRun()
        XCTAssertEqual(run.schemaVersion, RunState.currentSchemaVersion)
        XCTAssertEqual(run.hero.hp, balance.hero.maxHP)
        XCTAssertEqual(run.hero.potionCharges, balance.hero.potionCharges)
        XCTAssertEqual(run.hero.potionCapacity, balance.hero.potionCapacity)
        XCTAssertEqual(run.hero.engravingTokens, balance.hero.engravingTokens)
        XCTAssertEqual(run.hero.combatSlots, balance.structure.combatSlotsStart)
        XCTAssertEqual(run.hero.dice.map(\.defID.rawValue), Array(balance.structure.startingDice.prefix(balance.structure.combatSlotsStart)))
        XCTAssertEqual(run.hero.dice.map(\.iid), (1...run.hero.dice.count).map(DieIID.init))
        XCTAssertEqual(run.hero.dice.map(\.location), (0..<run.hero.dice.count).map(DieLocation.row))
        XCTAssertTrue(run.hero.dice.allSatisfy { $0.origin == .start })
        XCTAssertEqual(run.nextDieIID, run.hero.dice.count + 1)
        XCTAssertEqual(run.balanceHash, balance.hash)
        XCTAssertEqual(run.rng, RNGStreams(seed: Self.seed.value))
        XCTAssertEqual(run.phase, .awaitingRoll)
        XCTAssertEqual(run.counters, .zero)
        XCTAssertNil(run.combat)
    }

    func test_runFactory_deterministic() throws {
        let a = try Self.makeRun().0, b = try Self.makeRun().0
        XCTAssertEqual(a, b)
        XCTAssertEqual(try JSONValue.encode(a).canonicalString(), try JSONValue.encode(b).canonicalString())
    }

    func test_runFactory_heirloomsFirst() throws {
        let meta = MetaLoadout(training: ["atk": 2],
                               heirlooms: [HeirloomLoadout(slot: 1, defID: "die.bone", engravings: [1, 0, 0]),
                                           HeirloomLoadout(slot: 0, defID: "die.bone", engravings: [0, 0, 0, 0, 0, 2])],
                               relics: [RelicLoadoutEntry(defID: "relic.cup_deep", stars: 1)], pet: nil, startOption: nil)
        let (run, balance) = try Self.makeRun(meta: meta)
        let slots = balance.structure.combatSlotsStart
        XCTAssertEqual(run.hero.dice.count, slots)
        XCTAssertEqual(run.hero.dice[0].origin, .heirloom)
        XCTAssertEqual(run.hero.dice[0].engravings, [0, 0, 0, 0, 0, 2], "slot 0 comes first")
        XCTAssertEqual(run.hero.dice[1].engravings, [1, 0, 0, 0, 0, 0], "engravings padded to six faces")
        XCTAssertEqual(run.hero.dice[2...].map(\.origin), Array(repeating: .start, count: slots - 2))
        XCTAssertEqual(run.metaSnapshot, meta, "relics arrive only via the frozen meta loadout (D39)")
    }

    func test_runFactory_errors() throws {
        let core = try PackLoader.load(profile: .core).database
        let balance = try BalanceConfig.load(profile: .core)
        func make(_ ruleset: Ruleset, stage: ContentID = "stage.gravefields", meta: MetaLoadout = .empty) throws -> RunState {
            try RunFactory.newRun(runID: Self.runID, seed: Self.seed, ruleset: ruleset, stage: stage, meta: meta,
                                  database: core, balance: balance)
        }
        // Stage 2–3 are ready since step 5.10 (F5-127); the stub example is now the expansion stage, not loaded in core.
        XCTAssertThrowsError(try make(.core, stage: "stage.ashrose_garden")) {
            XCTAssertEqual($0 as? RunFactory.Error, .stageNotPlayable("stage.ashrose_garden"), "stage not ready in this profile")
        }
        XCTAssertThrowsError(try make(.core, stage: "die.bone")) {
            XCTAssertEqual($0 as? RunFactory.Error, .stageNotPlayable("die.bone"), "wrong kind")
        }
        XCTAssertThrowsError(try make(.expanded)) {
            XCTAssertEqual($0 as? RunFactory.Error, .profileMismatch(content: .core, ruleset: .expanded))
        }
        XCTAssertThrowsError(try make(Ruleset(profile: .core, ascension: 3))) {
            guard case .invalidRuleset? = $0 as? RunFactory.Error else { return XCTFail("\($0)") }
        }
        // Fase 3 made every die ready: an expansion die is missing from core content.
        let missingHeirloom = MetaLoadout(training: [:], heirlooms: [HeirloomLoadout(slot: 0, defID: "die.soul", engravings: [])],
                                          relics: [], pet: nil, startOption: nil)
        XCTAssertThrowsError(try make(.core, meta: missingHeirloom)) {
            XCTAssertEqual($0 as? RunFactory.Error, .dieNotPlayable("die.soul"))
        }
    }

    func test_runFactory_expandedProfile() throws {
        let (run, balance) = try Self.makeRun(.expanded)
        XCTAssertEqual(run.ruleset.profile, .expanded)
        XCTAssertEqual(run.hero.combatSlots, balance.structure.combatSlotsStart)
        XCTAssertNotEqual(run.contentHash, try Self.makeRun(.core).0.contentHash, "content hash differs per profile")
        let pathHeirloom = MetaLoadout(training: [:], heirlooms: [HeirloomLoadout(slot: 0, defID: "die.pilgrim", engravings: [])],
                                       relics: [], pet: nil, startOption: nil)
        XCTAssertThrowsError(try Self.makeRun(.expanded, meta: pathHeirloom)) {
            XCTAssertEqual($0 as? RunFactory.Error, .dieNotPlayable("die.pilgrim"), "a path-only die is not a combat die")
        }
    }

    // MARK: SV-01 round-trips

    /// A CombatState v2 with every field filled (SV-18), at a decision point.
    static func fullCombat(heroHP: Int) -> CombatState {
        let heroStats = CombatStats(maxHP: max(heroHP, 130), atkMilli: 10_800, defMilli: 1000, accuracyMilli: -10_000, speedMilli: 1300,
                                    critRateMilli: 80, critDmgMilli: 1500, evasionMilli: 30, lifestealMilli: 20, regenMilli: 2000,
                                    counterMilli: 120, killRecoveryMilli: 30, critRange: 1)
        let enemyStats = CombatStats(maxHP: 65, atkMilli: 5750, defMilli: 4000, speedMilli: 800)
        let roll = RollResult(context: .combat, side: .hero, dice: [
            DieRoll(slot: 0, iid: DieIID(1), defID: "die.bone", rolledFace: 5, base: 6, derived: 6, final: 6, special: nil, isWild: false,
                    naturalMax: 6, isNaturalMax: true, countsAs: 1, countsForMovement: true, rule: nil,
                    trace: [RollTraceEntry(step: 4, source: "bless.anvil", from: 6, to: 6)]),
            DieRoll(slot: 1, iid: nil, defID: "die.twin", rolledFace: 2, base: 3, derived: 3, final: 3, special: "face.crown", isWild: false,
                    naturalMax: nil, isNaturalMax: false, countsAs: 2, countsForMovement: true, rule: .twin, trace: []),
        ], fist: nil)
        return CombatState(
            encounter: .boss, cursor: .decision(.potion), round: 3,
            enemy: EnemyCombatant(id: "boss.pale_toll", hp: 40, dice: [EnemyDie(iid: 1, defID: "die.enemy.d6"), EnemyDie(iid: 2, defID: "die.enemy.d6")],
                                  traits: ["trait.savage"], phase: 1, pendingPhase: 2),
            hero: CombatSide(stats: heroStats, shield: 4, heldShield: 2, healedThisRound: 5, echoAccMilli: 300,
                             statuses: [StatusInstance(status: "scorch", stacks: 2, roundsLeft: 1)],
                             modifiers: [TimedModifier(source: EffectSource("trait.chill"), stat: "speed", mode: .flat, amountMilli: -200, roundsLeft: 2)],
                             counters: SideCounters(strikes: 7, damageTakenThisRound: 9, potionsThisRound: 0)),
            enemySide: CombatSide(stats: enemyStats, shield: 6, modifiers: [TimedModifier(source: EffectSource("boss.pale_toll"), stat: "speed", mode: .flat, amountMilli: 500, roundsLeft: nil)]),
            scheduled: [ScheduledEffect(source: EffectSource("pet.grave_hound"), path: "pet.ability", owner: .hero, round: 4)],
            pet: PetCombatState(defID: "pet.grave_hound", cooldownLeft: 2, flags: ["roared"]),
            lastRolls: CombatRolls(hero: SavedRoll(roll: roll, rite: SavedRite(id: "combo.pair", scoring: [1, 2], filledGap: nil), valueSlots: [0, 1, 1]),
                                   enemy: nil),
            pendingDecision: DecisionPoint(kind: .potion, options: ["drink", "skip"]))
    }

    /// A run with every optional part filled, so the round-trip covers the whole schema.
    static func fullRun() throws -> RunState {
        var run = try Self.makeRun(.expanded).0
        _ = run.rng.with(.combat) { rng in (0..<17).map { _ in rng.next() } }
        run.hero.gear["weapon"] = GearInstance(defID: "gear.rusted_blade", rarity: .rare, affixes: ["affix.keen"])
        run.hero.statuses = [StatusInstance(status: "burn", stacks: 2, roundsLeft: 3)]
        run.hero.dice[0].faceOverrides["3"] = FaceSpec(value: 6)
        run.hero.dice[0].element = .init(face: 2, element: "ember")
        run.hero.dice[0].counters["rolls"] = 4
        run.hero.dice.append(DieInstance(iid: DieIID(run.nextDieIID), defID: "die.bone", origin: .run, location: .reserve(0)))
        run.nextDieIID += 1
        run.board = BoardState(tiles: ["tile.empty", "tile.combat"], position: 1, beacons: [0], shadows: [1])
        run.budget.consume(EffectSource("event.shrine"), effectIndex: 0, budget: .init(scope: "perFloor", max: 2))
        run.counters.pendingShards = 3
        run.counters.resources = ResourceCounters(goldFromTriggersThisFloor: 12, statStepsThisFloor: ["relic.twin_coin": 2], lastWakeUsed: 1)
        run.hero.statGainsMilli = ["atk": 2000, "speed": 50]
        run.hero.gear["weapon"]?.lines = [GearLine(stat: "atk", amountMilli: 5400), GearLine(stat: "critRate", amountMilli: 54)]
        run.stats.highestStrike = 42
        run.combat = Self.fullCombat(heroHP: run.hero.hp)
        run.phase = .combat
        run.extensions["ext.omen"] = ["charge": 2, "faces": [1, 6]]
        return run
    }

    func test_SV_01_runStateRoundTrip() throws {
        let run = try Self.fullRun()
        let json = try JSONValue.encode(run)
        let decoded = try json.decode(RunState.self)
        XCTAssertEqual(decoded, run)
        XCTAssertEqual(try JSONValue.encode(decoded).canonicalString(), json.canonicalString(), "re-encoding is byte-identical")
        // The RNG continues exactly where it left off.
        var a = run.rng, b = decoded.rng
        for stream in RNGStream.allCases {
            XCTAssertEqual(a.with(stream) { $0.next() }, b.with(stream) { $0.next() })
        }
    }

    func test_SV_01_profileAndSettingsRoundTrip() throws {
        let db = try PackLoader.load(profile: .expanded).database
        var profile = ProfileState.new(profileID: Self.profileID, database: db)
        XCTAssertFalse(profile.unlocks.contains("pet.candle_moth"), "stubs are never unlocked (catalog unlock: default)")
        XCTAssertTrue(profile.unlocks.contains("pet.ash_raven"), "ready since Fase 4 step 1, unlock default")
        XCTAssertFalse(profile.unlocks.contains("pet.grave_hound"), "ready without an unlock rule: never unlocked by default")
        XCTAssertTrue(profile.unlocks.contains("die.blessed"), "ready dice with a default unlock are")
        XCTAssertTrue(profile.unlocks.allSatisfy { db[$0]?.isReady == true })
        profile.embers = 120
        profile.relics["relic.cup_deep"] = 2
        profile.relicLoadout = ["relic.cup_deep"]
        profile.heirlooms = [.init(slot: 0, defID: "die.bone", engravings: [0, 1, 0, 0, 0, 0])]
        profile.codex.insert("enemy.ash_wraith")
        profile.achievements["ach.first_win"] = .init(progress: 1, unlocked: true)
        profile.daily = .init(lastCountedDate: "2026-12-02", bestScoreByDate: ["2026-12-02": 900])
        profile.activeRunID = Self.runID
        let decoded = try JSONValue.encode(profile).decode(ProfileState.self)
        XCTAssertEqual(decoded, profile)

        let settings = Settings.defaults(balance: try BalanceConfig.load(profile: .expanded))
        XCTAssertEqual(try JSONValue.encode(settings).decode(Settings.self), settings)
        XCTAssertEqual(settings.language, .nl)
    }

    // MARK: Deterministic encoding

    func test_encodingIsCanonical() throws {
        let run = try Self.fullRun()
        let json = try JSONValue.encode(run)
        // Sets are sorted arrays; 64-bit values are strings; the seed is its code.
        XCTAssertEqual(json["ruleset"]?["flags"]?.arrayValue?.compactMap(\.stringValue),
                       run.ruleset.flags.map(\.rawValue).sorted())
        XCTAssertEqual(json["seed"], .string(Self.seed.code))
        XCTAssertEqual(json["rng"]?["seed"]?.stringValue?.count, 16)
        XCTAssertEqual(json["rng"]?["streams"]?["combat"]?.arrayValue?.count, 4)
        // Same state built in a different insertion order → identical bytes.
        var other = try Self.makeRun(Ruleset(profile: .expanded, flags: Set(RulesetProfile.expanded.defaultFlags.reversed()))).0
        var first = try Self.makeRun(.expanded).0
        other.extensions = ["b": 1, "a": 2]; first.extensions = ["a": 2, "b": 1]
        XCTAssertEqual(try JSONValue.encode(other).canonicalString(), try JSONValue.encode(first).canonicalString())
    }

    func test_decodingRejectsBadValues() throws {
        var json = try JSONValue.encode(try Self.makeRun().0)
        json["seed"] = "NOT-A-SEED"
        XCTAssertThrowsError(try json.decode(RunState.self))
        json = try JSONValue.encode(try Self.makeRun().0)
        json["rng"]?["streams"]?["combat"] = ["0", "0", "0", "0"]
        XCTAssertThrowsError(try json.decode(RunState.self), "all-zero xoshiro state")
    }

    /// Step 9.2: a missing stream is never started afresh from the seed (that would silently change every later draw),
    /// and an unknown stream is never dropped; both fail decoding (the save is incompatible, P-1).
    func test_RNGStreamsAreStrict() throws {
        let run = try Self.makeRun().0
        let json = try JSONValue.encode(run)
        guard case .object(let streams)? = json["rng"]?["streams"] else { return XCTFail() }
        XCTAssertEqual(streams.keys.sorted(), RNGStream.allCases.map(\.rawValue).sorted())
        XCTAssertEqual(try json.decode(RunState.self).rng, run.rng)
        for stream in RNGStream.allCases {
            var missing = streams
            missing[stream.rawValue] = nil
            var bad = json
            bad["rng"]?["streams"] = .object(missing)
            XCTAssertThrowsError(try bad.decode(RunState.self), stream.rawValue) { e in
                // Match the parts the code writes; the text around a DecodingError differs between Linux and macOS.
                XCTAssertTrue(["RNG stream", stream.rawValue, "is missing"].allSatisfy("\(e)".contains), "\(e)")
            }
        }
        var extra = streams
        extra["lottery"] = streams["combat"]
        var bad = json
        bad["rng"]?["streams"] = .object(extra)
        XCTAssertThrowsError(try bad.decode(RunState.self)) { XCTAssertTrue("\($0)".contains("unknown RNG streams")) }
    }
}
