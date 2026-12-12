import Foundation
import XCTest
@testable import CinderCore
@testable import CinderSession

/// UT-SES-09 (step 5.9, F5-124): the end of a run in the session. The session only passes the abandon step to the
/// engine (same state, same events, same save bytes as a `RunManager` of its own), the run overview exists only for
/// an ended run, and an ended run resumes as it ended.
final class RunEndSessionTests: SessionTestCase, @unchecked Sendable {

    // MARK: UT-SES-09 — the end texts

    @MainActor
    func test_UT_SES_09_theEndTextsRenderFullyInBothLanguages() async throws {
        let w = try world()
        let s = session(w, saves("s"))
        let settlement = RunSettlement(floorsReached: 7, bossDefeated: false, embers: 35, shards: 0, pendingEmbers: 45,
                                       pendingShards: 2)
        var lines = [SessionLines.line(for: .finalGatePassed(potionCharges: 2, healed: 9))]
        for outcome in [RunOutcome.victory, .defeat, .abandoned] {
            lines.append(SessionLines.line(for: .runEnded(RunEnding(outcome: outcome, settlement: settlement, score: 812))))
        }
        XCTAssertEqual(lines[0].args, ["potions": .int(2), "healed": .int(9)])
        XCTAssertEqual(lines[3].args["outcome"], .key(.outcomeAbandoned))
        XCTAssertEqual(lines[3].args["embers"], .int(35), "the line names what the settlement added, not the pending total")
        for line in lines {
            for language in Language.allCases {
                let text = s.text(line, language)
                XCTAssertFalse(text.contains("{"), "\(language): \(text)")
                XCTAssertFalse(text.contains("value."), "\(language): \(text)")
            }
        }
        XCTAssertTrue(s.text(lines[3], .nl).contains("opgegeven"))
        XCTAssertTrue(s.text(lines[3], .en).contains("812"))
    }

    // MARK: UT-SES-09 — giving up

    @MainActor
    func test_UT_SES_09_givingUpIsOneSavedEngineStepAndShowsTheOverview() async throws {
        let w = try world()
        for (seed, steps) in [(UInt64(0x5E5_0901), 0), (0x5E5_0902, 6), (0x5E5_0903, 25)] {
            let saves = self.saves("s\(seed)")
            let s = session(w, saves)
            try s.startNewRun(seed: RunSeed(seed), runID: Self.runID)
            s.perform(.beginRun)
            for step in 0..<steps {
                guard let action = SessionPolicy.mixed.pick(s.legalActions, step: step), s.run?.isEnded == false else { break }
                s.perform(action)
            }
            let before = try XCTUnwrap(s.run)
            guard !before.isEnded else { continue }
            XCTAssertNil(s.screen?.summary, "seed \(seed): no overview while the run goes on")

            var reference = try reference(w, before)
            let expectedEvents = try reference.abandon()
            let count = s.player.enqueuedCount
            s.abandonRun()
            XCTAssertNil(s.problem, "seed \(seed)")
            XCTAssertFalse(s.needsSave)
            XCTAssertEqual(s.run, reference.run, "seed \(seed): the session adds nothing to the engine's step")
            XCTAssertEqual(s.run?.phase, .defeat)
            XCTAssertEqual(s.legalActions, [], "an ended run has no moves")
            XCTAssertEqual(s.player.enqueuedCount - count, PlayedEvent.items(expectedEvents).count)
            guard case .runEnded(let ending)? = expectedEvents.last else { return XCTFail("seed \(seed): \(expectedEvents)") }
            XCTAssertEqual(ending.outcome, .abandoned)

            let summary = try XCTUnwrap(s.screen?.summary, "seed \(seed)")
            XCTAssertFalse(summary.won)
            XCTAssertEqual(summary.floor, before.floor)
            XCTAssertEqual(summary.embers, ending.settlement.pendingEmbers)
            XCTAssertEqual(summary.shards, ending.settlement.pendingShards)
            XCTAssertEqual(summary.score, ending.score)
            XCTAssertEqual(summary.scoreParts.boss, 0)

            // The same save bytes as the engine's own save of the ended run.
            let referenceSaves = self.saves("r\(seed)")
            try reference.persist(to: referenceSaves, as: GameSession.saveName)
            XCTAssertEqual(try bytes(saves), try bytes(referenceSaves), "seed \(seed)")

            // Giving up again does nothing; a new session resumes the ended run with its overview.
            let after = s.player.enqueuedCount
            s.abandonRun()
            XCTAssertNil(s.problem)
            XCTAssertEqual(s.player.enqueuedCount, after)
            XCTAssertEqual(s.run, reference.run)
            let resumed = session(w, try copy(saves, as: "resume"))
            XCTAssertTrue(resumed.resume())
            XCTAssertEqual(resumed.run, reference.run)
            XCTAssertEqual(resumed.screen?.summary, summary)
            XCTAssertEqual(resumed.legalActions, [])
        }
    }

    @MainActor
    func test_UT_SES_09_givingUpWithoutARunOrWithAMissingSaveIsRefused() async throws {
        let w = try world()
        let none = session(w, saves("none"))
        none.abandonRun()
        XCTAssertEqual(none.problem, .noRun)

        let fault = FaultSwitch()
        let saves = self.saves("fault", fault: fault)
        let s = session(w, saves)
        try s.startNewRun(seed: RunSeed(0x5E5_0911), runID: Self.runID)
        s.perform(.beginRun)
        let before = try XCTUnwrap(s.run)
        fault.arm(.wroteTemporary)
        s.abandonRun()
        XCTAssertEqual(fault.fired, 1)
        XCTAssertTrue(s.needsSave, "the step is committed in memory and waits for its save")
        XCTAssertEqual(s.run?.phase, .defeat)
        XCTAssertNotNil(s.screen?.summary)
        // The file still holds the run before the step until the save is retried.
        let onDisk = try XCTUnwrap(saves.load(RunState.self, from: GameSession.saveName, database: w.db, balance: w.balance))
        XCTAssertEqual(onDisk.document, before)
        s.retrySave()
        XCTAssertNil(s.problem)
        XCTAssertFalse(s.needsSave)
        let saved = try XCTUnwrap(saves.load(RunState.self, from: GameSession.saveName, database: w.db, balance: w.balance))
        XCTAssertEqual(saved.document, s.run)
    }
}
