import Foundation
import XCTest
@testable import CinderCore

/// DT-09 harness (Fase 4 step 2a; since step 7 with the CombatEngine in audit mode, so PT-08 is checked as well): "uninterrupted ↔ save and load at every save point". Every later step uses it as
/// acceptance with the real rules (PHASE4_PLAN §5).
struct ResumeHarness {
    let database: ContentDatabase
    let balance: BalanceConfig
    var rules: CombatRules = CombatEngine(audit: true)

    struct Checkpoint {
        /// Number of events before this save point.
        let eventCount: Int
        let run: RunState
    }

    struct Playthrough {
        let events: [CombatEvent]
        let checkpoints: [Checkpoint]
        let final: RunState
    }

    func session(_ run: RunState) throws -> CombatSession {
        try CombatSession(run: run, rules: rules, context: CombatContext(database: database, balance: balance, ruleset: run.ruleset))
    }

    /// One step from a save point to the next: a round, or the automatic answer to a decision (F4-33).
    func step(_ s: inout CombatSession) throws -> [CombatEvent] {
        if s.pendingDecision != nil { return try s.decide(s.automaticChoice(threshold: balance.combat.decisionHPThreshold) ?? "") }
        return try s.step()
    }

    /// Plays to the end without saving, recording every save point (the start and the end included).
    func uninterrupted(_ run: RunState) throws -> Playthrough {
        var s = try session(run)
        var events: [CombatEvent] = []
        var checkpoints = [Checkpoint(eventCount: 0, run: s.run)]
        while !s.isEnded {
            events += try step(&s)
            checkpoints.append(Checkpoint(eventCount: events.count, run: s.run))
        }
        return Playthrough(events: events, checkpoints: checkpoints, final: s.run)
    }

    /// For every save point: save with the real SaveManager, load the bytes with a freshly loaded ContentDatabase,
    /// resume and play on. Returns the differences with the uninterrupted fight (empty = DT-09 holds).
    func verify(_ run: RunState, directory: URL, profile: RulesetProfile = .expanded) throws -> [String] {
        let reference = try uninterrupted(run)
        var problems: [String] = []
        for (index, checkpoint) in reference.checkpoints.enumerated() {
            let label = "save point \(index) (\(checkpoint.run.combat!.cursor))"
            let dir = directory.appendingPathComponent("cp\(index)")
            let manager = SaveManager(directory: dir, appVersion: "harness", clock: { Date(timeIntervalSince1970: 0) })
            try session(checkpoint.run).save(to: manager)

            let freshDatabase = try PackLoader.load(profile: profile).database
            guard let (resumed, notes) = try CombatSession.resume(from: manager, database: freshDatabase, balance: balance, rules: rules) else {
                problems.append("\(label): nothing loaded"); continue
            }
            if !notes.isEmpty { problems.append("\(label): notes \(notes)") }
            // Loading executes and draws nothing.
            if resumed.run != checkpoint.run { problems.append("\(label): loaded state differs from the saved state") }
            for stream in RNGStream.allCases where resumed.run.rng.state(of: stream) != checkpoint.run.rng.state(of: stream) {
                problems.append("\(label): RNG stream \(stream) changed by loading")
            }

            var s = resumed
            var events: [CombatEvent] = []
            while !s.isEnded { events += try step(&s) }
            let expected = Array(reference.events[checkpoint.eventCount...])
            if events != expected {
                let i = Array(zip(events, expected)).firstIndex { $0.0 != $0.1 } ?? min(events.count, expected.count)
                problems.append("\(label): events differ from #\(i) (\(events.count) vs \(expected.count))")
            }
            if s.run != reference.final { problems.append("\(label): final RunState differs") }
            for stream in RNGStream.allCases where s.run.rng.state(of: stream) != reference.final.rng.state(of: stream) {
                problems.append("\(label): final RNG stream \(stream) differs")
            }
            if s.run.budget != reference.final.budget { problems.append("\(label): budgets differ") }
        }
        return problems
    }

    /// Point 6 of the step 7 check: one fight that is broken off at every save point in a row — save with the real
    /// SaveManager, load with a fresh ContentDatabase, play one step, save again … — against the uninterrupted
    /// fight. Returns the differences in events, final RunState, RNG streams and budgets (empty = identical).
    func chained(_ run: RunState, directory: URL, profile: RulesetProfile = .expanded) throws -> (problems: [String], saves: Int) {
        let reference = try uninterrupted(run)
        let manager = SaveManager(directory: directory, appVersion: "harness", clock: { Date(timeIntervalSince1970: 0) })
        var s = try session(run)
        var events: [CombatEvent] = []
        var saves = 0
        while !s.isEnded {
            try s.save(to: manager)
            saves += 1
            let freshDatabase = try PackLoader.load(profile: profile).database
            guard let (resumed, _) = try CombatSession.resume(from: manager, database: freshDatabase, balance: balance, rules: rules) else {
                return (["save \(saves): nothing loaded"], saves)
            }
            s = resumed
            events += try step(&s)
        }
        var problems: [String] = []
        if events != reference.events {
            let i = Array(zip(events, reference.events)).firstIndex { $0.0 != $0.1 } ?? min(events.count, reference.events.count)
            problems.append("events differ from #\(i) (\(events.count) vs \(reference.events.count))")
        }
        if s.run != reference.final { problems.append("final RunState differs") }
        for stream in RNGStream.allCases where s.run.rng.state(of: stream) != reference.final.rng.state(of: stream) {
            problems.append("final RNG stream \(stream) differs")
        }
        if s.run.budget != reference.final.budget { problems.append("budgets differ") }
        return (problems, saves)
    }
}
