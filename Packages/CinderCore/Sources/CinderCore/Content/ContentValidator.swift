import Foundation

/// Validates a loaded content database (CONTENT_CATALOG §0.4, TEST_STRATEGY §3).
///
/// Implemented in Fase 2: CV-01..CV-12 and CV-14; Fase 3: CV-15 (die mechanics) and CV-16 (combinations); Fase 4:
/// CV-17 (enemies, bosses, gear, pets) and CV-18 (arguments of combat effects and conditions); Fase 5: CV-19 (a ready
/// gear base per slot) and CV-20 (event records and their handlers). CV-13 (defence
/// warning) needs the strike formula and follows in Fase 4 step 5. `ready` records are checked strictly; `stub` records only for identity, pack, tags and a Dutch name.
public struct ContentValidator: Sendable {
    public let database: ContentDatabase
    /// Needed to check `@balance.path` references (CV-15); without it those references are not checked.
    public let balance: BalanceConfig?

    public init(_ database: ContentDatabase, balance: BalanceConfig? = nil) { self.database = database; self.balance = balance }

    /// Balance keys read by systems rather than by placeholders (CV-05 does not require them to be referenced).
    public static let systemBalanceKeys: Set<String> = ["price", "weight", "cooldown", "duration", "maxStacks", "mult", "roundPivot"]

    /// Keys under which run rewards are declared (CV-14).
    static let rewardKeys: Set<String> = ["reward", "rewards", "drops", "loot", "grants", "offers", "options", "outcome", "outcomes"]

    /// Kinds whose records belong to a run (anything they hand out is run loot, D39).
    static let runKinds: Set<ContentKind> = [.stage, .tile, .enemy, .boss, .trait, .die, .face, .combo, .rite, .bless,
                                             .gear, .gearBase, .gearSet, .affix, .pet, .event, .upgrade, .modifier, .start]

