import Foundation

// RunTriggers (issue #54, F5-136): the run and board triggers outside a fight. The RunManager calls them in the step that
// causes the moment, so every effect is part of that one committed and saved step (TECH §5.1):
// - `rollMovement`: `onMovementRoll`, then `onDouble` when two moving dice show the same value (the Voortekensteen does
//   not count, as in `RollPipeline.events`). `rollIs` reads this roll (`EffectContext.movementRoll`).
// - a Poort passage that raises the floor, after its passage effects (D19) and the new board: `onLapComplete`, then
//   `onFloorComplete`. The last floor's Poort gives neither: the boss transition draws and grants nothing (F5-07).
// - `finishCombat` of a won fight that does not end the run, before the reward: `onCombatWon`.
// Who listens: the listeners of TECH §5.3 order (F4-53) without dice and faces. The path effects of dice (the Gouden
// Steen's path gold, the Bloedsteen's `teleport`) belong to the dice in the path slots and follow in their own step
// (F5-44). `chance` and `statUp` draw from stream `board`; gold goes through the trigger budget of the floor and stat
// steps through `statGainPerFloor` (ResourceBudget). Follow-up events of an effect are combat moments: outside a fight
// nothing listens to them.

struct RunTriggers: Sendable {
    let resolver: EffectResolver

    init(database: ContentDatabase, balance: BalanceConfig) {
        resolver = EffectResolver(database: database, balance: balance)
    }

    /// The listeners outside a fight: everything but dice and faces.
    func listeners(_ run: RunState) -> [EffectListener] {
        resolver.listeners(run).filter { $0.kind != .die && $0.kind != .face }
    }

    /// Fires one board or run trigger; one `runEffect` event per effect that answered (also "budget used up").
    func fire(_ trigger: String, movementRoll: [Int]? = nil, _ run: inout RunState) throws -> [RunEvent] {
        let candidates = listeners(run).filter { $0.spec.trigger == trigger }
        guard !candidates.isEmpty else { return [] }
        var ctx = EffectContext(TriggerEvent(trigger), stream: .board)
        ctx.movementRoll = movementRoll
        let result = try resolver.fire(ctx, &run, among: candidates)
        return result.fired.map { .runEffect(EffectLog($0, trigger: trigger)) }
    }

    /// The movement roll: `onMovementRoll`, then `onDouble` for a double of the moving dice.
    func movementRolled(_ roll: RollResult, _ run: inout RunState) throws -> [RunEvent] {
        let values = roll.dice.filter(\.countsForMovement).map(\.final)
        var events = try fire("onMovementRoll", movementRoll: values, &run)
        if Set(values).count < values.count { events += try fire("onDouble", movementRoll: values, &run) }
        return events
    }

    /// A Poort passage that raised the floor: `onLapComplete`, then `onFloorComplete`.
    func floorCompleted(_ run: inout RunState) throws -> [RunEvent] {
        try fire("onLapComplete", &run) + fire("onFloorComplete", &run)
    }

    /// A won fight that did not end the run: `onCombatWon`.
    func combatWon(_ run: inout RunState) throws -> [RunEvent] {
        try fire("onCombatWon", &run)
    }
}
