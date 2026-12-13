import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 9.2: a save is checked against the content and balance it is loaded with. Every save that does not fit
/// (missing RNG stream, inconsistent boss phase, budget above its maximum, unknown or unready content, unknown scheduled
/// path, wrong profile) is incompatible (P-1): the file stays, a copy with the reason goes to `corrupt/`, the backup
/// is loaded exactly as it was saved. Nothing of the bad save reaches a session, and nothing is repaired.
final class SaveContentCheckTests: XCTestCase {
    var dir: URL!
    var database: ContentDatabase!
    var balance: BalanceConfig!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-check-\(UUID().uuidString)")
        database = try PackLoader.load(profile: .expanded).database
        balance = try BalanceConfig.load(profile: .expanded)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    var harness: ResumeHarness { ResumeHarness(database: database, balance: balance) }
    let saveName = "active_run.json"

    func manager(_ sub: String) -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { Date(timeIntervalSince1970: 0) })
    }

    /// A boss fight (ascension 6) at the first save point where the boss is in phase ≥ 2 with a pending phase or after
    /// it, so dice, phase modifiers, budgets and the pet are all in the state.
    func bossRun(_ boss: ContentID = "boss.extinguished_star", until phase: Int = 2) throws -> RunState {
        var meta = MetaLoadout.empty
        meta.pet = .init(defID: "pet.grave_hound", level: 1)
        meta.relics = [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)]
        var run = try RunFactory.newRun(runID: CombatScenario.runID, seed: try XCTUnwrap(RunSeed(code: CombatResumeTests.seeds[1])),
                                        ruleset: .expanded, stage: "stage.gravefields", meta: meta, database: database, balance: balance)
        run.ruleset.ascension = balance.scaling.boss.phase3FromAscension
        var stats = StatModifierStack(database: database, balance: balance).hero(run).combatStats
        stats.atkMilli = 20_000; stats.maxHP = 6000; stats.defMilli = 8000
        run.hero.hp = stats.maxHP
        try EnemyFactory(database: database, balance: balance).start(&run, enemy: boss, encounter: .boss, heroStats: stats)
        let checkpoints = try harness.uninterrupted(run).checkpoints.map(\.run)
        return try XCTUnwrap(checkpoints.first { $0.combat!.enemy.phase >= phase && !$0.combat!.scheduled.isEmpty }
                             ?? checkpoints.first { $0.combat!.enemy.phase >= phase })
    }

    /// Saves `good` twice (so it is the primary and the backup), then replaces the primary with `bad` (a valid
    /// envelope with a correct checksum: only the content check can catch it).
    func primary(_ bad: JSONValue, over good: RunState, in sub: String) throws -> SaveManager {
        let m = manager(sub)
        try m.save(good, as: saveName)
        try m.save(good, as: saveName)
        let envelope = SaveEnvelope(kind: .run, schemaVersion: RunState.currentSchemaVersion, appVersion: "test",
                                    contentHash: good.contentHash, savedAt: SaveManager.timestamp(Date(timeIntervalSince1970: 0)), payload: bad)
        try envelope.data.write(to: m.url(saveName))
        return m
    }

    /// The bad primary is incompatible; the backup loads exactly as saved; the primary is kept and a copy with the
    /// reason is in `corrupt/`; no `.tmp` is left behind.
    /// `reason` and every string of `also` must occur in the reason of the incompatible primary. Match on the parts
    /// the code writes itself: the text around a `DecodingError` differs between Linux and macOS.
    func assertFallsBack(_ bad: JSONValue, over good: RunState, reason: String, also: [String] = [], _ label: String,
                         database db: ContentDatabase? = nil, file: StaticString = #filePath, line: UInt = #line) throws {
        let m = try primary(bad, over: good, in: label.replacingOccurrences(of: " ", with: "-"))
        let before = FileManager.default.contents(atPath: m.url(saveName).path)
        let backupBefore = try XCTUnwrap(FileManager.default.contents(atPath: m.url(saveName + ".bak").path), label, file: file, line: line)
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: db ?? database, balance: balance), label, file: file, line: line)
        XCTAssertEqual(loaded.source, .backup, label, file: file, line: line)
        XCTAssertEqual(ResumeHarness.diff(loaded.document, good), [], "\(label): the backup is loaded unchanged", file: file, line: line)
        let incompatible = loaded.notes.compactMap { n -> String? in if case .incompatible(_, let r, _) = n { return r }; return nil }
        XCTAssertTrue(incompatible.contains { r in ([reason] + also).allSatisfy(r.contains) }, "\(label): \(incompatible)", file: file, line: line)
        XCTAssertTrue(loaded.notes.contains { if case .loadedFromBackup = $0 { return true }; return false }, label, file: file, line: line)
        XCTAssertEqual(FileManager.default.contents(atPath: m.url(saveName).path), before, "\(label): the primary is kept as it was", file: file, line: line)
        XCTAssertEqual(FileManager.default.contents(atPath: m.url(saveName + ".bak").path), backupBefore,
                       "\(label): the backup is untouched, byte for byte", file: file, line: line)
        let copies = try FileManager.default.contentsOfDirectory(atPath: m.quarantineDirectory.path)
        XCTAssertTrue(copies.contains { $0.hasSuffix(".reason.txt") }, label, file: file, line: line)
        XCTAssertFalse(FileManager.default.fileExists(atPath: m.url(saveName + ".tmp").path), label, file: file, line: line)
    }

    func json(_ run: RunState, _ change: (inout RunState) -> Void) throws -> JSONValue {
        var r = run
        change(&r)
        return try JSONValue.encode(r)
    }

    // MARK: 1. RNG streams

    func test_missingOrUnknownRNGStreamIsIncompatible() throws {
        let good = try bossRun()
        let payload = try JSONValue.encode(good)
        guard case .object(let streams)? = payload["rng"]?["streams"] else { return XCTFail() }
        for stream in RNGStream.allCases {
            var missing = streams
            missing[stream.rawValue] = nil
            var bad = payload
            bad["rng"]?["streams"] = .object(missing)
            try assertFallsBack(bad, over: good, reason: "RNG stream", also: [stream.rawValue, "is missing"], "rng \(stream.rawValue)")
        }
        var extra = streams
        extra["lottery"] = streams["combat"]
        var bad = payload
        bad["rng"]?["streams"] = .object(extra)
        try assertFallsBack(bad, over: good, reason: "unknown RNG streams", "rng extra")
    }

    // MARK: 2. Boss phase, pending phase, dice, phase modifiers

    func test_inconsistentBossPhasesAreIncompatible() throws {
        let star = try bossRun()
        XCTAssertEqual(BossRules(database: database, balance: balance).invariantViolations(star), [])
        XCTAssertEqual(star.combat!.enemy.dice.count, 5, "phase 2 added a die")
        try assertFallsBack(try json(star) { $0.combat!.enemy.dice.removeLast() }, over: star, reason: "A9 boss dice", "phase without its die")
        try assertFallsBack(try json(star) { $0.combat!.enemy.dice[0].defID = "die.enemy.abbey" }, over: star, reason: "A9 boss dice", "other die")
        try assertFallsBack(try json(star) { $0.combat!.enemy.phase = 1 }, over: star, reason: "A9 boss dice", "phase back without its die")
        try assertFallsBack(try json(star) { $0.combat!.enemy.pendingPhase = 4 }, over: star, reason: "A9 pending phase 4 > 3", "pending beyond the phases")
        try assertFallsBack(try json(star) { $0.combat!.enemy.phase = 4; $0.combat!.enemy.pendingPhase = nil }, over: star,
                            reason: "A9 phase 4 > 3", "phase beyond the phases")

        let toll = try bossRun("boss.pale_toll")
        XCTAssertTrue(toll.combat!.enemySide.modifiers.contains { $0.source.id == "boss.pale_toll" && $0.roundsLeft == nil })
        try assertFallsBack(try json(toll) { $0.combat!.enemySide.modifiers.removeAll { $0.roundsLeft == nil } }, over: toll,
                            reason: "A9 phase modifiers", "phase without its modifier")
        try assertFallsBack(try json(toll) { $0.combat!.enemySide.modifiers += $0.combat!.enemySide.modifiers.filter { $0.roundsLeft == nil } },
                            over: toll, reason: "A9 phase modifiers", "modifier twice")
        try assertFallsBack(try json(toll) { $0.combat!.encounter = .normal }, over: toll, reason: "in a fight without a boss", "phase in a normal fight")
        let normal = try XCTUnwrap(try harness.uninterrupted(try CombatScenario.probe(seed: try XCTUnwrap(RunSeed(code: CombatResumeTests.seeds[0])),
                                                                                     database: database, balance: balance)).checkpoints.first?.run)
        try assertFallsBack(try json(normal) { $0.combat!.encounter = .boss }, over: normal, reason: "which is no boss", "boss fight without a boss")
    }

    // MARK: 3. Budgets and resource caps

    func test_budgetsAboveTheirMaximumAreIncompatible() throws {
        var good = try bossRun()
        good.budget.consume(EffectSource("relic.last_stand"), effectIndex: 0, budget: .init(scope: "perRun", max: 1))
        try assertFallsBack(try json(good) { $0.budget.consume(EffectSource("relic.last_stand"), effectIndex: 0, budget: .init(scope: "perRun", max: 9)) },
                            over: good, reason: "used 2 > max 1", "budget above max")
        try assertFallsBack(try json(good) { $0.budget.consume(EffectSource("relic.last_stand"), effectIndex: 0, budget: .init(scope: "perCombat", max: 1)) },
                            over: good, reason: "the effect's scope is perRun", "budget in another scope")
        try assertFallsBack(try json(good) { $0.budget.consume(EffectSource("trait.armored"), effectIndex: 0, budget: .init(scope: "perRound", max: 1)) },
                            over: good, reason: "has no budgeted effect 0", "budget without a budgeted effect")
        try assertFallsBack(try json(good) { $0.budget.consume(EffectSource("relic.gone"), effectIndex: 0, budget: .init(scope: "perRun", max: 1)) },
                            over: good, reason: "budget of unknown source relic.gone", "budget of an unknown source")
        try assertFallsBack(try json(good) { $0.counters.resources.lastWakeUsed = 2 }, over: good, reason: "Laatste Wake used 2 > 1", "last wake")
        try assertFallsBack(try json(good) { $0.counters.resources.goldFromTriggersThisFloor = 61 }, over: good, reason: "gold from triggers 61", "gold")
        try assertFallsBack(try json(good) { $0.counters.resources.statStepsThisFloor = ["die.bone": 4] }, over: good, reason: "stat steps of die.bone 4", "stat steps")
    }

    // MARK: 4. Content IDs and scheduled effect paths

    func test_unknownOrUnreadyContentAndScheduledPathsAreIncompatible() throws {
        let good = try bossRun()
        XCTAssertFalse(good.combat!.scheduled.isEmpty, "the Grafhond scheduled an effect")
        let cases: [(String, String, (inout RunState) -> Void)] = [
            ("unknown enemy", "unknown content ID enemy.gone", { $0.combat!.enemy.id = "enemy.gone" }),
            ("unknown enemy die", "enemy die 1: unknown content ID die.gone", { $0.combat!.enemy.dice[0].defID = "die.gone" }),
            ("enemy die that is no die", "is a relic", { $0.combat!.enemy.dice[0].defID = "relic.last_stand" }),
            ("unknown trait", "trait: unknown content ID trait.gone", { $0.combat!.enemy.traits.append("trait.gone") }),
            ("stub relic", "relic.frost_seal is not ready", { $0.metaSnapshot.relics.append(RelicLoadoutEntry(defID: "relic.frost_seal", stars: 1)) }),   // every core relic is ready since F6-1/F6-2
            ("stub blessing", "bless.balance is not ready", { $0.hero.blessings.append("bless.balance") }),   // bless.gate is ready since F5-136
            ("unknown hero die", "unknown content ID die.gone", { $0.hero.dice[0].defID = "die.gone" }),
            ("unknown stage", "stage: unknown content ID stage.gone", { $0.stageID = "stage.gone" }),
            ("other fight pet", "is not the run's pet", { $0.combat!.pet!.defID = "pet.ash_raven" }),
            ("unknown scheduled path", "unknown path 'pet.gone'", { $0.combat!.scheduled[0].path = "pet.gone" }),
            ("unknown scheduled source", "scheduled effect of unknown source", { $0.combat!.scheduled[0].source = EffectSource("pet.gone") }),
            ("unknown status", "status 'plague' unknown", { $0.combat!.enemySide.statuses.append(StatusInstance(status: "plague", stacks: 1, roundsLeft: 2)) }),
            ("unknown modifier stat", "modifier of unknown stat 'luck'", { $0.combat!.hero.modifiers.append(TimedModifier(source: EffectSource("bless.ember"), stat: "luck", mode: .flat, amountMilli: 1, roundsLeft: 1)) }),
            ("unknown modifier source", "modifier from unknown source", { $0.combat!.hero.modifiers.append(TimedModifier(source: EffectSource("bless.gone"), stat: "atk", mode: .flat, amountMilli: 1, roundsLeft: 1)) }),
        ]
        for (label, reason, change) in cases { try assertFallsBack(try json(good, change), over: good, reason: reason, label) }
    }

    // MARK: 5. Content profile

    func test_otherContentProfileIsIncompatible() throws {
        let good = try bossRun()
        // An expanded run whose primary is read with the core content: incompatible, and the backup does not fit either.
        let core = try PackLoader.load(profile: .core).database
        let m = try primary(try JSONValue.encode(good), over: good, in: "profile")
        XCTAssertThrowsError(try m.load(RunState.self, from: saveName, database: core, balance: balance)) { error in
            guard case SaveManager.Error.incompatible(_, let reasons, let copies) = error else { return XCTFail("\(error)") }
            XCTAssertTrue(reasons.allSatisfy { $0.contains("content profile core ≠ run profile expanded") }, "\(reasons)")
            XCTAssertEqual(copies.count, 2)
        }
        // Both files are still there, unchanged: the right content loads them again.
        XCTAssertEqual(try m.load(RunState.self, from: saveName, database: database, balance: balance)?.document, good)
    }

    // MARK: 6–8. Nothing partial, nothing repaired

    func test_aBadSaveNeverReachesTheActiveSession() throws {
        let good = try bossRun()
        // The session that is playing keeps playing; a failed resume gives nothing.
        var active = try harness.session(good)
        let m = try primary(try json(good) { $0.combat!.enemy.dice.removeLast() }, over: good, in: "active")
        try FileManager.default.removeItem(at: m.url(saveName + ".bak"))
        let badBytes = FileManager.default.contents(atPath: m.url(saveName).path)
        XCTAssertThrowsError(try CombatSession.resume(from: m, database: database, balance: balance, rules: CombatEngine())) {
            guard case SaveManager.Error.incompatible = $0 else { return XCTFail("\($0)") }
        }
        XCTAssertEqual(active.run, good)
        // … and plays on to the end exactly as without the failed attempt.
        var reference = try harness.session(good)
        XCTAssertEqual(ResumeHarness.compare(try harness.segments(&active), try harness.segments(&reference), label: "active session"), [])
        // The bad file is still there unchanged (P-1), so it is not lost either.
        XCTAssertEqual(FileManager.default.contents(atPath: m.url(saveName).path), badBytes)

        // A session is never built on a run that does not fit the content, however it was obtained.
        var bad = good
        bad.combat!.enemy.dice.removeLast()
        XCTAssertThrowsError(try harness.session(bad)) {
            guard case CombatSession.Error.invalidState(let v) = $0 else { return XCTFail("\($0)") }
            XCTAssertTrue(v.contains { $0.hasPrefix("A9 boss dice") }, "\(v)")
        }
    }

    /// P-3 with a newer `.tmp` that does not fit the content (crash between the renames): it is never promoted; it is
    /// kept and copied with the reason, and the backup loads unchanged.
    func test_anIncompatibleTemporaryIsNotPromoted() throws {
        let good = try bossRun()
        let m = manager("tmp")
        try m.save(good, as: saveName)
        try m.save(good, as: saveName)
        try FileManager.default.removeItem(at: m.url(saveName))   // the crash: primary moved away, .tmp not yet in place
        let bad = try json(good) { $0.combat!.enemy.dice.removeLast() }
        let envelope = SaveEnvelope(kind: .run, schemaVersion: RunState.currentSchemaVersion, appVersion: "test", contentHash: good.contentHash,
                                    savedAt: SaveManager.timestamp(Date(timeIntervalSince1970: 1)), payload: bad)
        try envelope.data.write(to: m.url(saveName + ".tmp"))
        let loaded = try XCTUnwrap(try m.load(RunState.self, from: saveName, database: database, balance: balance))
        XCTAssertEqual(loaded.source, .backup)
        XCTAssertEqual(loaded.document, good)
        XCTAssertFalse(loaded.notes.contains(.recoveredTemporary))
        XCTAssertTrue(loaded.notes.contains { if case .incompatible(let f, let r, _) = $0 { return f.hasSuffix(".tmp") && r.contains("A9 boss dice") }; return false },
                      "\(loaded.notes)")
        XCTAssertFalse(FileManager.default.fileExists(atPath: m.url(saveName).path), "nothing was promoted")
        XCTAssertEqual(FileManager.default.contents(atPath: m.url(saveName + ".tmp").path), envelope.data, "the .tmp is kept as it was")
        XCTAssertEqual(try m.load(RunState.self, from: saveName + ".bak", database: database, balance: balance)?.document, good,
                       "the backup itself is untouched")
        // The next save of the playing session replaces the unusable .tmp and leaves a valid primary.
        try m.save(good, as: saveName)
        XCTAssertEqual(try m.load(RunState.self, from: saveName, database: database, balance: balance)?.source, .primary)
    }

    func test_resumeFromTheBackupContinuesExactly() throws {
        // The primary does not fit; the backup is the previous save point and the fight continues from there exactly as
        // the uninterrupted fight (the bad primary changes nothing).
        let run = try bossRun()
        let reference = try harness.uninterrupted(run)
        let m = try primary(try json(reference.checkpoints[1].run) { $0.combat!.enemy.pendingPhase = 9 }, over: run, in: "resume")
        guard let (resumed, notes) = try CombatSession.resume(from: m, database: database, balance: balance, rules: CombatEngine(audit: true)) else {
            return XCTFail("nothing loaded")
        }
        XCTAssertTrue(notes.contains { if case .loadedFromBackup = $0 { return true }; return false })
        var s = resumed
        let expected = (1..<reference.checkpoints.count).map(reference.segment)
        XCTAssertEqual(ResumeHarness.compare(try harness.segments(&s), expected, label: "from backup"), [])
    }

    func test_everyValidSavePointPassesTheCheck() throws {
        // The check never rejects a state the engine produced (boss fights with every phase, pets, relics, budgets).
        for boss in ["boss.extinguished_star", "boss.pale_toll", "boss.mother_of_chains"] as [ContentID] {
            var meta = MetaLoadout.empty
            meta.pet = .init(defID: "pet.grave_hound", level: 1)
            meta.relics = [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)]
            var run = try RunFactory.newRun(runID: CombatScenario.runID, seed: try XCTUnwrap(RunSeed(code: CombatResumeTests.seeds[2])),
                                            ruleset: .expanded, stage: "stage.gravefields", meta: meta, database: database, balance: balance)
            run.ruleset.ascension = balance.scaling.boss.phase3FromAscension
            var stats = StatModifierStack(database: database, balance: balance).hero(run).combatStats
            stats.atkMilli = 20_000; stats.maxHP = 6000
            run.hero.hp = stats.maxHP
            run.hero.blessings = ["bless.ember"]
            try EnemyFactory(database: database, balance: balance).start(&run, enemy: boss, encounter: .boss, heroStats: stats)
            for cp in try harness.uninterrupted(run).checkpoints {
                XCTAssertEqual(cp.run.contentViolations(database: database, balance: balance), [], "\(boss) \(cp.run.combat!.cursor)")
            }
        }
    }
}