    public func validate() -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        for def in database.definitions.values.sorted(by: { $0.id < $1.id }) {
            out += validate(def)
        }
        out += validateDeprecated()
        out += validateComboTables()
        out += validateStructureDice()
        out += validateGearSlots()
        out += validateStageBases()
        return out
    }

    /// CV-22 (F5-134): every ready stage has a fixed base in `scaling.stageBase`, from which the Schaduwwacht, the
    /// Dief and the boss are built. Without a balance there is nothing to check.
    func validateStageBases() -> [ContentDiagnostic] {
        guard let balance else { return [] }
        return database.ready(.stage).filter { balance.scaling.stageBase[$0.id.rawValue] == nil }.map {
            ContentDiagnostic(.error, "CV-22", id: $0.id, file: $0.file, "ready stage has no scaling.stageBase")
        }
    }

    /// CV-19 (F5-48): every gear slot has at least one ready `gearBase` in this profile, so a gear drop can always
    /// draw a base (F5-39). An invalid configuration is rejected here; there is no fallback during play.
    func validateGearSlots() -> [ContentDiagnostic] {
        let ready = database.ready(.gearBase).compactMap(\.gearBaseData)
        return GearSlot.allCases.filter { slot in !ready.contains { $0.slot == slot } }.map {
            ContentDiagnostic(.error, "CV-19", "profile \(database.profile.rawValue) has no ready gearBase for slot '\($0.rawValue)'")
        }
    }

    /// Compares the loaded IDs with an expected ID list (the catalog fixture; CV-12, D36).
    public func compare(withExpected expected: Set<ContentID>) -> [ContentDiagnostic] {
        let loaded = Set(database.definitions.keys)
        var out: [ContentDiagnostic] = []
        for id in expected.subtracting(loaded).sorted() {
            out.append(ContentDiagnostic(.error, "CV-12", id: id, "catalog ID has no record"))
        }
        for id in loaded.subtracting(expected).sorted() {
            out.append(ContentDiagnostic(.error, "CV-12", id: id, "record is not in the catalog"))
        }
        return out
    }

    // MARK: Per record

    func validate(_ def: ContentDefinition) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        func err(_ rule: String, _ message: String) { out.append(ContentDiagnostic(.error, rule, id: def.id, file: def.file, message)) }
        func warn(_ rule: String, _ message: String) { out.append(ContentDiagnostic(.warning, rule, id: def.id, file: def.file, message)) }

        // CV-07: pack rules
        if def.kind == .lab && def.pack != .lab { err("CV-07", "lab content must be in the lab pack") }
        if def.pack == .core && !def.requires.isEmpty {
            err("CV-07", "core content requires EXPANSION flags \(def.requires.map(\.rawValue).sorted())")
        }

        // CV-08: tags
        for tag in def.tags where !database.tags.tags.contains(tag) { err("CV-08", "unknown tag '\(tag)'") }
        if !def.resonance.isEmpty {
            if def.kind != .relic { err("CV-08", "resonance tags are only allowed on relics") }
            for tag in def.resonance where !database.tags.resonanceTags.contains(tag) { err("CV-08", "unknown resonance tag '\(tag)'") }
        }

        // CV-11: localisation
        out += validateLocalization(def)

        guard def.isReady else { return out }

        // CV-03: required fields for ready records
        if def.origin == nil { err("CV-03", "missing 'origin'") }
        if def.name == nil { err("CV-03", "missing 'name'") }
        if def.description == nil { err("CV-03", "missing 'description'") }
        if def.raw["tags"] == nil { err("CV-03", "missing 'tags' (may be empty)") }
        if def.isHeroDie || [.bless, .gear, .relic].contains(def.kind), def.rarity == nil { err("CV-03", "items need a 'rarity'") }
        if def.isHeroDie && def.balance["price"]?.intValue == nil { err("CV-03", "hero dice need balance.price") }
        if KindData.typedKinds.contains(def.kind), case .untyped = def.data {
            err("CV-03", "ready \(def.kind.rawValue) needs a valid '\(def.kind.rawValue)' object")
        }
        if def.design != nil { warn("CV-03", "'design' notes should be removed once a record is ready") }

        // CV-04 / CV-06 / CV-10 / CV-14: effects
        for (path, effect) in def.allEffects { out += validateEffect(effect, at: path, in: def) }

        // CV-17: combat records
        out += validateCombatRecord(def)

        // CV-20: events
        if def.kind == .event { out += validateEvent(def) }

        // CV-21: minigame tiles
        out += validateMinigameTile(def)

        // CV-05: placeholders
        out += validatePlaceholders(def)

        // CV-09: dice
        if def.kind == .die { out += validateDie(def) + validateDieMechanics(def) }
        if def.kind == .face, let face = def.faceData, face.role == .plain, def.id != "face.plain" {
            warn("CV-15", "special face with role 'plain'")
        }
        // CV-16: combinations
        if def.kind == .combo || def.kind == .rite { out += validateCombo(def) }
        // CV-17 for items (Fase 6, F6-2): a `custom` rule of a relic or gear record must be a known passive item rule.
        if [.relic, .gear, .gearBase].contains(def.kind) {
            for e in def.allEffects {
                guard let rule = e.spec.effect["custom"]?["rule"]?.stringValue else { continue }
                if !ItemRules.rules.contains(rule) {
                    err("CV-17", "\(e.path): unknown item rule '\(rule)' (\(ItemRules.rules.sorted().joined(separator: ", ")))")
                } else if e.spec.trigger != "passive" {
                    err("CV-17", "\(e.path): item rule '\(rule)' must be passive")
                }
            }
        }

        // CV-02 / CV-07: references
        for ref in references(of: def) {
            guard let target = database.definitions[ref] else {
                err("CV-02", "references unknown ID '\(ref)'"); continue
            }
            if target.pack > def.pack {
                err("CV-07", "\(def.pack.rawValue) content references \(target.pack.rawValue) content '\(ref)'")
            }
            if !target.isReady { warn("READY-STUB", "references '\(ref)', which is still a stub") }
        }
        if let unlock = def.unlock {
            switch unlock.type {
            case .winStage where unlock.ref?.kind != .stage: err("CV-02", "unlock winStage needs a stage.* ref")
            case .achievement where unlock.ref?.kind != .ach: err("CV-02", "unlock achievement needs an ach.* ref (D27)")
            case .ascension where unlock.value == nil: err("CV-02", "unlock ascension needs a value")
            default: break
            }
        }
        return out
    }

    func validateLocalization(_ def: ContentDefinition) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        let nl = database.localization[.nl] ?? [:]
        let en = database.localization[.en] ?? [:]
        if !def.isReady {
            let hasName = def.name.map { nl[$0.key] != nil } ?? false
            let hasDesc = def.description.map { nl[$0.key] != nil } ?? false
            if !hasName && !hasDesc {
                out.append(ContentDiagnostic(.error, "CV-11", id: def.id, file: def.file, "stub needs a Dutch name or description"))
            }
            return out
        }
        for key in locKeys(of: def) {
            for (lang, table) in [(Language.en, en), (.nl, nl)] where table[key.key] == nil {
                out.append(ContentDiagnostic(.error, "CV-11", id: def.id, file: def.file, "missing \(lang.rawValue) text for '\(key.key)'"))
            }
        }
        return out
    }

    func locKeys(of def: ContentDefinition) -> [LocKey] {
        var keys = [def.name, def.description, def.flavor].compactMap { $0 }
        if let identity = def.dieData?.identity {
            keys += [identity.role, identity.advantage, identity.drawback].compactMap(LocKey.init(reference:))
        }
        return keys
    }

    func validateEffect(_ e: EffectSpec, at path: String, in def: ContentDefinition) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        func err(_ rule: String, _ m: String) { out.append(ContentDiagnostic(.error, rule, id: def.id, file: def.file, "\(path): " + m)) }
        var used: [VocabularyEntry] = []

        if let t = Vocabulary.triggers[e.trigger] { used.append(t) } else { err("CV-04", "unknown trigger '\(e.trigger)'") }
        if let c = e.condition { used += conditionEntries(c, err: { err("CV-04", $0) }) }
        if let name = e.effectName, let entry = Vocabulary.effects[name] {
            used.append(entry)
            out += validateEffectArguments(name, e.effect[name]!, spec: e, def: def, path: path)
        } else {
            err("CV-04", "effect must be an object with exactly one known effect name, got \(e.effect.canonicalString())")
        }
        if let s = e.stacking, !Vocabulary.stackingModes.contains(s) { err("CV-04", "unknown stacking '\(s)'") }
        if e.subject == .opponent && !CombatSchema.actorTriggers.contains(e.trigger) {
            err("CV-18", "subject 'opponent' needs a trigger with one acting side, not '\(e.trigger)' (F4-21)")
        }

        // CV-18: argument values of combat effects and conditions (also in the fallback).
        var checker = CombatArgumentChecker(def, balance: balance)
        if let name = e.effectName { checker.effect(name, e.effect[name]!) }
        if let c = e.condition { checker.condition(c) }
        if let fb = e.fallback?.objectValue, fb.count == 1, let (name, args) = fb.first { checker.effect(name, args) }
        for m in checker.problems { err("CV-18", m) }
        if e.stacking == "multiplicative" && e.condition == nil { err("CV-04", "multiplicative effects need a condition (BALANCING §11, rule 2)") }
        if let b = e.budget {
            if !Vocabulary.budgetScopes.contains(b.scope) { err("CV-04", "unknown budget scope '\(b.scope)'") }
            if b.max < 1 { err("CV-04", "budget max must be ≥ 1") }
        }

        // CV-06: EXPANSION vocabulary needs the flag on the item, or on the effect plus a fallback.
        let available = def.requires.union(e.requires)
        for entry in used {
            if case .expansion(let flag) = entry.scope, !available.contains(flag) {
                err("CV-06", "'\(entry.name)' needs requires '\(flag.rawValue)'")
            }
        }
        if !e.requires.isSubset(of: def.requires) && e.fallback == nil {
            err("CV-06", "effect requires \(e.requires.subtracting(def.requires).map(\.rawValue).sorted()) that the item does not; a 'fallback' is required")
        }
        if let fb = e.fallback, fb != .null {
            if let o = fb.objectValue, o.count == 1, let name = o.keys.first, let entry = Vocabulary.effects[name] {
                if case .expansion(let flag) = entry.scope, !def.requires.contains(flag) { err("CV-06", "fallback '\(name)' itself needs '\(flag.rawValue)'") }
            } else { err("CV-04", "fallback must be an object with exactly one known effect name") }
        }

        // CV-10: die contexts against trigger contexts.
        if let die = def.dieData, let t = Vocabulary.triggers[e.trigger] {
            if t.context == .combat && !die.contexts.allowsCombat { err("CV-10", "combat trigger '\(e.trigger)' on a path-only die") }
            if t.context == .board && !die.contexts.allowsPath { err("CV-10", "board trigger '\(e.trigger)' on a combat-only die") }
        }

        // CV-14: run content never hands out relics (D39).
        if Self.runKinds.contains(def.kind), e.effect.allStrings.contains(where: { $0.hasPrefix("relic.") }) {
            err("CV-14", "run content may not grant a relic (D39)")
        }
        return out
    }

    private func conditionEntries(_ c: JSONValue, err: (String) -> Void) -> [VocabularyEntry] {
        guard let o = c.objectValue, o.count == 1, let name = o.keys.first else {
            err("condition must be an object with exactly one key, got \(c.canonicalString())"); return []
        }
        guard let entry = Vocabulary.conditions[name] else { err("unknown condition '\(name)'"); return [] }
        var out = [entry]
        if ["and", "or"].contains(name) {
            guard let parts = o[name]?.arrayValue, !parts.isEmpty else { err("'\(name)' needs a non-empty array"); return out }
            for p in parts { out += conditionEntries(p, err: err) }
        } else if name == "not", let inner = o[name] {
            out += conditionEntries(inner, err: err)
        }
        return out
    }

    private func validateEffectArguments(_ name: String, _ args: JSONValue, spec: EffectSpec, def: ContentDefinition, path: String) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        func err(_ m: String) { out.append(ContentDiagnostic(.error, "CV-04", id: def.id, file: def.file, "\(path).\(name): " + m)) }
        switch name {
        case "statAdd", "statMul":
            guard let stat = args["stat"]?.stringValue else { err("needs a 'stat'"); break }
            if !Vocabulary.stats.contains(stat) { err("unknown stat '\(stat)'") }
            if args["amount"] == nil { err("needs an 'amount'") }
        case "dieValueAdd", "setDieValue":
            // Fase 3 (pipeline steps 4–5): {amount|value, target?}; a number, '{key}' or '@balance.path'.
            let key = name == "dieValueAdd" ? "amount" : "value"
            if let raw = args[key] {
                if let ref = try? raw.decode(NumberRef.self) {
                    if name == "setDieValue", case .literal(let v) = ref, !(0...9).contains(Int(v)) { err("value must be 0–9") }
                } else { err("'\(key)' must be a number, '{key}' or '@balance.path'") }
            } else { err("needs '\(key)'") }
            if let t = args["target"], t.stringValue.flatMap(DiceModifier.Target.init(rawValue:)) == nil {
                err("target must be each, lowest or highest")
            }
        case "dieCounterAdd":
            // Fase 3 (TECH §6.6): raises a counter declared in the die's own `counters`.
            guard let counter = args["counter"]?.stringValue else { err("needs a 'counter'"); break }
            if def.kind == .die, def.dieData?.counters?[counter] == nil { err("counter '\(counter)' is not declared in die.counters") }
            if let a = args["amount"]?.intValue { if a < 1 { err("amount must be ≥ 1") } } else { err("needs an integer 'amount'") }
            if let face = args["face"] {
                if face.stringValue != "random" && !(face.intValue.map { (0...5).contains($0) } ?? false) {
                    err("face must be \"random\" or 0–5")
                }
            }
        case "applyStatus":
            let status = args.stringValue ?? args["status"]?.stringValue
            guard let status else { err("needs a status"); break }
            if Vocabulary.expansionStatuses.contains(status) {
                if !def.requires.contains(.elements) && spec.requires.isDisjoint(with: [.elements]) {
                    out.append(ContentDiagnostic(.error, "CV-06", id: def.id, file: def.file, "\(path): status '\(status)' needs requires 'elements'"))
                }
            } else if !Vocabulary.coreStatuses.contains(status) { err("unknown status '\(status)'") }
        default:
            break
        }
        return out
    }

    static let placeholderPattern = try! NSRegularExpression(pattern: "\\{([A-Za-z_][A-Za-z0-9_]*)\\}")

    static func placeholders(in s: String) -> [String] {
        let range = NSRange(s.startIndex..., in: s)
        return placeholderPattern.matches(in: s, range: range).compactMap { m in
            Range(m.range(at: 1), in: s).map { String(s[$0]) }
        }
    }

    func validatePlaceholders(_ def: ContentDefinition) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        var used = Set<String>()
        for counter in def.dieData?.counters?.values ?? [:].values {
            if case .placeholder(let k) = counter.max { used.insert(k) }
        }
        for (_, e) in def.allEffects {
            for s in [e.effect, e.condition ?? .null, e.triggerParam ?? .null, e.fallback ?? .null].flatMap(\.allStrings) {
                used.formUnion(Self.placeholders(in: s))
            }
        }
        for phase in def.bossData?.phases ?? [] {
            if case .placeholder(let k) = phase.atHPPct { used.insert(k) }
        }
        // The numbers an event handler reads are used by the system, not by a placeholder (CV-20).
        if def.kind == .event { used.formUnion(EventRules.numbers[def.id] ?? []) }
        // The same for the numbers the minigame rules read (CV-21).
        if def.kind == .tile { used.formUnion(MinigameRules.numbers[def.id] ?? []) }
        var textUsed = Set<String>()
        for key in locKeys(of: def) {
            for lang in Language.allCases { textUsed.formUnion(Self.placeholders(in: database.localization[lang]?[key.key] ?? "")) }
        }
        for p in used.union(textUsed).sorted() where def.balance[p] == nil {
            out.append(ContentDiagnostic(.error, "CV-05", id: def.id, file: def.file, "placeholder {\(p)} has no value in 'balance'"))
        }
        for key in def.balance.keys.sorted() where !used.contains(key) && !textUsed.contains(key) && !Self.systemBalanceKeys.contains(key) {
            out.append(ContentDiagnostic(.warning, "CV-05", id: def.id, file: def.file, "balance.\(key) is never used"))
        }
        return out
    }

    func validateDie(_ def: ContentDefinition) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        func err(_ m: String) { out.append(ContentDiagnostic(.error, "CV-09", id: def.id, file: def.file, m)) }
        guard let die = def.dieData else { return out }
        if die.faces.count != 6 { err("a die has exactly 6 faces (has \(die.faces.count))") }
        for f in die.faces where !(0...9).contains(f.value) { err("face value \(f.value) outside 0–9") }
        if die.slotCost < 1 { err("slotCost must be ≥ 1") }
        for f in die.faces { if let s = f.special, s.kind != .face { err("special '\(s)' is not a face.*") } }
        if def.isHeroDie {
            if die.identity == nil { err("hero dice need an identity (role, advantage, drawback; D22)") }
            // D22: no die may be strictly better than the Bone Die without paying for it.
            // Only a die usable everywhere die.bone is usable can be strictly better than it.
            if def.id != "die.bone", let bone = database.definitions["die.bone"]?.dieData,
               (!bone.contexts.allowsCombat || die.contexts.allowsCombat) && (!bone.contexts.allowsPath || die.contexts.allowsPath) {
                let a = die.faces.map(\.value).sorted(), b = bone.faces.map(\.value).sorted()
                let dominates = a.count == b.count && zip(a, b).allSatisfy { $0 >= $1 } && a != b && die.slotCost <= bone.slotCost
                if dominates && def.effects.isEmpty {
                    err("faces dominate die.bone, but no effect expresses the drawback (D22)")
                }
            }
        }
        return out
    }

    func validateDeprecated() -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        for entry in database.deprecated.values.sorted(by: { $0.old < $1.old }) {
            if database.definitions[entry.old] != nil {
                out.append(ContentDiagnostic(.error, "CV-12", id: entry.old, file: "deprecated.json", "deprecated ID is still defined"))
            }
            if database.resolve(entry.old) == nil {
                out.append(ContentDiagnostic(.error, "CV-12", id: entry.old, file: "deprecated.json", "replacement '\(entry.replacement)' does not resolve to a record"))
            }
        }
        return out
    }

    // MARK: References

    /// IDs a record refers to: typed fields, unlock and effects. Stub `design` notes are not references.
    public func references(of def: ContentDefinition) -> [ContentID] {
        var ids: [ContentID] = []
        switch def.data {
        case .die(let d): ids += d.faces.compactMap(\.special)
        case .enemy(let d): ids += d.dice + d.traits + d.stages
        case .stage(let d): ids.append(d.boss)
        case .face, .combo, .pet, .gearBase, .event: break
        case .boss(let d): ids += d.dice + d.phases.flatMap(\.addDice)
        case .gear(let d): ids.append(d.base)
        case .untyped(let v): ids += (v?.allStrings ?? []).filter(ContentID.looksLikeReference).map { ContentID($0) }
        }
        if let ref = def.unlock?.ref { ids.append(ref) }
        for (_, e) in def.allEffects {
            let strings = [e.effect, e.condition ?? .null, e.triggerParam ?? .null, e.fallback ?? .null].flatMap(\.allStrings)
            ids += strings.filter(ContentID.looksLikeReference).map { ContentID($0) }
        }
        var seen = Set<ContentID>()
        return ids.filter { seen.insert($0).inserted }
    }
}

