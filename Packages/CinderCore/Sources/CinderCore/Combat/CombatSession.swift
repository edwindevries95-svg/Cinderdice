import Foundation

// CombatSession (Fase 4 step 2a, F4-34, TECH §5.2): plays a fight from save point to save point and guards the
// resume contract. The rules of a round sit behind `CombatRules`; the game's rules are the `CombatEngine` (step 7).
//
// Contract (F4-34): at a save point every effect before the cursor is fully applied (state, budgets, RNG) and none
// after it. A rule step works on a copy of the run and is committed only when it ends on a valid save point, so a
// half-played round can never be observed or saved. Resuming loads the run and executes and draws nothing.

/// How far `advance` plays (TECH §5.1 `GameAction.advanceCombat`).
public enum CombatAdvance: String, Codable, Sendable { case nextDecision, end }

/// Everything a rule step may read besides the run: content, balance and the dice machinery (R-1).
public struct CombatContext: Sendable {
    public let database: ContentDatabase
    public let balance: BalanceConfig
    public let pipeline: RollPipeline
    public let detector: ComboDetector
    /// The domain services the CombatEngine coordinates (step 7); each keeps its own rules.
    public let effects: EffectResolver
    public let strikes: StrikeResolver
    public let statuses: StatusSystem
    public let caps: CapPolicy
    /// The rules only bosses have (step 8): phases, the potion rule, immunity, `custom` boss rules.
    public let bosses: BossRules

    public init(database: ContentDatabase, balance: BalanceConfig, ruleset: Ruleset) {
        self.database = database; self.balance = balance
        pipeline = RollPipeline(database: database, balance: balance)
        detector = ComboDetector(database: database, ruleset: ruleset, balance: balance)
        effects = EffectResolver(database: database, balance: balance)
        strikes = StrikeResolver(balance: balance)
        statuses = StatusSystem(balance: balance)
        caps = CapPolicy(balance)
        bosses = BossRules(database: database, balance: balance)
    }
}

/// The rules of a fight between two save points. Both functions start on a save point and must end on the next one.
public protocol CombatRules: Sendable {
    /// From `roundStart(n)`: plays round n up to the next save point (`roundStart(n+1)`, a decision or the end).
    func playRound(_ run: inout RunState, _ context: CombatContext) throws -> [CombatEvent]
    /// From a decision point: applies the chosen option and plays on to the next save point.
    func resolve(_ decision: DecisionPoint, option: String, _ run: inout RunState, _ context: CombatContext) throws -> [CombatEvent]
}

public struct CombatSession: Sendable {
    public enum Error: Swift.Error, Equatable, CustomStringConvertible {
        case noCombat
        case invalidState([String])
        case notAtDecision(CombatCursor)
        case atDecision(DecisionKind)
        case illegalOption(String, options: [String])
        case ended(CombatOutcome)
        /// A rule step did not end on a legal next save point (a bug in the rules, never a player error).
        case contractViolated(from: CombatCursor, to: CombatCursor, reason: String)

        public var description: String {
            switch self {
            case .noCombat: return "the run has no fight in progress"
            case .invalidState(let v): return "invalid fight state: \(v.joined(separator: "; "))"
            case .notAtDecision(let c): return "no decision pending (at \(c))"
            case .atDecision(let k): return "a \(k.rawValue) decision is pending"
            case .illegalOption(let o, let options): return "'\(o)' is not one of \(options)"
            case .ended(let o): return "the fight has ended (\(o.rawValue))"
            case .contractViolated(let a, let b, let r): return "rule step \(a) → \(b) breaks the resume contract: \(r)"
            }
        }
    }

    public private(set) var run: RunState
    public let rules: CombatRules
    public let context: CombatContext
    /// Step 9.3: true when the committed state is not on disk because the last save failed (`SaveFailed`). The next
    /// save (`persist`, or the next saving step) writes the whole current state again.
    public private(set) var hasUnsavedState = false

