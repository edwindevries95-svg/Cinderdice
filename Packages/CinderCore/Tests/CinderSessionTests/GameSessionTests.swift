import Foundation
import XCTest
@testable import CinderCore
@testable import CinderSession

/// UT-SES-01..05 (P2-2, F5-107): the GameSession only passes actions to the engine. Every test compares it with a
/// `RunManager` of its own (the reference): same states, same events, same RNG and the same save bytes.
final class GameSessionTests: SessionTestCase, @unchecked Sendable {

    // MARK: UT-SES-01 — a new run

    @MainActor
    func test_UT_SES_01_aNewRunStartsSavedAndEqualsTheEngineRun() async throws {
        let w = try world()
        for seed in [UInt64(0x5E5_0101), 0x5E5_0102, 0x5E5_0103] {
            let saves = self.saves("s\(seed)")
            let s = session(w, saves)
            XCTAssertFalse(s.resume(), "no saved run yet")
            XCTAssertNil(s.run)
            XCTAssertNil(s.problem)
            XCTAssertEqual(s.legalActions, [])

            try s.startNewRun(seed: RunSeed(seed), runID: Self.runID)
            let expected = try factoryRun(w, seed: seed)
            XCTAssertEqual(s.run, expected, "the session adds nothing to the engine's new run")
            XCTAssertEqual(s.run?.rng, expected.rng, "no stream moved")
            XCTAssertEqual(s.run?.ruleset.profile, .core)
            XCTAssertEqual(s.legalActions, [.beginRun], "nothing was performed by the session (S-6)")
            XCTAssertNil(s.problem)
            XCTAssertFalse(s.needsSave)
            XCTAssertTrue(s.player.isIdle)
            XCTAssertEqual(s.player.log, [])

            let loaded = try XCTUnwrap(saves.load(RunState.self, from: GameSession.saveName, database: w.db, balance: w.balance))
            XCTAssertEqual(loaded.document, expected, "the new run is saved")
            let referenceSaves = self.saves("r\(seed)")
            var reference = try reference(w, expected)
            try reference.persist(to: referenceSaves, as: GameSession.saveName)
            XCTAssertEqual(try bytes(saves), try bytes(referenceSaves), "the same bytes as the engine's own save")
        }
    }

    // MARK: UT-SES-02 — resuming

    @MainActor
    func test_UT_SES_02_resumingGivesTheSameRunAndTheSameContinuation() async throws {
        let w = try world()
        var phases: Set<RunPhase> = []
        var continuations = 0
        for (seed, policy) in [(UInt64(0x5E5_0201), SessionPolicy.first), (0x5E5_0202, .mixed), (0x5E5_0203, .mixed)] {
            let saves = self.saves("s\(seed)")
            let s = session(w, saves)
            try s.startNewRun(seed: RunSeed(seed), runID: Self.runID)
            var step = 0
            while step < 300 {
                // After every step: a new session on the same files resumes the same run with the same actions.
                let copy = try copy(saves, as: "resume")
                let resumed = session(w, copy)
                XCTAssertTrue(resumed.resume(), "seed \(seed) step \(step)")
                XCTAssertEqual(resumed.run, s.run, "seed \(seed) step \(step)")
                XCTAssertEqual(resumed.legalActions, s.legalActions, "seed \(seed) step \(step)")
                XCTAssertEqual(resumed.loadNotes, [], "seed \(seed) step \(step)")
                XCTAssertNil(resumed.problem)
                XCTAssertTrue(resumed.player.isIdle, "resuming plays and draws nothing")
                phases.insert(try XCTUnwrap(s.run).phase)

                // Every 15 steps: the resumed session continues exactly as the engine does from that state.
                if step % 15 == 0 {
                    var reference = try reference(w, try XCTUnwrap(s.run))
                    for k in 0..<15 {
                        guard let action = policy.pick(reference.legalActions(), step: step + k) else { break }
                        let before = resumed.player.log.count
                        let events = try reference.apply(action)
                        resumed.perform(action)
                        XCTAssertNil(resumed.problem, "seed \(seed) step \(step)+\(k)")
                        XCTAssertEqual(resumed.run, reference.run, "seed \(seed) step \(step)+\(k)")
                        XCTAssertEqual(played(resumed, after: before), PlayedEvent.items(events), "seed \(seed) step \(step)+\(k)")
                    }
                    continuations += 1
                }

                guard let action = policy.pick(s.legalActions, step: step) else { break }
                s.perform(action)
                XCTAssertNil(s.problem, "seed \(seed) step \(step)")
                step += 1
            }
        }
        XCTAssertGreaterThan(continuations, 10)
        XCTAssertTrue(phases.isSuperset(of: [.awaitingRoll, .movementPreview, .combat]), "\(phases)")
    }