// MARK: Fase 3: dice mechanics and combinations

extension ContentValidator {
    /// CV-15: rules, counters and context faces of a die are consistent.
    func validateDieMechanics(_ def: ContentDefinition) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        func err(_ m: String) { out.append(ContentDiagnostic(.error, "CV-15", id: def.id, file: def.file, m)) }
        guard def.isReady, let die = def.dieData else { return out }
        if let pf = die.pathFaces {
            if pf.count != 6 { err("pathFaces needs exactly 6 faces (has \(pf.count))") }
            for f in pf where !(0...9).contains(f.value) { err("path face value \(f.value) outside 0–9") }
            if !die.contexts.allowsPath { err("pathFaces on a die that cannot be a path die") }
            for f in pf { if let sp = f.special, sp.kind != .face { err("special '\(sp)' is not a face.*") } }
        }
        if let rule = die.rule {
            switch rule {
            case .twin where die.slotCost < 2: err("rule twin needs slotCost ≥ 2")
            case .mirror, .hourglass, .prism, .twin:
                if !die.contexts.allowsCombat { err("rule \(rule.rawValue) only works on combat dice") }
            }
            for key in rule.requiredBalanceKeys where def.balance[key]?.doubleValue == nil {
                err("rule \(rule.rawValue) needs a number in balance.\(key)")
            }
        }
        for (name, counter) in (die.counters ?? [:]).sorted(by: { $0.key < $1.key }) {
            if name.isEmpty || name.contains(".") { err("counter name '\(name)' must be non-empty without dots") }
            switch counter.max {
            case .literal(let d) where d < 1 || d != d.rounded(): err("counter \(name): max must be a whole number ≥ 1")
            case .placeholder(let k) where def.balance[k]?.doubleValue == nil: err("counter \(name): balance.\(k) is missing")
            case .balance(let p) where balance != nil && balance?.value(at: p)?.doubleValue == nil:
                err("counter \(name): BalanceConfig has no number at '\(p)'")
            default: break
            }
        }
        // Wildcard faces only on combat dice: the movement roll has no damage to maximise.
        for f in die.faces where f.special.flatMap({ database[$0]?.faceData?.role }) == .wild && die.contexts != .combat {
            err("a wildcard face needs contexts 'combat'")
        }
        return out
    }

    /// CV-16: a combination's context matches its kind, its pattern is valid and its numbers are present.
    func validateCombo(_ def: ContentDefinition) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        func err(_ m: String) { out.append(ContentDiagnostic(.error, "CV-16", id: def.id, file: def.file, m)) }
        guard def.isReady, let combo = def.comboData else { return out }
        let expected: ComboContext = def.kind == .combo ? .combat : .movement
        if combo.context != expected { err("\(def.kind.rawValue).* must have context '\(expected.rawValue)'") }
        guard let minimum = combo.pattern.minimumDice else {
            err("invalid pattern \(combo.pattern)"); return out
        }
        switch combo.pattern.kind {
        case .ofAKind, .straight, .allEven, .allOdd, .sumEq, .sumGte, .sumLte:
            if combo.pattern.values != nil { err("pattern \(combo.pattern.kind.rawValue) takes 'n', not 'values'") }
        case .contains:
            if combo.pattern.n != nil { err("pattern contains takes 'values', not 'n'") }
        case .none, .twoPair, .fullHouse:
            if combo.pattern.n != nil || combo.pattern.values != nil { err("pattern \(combo.pattern.kind.rawValue) takes no parameters") }
        }
        if combo.minDice < minimum { err("minDice \(combo.minDice) is below what the pattern needs (\(minimum))") }
        if combo.rank < 0 { err("rank must be ≥ 0") }
        if def.kind == .combo {
            if let m = def.balance["mult"]?.doubleValue {
                if m < 1 { err("balance.mult must be ≥ 1 (a rite never lowers damage)") }
            } else { err("Slagrites need balance.mult") }
        }
        return out
    }

    /// CV-16 (table level): every profile with ready Slagrites has exactly one fallback rite (`none`), and two
    /// rites never share both rank and pattern.
    func validateComboTables() -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        let combat = database.definitions.values.filter { $0.isReady && $0.kind == .combo }.compactMap { d in d.comboData.map { (d, $0) } }
        guard !combat.isEmpty else { return out }
        let fallbacks = combat.filter { $0.1.pattern.kind == .none }
        if fallbacks.count != 1 {
            out.append(ContentDiagnostic(.error, "CV-16", "profile \(database.profile.rawValue) needs exactly one Slagrite with pattern 'none' (has \(fallbacks.count))"))
        }
        var seen: [String: ContentID] = [:]
        for (def, combo) in combat.sorted(by: { $0.0.id < $1.0.id }) {
            let key = "\(combo.rank)|\(combo.pattern)"
            if let other = seen[key] {
                out.append(ContentDiagnostic(.error, "CV-16", id: def.id, file: def.file, "same rank and pattern as \(other)"))
            }
            seen[key] = def.id
        }
        return out
    }

    /// CV-15 (BalanceConfig): the dice in `structure.startingDice` and `structure.defaultPathDice` are ready hero
    /// dice of this profile that work in that context. Only with a BalanceConfig.
    func validateStructureDice() -> [ContentDiagnostic] {
        guard let structure = balance?.structure else { return [] }
        var out: [ContentDiagnostic] = []
        for (key, ids, combat) in [("startingDice", structure.startingDice, true), ("defaultPathDice", structure.defaultPathDice, false)] {
            for id in ids {
                guard let def = database.definitions[ContentID(id)], def.isReady, def.isHeroDie, let die = def.dieData else {
                    out.append(ContentDiagnostic(.error, "CV-15", "structure.\(key): '\(id)' is not a ready hero die in profile \(database.profile.rawValue)"))
                    continue
                }
                if combat ? !die.contexts.allowsCombat : !die.contexts.allowsPath {
                    out.append(ContentDiagnostic(.error, "CV-15", id: def.id, "structure.\(key): '\(id)' cannot be used as a \(combat ? "combat" : "path") die"))
                }
            }
        }
        return out
    }
}

