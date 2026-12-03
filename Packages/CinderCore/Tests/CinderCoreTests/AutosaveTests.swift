import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 9.3: saving after every committed step (F4-75). Order: rule step on a copy → commit → atomic save →
/// events. A failed save is reported (`SaveFailed`), the session stays valid and the next save writes the whole state;
/// a crash at any write step in the middle of a fight leaves the previous or the new save point, and the fight goes on
/// from it exactly as the uninterrupted fight (nothing applied or drawn twice). One serial writer per save file.
final class AutosaveTests: XCTestCase {
    var dir: URL!
    var database: ContentDatabase!
    var balance: BalanceConfig!
    /// Loaded separately from the ones the fights are played with: a resume after a restart.
    var freshDatabase: ContentDatabase!
    var freshBalance: BalanceConfig!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-autosave-\(UUID().uuidString)")
        database = try PackLoader.load(profile: .expanded).database
        balance = try BalanceConfig.load(profile: .expanded)
        freshDatabase = try PackLoader.load(profile: .expanded).database
        freshBalance = try BalanceConfig.load(profile: .expanded)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    var harness: ResumeHarness { ResumeHarness(database: database, balance: balance) }
    let saveName = "active_run.json"
    var threshold: Double { balance.combat.decisionHPThreshold }

    final class Box<T>: @unchecked Sendable {
        private let lock = NSLock()
        private var value: T
        init(_ value: T) { self.value = value }
        func with<R>(_ body: (inout T) -> R) -> R { lock.lock(); defer { lock.unlock() }; return body(&value) }
    }
    struct Crash: Error {}

