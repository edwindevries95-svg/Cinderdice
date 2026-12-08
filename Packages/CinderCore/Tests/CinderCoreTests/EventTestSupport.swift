import Foundation
@testable import CinderCore

/// The gold of one event step (step 5.6-5, F5-79 E6), computed for the run audits independently of the RunManager and
/// `EventRules`: from the event record's options and `balance` numbers and the gold before the step.
/// - `paid`: the option's gold cost (Tolpoort A, Ketenvloek B, De Scheve Teerling B);
/// - `earned`: event gold, counted in `goldEarned` (Verdwaalde Pelgrim B, Ravengift A);
/// - `stolen`: what Diefstal A or B takes, round(gold × goldLossPct) half away from zero, after the cost (0 here);
/// - `returned` (step 5.6-6, F5-85): what the step `finishCombat` of a won Thief fight gives back, the fight's
///   `stolenGold`; the bonus (`winBonus` of the record, F5-96 D-3) is `earned`.
/// Paid and stolen gold count nowhere (F5-64), like shop prices; returned gold is neither earned nor spent. Every other
/// step, and every choice that is not a plain option, has no event gold.
struct EventGold: Equatable {
    var paid = 0
    var earned = 0
    var stolen = 0
    var returned = 0

    /// Gold that leaves the hero without being earned back.
    var spent: Int { paid + stolen }

    init() {}

    init(_ action: GameAction, before run: RunState, database: ContentDatabase) {
        if action == .finishCombat {
            guard let combat = run.combat, combat.encounter == .thief, combat.cursor == .ended(.victory) else { return }
            returned = combat.stolenGold ?? .min
            earned = database["event.thief"]?.balance["winBonus"]?.intValue ?? .min
            return
        }
        guard case .resolveEvent(.option(let index)) = action, let pending = run.pendingEvent, pending.node == .options,
              let def = database[pending.event], let data = def.eventData, data.options.indices.contains(index) else { return }
        let key = data.options[index].key
        paid = data.options[index].goldCost
        func number(_ name: String) -> Double { def.balance[name]?.doubleValue ?? .nan }
        switch (pending.event.rawValue, key) {
        case ("event.lost_pilgrim", "b"), ("event.raven_gift", "a"):
            earned = Int(number("gold"))
        case ("event.thief", "a"), ("event.thief", "b"):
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

extension EventGold {
    /// True when this step moves event gold: an event choice, or the payout of a won Thief fight (step 5.6-6).
    var isEmpty: Bool { self == EventGold() }
}