// MARK: Fase 4: combat records (CV-17)

extension ContentValidator {
    /// CV-17: enemies, bosses, gear and pets are consistent (BALANCING §2, §4, §7; F4-43..F4-45).
    func validateCombatRecord(_ def: ContentDefinition) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        func err(_ m: String) { out.append(ContentDiagnostic(.error, "CV-17", id: def.id, file: def.file, m)) }
        let minDice = balance?.caps.enemyDiceMin ?? 1
        let maxEvasion = balance?.caps.evasion ?? 0.5
        let speedRange = (balance?.caps.speedMin ?? 0.5)...(balance?.caps.speedMax ?? 2.0)

        func enemyDice(_ ids: [ContentID], _ field: String) {
            for id in ids {
                guard let d = database[id] else { continue }                       // CV-02
                if !id.rawValue.hasPrefix("die.enemy.") || !(d.dieData?.contexts.allowsCombat ?? false) {
                    err("\(field): '\(id)' is not an enemy combat die (die.enemy.*)")
                }
            }
        }
        func defence(def d: Int, evasion: Double, speed: Double) {
            if d < 0 { err("stats.def must be ≥ 0") }
            if !(0...maxEvasion).contains(evasion) { err("stats.evasion \(evasion) outside 0…\(maxEvasion) (caps.evasion)") }
            if !speedRange.contains(speed) { err("stats.speed \(speed) outside \(speedRange.lowerBound)…\(speedRange.upperBound)") }
        }

