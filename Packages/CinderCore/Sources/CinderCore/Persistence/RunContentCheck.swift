import Foundation

// Content checks of a loaded run (Fase 4 step 9.2, TECH §9). The domain invariants (`invariantViolations`) need no
// content; these do: they check a save against the ContentDatabase and BalanceConfig it is loaded with. A violation
// makes an intact save **incompatible** (P-1: the file stays, a copy goes to `corrupt/`, the backup is tried); it is
// never repaired or normalised into another valid state, because a fight that continues on other data would not be
// the saved fight.
//
// - the content profile of the database is the profile of the run (`ruleset.profile`);
// - every content ID the run refers to exists and is `ready` (a listener of a record that is not ready is skipped, so a
//   stub would silently change the fight), dice are dice and the enemy is an enemy or boss;
// - statuses are known statuses, modifiers name a known stat and an existing source;
// - every scheduled effect points at an effect line that exists in its record;
// - every budget count belongs to an effect with that budget scope and stays within its maximum, and the resource
//   counters stay within their caps (gold per floor, stat steps per floor per source, Laatste Wake per run);
// - boss fights: phase, pending phase, dice and permanent phase modifiers agree (BossRules, A9).

extension RunState {
    public func contentViolations(database: ContentDatabase, balance: BalanceConfig?) -> [String] {
        var v: [String] = []
        if database.profile != ruleset.profile {
            v.append("content profile \(database.profile.rawValue) ≠ run profile \(ruleset.profile.rawValue)")
        }
        func record(_ id: ContentID, _ what: String, kinds: Set<ContentKind>? = nil) {
            guard let def = database[id] else { v.append("\(what): unknown content ID \(id)"); return }
            if !def.isReady { v.append("\(what): \(id) is not ready (\(def.status.rawValue))") }
            if let kinds, !kinds.contains(def.kind) { v.append("\(what): \(id) is a \(def.kind.rawValue)") }
        }
        record(stageID, "stage", kinds: [.stage])
        if let archetype = hero.archetype { record(archetype, "archetype") }
        for die in hero.dice { record(die.defID, "hero die \(die.iid)", kinds: [.die]) }
        for slot in hero.gear.keys.sorted() { record(hero.gear[slot]!.defID, "gear \(slot)") }
        for id in hero.blessings { record(id, "blessing") }
        for id in hero.upgrades { record(id, "upgrade") }
        for relic in metaSnapshot.relics { record(relic.defID, "relic") }
        if let pet = metaSnapshot.pet { record(pet.defID, "pet") }
        for status in hero.statuses where !Vocabulary.coreStatuses.contains(status.status) { v.append("hero status '\(status.status)' unknown") }

        if let combat {
            record(combat.enemy.id, "enemy", kinds: [.enemy, .boss])
            for die in combat.enemy.dice { record(die.defID, "enemy die \(die.iid)", kinds: [.die]) }
            for trait in combat.enemy.traits { record(trait, "trait") }
            // F4-77: a boss never flees (content validation forbids it; a save with a fleeing boss is not played on).
            if combat.encounter == .boss, combat.enemy.traits.contains("trait.flee") { v.append("a boss cannot flee (trait.flee, F4-77)") }
            if let pet = combat.pet {
                record(pet.defID, "fight pet")
                if pet.defID != metaSnapshot.pet?.defID { v.append("fight pet \(pet.defID) is not the run's pet") }
            }
            for (name, side) in [("hero", combat.hero), ("enemy", combat.enemySide)] {
                for status in side.statuses where !Vocabulary.coreStatuses.contains(status.status) { v.append("\(name) status '\(status.status)' unknown") }
                for m in side.modifiers {
                    if StatKey(rawValue: m.stat) == nil { v.append("\(name) modifier of unknown stat '\(m.stat)'") }
                    if database[m.source.id] == nil { v.append("\(name) modifier from unknown source \(m.source)") }
                }
            }
            for s in combat.scheduled {
                guard let def = database[s.source.id] else { v.append("scheduled effect of unknown source \(s.source)"); continue }
                if !def.allEffects.contains(where: { $0.path == s.path }) { v.append("scheduled effect \(s.source) at unknown path '\(s.path)'") }
            }
            if let balance { v += BossRules(database: database, balance: balance).invariantViolations(self) }
        }

        // v3 (step 5.2): a generated board keeps the structure of the BoardGenerator (corners, one Smous, size) and holds
        // tiles only. A board from v2 (`shopIndex` nil, F5-16) is not checked: `beginRun` replaces it.
        if board.isGenerated {
            for (i, id) in board.tiles.enumerated() where database[id]?.kind != .tile { v.append("board tile \(i): \(id) is not a tile") }
            if let balance {
                do {
                    try BoardGenerator(database: database, balance: balance, ruleset: ruleset)
                        .validate(BoardLayout(tiles: board.tiles, shopIndex: board.shopIndex!))
                } catch { v.append("board: \(error)") }
            }
        }

        // v3 (step 5.3): a tile choice belongs to its tile; blessing options are ready blessings the hero does not have,
        // at most `structure.blessingChoiceCount` (F5-18).
        if let choice = pendingChoice, board.tiles.indices.contains(choice.tile) {
            let expected: ContentID = choice.kind == .blessing ? TileRules.blessingShrine : TileRules.crucible
            if board.tiles[choice.tile] != expected { v.append("a \(choice.kind.rawValue) choice on \(board.tiles[choice.tile])") }
            for id in choice.options {
                guard let def = database[id], def.kind == .bless, def.isReady, def.requires.isSubset(of: ruleset.flags) else {
                    v.append("choice option \(id) is not a ready blessing"); continue
                }
                if hero.blessings.contains(id) { v.append("choice option \(id) is already owned") }
            }
            if let balance, choice.options.count > balance.structure.blessingChoiceCount {
                v.append("\(choice.options.count) blessing options > \(balance.structure.blessingChoiceCount)")
            }
        }

        for key in budget.counts.keys.sorted() {
            v += budgetViolations(key, budget.counts[key]!, database)
        }
        if let balance {
            let r = counters.resources, caps = ResourceBudget(balance)
            if r.goldFromTriggersThisFloor > caps.goldPerFloor { v.append("gold from triggers \(r.goldFromTriggersThisFloor) > \(caps.goldPerFloor) per floor") }
            for key in r.statStepsThisFloor.keys.sorted() where r.statStepsThisFloor[key]! > caps.budgets.statGainPerFloor {
                v.append("stat steps of \(key) \(r.statStepsThisFloor[key]!) > \(caps.budgets.statGainPerFloor) per floor")
            }
            if r.lastWakeUsed > caps.budgets.lastWakePerRun { v.append("Laatste Wake used \(r.lastWakeUsed) > \(caps.budgets.lastWakePerRun)") }
        }
        return v
    }

    /// A budget count `scope|source|effectIndex` (TriggerBudget.key) must belong to an effect line of its source with a
    /// budget of that scope, and stay within the maximum.
    func budgetViolations(_ key: String, _ count: Int, _ database: ContentDatabase) -> [String] {
        let parts = key.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, BudgetScope(rawValue: parts[0]) != nil, let index = Int(parts[2]) else { return ["budget key '\(key)' malformed"] }
        let id = ContentID(String(parts[1].prefix { $0 != "#" }))
        guard let def = database[id] else { return ["budget of unknown source \(parts[1])"] }
        let effects = def.allEffects
        guard effects.indices.contains(index), let budget = effects[index].spec.budget else {
            return ["budget '\(key)': \(id) has no budgeted effect \(index)"]
        }
        if budget.scope != parts[0] { return ["budget '\(key)': the effect's scope is \(budget.scope)"] }
        if count > budget.max { return ["budget '\(key)' used \(count) > max \(budget.max)"] }
        return []
    }
}