    /// A step was committed but saving it failed (step 9.3, O-10). The session holds the committed state and stays
    /// valid; the events of the step are here, never returned as a success. Saving again writes the whole state.
    public struct SaveFailed: Swift.Error, CustomStringConvertible {
        /// Everything the committed steps emitted since the last successful save of this call.
        public let events: [CombatEvent]
        /// The save point the session is at (committed, not on disk).
        public let cursor: CombatCursor
        public let reason: String
        public var description: String { "the fight is at \(cursor) but could not be saved: \(reason)" }
    }

    /// Starts or resumes at the run's cursor. Executes and draws nothing.
    public init(run: RunState, rules: CombatRules, context: CombatContext) throws {
        guard run.combat != nil else { throw Error.noCombat }
        // The same checks as loading (step 9.2): a run that does not fit the content and balance is never played on.
        let violations = run.invariantViolations() + run.contentViolations(database: context.database, balance: context.balance)
        guard violations.isEmpty else { throw Error.invalidState(violations) }
        self.run = run; self.rules = rules; self.context = context
    }

    public var cursor: CombatCursor { run.combat!.cursor }
    public var pendingDecision: DecisionPoint? { run.combat!.pendingDecision }
    public var isEnded: Bool { if case .ended = cursor { return true }; return false }

    // MARK: Stepping

    /// Plays from a `roundStart` to the next save point. Throws at a decision (use `decide`) or at the end.
    public mutating func step() throws -> [CombatEvent] {
        switch cursor {
        case .roundStart:
            let (rules, context) = (self.rules, self.context)
            return try commit { try rules.playRound(&$0, context) }
        case .decision(let k): throw Error.atDecision(k)
        case .ended(let o): throw Error.ended(o)
        }
    }

    /// Answers the pending decision and plays to the next save point.
    public mutating func decide(_ option: String) throws -> [CombatEvent] {
        guard let decision = pendingDecision else { throw Error.notAtDecision(cursor) }
        guard decision.options.contains(option) else { throw Error.illegalOption(option, options: decision.options) }
        let (rules, context) = (self.rules, self.context)
        return try commit { try rules.resolve(decision, option: option, &$0, context) }
    }

    /// The automatic choice (F4-33): drink when HP is below the threshold and a charge is left; otherwise skip.
    /// `threshold` is `Settings.decisionHPThreshold` (default `combat.decisionHPThreshold`).
    public func automaticChoice(threshold: Double) -> String? {
        guard let decision = pendingDecision, let combat = run.combat else { return nil }
        switch decision.kind {
        case .potion:
            let below = run.hero.hp * Milli.scale < Milli.from(threshold) * combat.hero.stats.maxHP
            let drink = below && run.hero.potionCharges > 0 && decision.options.contains("drink")
            return drink ? "drink" : (decision.options.contains("skip") ? "skip" : decision.options.first)
        case .afterRoll:
            return decision.options.contains("skip") ? "skip" : decision.options.first
        }
    }

    /// `.nextDecision`: plays until a decision is pending or the fight has ended (stops at once if already there).
    /// `.end`: plays to the end and answers every decision with `automaticChoice` (F4-33, DT-11).
    public mutating func advance(until target: CombatAdvance, threshold: Double) throws -> [CombatEvent] {
        var events: [CombatEvent] = []
        while true {
            switch cursor {
            case .ended: return events
            case .decision:
                if target == .nextDecision { return events }
                events += try decide(automaticChoice(threshold: threshold) ?? "")
            case .roundStart:
                events += try step()
                if target == .nextDecision, pendingDecision != nil { return events }
            }
        }
    }

    // MARK: Saving steps (step 9.3)
    //
    // Order (F4-75): the rule step runs on a copy → the result is committed to the session → the session's whole state
    // is saved atomically → only then are the events returned. A crash before the save completes leaves the previous
    // save point on disk; playing on from it repeats the same step with the same draws, so nothing is applied twice.
    // A save that fails throws `SaveFailed` (with the events); the committed state stays and the next save retries it.