        switch def.data {
        case .enemy(let e):
            if e.stats.hp < 1 { err("stats.hp must be ≥ 1") }
            if e.stats.atk < 0 { err("stats.atk must be ≥ 0") }
            defence(def: e.stats.def, evasion: e.stats.evasion, speed: e.stats.speed)
            if e.dice.count < minDice { err("an enemy needs at least \(minDice) dice (caps.enemyDiceMin)") }
            enemyDice(e.dice, "enemy.dice")
            for t in e.traits where t.kind != .trait { err("enemy.traits: '\(t)' is not a trait.*") }
            for s in e.stages where s.kind != .stage { err("enemy.stages: '\(s)' is not a stage.*") }
            if e.stages.isEmpty { err("enemy.stages may not be empty (the enemy would join no pool)") }

        case .boss(let b):
            defence(def: b.stats.def, evasion: b.stats.evasion, speed: b.stats.speed)
            if b.dice.count < minDice { err("a boss needs at least \(minDice) dice") }
            enemyDice(b.dice, "boss.dice")
            // F4-77: a boss never flees. Bosses have no traits (CV-03), and a boss `custom` rule must be a known boss rule.
            for e in def.allEffects {
                guard let rule = e.spec.effect["custom"]?["rule"]?.stringValue else { continue }
                if !BossRules.rules.contains(rule) {
                    err("\(e.path): unknown boss rule '\(rule)' (\(BossRules.rules.sorted().joined(separator: ", ")); a boss cannot flee, F4-77)")
                }
            }
            guard let first = b.phases.first else { err("boss.phases needs at least phase 1"); break }
            if first.atHPPct != nil { err("boss.phases[0] is phase 1 and has no atHPPct") }
            if !first.addDice.isEmpty || !first.addStats.isEmpty { err("boss.phases[0] cannot add dice or stats (use boss.dice and boss.stats)") }
            var previous = 1.0
            for (p, phase) in b.phases.enumerated().dropFirst() {
                guard let ref = phase.atHPPct else { err("boss.phases[\(p)] needs atHPPct"); continue }
                let pct: Double?
                switch ref {
                case .literal(let v): pct = v
                case .placeholder(let k): pct = def.balance[k]?.doubleValue
                case .balance(let path):
                    pct = balance?.value(at: path)?.doubleValue
                    if balance != nil && pct == nil { err("boss.phases[\(p)].atHPPct: BalanceConfig has no number at '\(path)'") }
                }
                if let pct {
                    if !(0 < pct && pct < previous) { err("boss.phases[\(p)].atHPPct \(pct) must be below the previous threshold (\(previous)) and above 0") }
                    previous = pct
                }
                enemyDice(phase.addDice, "boss.phases[\(p)].addDice")
                for k in phase.addStats.keys.sorted() where !BossPhase.stats.contains(k) {
                    err("boss.phases[\(p)].addStats: unknown stat '\(k)' (\(BossPhase.stats.sorted().joined(separator: ", ")))")
                }
            }

        case .gearBase(let g):
            if let p = g.primary, !Vocabulary.stats.contains(p) { err("gearBase.primary: unknown stat '\(p)'") }
            if let a = g.archetype {
                for s in [a.strong, a.weak].compactMap({ $0 }) where !Vocabulary.stats.contains(s) { err("gearBase.archetype: unknown stat '\(s)'") }
                if a.strong == nil && a.weak == nil { err("gearBase.archetype needs 'strong' or 'weak'") }
                if a.strong != nil && a.strong == a.weak { err("gearBase.archetype: strong and weak are the same stat") }
            }
            if g.primary == nil && def.effects.isEmpty { err("a gear base without a primary stat needs an effect") }

        case .gear(let g):
            if g.base.kind != .gearBase { err("gear.base: '\(g.base)' is not a gearBase.*") }
            if let base = database[g.base], def.isReady, !base.isReady { err("gear.base '\(g.base)' must be ready") }
            if def.effects.isEmpty { err("a named gear piece needs its unique effect") }

        case .pet(let p):
            guard let cd = def.balance["cooldown"] else { err("pets need balance.cooldown (rounds)"); break }
            if !(cd.intValue.map { $0 >= 1 } ?? false) { err("balance.cooldown must be a whole number ≥ 1") }
            if p.ability.budget != nil { err("pet.ability has no budget; its cooldown limits it") }

        default:
            break
        }
        return out
    }
}

