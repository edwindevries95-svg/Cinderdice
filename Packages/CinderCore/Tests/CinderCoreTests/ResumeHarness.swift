import Foundation
import XCTest
@testable import CinderCore

/// DT-09 harness (Fase 4 step 2a; since step 7 with the CombatEngine in audit mode, so PT-08 is checked as well): "uninterrupted ↔ save and load at every save point". Every later step uses it as
/// acceptance with the real rules (PHASE4_PLAN §5).
///
/// Since step 9.1 a resumed fight is compared with the uninterrupted one at **every** later save point (events of each
/// step and the whole RunState, field by field: HP, shields, statuses, modifiers, Echo, counters, scheduled effects,
/// pet, potions, boss phase, budgets, all RNG streams, statistics, outcome), loading uses a freshly loaded
/// ContentDatabase **and** BalanceConfig (INT-06), and a loaded save written again must give the same bytes.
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

        /// The step that leads to save point `index` (≥ 1): its events and the state it ends in.
        func segment(_ index: Int) -> Segment {
            Segment(events: Array(events[checkpoints[index - 1].eventCount..<checkpoints[index].eventCount]), run: checkpoints[index].run)
        }
    }

    /// One step from a save point to the next: what it emitted and where it ended.
    struct Segment {
        let events: [CombatEvent]
        let run: RunState
    }

    func session(_ run: RunState, database: ContentDatabase? = nil, balance: BalanceConfig? = nil) throws -> CombatSession {
        try CombatSession(run: run, rules: rules, context: CombatContext(database: database ?? self.database,
                                                                          balance: balance ?? self.balance, ruleset: run.ruleset))
    }

    /// One step from a save point to the next: a round, or the answer to a decision — `option` if given, otherwise the
    /// automatic choice (F4-33).
    func step(_ s: inout CombatSession, option: String? = nil) throws -> [CombatEvent] {
        if s.pendingDecision != nil { return try s.decide(option ?? s.automaticChoice(threshold: balance.combat.decisionHPThreshold) ?? "") }
        return try s.step()
    }

    /// Plays `s` to the end, one segment per save point. `first` answers a decision pending at the start.
    func segments(_ s: inout CombatSession, first: String? = nil) throws -> [Segment] {
        var out: [Segment] = []
        var option = first
        while !s.isEnded {
            let events = try step(&s, option: option)
            option = nil
            out.append(Segment(events: events, run: s.run))
        }
        return out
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

    // MARK: Comparison

    /// The differences between two states as field paths with both values (`combat.enemy.pendingPhase: 2 ≠ null`), in
    /// a stable order; at most `limit`. Empty when the states are equal. Covers every persisted field, because it
    /// compares the saved JSON of both.
    static func diff(_ a: RunState, _ b: RunState, limit: Int = 8) -> [String] {
        guard a != b else { return [] }
        guard let x = try? JSONValue.encode(a), let y = try? JSONValue.encode(b) else { return ["state not encodable"] }
        var out: [String] = []
        func show(_ v: JSONValue?) -> String {
            guard let v else { return "absent" }
            let s = v.canonicalString()
            return s.count > 80 ? String(s.prefix(77)) + "…" : s
        }
        func walk(_ p: String, _ l: JSONValue?, _ r: JSONValue?) {
            guard out.count < limit, l != r else { return }
            switch (l, r) {
            case (.object(let lo)?, .object(let ro)?):
                for key in Set(lo.keys).union(ro.keys).sorted() { walk(p.isEmpty ? key : "\(p).\(key)", lo[key], ro[key]) }
            case (.array(let la)?, .array(let ra)?) where la.count == ra.count:
                for i in la.indices { walk("\(p)[\(i)]", la[i], ra[i]) }
            default:
                out.append("\(p): \(show(l)) ≠ \(show(r))")
            }
        }
        walk("", x, y)
        return out.isEmpty ? ["states differ outside their JSON"] : out
    }

    /// Compares what a resumed fight did with the reference, step by step: the events of every step and the state at
    /// every save point. Stops at the first divergence (everything after it differs as a consequence).
    static func compare(_ got: [Segment], _ expected: [Segment], label: String) -> [String] {
        for (i, (g, e)) in zip(got, expected).enumerated() {
            let at = "\(label), step \(i + 1) → \(e.run.combat?.cursor.description ?? "?")"
            if g.events != e.events {
                let k = Array(zip(g.events, e.events)).firstIndex { $0.0 != $0.1 } ?? min(g.events.count, e.events.count)
                return ["\(at): events differ from #\(k) (\(g.events.count) vs \(e.events.count))"]
            }
            let d = diff(g.run, e.run)
            if !d.isEmpty { return ["\(at): state differs: " + d.joined(separator: "; ")] }
        }
        if got.count != expected.count { return ["\(label): \(got.count) steps vs \(expected.count)"] }
        return []
    }

    // MARK: Save and load

    func manager(_ directory: URL) -> SaveManager {
        SaveManager(directory: directory, appVersion: "harness", clock: { Date(timeIntervalSince1970: 0) })
    }

    /// Saves `run` in `directory`, loads it as after a restart (new SaveManager, freshly loaded ContentDatabase and
    /// BalanceConfig, INT-06) and writes the loaded state again elsewhere. Problems: notes on loading, a loaded state
    /// that differs from the saved one, a second save with other bytes.
    func roundTrip(_ run: RunState, directory: URL, profile: RulesetProfile, label: String) throws -> (session: CombatSession?, problems: [String]) {
        let first = manager(directory.appendingPathComponent("a"))
        try session(run).save(to: first)
        let freshDatabase = try PackLoader.load(profile: profile).database
        let freshBalance = try BalanceConfig.load(profile: profile)
        guard let (resumed, notes) = try CombatSession.resume(from: manager(directory.appendingPathComponent("a")),
                                                              database: freshDatabase, balance: freshBalance, rules: rules) else {
            return (nil, ["\(label): nothing loaded"])
        }
        var problems: [String] = []
        if !notes.isEmpty { problems.append("\(label): notes \(notes)") }
        // Loading executes and draws nothing.
        let d = Self.diff(resumed.run, run)
        if !d.isEmpty { problems.append("\(label): loaded state differs from the saved state: " + d.joined(separator: "; ")) }
        // Save → load → save gives the same bytes (canonical JSON, checksum, numbers).
        let second = manager(directory.appendingPathComponent("b"))
        try resumed.save(to: second)
        if FileManager.default.contents(atPath: first.url("active_run.json").path)
            != FileManager.default.contents(atPath: second.url("active_run.json").path) {
            problems.append("\(label): a loaded save written again has other bytes")
        }
        return (resumed, problems)
    }

    /// DT-09: for every save point, save, load as after a restart and play on; the resumed fight must equal the
    /// uninterrupted one at every later save point. Returns the differences (empty = DT-09 holds).
    func verify(_ run: RunState, directory: URL, profile: RulesetProfile = .expanded) throws -> [String] {
        let reference = try uninterrupted(run)
        var problems: [String] = []
        for (index, checkpoint) in reference.checkpoints.enumerated() {
            let label = "save point \(index) (\(checkpoint.run.combat!.cursor))"
            let (resumed, p) = try roundTrip(checkpoint.run, directory: directory.appendingPathComponent("cp\(index)"),
                                             profile: profile, label: label)
            problems += p
            guard var s = resumed else { continue }
            let expected = (index + 1..<reference.checkpoints.count).map(reference.segment)
            problems += Self.compare(try segments(&s), expected, label: label)
        }
        return problems
    }

    /// Every option of every decision point: the answer given after a save and load must lead to the same fight as the
    /// same answer given without interruption (the choice is not replayed or drawn again). Returns the differences and
    /// the number of decisions checked.
    func verifyDecisions(_ run: RunState, directory: URL, profile: RulesetProfile = .expanded) throws -> (problems: [String], decisions: Int) {
        let reference = try uninterrupted(run)
        var problems: [String] = []
        var decisions = 0
        for (index, checkpoint) in reference.checkpoints.enumerated() {
            guard let decision = checkpoint.run.combat?.pendingDecision else { continue }
            decisions += 1
            for option in decision.options {
                let label = "save point \(index) (\(checkpoint.run.combat!.cursor)) option \(option)"
                var live = try session(checkpoint.run)
                let expected = try segments(&live, first: option)
                let (resumed, p) = try roundTrip(checkpoint.run, directory: directory.appendingPathComponent("d\(index)-\(option)"),
                                                 profile: profile, label: label)
                problems += p
                guard var s = resumed else { continue }
                problems += Self.compare(try segments(&s, first: option), expected, label: label)
            }
        }
        return (problems, decisions)
    }

    /// Point 6 of the step 7 check: one fight that is broken off at every save point in a row — save with the real
    /// SaveManager, load with a fresh ContentDatabase and BalanceConfig, play one step, save again … — against the
    /// uninterrupted fight, compared after every step (events and the whole state). Empty problems = identical.
    func chained(_ run: RunState, directory: URL, profile: RulesetProfile = .expanded) throws -> (problems: [String], saves: Int) {
        let reference = try uninterrupted(run)
        let manager = manager(directory)
        var s = try session(run)
        var got: [Segment] = []
        var saves = 0
        while !s.isEnded {
            try s.save(to: manager)
            saves += 1
            let freshDatabase = try PackLoader.load(profile: profile).database
            let freshBalance = try BalanceConfig.load(profile: profile)
            guard let (resumed, notes) = try CombatSession.resume(from: manager, database: freshDatabase, balance: freshBalance, rules: rules) else {
                return (["save \(saves): nothing loaded"], saves)
            }
            if !notes.isEmpty { return (["save \(saves): notes \(notes)"], saves) }
            s = resumed
            let events = try step(&s)
            got.append(Segment(events: events, run: s.run))
        }
        let expected = (1..<reference.checkpoints.count).map(reference.segment)
        return (Self.compare(got, expected, label: "chain"), saves)
    }
}