    // MARK: UT-SES-03 — only legal actions

    @MainActor
    func test_UT_SES_03_anIllegalActionChangesNothing() async throws {
        let w = try world()
        // Without a run: nothing to play, no file written.
        let empty = session(w, saves("empty"))
        empty.perform(.beginRun)
        XCTAssertEqual(empty.problem, .noRun)
        XCTAssertNil(empty.run)
        XCTAssertFalse(FileManager.default.fileExists(atPath: empty.saves.url(GameSession.saveName).path))

        let saves = self.saves("s")
        let s = session(w, saves)
        try s.startNewRun(seed: RunSeed(0x5E5_0301), runID: Self.runID)
        var checked = 0
        for step in 0..<60 {
            let run = try XCTUnwrap(s.run)
            let file = try bytes(saves)
            let log = s.player.log
            let legal = s.legalActions
            let illegal: [GameAction] = [.beginRun, .rollMovement, .confirmMovement, .finishCombat, .combatStep, .skipChoice,
                                         .leaveShop, .twentyOne(.stand), .choose(index: 99)].filter { !legal.contains($0) }
            for action in illegal {
                s.perform(action)
                XCTAssertEqual(s.problem, .illegalAction(action), "step \(step)")
                XCTAssertEqual(s.run, run, "step \(step) \(action)")
                XCTAssertEqual(try bytes(saves), file, "step \(step) \(action)")
                XCTAssertEqual(s.player.log, log, "step \(step) \(action)")
                XCTAssertEqual(s.legalActions, legal, "step \(step) \(action)")
                checked += 1
            }
            s.retrySave()
            XCTAssertNil(s.problem, "nothing to retry")
            XCTAssertEqual(try bytes(saves), file)
            guard let action = SessionPolicy.mixed.pick(legal, step: step) else { break }
            s.perform(action)
            XCTAssertNil(s.problem)
        }
        XCTAssertGreaterThan(checked, 200)
    }

    // MARK: UT-SES-04 — whole runs against the engine

    @MainActor
    func test_UT_SES_04_everyStepIsTheEngineStepAndIsSaved() async throws {
        let w = try world()
        var steps = 0, fights = 0, phases: Set<RunPhase> = []
        for seed in [UInt64(0x5E5_0401), 0x5E5_0402, 0x5E5_0403, 0x5E5_0404] {
            for policy in SessionPolicy.allCases {
                let saves = self.saves("s-\(seed)-\(policy)")
                let s = session(w, saves)
                try s.startNewRun(seed: RunSeed(seed), runID: Self.runID)
                let referenceSaves = self.saves("r-\(seed)-\(policy)")
                var reference = try reference(w, try factoryRun(w, seed: seed))
                try reference.persist(to: referenceSaves, as: GameSession.saveName)
                var step = 0
                while step < 400 {
                    XCTAssertEqual(s.legalActions, reference.legalActions(), "seed \(seed) \(policy) step \(step)")
                    guard let action = policy.pick(s.legalActions, step: step) else { break }
                    let before = s.player.log.count
                    s.perform(action)
                    let events = try reference.apply(action, savingTo: referenceSaves, as: GameSession.saveName)
                    XCTAssertNil(s.problem, "seed \(seed) \(policy) step \(step)")
                    XCTAssertFalse(s.needsSave)
                    XCTAssertEqual(s.run, reference.run, "seed \(seed) \(policy) step \(step)")
                    XCTAssertEqual(played(s, after: before), PlayedEvent.items(events), "seed \(seed) \(policy) step \(step)")
                    XCTAssertEqual(try bytes(saves), try bytes(referenceSaves), "seed \(seed) \(policy) step \(step): saved after every step")
                    let onDisk = try XCTUnwrap(saves.load(RunState.self, from: GameSession.saveName, database: w.db, balance: w.balance))
                    XCTAssertEqual(onDisk.document, s.run)
                    fights += events.filter { if case .combatStarted = $0 { return true }; return false }.count
                    phases.insert(try XCTUnwrap(s.run).phase)
                    step += 1
                }
                steps += step
            }
        }
        XCTAssertGreaterThan(steps, 600)
        XCTAssertGreaterThan(fights, 8)
        XCTAssertTrue(phases.isSuperset(of: [.awaitingRoll, .movementPreview, .combat]), "\(phases)")
    }

