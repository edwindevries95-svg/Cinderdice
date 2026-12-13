// Production migrations of the run save (TECH §9, DECISION_LOG T5, F4-24, F4-37). Each step is a pure function on
// the JSON payload: it reads nothing else, writes nothing and gives the same output for the same input (SV-19).

public enum RunMigrations {
    public static let all: [SaveMigration] = [v1ToV2, v2ToV3]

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

    /// What v3 adds to a v2 run (SV-19-style listing; F5-05, F5-16). No v2 field is removed or changed.
    public static let v2ToV3Changes: [(path: String, change: String)] = [
        ("board.shopIndex", "new, absent after migration: the v2 board was never generated (F5-16); tiles, position, beacons and shadows are kept unchanged and `beginRun` generates a v3 board when the run is on the board again"),
        ("pendingMove", "new, absent: a v2 run has no movement preview (phase movementPreview is new in v3)"),
        ("pendingChoice", "new, absent: a v2 run has no tile choice (phase choice is new in v3, step 5.3)"),
        ("pendingReward", "new, absent: a v2 run has no combat reward waiting for a choice (phase reward is new in v3, step 5.4-5, F5-31)"),
        ("pendingShop", "new, absent: a v2 run has no shop visit in progress (phase shop is new in v3, step 5.5-4, F5-63)"),
        ("pendingEvent", "new, absent: a v2 run has no event in progress (phase event is new in v3, step 5.6-3, F5-91)"),
        ("eventCycles", "new, absent: a v2 run has drawn no event (step 5.6-3, F5-91)"),
        ("curses", "new, absent: a v2 run has no curse (step 5.6-3, F5-81, F5-91)"),
        ("pendingMinigame", "new, absent: a v2 run has no game of Eenentwintig in progress (phase minigame is new in v3, step 5.7 block 2, F5-99 M-2, F5-106)"),
        ("duelStreak", "new, absent: a v2 run has won no duel (the Duelkring is played from v3, step 5.8, F5-121 S-6)"),
        ("combat.group", "new, absent: a v2 fight is never a group fight (group fights are new in v3, Fase 6, F6-6)"),
        ("combat.stolenGold", "new, absent: a v2 fight is never a Thief fight (encounter thief is new in v3, step 5.6-3, F5-85, F5-91)"),
        ("phase", "unchanged: the v2 phases awaitingRoll, combat, victory and defeat keep their meaning; a fight in progress stays one"),
    ]

    /// v2 → v3 (Fase 5 step 5.2). Pure; reads no RNG and generates no board (F5-10). It only checks that the payload is a
    /// v2 run: an object with a board and a v2 phase, and none of the v3 fields.
    static let v2ToV3 = SaveMigration(kind: .run, from: 2) { v2 in
        guard v2.objectValue != nil else { throw Unsupported(reason: "payload is not an object") }
        guard v2["board"]?.objectValue != nil else { throw Unsupported(reason: "board is not an object") }
        let v2Phases: Set<String> = ["awaitingRoll", "combat", "victory", "defeat"]
        guard let phase = v2["phase"]?.stringValue, v2Phases.contains(phase) else {
            throw Unsupported(reason: "phase \(v2["phase"].map { "\($0)" } ?? "missing") is not a v2 phase")
        }
        if v2["pendingMove"] != nil || v2["pendingChoice"] != nil || v2["pendingReward"] != nil || v2["pendingShop"] != nil
            || v2["board"]?["shopIndex"] != nil {
            throw Unsupported(reason: "a v2 run cannot hold the v3 fields pendingMove, pendingChoice, pendingReward, pendingShop or board.shopIndex")
        }
        // Step 5.6-3 (F5-91): the event fields and the Thief fight are new in v3.
        if v2["pendingEvent"] != nil || v2["eventCycles"] != nil || v2["curses"] != nil || v2["combat"]?["stolenGold"] != nil {
            throw Unsupported(reason: "a v2 run cannot hold the v3 fields pendingEvent, eventCycles, curses or combat.stolenGold")
        }
        // Step 5.7 block 2 (F5-106): the pending minigame is new in v3.
        if v2["pendingMinigame"] != nil {
            throw Unsupported(reason: "a v2 run cannot hold the v3 field pendingMinigame")
        }
        // Step 5.8 (F5-121 S-6): the duel streak is new in v3.
        if v2["duelStreak"] != nil {
            throw Unsupported(reason: "a v2 run cannot hold the v3 field duelStreak")
        }
        if v2["combat"]?["encounter"]?.stringValue == "thief" {
            throw Unsupported(reason: "a v2 fight cannot be a Thief fight (encounter thief is new in v3)")
        }
        return v2
    }
}
