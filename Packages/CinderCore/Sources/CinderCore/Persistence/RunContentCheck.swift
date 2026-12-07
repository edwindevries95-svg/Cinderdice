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

        // Step 5.5-4c (F5-74, issue #36): a run on a floor above the current `structure.floorsPerStage` cannot move any
        // more (the MovementResolver reads the last floor from the BalanceConfig), so it is incompatible, with its own
        // message. A run on the last floor stays playable and a raise is allowed.
        if let balance, floor > balance.structure.floorsPerStage {
            v.append("floor: saved on floor \(floor), but floorsPerStage is now \(balance.structure.floorsPerStage); "
                     + "a run cannot continue beyond the last floor of its Stage (F5-74)")
        }

        // v3 (step 5.2): a generated board keeps the structure of the BoardGenerator (corners, one Smous, size) and holds
        // tiles only. A board from v2 (`shopIndex` nil, F5-16) is not checked: `beginRun` replaces it.
        if board.isGenerated {
            for (i, id) in board.tiles.enumerated() where database[id]?.kind != .tile { v.append("board tile \(i): \(id) is not a tile") }
            // Step 5.5-4b (F5-73, issue #35): a change of `structure.boardSize` makes a running run incompatible on
            // purpose (movement and refresh read the size from the BalanceConfig); checked first, with its own message.
            if let balance, board.tiles.count != balance.structure.boardSize {
                v.append("board: saved with \(board.tiles.count) tiles, but boardSize is now \(balance.structure.boardSize); "
                         + "a run cannot continue after a change of boardSize (F5-73)")
            } else if let balance {
                do {
                    try BoardGenerator(database: database, balance: balance, ruleset: ruleset)
                        .validate(BoardLayout(tiles: board.tiles, shopIndex: board.shopIndex!))
                } catch { v.append("board: \(error)") }
            }
        }

        // v3 (step 5.3): a tile choice belongs to its tile; blessing options are ready blessings the hero does not have
        // (F5-18). The number of options is not checked against the current `structure.blessingChoiceCount`: that limit
        // holds when a choice is drawn (`TileRules`), and a balance change never refuses a saved choice (step 5.5-4a,
        // F5-72, issue #28; the same rule as F5-34 and F5-63).
        if let choice = pendingChoice, board.tiles.indices.contains(choice.tile) {
            let expected: ContentID = choice.kind == .blessing ? TileRules.blessingShrine : TileRules.crucible
            if board.tiles[choice.tile] != expected { v.append("a \(choice.kind.rawValue) choice on \(board.tiles[choice.tile])") }
            for id in choice.options {
                guard let def = database[id], def.kind == .bless, def.isReady, def.requires.isSubset(of: ruleset.flags) else {
                    v.append("choice option \(id) is not a ready blessing"); continue
                }
                if hero.blessings.contains(id) { v.append("choice option \(id) is already owned") }
            }
        }

        // v3 (step 5.4-5, F5-34): an offered reward refers to ready content the ruleset allows. The gear is a ready gear
        // base with a slot, a rarity a drop can have (`RewardRules.rarityOrder`, but not legendary: F5-41, F5-55), known
        // stats and, when the base has a primary stat, that stat as its first line (F5-40). Die options are ready hero
        // dice. The values are kept as saved: nothing is recomputed from the current BalanceConfig, so a balance change
        // never refuses the reward.
        // A record that is no longer ready makes the save incompatible (P-1, F5-34 K2). (The two checks are shared with
        // the shop since step 5.5-4; the messages of the reward are unchanged.)
        // An offered gear piece (reward or shop): a ready gear base with a slot that the ruleset allows, a rarity a drop
        // can have but not legendary (F5-41, F5-55), known stats, the primary stat first (F5-40), ready affixes.
        func offeredGear(_ gear: GearInstance, _ what: String) {
            record(gear.defID, what, kinds: [.gearBase])
            if let def = database[gear.defID] {
                if !def.requires.isSubset(of: ruleset.flags) { v.append("\(what) \(gear.defID) is not allowed by the ruleset") }
                if def.gearBaseData?.slot == nil { v.append("\(what) \(gear.defID) has no gear slot") }
                if let primary = def.gearBaseData?.primary, gear.lines.first?.stat != primary {
                    v.append("\(what) \(gear.defID) does not start with its primary stat \(primary)")
                }
            }
            if !RewardRules.rarityOrder.contains(gear.rarity) { v.append("\(what) rarity \(gear.rarity.rawValue) cannot drop") }
            // F5-41, F5-55: legendary needs a unique item, and none can be offered before Fase 7; a gear base is never
            // legendary. Checked on the saved value alone, without the BalanceConfig.
            if gear.rarity == .legendary { v.append("\(what) rarity legendary cannot be offered before Fase 7 (F5-41)") }
            for line in gear.lines where StatKey(rawValue: line.stat) == nil { v.append("\(what) line of unknown stat '\(line.stat)'") }
            for affix in gear.affixes { record(affix, "\(what) affix") }
        }
        // An offered die (reward or shop): a ready hero die that the ruleset allows.
        func offeredDie(_ id: ContentID, _ what: String) {
            record(id, what, kinds: [.die])
            if let def = database[id] {
                if !def.isHeroDie { v.append("\(what) \(id) is not a hero die") }
                if !def.requires.isSubset(of: ruleset.flags) { v.append("\(what) \(id) is not allowed by the ruleset") }
            }
        }
        if let reward = pendingReward {
            if let gear = reward.gear { offeredGear(gear, "reward gear") }
            for id in reward.dieOptions ?? [] { offeredDie(id, "reward die option") }
        }

        // v3 (step 5.5-4, F5-63): a shop visit refers to ready content the ruleset allows, with the same rules as an
        // offered reward. The shop tile itself is checked by the invariants (the tile of its kind on the board), like
        // every board tile, not for its status here. The saved prices and factors are kept as they are: nothing is recomputed from
        // the content or the current BalanceConfig (also not whether the Smous is active on this floor), so a balance
        // or price change never refuses a visit. A record that is no longer ready makes the save incompatible (P-1).
        if let shop = pendingShop {
            for slot in shop.dice { if let id = slot.die { offeredDie(id, "shop die") } }
            for slot in shop.gear { offeredGear(slot.gear, "shop gear") }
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