    func manager(_ sub: String, failAt step: SaveManager.WriteStep? = nil, times: Int = .max) -> SaveManager {
        var m = SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { Date(timeIntervalSince1970: 0) })
        if let step {
            let left = Box(times)
            m.faultInjection = { s in
                guard s == step else { return }
                if left.with({ n -> Bool in n -= 1; return n >= 0 }) { throw Crash() }
            }
        }
        return m
    }

    /// A Grafhond boss fight (ascension 6: two transitions, scheduled effects, potions) and a normal fight with potion
    /// decisions: every kind of save point.
    func fights() throws -> [(String, RunState)] {
        var meta = MetaLoadout.empty
        meta.pet = .init(defID: "pet.grave_hound", level: 1)
        var boss = try RunFactory.newRun(runID: CombatScenario.runID, seed: try XCTUnwrap(RunSeed(code: CombatResumeTests.seeds[1])),
                                         ruleset: .expanded, stage: "stage.gravefields", meta: meta, database: database, balance: balance)
        boss.ruleset.ascension = balance.scaling.boss.phase3FromAscension
        var stats = StatModifierStack(database: database, balance: balance).hero(boss).combatStats
        stats.atkMilli = 20_000; stats.maxHP = 6000; stats.defMilli = 8000
        boss.hero.hp = stats.maxHP
        try EnemyFactory(database: database, balance: balance).start(&boss, enemy: "boss.pale_toll", encounter: .boss, heroStats: stats)
        var normal = try CombatScenario.probe(seed: try XCTUnwrap(RunSeed(code: CombatResumeTests.seeds[0])), enemy: "enemy.ash_wraith", hp: 45,
                                              database: database, balance: balance)
        normal.hero.potionCapacity = 2; normal.hero.potionCharges = 2
        return [("boss", boss), ("potions", normal)]
    }

    func load(_ m: SaveManager) throws -> (CombatSession, [SaveManager.Note], SaveManager.Loaded<RunState>.Source) {
        let fresh = SaveManager(directory: m.directory, appVersion: "test", clock: { Date(timeIntervalSince1970: 0) })
        let loaded = try XCTUnwrap(try fresh.load(RunState.self, from: saveName, database: freshDatabase, balance: freshBalance))
        let s = try CombatSession(run: loaded.document, rules: CombatEngine(audit: true),
                                  context: CombatContext(database: freshDatabase, balance: freshBalance, ruleset: loaded.document.ruleset))
        return (s, loaded.notes, loaded.source)
    }

    /// Plays on from `s` with a save after every step and compares every step (events and state) with the reference
    /// from save point `index`; after every step the file on disk is the session's state.
    func playOn(_ s: inout CombatSession, from index: Int, _ reference: ResumeHarness.Playthrough, saving m: SaveManager,
                label: String) throws -> [String] {
        var got: [ResumeHarness.Segment] = []
        var problems: [String] = []
        while !s.isEnded {
            let events = s.pendingDecision != nil
                ? try s.decide(s.automaticChoice(threshold: threshold) ?? "", savingTo: m, as: saveName)
                : try s.step(savingTo: m, as: saveName)
            got.append(.init(events: events, run: s.run))
            if s.hasUnsavedState { problems.append("\(label): unsaved state after a successful save") }
            let onDisk = try m.load(RunState.self, from: saveName, database: freshDatabase, balance: freshBalance)?.document
            if onDisk != s.run { problems.append("\(label): the file is not the session's state after \(s.cursor)") }
        }
        let expected = (index + 1..<reference.checkpoints.count).map(reference.segment)
        return problems + ResumeHarness.compare(got, expected, label: label)
    }

    // MARK: Order and failed saves

    func test_savingStepsGiveTheUninterruptedFightAndTheFileFollows() throws {
        for (label, run) in try fights() {
            let reference = try harness.uninterrupted(run)
            let m = manager(label)
            var s = try harness.session(run)
            try s.persist(to: m, as: saveName)
            XCTAssertEqual(try playOn(&s, from: 0, reference, saving: m, label: label), [])
        }
    }

    func test_aFailedSaveIsReportedTheSessionStaysValidAndTheNextSaveWritesEverything() throws {
        for (label, run) in try fights() {
            let reference = try harness.uninterrupted(run)
            for step in SaveManager.WriteStep.allCases where step != .syncedDirectory {
                let sub = "\(label)-\(step)"
                // Saved at the start; the next save fails once at `step`.
                let healthy = manager(sub)
                var s = try harness.session(run)
                try s.persist(to: healthy, as: saveName)
                let failing = manager(sub, failAt: step, times: 1)
                var reported: CombatSession.SaveFailed?
                do { _ = try s.step(savingTo: failing, as: saveName); XCTFail("\(sub): a failed save returned events as a success") }
                catch let e as CombatSession.SaveFailed { reported = e }
                // Reported, with the events of the committed step and where the session is.
                let failure = try XCTUnwrap(reported, sub)
                XCTAssertEqual(failure.events, reference.segment(1).events, sub)
                XCTAssertEqual(failure.cursor, reference.checkpoints[1].run.combat!.cursor, sub)
                XCTAssertTrue(failure.description.contains("could not be saved"), sub)
                // The session holds the committed step and is valid.
                XCTAssertTrue(s.hasUnsavedState, sub)
                XCTAssertEqual(ResumeHarness.diff(s.run, reference.checkpoints[1].run), [], sub)
                // The next save (here the next saving step, through the same manager that now works) writes the whole
                // current state, and the fight goes on exactly.
                XCTAssertEqual(try playOn(&s, from: 1, reference, saving: failing, label: sub), [])
            }
        }
    }

    func test_retryingAFailedSaveWithPersist() throws {
        let (_, run) = try fights()[1]
        let reference = try harness.uninterrupted(run)
        let m = manager("retry", failAt: .wroteTemporary, times: 1)
        var s = try harness.session(run)
        XCTAssertThrowsError(try s.persist(to: m, as: saveName)) { XCTAssertTrue($0 is CombatSession.SaveFailed) }
        XCTAssertTrue(s.hasUnsavedState)
        // Not reported as saved, and there is no primary save yet; the complete `.tmp` it left is the newest valid state
        // and P-3 would recover it after a restart (it equals the session).
        XCTAssertFalse(FileManager.default.fileExists(atPath: m.url(saveName).path))
        let recovered = try XCTUnwrap(try manager("retry").load(RunState.self, from: saveName, database: freshDatabase, balance: freshBalance))
        XCTAssertEqual(recovered.source, .temporary)
        XCTAssertEqual(recovered.document, s.run)
        try s.persist(to: m, as: saveName)
        XCTAssertFalse(s.hasUnsavedState)
        XCTAssertEqual(try m.load(RunState.self, from: saveName, database: freshDatabase, balance: freshBalance)?.document, s.run)
        XCTAssertEqual(try playOn(&s, from: 0, reference, saving: m, label: "retry"), [])
    }

    func test_advanceStopsAtTheFirstFailedSave() throws {
        let (_, run) = try fights()[0]
        let reference = try harness.uninterrupted(run)
        let m = manager("advance", failAt: .movedTemporaryToPrimary, times: 1)
        var s = try harness.session(run)
        try s.persist(to: manager("advance"), as: saveName)
        do { _ = try s.advance(until: .end, threshold: threshold, savingTo: m, as: saveName); XCTFail("no failure reported") }
        catch let e as CombatSession.SaveFailed {
            // It stopped right after the step whose save failed: one step played, its events carried.
            XCTAssertEqual(e.events, reference.segment(1).events)
            XCTAssertEqual(s.run, reference.checkpoints[1].run)
        }
        XCTAssertTrue(s.hasUnsavedState)
        var events = try s.advance(until: .end, threshold: threshold, savingTo: m, as: saveName)
        XCTAssertFalse(s.hasUnsavedState)
        XCTAssertEqual(s.run, reference.final)
        events = Array(reference.events[..<reference.checkpoints[1].eventCount]) + events
        XCTAssertEqual(events, reference.events)
        XCTAssertEqual(try m.load(RunState.self, from: saveName, database: freshDatabase, balance: freshBalance)?.document, reference.final)
    }

    // MARK: Crashes in the middle of a fight

    /// A crash at every write step of the save after every step of the fight: the files then hold the previous save
    /// point (crash before the new file is complete: primary) or the new one (`.tmp` promoted, or primary), the game
    /// loads it as after a restart and plays on exactly as the uninterrupted fight.
    func test_crashAtEveryWriteStepOfEverySave() throws {
        var sources: Set<String> = []
        for (label, run) in try fights() {
            let reference = try harness.uninterrupted(run)
            for k in 0..<reference.checkpoints.count - 1 {
                for step in SaveManager.WriteStep.allCases {
                    let sub = "\(label)-\(k)-\(step)"
                    // The game saved save point k (and k − 1 before it, now the backup).
                    let healthy = manager(sub)
                    if k > 0 { try healthy.save(reference.checkpoints[k - 1].run, as: saveName) }
                    try healthy.save(reference.checkpoints[k].run, as: saveName)
                    var s = try harness.session(reference.checkpoints[k].run)
                    // The process dies while saving step k → k + 1 (the session is lost with it).
                    XCTAssertThrowsError(try harness.stepSaving(&s, manager(sub, failAt: step), saveName, threshold), sub)
                    // Restart.
                    let (resumed, notes, source) = try load(healthy)
                    let expected = step == .wroteTemporary ? k : k + 1
                    XCTAssertEqual(ResumeHarness.diff(resumed.run, reference.checkpoints[expected].run), [], "\(sub): loaded")
                    switch step {
                    case .wroteTemporary: XCTAssertEqual(source, .primary, sub)
                    case .movedPreviousToBackup: XCTAssertEqual(source, .temporary, sub); XCTAssertTrue(notes.contains(.recoveredTemporary), sub)
                    case .movedTemporaryToPrimary, .syncedDirectory: XCTAssertEqual(source, .primary, sub)
                    }
                    sources.insert("\(source)")
                    var r = resumed
                    XCTAssertEqual(try playOn(&r, from: expected, reference, saving: healthy, label: sub), [])
                }
            }
        }
        XCTAssertEqual(sources, ["primary", "temporary"])
    }

    /// A damaged primary in the middle of a fight (truncated, bits flipped, empty): the backup is the previous save point
    /// and the fight goes on from it exactly; the damaged file is quarantined.
    func test_damagedPrimaryRecoversFromTheBackup() throws {
        let (label, run) = try fights()[0]
        let reference = try harness.uninterrupted(run)
        let k = reference.checkpoints.count / 2
        let damages: [(String, (Data) -> Data)] = [
            ("truncated", { $0.prefix($0.count / 2) }),
            ("flipped", { d in var b = [UInt8](d); b[b.count / 2] ^= 0x20; return Data(b) }),
            ("empty", { _ in Data() }),
        ]
        for (kind, damage) in damages {
            let sub = "\(label)-\(kind)"
            let m = manager(sub)
            try m.save(reference.checkpoints[k - 1].run, as: saveName)
            try m.save(reference.checkpoints[k].run, as: saveName)
            let primary = try XCTUnwrap(FileManager.default.contents(atPath: m.url(saveName).path))
            try damage(primary).write(to: m.url(saveName))
            let (resumed, notes, source) = try load(m)
            XCTAssertEqual(source, .backup, sub)
            XCTAssertTrue(notes.contains { if case .loadedFromBackup = $0 { return true }; return false }, sub)
            XCTAssertEqual(ResumeHarness.diff(resumed.run, reference.checkpoints[k - 1].run), [], sub)
            var r = resumed
            XCTAssertEqual(try playOn(&r, from: k - 1, reference, saving: m, label: sub), [])
        }
    }

    /// No double execution: a crash right after a potion was drunk (before the save completed) reloads the decision,
    /// and drinking again drinks once: the charges, HP and draws are those of the uninterrupted fight.
    func test_aCrashAfterADecisionNeverDrinksTwice() throws {
        let (_, run) = try fights()[1]
        let reference = try harness.uninterrupted(run)
        let k = try XCTUnwrap(reference.checkpoints.firstIndex { $0.run.combat?.pendingDecision != nil })
        let m = manager("drink")
        try m.save(reference.checkpoints[k].run, as: saveName)
        var s = try harness.session(reference.checkpoints[k].run)
        XCTAssertThrowsError(try s.decide("drink", savingTo: manager("drink", failAt: .wroteTemporary), as: saveName))
        XCTAssertEqual(s.run.hero.potionCharges, reference.checkpoints[k].run.hero.potionCharges - 1, "drunk in memory")
        let (resumed, _, _) = try load(m)
        XCTAssertEqual(resumed.pendingDecision?.kind, .potion, "the decision is open again")
        XCTAssertEqual(resumed.run.hero.potionCharges, reference.checkpoints[k].run.hero.potionCharges)
        var r = resumed
        let events = try r.decide("drink", savingTo: m, as: saveName)
        XCTAssertEqual(events.filter { if case .potion = $0 { return true }; return false }.count, 1)
        XCTAssertEqual(ResumeHarness.diff(r.run, s.run), [], "same as the drink before the crash: one charge, same HP, same draws")
    }

    // MARK: One serial writer per save file

    func test_concurrentSavesOfOneFileAreSerial() throws {
        let (_, run) = try fights()[0]
        let states = try harness.uninterrupted(run).checkpoints.map(\.run)
        let m = manager("serial")
        let failures = Box(0)
        let name = saveName
        DispatchQueue.concurrentPerform(iterations: 48) { i in
            do { try m.save(states[i % states.count], as: name) } catch { failures.with { $0 += 1 } }
            // Another file in the same folder never waits for or disturbs this one.
            do { try m.save(states[(i + 1) % states.count], as: "other_\(i % 3).json") } catch { failures.with { $0 += 1 } }
        }
        XCTAssertEqual(failures.with { $0 }, 0, "no save failed")
        for name in [saveName, "other_0.json", "other_1.json", "other_2.json"] {
            let loaded = try XCTUnwrap(try m.load(RunState.self, from: name, database: freshDatabase, balance: freshBalance), name)
            XCTAssertEqual(loaded.source, .primary, name)
            XCTAssertTrue(states.contains(loaded.document), name)
            XCTAssertNotNil(try m.load(RunState.self, from: name + ".bak", database: freshDatabase, balance: freshBalance), "\(name): valid backup")
            XCTAssertFalse(FileManager.default.fileExists(atPath: m.url(name + ".tmp").path), name)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: m.quarantineDirectory.path), "nothing was damaged")
    }
}

extension ResumeHarness {
    /// One saving step (a round, or the automatic answer to a decision).
    func stepSaving(_ s: inout CombatSession, _ m: SaveManager, _ name: String, _ threshold: Double) throws {
        if s.pendingDecision != nil { _ = try s.decide(s.automaticChoice(threshold: threshold) ?? "", savingTo: m, as: name) }
        else { _ = try s.step(savingTo: m, as: name) }
    }
}
