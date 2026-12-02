import Foundation

/// Validates a loaded content database (CONTENT_CATALOG §0.4, TEST_STRATEGY §3).
///
/// Implemented in Fase 2: CV-01..CV-12 and CV-14. CV-13 (defence warning) needs the strike formula and follows in
/// Fase 4. `ready` records are checked strictly; `stub` records only for identity, pack, tags and a Dutch name.
public struct ContentValidator: Sendable {
    public let database: ContentDatabase

    public init(_ database: ContentDatabase) { self.database = database }

    /// Balance keys read by systems rather than by placeholders (CV-05 does not require them to be referenced).
    public static let systemBalanceKeys: Set<String> = ["price", "weight", "cooldown", "duration", "maxStacks"]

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
        return out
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
        for (i, effect) in def.effects.enumerated() { out += validateEffect(effect, index: i, in: def) }

        // CV-05: placeholders
        out += validatePlaceholders(def)

        // CV-09: dice
        if def.kind == .die { out += validateDie(def) }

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

    func validateEffect(_ e: EffectSpec, index i: Int, in def: ContentDefinition) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        func err(_ rule: String, _ m: String) { out.append(ContentDiagnostic(.error, rule, id: def.id, file: def.file, "effects[\(i)]: " + m)) }
        var used: [VocabularyEntry] = []

        if let t = Vocabulary.triggers[e.trigger] { used.append(t) } else { err("CV-04", "unknown trigger '\(e.trigger)'") }
        if let c = e.condition { used += conditionEntries(c, err: { err("CV-04", $0) }) }
        if let name = e.effectName, let entry = Vocabulary.effects[name] {
            used.append(entry)
            out += validateEffectArguments(name, e.effect[name]!, def: def, index: i)
        } else {
            err("CV-04", "effect must be an object with exactly one known effect name, got \(e.effect.canonicalString())")
        }
        if let s = e.stacking, !Vocabulary.stackingModes.contains(s) { err("CV-04", "unknown stacking '\(s)'") }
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

    private func validateEffectArguments(_ name: String, _ args: JSONValue, def: ContentDefinition, index i: Int) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        func err(_ m: String) { out.append(ContentDiagnostic(.error, "CV-04", id: def.id, file: def.file, "effects[\(i)].\(name): " + m)) }
        switch name {
        case "statAdd", "statMul":
            guard let stat = args["stat"]?.stringValue else { err("needs a 'stat'"); break }
            if !Vocabulary.stats.contains(stat) { err("unknown stat '\(stat)'") }
            if args["amount"] == nil { err("needs an 'amount'") }
        case "applyStatus":
            let status = args.stringValue ?? args["status"]?.stringValue
            guard let status else { err("needs a status"); break }
            if Vocabulary.expansionStatuses.contains(status) {
                if !def.requires.contains(.elements) && def.effects[i].requires.isDisjoint(with: [.elements]) {
                    out.append(ContentDiagnostic(.error, "CV-06", id: def.id, file: def.file, "effects[\(i)]: status '\(status)' needs requires 'elements'"))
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
        for e in def.effects {
            for s in [e.effect, e.condition ?? .null, e.triggerParam ?? .null, e.fallback ?? .null].flatMap(\.allStrings) {
                used.formUnion(Self.placeholders(in: s))
            }
        }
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
            if def.id != "die.bone", let bone = database.definitions["die.bone"]?.dieData {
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
        case .face: break
        case .untyped(let v): ids += (v?.allStrings ?? []).filter(ContentID.looksLikeReference).map { ContentID($0) }
        }
        if let ref = def.unlock?.ref { ids.append(ref) }
        for e in def.effects {
            let strings = [e.effect, e.condition ?? .null, e.triggerParam ?? .null, e.fallback ?? .null].flatMap(\.allStrings)
            ids += strings.filter(ContentID.looksLikeReference).map { ContentID($0) }
        }
        var seen = Set<ContentID>()
        return ids.filter { seen.insert($0).inserted }
    }
}
