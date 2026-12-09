import Foundation
@testable import CinderCore

/// The gold of one step of Eenentwintig (step 5.7 block 2; F5-102, F5-106 E-1), computed independently from the state
/// before the step, the record's numbers and the ghost's draws in the events, for the gold audits of the integration
/// tests (like `EventGold`):
/// - the bet is paid at the start: gold that leaves the hero without being earned (`spent`);
/// - at the stand the outcome follows from the player's saved draws and the ghost's values: a win pays the bet ×
///   `winMult` (exactly the target: × `exactMult`), a tie pays the bet back; the bet that comes back is `returned`,
///   only the profit is `earned`;
/// - the consolation gold after a win with bet 0 is `earned`.
struct TwentyOneGold: Equatable {
    var spent = 0
    var returned = 0
    var earned = 0

    init() {}

    init(_ action: GameAction, before run: RunState, events: [RunEvent], database: ContentDatabase) {
        guard case .twentyOne(let move) = action, let game = run.pendingMinigame,
              let crypt = database["tile.gamblers_crypt"] else { return }
        func number(_ name: String) -> Int { crypt.balance[name]?.intValue ?? .min }
        switch move {
        case .bet(let bet):
            spent = bet
        case .stand:
            let bet = game.bet ?? .min
            let player = game.draws.reduce(0) { $0 + $1.value }
            let ghost = events.compactMap { e -> [Int]? in
                if case .twentyOneSettled(_, let ghost, _, _) = e { return ghost }; return nil
            }.first.map { $0.reduce(0, +) } ?? .min
            let target = number("target")
            let payout: Int
            if ghost > target || player > ghost {
                payout = bet * number(player == target ? "exactMult" : "winMult")
            } else {
                payout = player == ghost ? bet : 0
            }
            returned = Swift.min(bet, payout)
            earned = payout - returned
        case .takeGold:
            earned = number("consolationGold")
        case .leave, .draw, .takeGear:
            break
        }
    }
}