    // MARK: UT-SES-05 — save failures and load errors

    @MainActor
    func test_UT_SES_05_aFailedSaveBlocksUntilItIsRetriedAndNeverRepeatsTheStep() async throws {
        let w = try world()
        for writeStep in SaveManager.WriteStep.allCases {
            for warmUp in [2, 9] {
                let fault = FaultSwitch()
                let saves = self.saves("s-\(writeStep)-\(warmUp)", fault: fault)
                let s = session(w, saves)
                try s.startNewRun(seed: RunSeed(0x5E5_0501), runID: Self.runID)
                for step in 0..<warmUp { s.perform(try XCTUnwrap(SessionPolicy.mixed.pick(s.legalActions, step: step))) }
                XCTAssertNil(s.problem)

                let before = try XCTUnwrap(s.run)
                var reference = try reference(w, before)
                let action = try XCTUnwrap(SessionPolicy.mixed.pick(s.legalActions, step: warmUp))
                let events = try reference.apply(action)
                let logCount = s.player.log.count
                fault.arm(writeStep)
                s.perform(action)
                XCTAssertEqual(fault.fired, 1)
                guard case .saveFailed = s.problem else { return XCTFail("\(writeStep): \(String(describing: s.problem))") }
                XCTAssertTrue(s.needsSave)
                XCTAssertEqual(s.run, reference.run, "\(writeStep): the step is committed in memory")
                XCTAssertEqual(s.legalActions, [], "\(writeStep): no actions until the save is retried (S-4)")
                XCTAssertEqual(played(s, after: logCount), PlayedEvent.items(events), "\(writeStep): the events are shown once")

                // On disk: the step before or the step after, never anything else.
                let resumed = session(w, try copy(saves, as: "crash"))
                XCTAssertTrue(resumed.resume())
                XCTAssertTrue(resumed.run == before || resumed.run == reference.run, "\(writeStep)")

                // Blocked: no action is applied while the save is missing.
                let blockedLog = s.player.log
                for blocked in reference.legalActions() + [action] {
                    s.perform(blocked)
                    XCTAssertEqual(s.problem, .saveRequired, "\(writeStep)")
                    XCTAssertEqual(s.run, reference.run)
                    XCTAssertEqual(s.player.log, blockedLog)
                }

                // The retry saves the committed step without applying it again.
                s.retrySave()
                XCTAssertNil(s.problem)
                XCTAssertFalse(s.needsSave)
                XCTAssertEqual(s.run, reference.run, "\(writeStep): retrying applies nothing")
                XCTAssertEqual(s.legalActions, reference.legalActions())
                XCTAssertEqual(s.player.log, blockedLog, "\(writeStep): no event is shown twice")
                let onDisk = try XCTUnwrap(saves.load(RunState.self, from: GameSession.saveName, database: w.db, balance: w.balance))
                XCTAssertEqual(onDisk.document, reference.run)

                // And the run goes on as the engine's.
                for k in 1...5 {
                    guard let next = SessionPolicy.mixed.pick(reference.legalActions(), step: warmUp + k) else { break }
                    let more = try reference.apply(next)
                    let count = s.player.log.count
                    s.perform(next)
                    XCTAssertNil(s.problem)
                    XCTAssertEqual(s.run, reference.run)
                    XCTAssertEqual(played(s, after: count), PlayedEvent.items(more))
                }
            }
        }
    }

    @MainActor
    func test_UT_SES_05_aNewRunWhoseSaveFailsWaitsForTheRetry() async throws {
        let w = try world()
        // A first save has no previous file to move aside (SaveManager skips that step); replacing a run has one.
        let cases = SaveManager.WriteStep.allCases.filter { $0 != .movedPreviousToBackup }.map { ($0, false) }
            + SaveManager.WriteStep.allCases.map { ($0, true) }
        for (writeStep, replacing) in cases {
            let fault = FaultSwitch()
            let saves = self.saves("s-\(writeStep)-\(replacing)", fault: fault)
            let s = session(w, saves)
            if replacing { try s.startNewRun(seed: RunSeed(0x5E5_0512), runID: Self.runID) }
            fault.arm(writeStep)
            XCTAssertThrowsError(try s.startNewRun(seed: RunSeed(0x5E5_0511), runID: Self.runID, replacing: replacing)) {
                guard case .saveFailed = $0 as? SessionProblem else { return XCTFail("\($0)") }
            }
            XCTAssertEqual(fault.fired, 1, "\(writeStep) replacing \(replacing)")
            let expected = try factoryRun(w, seed: 0x5E5_0511)
            XCTAssertEqual(s.run, expected)
            XCTAssertTrue(s.needsSave)
            XCTAssertEqual(s.legalActions, [])
            s.perform(.beginRun)
            XCTAssertEqual(s.problem, .saveRequired)
            XCTAssertEqual(s.run, expected)
            s.retrySave()
            XCTAssertNil(s.problem)
            XCTAssertEqual(s.legalActions, [.beginRun])
            let onDisk = try XCTUnwrap(saves.load(RunState.self, from: GameSession.saveName, database: w.db, balance: w.balance))
            XCTAssertEqual(onDisk.document, expected)
        }
    }

