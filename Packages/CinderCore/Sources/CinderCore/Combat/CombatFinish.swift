import Foundation

// Step 9.4 (F4-76, O-9): the move from an ended fight to the next phase of the run. The statistics are already
// counted inside the rule steps (they are part of the `ended` save point); finishing only removes the fight and sets
// the run phase, both at once, and is idempotent. Rewards and the board are Fase 5.
//
// Run phases after a fight (GAME_DESIGN §3: a run is one Stage, 10 floors and then the boss; the end is victory or
// defeat):
// - defeat (any encounter but the duel) → `.defeat`: the run is over; a lost duel (Kampioen) → `.awaitingRoll`, the hero
//   kept 1 HP (step 5.8, F5-121 S-5);
// - victory over the boss → `.victory`: the run is won;
// - victory over any other enemy, or the enemy fled → `.awaitingRoll`: back to the board. Fleeing is never a win.

public enum CombatFinishError: Swift.Error, Equatable, CustomStringConvertible {
    /// The fight is still on (a round or a decision is pending).
    case notEnded(CombatCursor)
    /// The run phase and the fight state do not belong together (never written by the rules).
    case inconsistent(String)
    /// A boss that fled. Never happens: a boss cannot flee (F4-77, enforced by CV-17 and the load check); refused as
    /// a safety net, without a run phase for it.
    case bossFled

    public var description: String {
        switch self {
        case .notEnded(let c): return "the fight has not ended (at \(c))"
        case .inconsistent(let s): return "cannot finish: \(s)"
        case .bossFled: return "a boss cannot flee (F4-77)"
        }
    }
}

extension RunState {
    /// The run phase an ended fight leads to.
    public static func phase(after outcome: CombatOutcome, encounter: CombatState.Encounter) throws -> RunPhase {
        switch (outcome, encounter) {
        // Step 5.8 (F5-121 S-5): a lost duel stops at 1 HP; the run goes on.
        case (.defeat, .champion): return .awaitingRoll
        case (.defeat, _): return .defeat
        case (.victory, .boss): return .victory
        case (.fled, .boss): throw CombatFinishError.bossFled
        case (.victory, _), (.fled, _): return .awaitingRoll
        }
    }

    /// Ends the fight: removes `combat` and sets the next phase in one change. Returns the outcome, or nil when there
    /// is no fight to finish (already finished: nothing changes, so calling it again is harmless). Throws, changing
    /// nothing, when the fight has not ended. Touches no statistic (they were counted in the rule steps).
    /// Internal (F5-33): a run fight is ended by the RunManager step `finishCombat`, which also rewards it; UT-LINT-03
    /// allows calls only in CombatFinish, RunManager and GoldenRecords.
    @discardableResult
    mutating func finishCombat() throws -> CombatOutcome? {
        guard let combat else {
            if phase == .combat { throw CombatFinishError.inconsistent("phase combat without combat state") }
            return nil
        }
        guard phase == .combat else { throw CombatFinishError.inconsistent("combat state in phase \(phase.rawValue)") }
        guard case .ended(let outcome) = combat.cursor else { throw CombatFinishError.notEnded(combat.cursor) }
        let next = try Self.phase(after: outcome, encounter: combat.encounter)
        self.combat = nil
        phase = next
        return outcome
    }
}

extension CombatSession {
    /// Step 9.4: finishes the ended fight and saves the finished run atomically, then returns it. The session itself
    /// does not change (it keeps the ended fight), so a failed save (`SaveFailed`, never a success) can simply be
    /// retried; a crash leaves either the ended fight or the finished run on disk, and finishing either again gives
    /// the same run. The session is not used after a successful finish.
    func finish(savingTo manager: SaveManager, as name: String = "active_run.json") throws -> RunState {
        var finished = run
        try finished.finishCombat()
        do {
            try manager.save(finished, as: name)
        } catch {
            throw SaveFailed(events: [], cursor: cursor, reason: "\(error)")
        }
        return finished
    }
}
