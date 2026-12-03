// Production migrations of the run save (TECH §9, DECISION_LOG T5, F4-24, F4-37). Each step is a pure function on
// the JSON payload: it reads nothing else, writes nothing and gives the same output for the same input (SV-19).

public enum RunMigrations {
    public static let all: [SaveMigration] = [v1ToV2]

    public struct Unsupported: Error, Equatable, CustomStringConvertible {
        public let reason: String
        public var description: String { reason }
    }

    /// What happens to every v1 field that is not copied unchanged (SV-19: no v1 field disappears unmentioned).
    public static let v1ToV2Changes: [(path: String, change: String)] = [
        ("counters.perFloor", "moved into budget.counts as \"perFloor|<key>\" (TriggerBudget key format)"),
        ("counters.perRun", "moved into budget.counts as \"perRun|<key>\""),
        ("counters.resources", "new: zero resource counters"),
        ("budget", "new: TriggerBudget with the moved counts"),
        ("hero.statGainsMilli", "new: no stat gains"),
        ("hero.gear.*.lines", "new: no concrete stat lines (v1 never created gear)"),
        ("combat", "must be null: v1 had no combat engine, so a v1 combat state has none of the v2 data (F4-34); a non-null value fails the migration (P-1: the save is kept)"),
    ]

    /// v1 → v2 (Fase 4 step 2).
    static let v1ToV2 = SaveMigration(kind: .run, from: 1) { v1 in
        var out = v1
        guard v1.objectValue != nil else { throw Unsupported(reason: "payload is not an object") }

        // Combat: only "no fight in progress" can be carried over.
        if let combat = v1["combat"], combat != .null {
            throw Unsupported(reason: "a v1 combat state cannot be migrated to v2 (no cursor, frozen stats or sides)")
        }

        // Budgets: the unused v1 counters move into the one TriggerBudget.
        var counts: [String: JSONValue] = [:]
        for scope in ["perFloor", "perRun"] {
            guard let entries = v1["counters"]?[scope] else { continue }
            guard let o = entries.objectValue else { throw Unsupported(reason: "counters.\(scope) is not an object") }
            for (key, value) in o {
                guard value.intValue != nil else { throw Unsupported(reason: "counters.\(scope).\(key) is not a number") }
                counts["\(scope)|\(key)"] = value
            }
        }
        out["budget"] = .object(["counts": .object(counts)])
        if var counters = v1["counters"], counters.objectValue != nil {
            counters["perFloor"] = nil
            counters["perRun"] = nil
            counters["resources"] = .object(["goldFromTriggersThisFloor": 0, "statStepsThisFloor": .object([:]), "lastWakeUsed": 0])
            out["counters"] = counters
        }

        // Hero: run-permanent stat gains and concrete gear lines.
        if var hero = v1["hero"], hero.objectValue != nil {
            hero["statGainsMilli"] = .object([:])
            if let gear = hero["gear"]?.objectValue {
                var mapped: [String: JSONValue] = [:]
                for (slot, piece) in gear {
                    var p = piece
                    if p.objectValue != nil && p["lines"] == nil { p["lines"] = .array([]) }
                    mapped[slot] = p
                }
                hero["gear"] = .object(mapped)
            }
            out["hero"] = hero
        }
        return out
    }
}
