// TriggerBudget (TECH §6.4, BALANCING §12): how often an effect may fire per scope, and the recursion limit.
//
// - Counts per (source instance, effect index, scope); `budget.max` from the content.
// - Scopes are nested: perStrike ⊂ perRound ⊂ perCombat ⊂ perFloor ⊂ perRun. Ending a scope resets it and
//   every narrower scope (the end of a combat also ends its round and strike).
// - Recursion depth (`budgets.recursionDepth`, 1): events caused by an effect carry depth + 1; an event at
//   depth ≥ the limit is logged but fires nothing.

public enum BudgetScope: String, Codable, Sendable, CaseIterable, Comparable {
    case perStrike, perRound, perCombat, perFloor, perRun

    /// Nesting order: a wider scope ends every narrower one.
    var width: Int { Self.allCases.firstIndex(of: self)! }
    public static func < (a: Self, b: Self) -> Bool { a.width < b.width }
}

/// Who owns an effect: a content record, optionally a concrete die instance (two Gouden Stenen each have
/// their own budget).
public struct EffectSource: Hashable, Codable, Sendable, CustomStringConvertible {
    public var id: ContentID
    public var iid: DieIID?
    public init(_ id: ContentID, iid: DieIID? = nil) { self.id = id; self.iid = iid }
    public var description: String { iid.map { "\(id)#\($0.rawValue)" } ?? id.rawValue }
}

public struct TriggerBudget: Codable, Equatable, Sendable {
    /// Key "scope|source|effectIndex" → times fired.
    public private(set) var counts: [String: Int] = [:]

    public init() {}

    static func key(_ scope: BudgetScope, _ source: EffectSource, _ effectIndex: Int) -> String {
        "\(scope.rawValue)|\(source)|\(effectIndex)"
    }

    /// Whether an effect may fire once more; never changes the count.
    public func allows(_ source: EffectSource, effectIndex: Int, budget: EffectSpec.Budget?) -> Bool {
        guard let budget else { return true }
        guard let scope = BudgetScope(rawValue: budget.scope) else { return false }   // CV-04 rejects unknown scopes
        return counts[Self.key(scope, source, effectIndex), default: 0] < budget.max
    }

    /// Counts one firing if the budget allows it. Returns false (and counts nothing) when exhausted.
    @discardableResult
    public mutating func consume(_ source: EffectSource, effectIndex: Int, budget: EffectSpec.Budget?) -> Bool {
        guard allows(source, effectIndex: effectIndex, budget: budget) else { return false }
        if let budget, let scope = BudgetScope(rawValue: budget.scope) { counts[Self.key(scope, source, effectIndex), default: 0] += 1 }
        return true
    }

    /// Ends a scope: resets its counts and those of every narrower scope.
    public mutating func end(_ scope: BudgetScope) {
        let ended = Set(BudgetScope.allCases.filter { $0 <= scope }.map(\.rawValue))
        counts = counts.filter { key, _ in !ended.contains(String(key.prefix { $0 != "|" })) }
    }

    public func used(_ source: EffectSource, effectIndex: Int, scope: BudgetScope) -> Int {
        counts[Self.key(scope, source, effectIndex), default: 0]
    }
}

/// A trigger event from pipeline step 7 (or any later system). Fase 3 only reports them; Fase 4 executes
/// the effects that listen to them.
public struct TriggerEvent: Equatable, Sendable, CustomStringConvertible {
    public var trigger: String
    /// `onFaceRolled(v)`, `onCombo(k)`, `onRite(k)`: the parameter.
    public var param: String?
    /// Roll slot the event belongs to, if any.
    public var slot: Int?
    /// 0 for events of the game itself; +1 for each effect in between.
    public var depth: Int

    public init(_ trigger: String, param: String? = nil, slot: Int? = nil, depth: Int = 0) {
        self.trigger = trigger; self.param = param; self.slot = slot; self.depth = depth
    }

    /// The event parameter a `triggerParam` stands for: a string as is, a whole number without decimals, any other
    /// number as Swift prints it (`onLowHP(0.3)` → "0.3"). Listener and engine both use this spelling.
    public static func param(_ value: JSONValue) -> String? {
        value.stringValue ?? value.intValue.map(String.init) ?? value.doubleValue.map { "\($0)" }
    }

    /// Whether listeners may react (recursion limit `budgets.recursionDepth`).
    public func mayFire(recursionDepth: Int) -> Bool { depth < recursionDepth }

    public var description: String {
        var s = trigger
        if let param { s += "(\(param))" }
        if let slot { s += "@\(slot)" }
        return depth > 0 ? "\(s) [depth \(depth)]" : s
    }
}