    /// `step()` and then save the new save point.
    public mutating func step(savingTo manager: SaveManager, as name: String = "active_run.json") throws -> [CombatEvent] {
        let events = try step()
        try persist(to: manager, as: name, events: events)
        return events
    }

    /// `decide(option)` and then save the new save point.
    public mutating func decide(_ option: String, savingTo manager: SaveManager, as name: String = "active_run.json") throws -> [CombatEvent] {
        let events = try decide(option)
        try persist(to: manager, as: name, events: events)
        return events
    }

    /// `advance(until:threshold:)` with a save after every step. Stops at the first failed save (`SaveFailed` carries
    /// every event up to there); nothing is played past a save point that is not on disk.
    public mutating func advance(until target: CombatAdvance, threshold: Double, savingTo manager: SaveManager,
                                 as name: String = "active_run.json") throws -> [CombatEvent] {
        var events: [CombatEvent] = []
        while true {
            switch cursor {
            case .ended: return events
            case .decision:
                if target == .nextDecision { return events }
                let step = try decide(automaticChoice(threshold: threshold) ?? "")
                events += step
                try persist(to: manager, as: name, events: events)
            case .roundStart:
                events += try step()
                try persist(to: manager, as: name, events: events)
                if target == .nextDecision, pendingDecision != nil { return events }
            }
        }
    }

    /// Saves the whole current state (also to retry after `SaveFailed`). Throws `SaveFailed` with `events`.
    public mutating func persist(to manager: SaveManager, as name: String = "active_run.json", events: [CombatEvent] = []) throws {
        do {
            try manager.save(run, as: name)
            hasUnsavedState = false
        } catch {
            hasUnsavedState = true
            throw SaveFailed(events: events, cursor: cursor, reason: "\(error)")
        }
    }

    // MARK: Contract

    /// Runs a rule step on a copy and commits it only when it ends on a legal next save point.
    private mutating func commit(_ body: (inout RunState) throws -> [CombatEvent]) throws -> [CombatEvent] {
        let from = cursor
        let fromRound = run.combat!.round
        var next = run
        let events = try body(&next)
        guard let combat = next.combat else { throw Error.contractViolated(from: from, to: from, reason: "combat removed") }
        let to = combat.cursor
        let roundNow: Int
        if case .roundStart(let n) = from { roundNow = n } else { roundNow = fromRound }
        var problems = next.invariantViolations()
        switch to {
        case .roundStart(let n) where n != roundNow + 1:
            problems.append("next round must be \(roundNow + 1)")
        case .decision, .ended:
            if combat.round != roundNow { problems.append("round \(combat.round) ≠ \(roundNow)") }
        default: break
        }
        if case .decision = from, case .decision = to { problems.append("a decision must lead on") }
        guard problems.isEmpty else {
            throw Error.contractViolated(from: from, to: to, reason: problems.joined(separator: "; "))
        }
        run = next
        return events
    }

    // MARK: Save and resume

    /// Saves the run at its save point (the session is never anywhere else).
    public func save(to manager: SaveManager, as name: String = "active_run.json") throws {
        try manager.save(run, as: name)
    }

    /// Loads the run and resumes at its cursor; executes and draws nothing (F4-34).
    public static func resume(from manager: SaveManager, name: String = "active_run.json", database: ContentDatabase,
                              balance: BalanceConfig, rules: CombatRules) throws -> (CombatSession, [SaveManager.Note])? {
        guard let loaded = try manager.load(RunState.self, from: name, database: database, balance: balance) else { return nil }
        let context = CombatContext(database: database, balance: balance, ruleset: loaded.document.ruleset)
        return (try CombatSession(run: loaded.document, rules: rules, context: context), loaded.notes)
    }
}
