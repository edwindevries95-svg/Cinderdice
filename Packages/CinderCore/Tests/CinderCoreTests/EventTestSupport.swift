import Foundation
@testable import CinderCore

/// The gold of one event step (step 5.6-5, F5-79 E6), computed for the run audits independently of the RunManager and
/// `EventRules`: from the event record's options and `balance` numbers and the gold before the step.
/// - `paid`: the option's gold cost (Tolpoort A, Ketenvloek B, De Scheve Teerling B);
/// - `earned`: event gold, counted in `goldEarned` (Verdwaalde Pelgrim B, Ravengift A);
/// - `stolen`: what Diefstal A takes, round(gold × goldLossPct) half away from zero, after the cost (0 here).
/// Paid and stolen gold count nowhere (F5-64), like shop prices. Every other step, and every choice that is not a plain
/// option, has no event gold.
struct EventGold: Equatable {
    var paid = 0
    var earned = 0
    var stolen = 0

    /// Gold that leaves the hero without being earned back.
    var spent: Int { paid + stolen }

    init() {}

    init(_ action: GameAction, before run: RunState, database: ContentDatabase) {
        guard case .resolveEvent(.option(let index)) = action, let pending = run.pendingEvent, pending.node == .options,
              let def = database[pending.event], let data = def.eventData, data.options.indices.contains(index) else { return }
        let key = data.options[index].key
        paid = data.options[index].goldCost
        func number(_ name: String) -> Double { def.balance[name]?.doubleValue ?? .nan }
        switch (pending.event.rawValue, key) {
        case ("event.lost_pilgrim", "b"), ("event.raven_gift", "a"):
            earned = Int(number("gold"))
        case ("event.thief", "a"):
            let gold = Double(run.hero.gold - paid) * number("goldLossPct")
            stolen = Int(gold.rounded(.toNearestOrAwayFromZero))
        default:
            break
        }
    }
}

extension GameAction {
    /// True for `resolveEvent` (step 5.6-5).
    var isEventChoice: Bool { if case .resolveEvent = self { return true }; return false }
}