// MARK: Fase 5: events

extension ContentValidator {
    /// CV-20 (F5-78 E1, F5-92): a ready event has a handler in `EventRules`, exactly the option keys of that handler in
    /// the same order, and every number that handler reads in its `balance` (a count as a whole number ≥ 0, a fraction
    /// between 0 and 1). An event without a handler may not be ready. The Ketenvloek
    /// needs its modifier.
    func validateEvent(_ def: ContentDefinition) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        func err(_ m: String) { out.append(ContentDiagnostic(.error, "CV-20", id: def.id, file: def.file, m)) }
        guard def.isReady else { return out }
        guard let keys = EventRules.handlers[def.id], let numbers = EventRules.numbers[def.id] else {
            err("a ready event needs a handler in EventRules; this event has none, so it must stay a stub"); return out
        }
        if let data = def.eventData, data.options.map(\.key) != keys {
            err("event.options are \(data.options.map(\.key)), but the handler expects \(keys) in this order")
        }
        for name in numbers {
            guard let value = def.balance[name] else { err("the handler reads balance.\(name), which is missing"); continue }
            if EventRules.wholeNumbers.contains(name) {
                if !(value.intValue.map { $0 >= 0 } ?? false) { err("balance.\(name) must be a whole number ≥ 0") }
            } else if !(value.doubleValue.map { (0...1).contains($0) } ?? false) {
                err("balance.\(name) must be a fraction between 0 and 1")
            }
        }
        if def.id == EventRules.chainCurse, database[EventRules.chainCurseModifier]?.kind != .modifier {
            err("the Ketenvloek needs '\(EventRules.chainCurseModifier)' as a modifier")
        }
        return out
    }
}
