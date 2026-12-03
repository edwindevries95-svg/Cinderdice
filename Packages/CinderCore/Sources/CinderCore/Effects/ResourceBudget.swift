import Foundation

/// Resource caps that are not effect budgets (BALANCING §12; UT-BUD-03, 04, 06): gold from triggers per floor, stat
/// steps per floor per source, Laatste Wake per run. The counters live in `RunState.counters.resources` (F4-48).
public struct ResourceBudget: Sendable {
    public let budgets: BalanceConfig.Budgets
    public let goldPerFloor: Int

    public init(_ balance: BalanceConfig) {
        budgets = balance.budgets
        goldPerFloor = balance.economy.goldFromTriggersPerFloor
    }

    /// Gold from a trigger: what is still allowed this floor is added to the counter and returned (UT-BUD-04).
    public func takeGold(_ amount: Int, _ run: inout RunState) -> Int {
        let r = run.counters.resources
        let granted = max(0, min(amount, goldPerFloor - r.goldFromTriggersThisFloor))
        run.counters.resources.goldFromTriggersThisFloor += granted
        return granted
    }

    /// One stat step of `source` (UT-BUD-03): false when the source used its steps this floor.
    public func takeStatStep(_ source: EffectSource, _ run: inout RunState) -> Bool {
        let key = source.description
        let used = run.counters.resources.statStepsThisFloor[key] ?? 0
        guard used < budgets.statGainPerFloor else { return false }
        run.counters.resources.statStepsThisFloor[key] = used + 1
        return true
    }

    /// Laatste Wake (UT-BUD-06): false when it was used this run.
    public func takeLastWake(_ run: inout RunState) -> Bool {
        guard run.counters.resources.lastWakeUsed < budgets.lastWakePerRun else { return false }
        run.counters.resources.lastWakeUsed += 1
        return true
    }

    /// A new floor: the per-floor resource counters start again (the run counter stays).
    public func endFloor(_ run: inout RunState) {
        run.counters.resources.goldFromTriggersThisFloor = 0
        run.counters.resources.statStepsThisFloor = [:]
    }
}