    @MainActor
    func test_UT_SES_05_aRunThatCannotBeLoadedIsReportedAndNotPlayed() async throws {
        let w = try world()
        let saves = self.saves("s")
        try FileManager.default.createDirectory(at: saves.directory, withIntermediateDirectories: true)
        try Data("not a save".utf8).write(to: saves.url(GameSession.saveName))
        let s = session(w, saves)
        XCTAssertFalse(s.resume())
        guard case .loadFailed(.unreadable) = s.problem else { return XCTFail("\(String(describing: s.problem))") }
        XCTAssertNil(s.run)
        XCTAssertEqual(s.legalActions, [])
        s.perform(.beginRun)
        XCTAssertEqual(s.problem, .noRun)
    }

    // MARK: UT-SES-05 — S-3: replacing a run

    @MainActor
    func test_UT_SES_05_aNewRunReplacesAnExistingRunOnlyWhenConfirmed() async throws {
        let w = try world()
        let saves = self.saves("s")
        let s = session(w, saves)
        try s.startNewRun(seed: RunSeed(0x5E5_0521), runID: Self.runID)
        s.perform(.beginRun)
        let run = try XCTUnwrap(s.run)
        let file = try bytes(saves)

        // The same session, and a new session that only sees the file: both refuse without confirmation.
        for candidate in [s, session(w, saves)] {
            XCTAssertThrowsError(try candidate.startNewRun(seed: RunSeed(0x5E5_0522), runID: Self.runID)) {
                XCTAssertEqual($0 as? SessionProblem, .runExists)
            }
            XCTAssertEqual(candidate.problem, .runExists)
            XCTAssertEqual(try bytes(saves), file)
        }
        XCTAssertEqual(s.run, run)

        // With confirmation the new run replaces the old one.
        try s.startNewRun(seed: RunSeed(0x5E5_0522), runID: Self.runID, replacing: true)
        let fresh = try factoryRun(w, seed: 0x5E5_0522)
        XCTAssertEqual(s.run, fresh)
        XCTAssertEqual(s.legalActions, [.beginRun])
        XCTAssertEqual(try XCTUnwrap(saves.load(RunState.self, from: GameSession.saveName, database: w.db, balance: w.balance)).document, fresh)
    }

    @MainActor
    func test_UT_SES_05_aSaveOfANewerVersionIsNeverOverwritten() async throws {
        let w = try world()
        let saves = self.saves("s")
        try FileManager.default.createDirectory(at: saves.directory, withIntermediateDirectories: true)
        var payload = try JSONValue.encode(try factoryRun(w, seed: 0x5E5_0531))
        let newer = RunState.currentSchemaVersion + 1
        payload["schemaVersion"] = .int(Int64(newer))
        payload["futureField"] = "x"
        let future = SaveEnvelope(kind: .run, schemaVersion: newer, appVersion: "9.0", contentHash: nil,
                                  savedAt: "2030-01-01T00:00:00Z", payload: payload)
        try future.data.write(to: saves.url(GameSession.saveName))
        let file = try bytes(saves)

        let s = session(w, saves)
        XCTAssertFalse(s.resume())
        XCTAssertEqual(s.problem, .newerSave)
        XCTAssertNil(s.run)
        for replacing in [false, true] {
            XCTAssertThrowsError(try s.startNewRun(seed: RunSeed(0x5E5_0532), runID: Self.runID, replacing: replacing)) {
                XCTAssertEqual($0 as? SessionProblem, .newerSave)
            }
            XCTAssertEqual(s.problem, .newerSave)
            XCTAssertNil(s.run)
            XCTAssertEqual(try bytes(saves), file, "never overwritten (SV-05)")
        }
    }
}
