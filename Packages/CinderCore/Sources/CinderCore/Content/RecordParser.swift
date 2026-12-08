import Foundation

/// Turns one JSON record into a `ContentDefinition`, reporting every schema problem instead of stopping at the
/// first one (CV-03 required fields, unknown keys, wrong types).
struct RecordParser {
    let pack: PackID
    let file: String
    let fileKind: ContentKind
    var diagnostics: [ContentDiagnostic] = []

    private mutating func error(_ rule: String, _ id: ContentID?, _ message: String) {
        diagnostics.append(ContentDiagnostic(.error, rule, id: id, file: file, message))
    }

    mutating func parse(_ value: JSONValue) -> ContentDefinition? {
        guard let obj = value.objectValue else { error("LOAD", nil, "record is not a JSON object"); return nil }
        guard let idString = obj["id"]?.stringValue else { error("CV-03", nil, "record without a string 'id'"); return nil }
        let id = ContentID(idString)
        guard id.isWellFormed, let kind = id.kind else {
            error("CV-01", id, "malformed ID (expected <kind>.<snake_name>)"); return nil
        }
        if kind != fileKind { error("CV-01", id, "kind '\(kind.rawValue)' does not match file '\(fileKind.fileName)'") }

        for key in obj.keys.sorted() where !ContentDefinition.commonKeys.contains(key) && key != kind.rawValue {
            error("CV-03", id, "unknown field '\(key)'")
        }

        // pack
        let packValue = obj["pack"]?.stringValue
        if packValue == nil { error("CV-03", id, "missing 'pack'") }
        if let p = packValue, PackID(rawValue: p) != pack { error("CV-03", id, "'pack' is '\(p)' but the file is in pack '\(pack.rawValue)'") }

        // status
        guard let statusString = obj["status"]?.stringValue, let status = ContentStatus(rawValue: statusString) else {
            error("CV-03", id, "missing or invalid 'status' (stub | ready)"); return nil
        }

        var def = ContentDefinition(
            id: id, kind: kind, pack: pack, status: status, origin: nil, name: nil, description: nil, flavor: nil,
            rarity: nil, tags: [], resonance: [], requires: [], effects: [], balance: [:], unlock: nil,
            data: .untyped(obj[kind.rawValue]), design: obj["design"], raw: value, file: file)

        if let o = obj["origin"] {
            if let s = o.stringValue, let origin = Origin(rawValue: s) { def.origin = origin } else { error("CV-03", id, "invalid 'origin' \(o.canonicalString())") }
        }
        def.name = loc(obj["name"], "name", id)
        def.description = loc(obj["description"], "description", id)
        def.flavor = loc(obj["flavor"], "flavor", id)
        if let r = obj["rarity"] {
            if let s = r.stringValue, let rarity = Rarity(rawValue: s) { def.rarity = rarity } else { error("CV-03", id, "invalid 'rarity' \(r.canonicalString())") }
        }
        def.tags = stringArray(obj["tags"], "tags", id) ?? []
        def.resonance = stringArray(obj["resonance"], "resonance", id) ?? []
        def.requires = flags(obj["requires"], id)
        if let b = obj["balance"] {
            if let o = b.objectValue { def.balance = o } else { error("CV-03", id, "'balance' must be an object") }
        }
        if let u = obj["unlock"] { def.unlock = unlock(u, id) }
        if let e = obj["effects"] {
            if let arr = e.arrayValue { def.effects = arr.enumerated().compactMap { effect($1, index: $0, id) } } else { error("CV-03", id, "'effects' must be an array") }
        }

        if KindData.typedKinds.contains(kind), let payload = obj[kind.rawValue] {
            def.data = typed(kind, payload, id) ?? .untyped(payload)
        }
        return def
    }

    private mutating func loc(_ v: JSONValue?, _ field: String, _ id: ContentID) -> LocKey? {
        guard let v else { return nil }
        guard let s = v.stringValue, let key = LocKey(reference: s) else {
            error("CV-03", id, "'\(field)' must be a loc reference \"loc:<key>\""); return nil
        }
        return key
    }

    private mutating func stringArray(_ v: JSONValue?, _ field: String, _ id: ContentID) -> [String]? {
        guard let v else { return nil }
        guard let arr = v.arrayValue, arr.allSatisfy({ $0.stringValue != nil }) else {
            error("CV-03", id, "'\(field)' must be an array of strings"); return nil
        }
        return arr.compactMap(\.stringValue)
    }

    private mutating func flags(_ v: JSONValue?, _ id: ContentID) -> Set<RulesetFlag> {
        guard let names = stringArray(v, "requires", id) else { return [] }
        var out = Set<RulesetFlag>()
        for n in names {
            if let f = RulesetFlag(rawValue: n) { out.insert(f) } else { error("CV-06", id, "unknown ruleset flag '\(n)' in 'requires'") }
        }
        return out
    }

    private mutating func unlock(_ v: JSONValue, _ id: ContentID) -> UnlockRule? {
        guard let o = v.objectValue, let t = o["type"]?.stringValue, let type = UnlockType(rawValue: t) else {
            error("CV-03", id, "'unlock' needs a 'type' (\(UnlockType.allCases.map(\.rawValue).joined(separator: ", ")))"); return nil
        }
        for key in o.keys where !["type", "ref", "value"].contains(key) { error("CV-03", id, "unknown field 'unlock.\(key)'") }
        return UnlockRule(type: type, ref: o["ref"]?.stringValue.map { ContentID($0) }, value: o["value"]?.intValue)
    }

    private mutating func effect(_ v: JSONValue, index: Int, _ id: ContentID) -> EffectSpec? {
        effect(v, at: "effects[\(index)]", id)
    }

    private mutating func effect(_ v: JSONValue, at: String, _ id: ContentID) -> EffectSpec? {
        guard let o = v.objectValue else { error("CV-03", id, "\(at) must be an object"); return nil }
        for key in o.keys.sorted() where !["trigger", "triggerParam", "condition", "effect", "budget", "stacking", "fallback", "requires", "subject"].contains(key) {
            error("CV-03", id, "unknown field '\(at).\(key)'")
        }
        guard let trigger = o["trigger"]?.stringValue else { error("CV-03", id, "\(at) needs a 'trigger'"); return nil }
        guard let eff = o["effect"] else { error("CV-03", id, "\(at) needs an 'effect'"); return nil }
        var budget: EffectSpec.Budget?
        if let b = o["budget"] {
            if let bo = b.objectValue, let scope = bo["scope"]?.stringValue, let max = bo["max"]?.intValue {
                budget = .init(scope: scope, max: max)
            } else { error("CV-03", id, "\(at).budget must be {\"scope\": ..., \"max\": n}") }
        }
        var subject = EffectSubject.owner
        if let s = o["subject"] {
            if let v = s.stringValue.flatMap(EffectSubject.init(rawValue:)) { subject = v } else {
                error("CV-03", id, "\(at).subject must be \"self\" or \"opponent\"")
            }
        }
        return EffectSpec(trigger: trigger, triggerParam: o["triggerParam"], condition: o["condition"], effect: eff,
                          budget: budget, stacking: o["stacking"]?.stringValue, fallback: o["fallback"],
                          requires: flags(o["requires"], id), subject: subject)
    }

    /// Bosses: phases hold effect lines, so they are parsed by hand (F4-44).
    private mutating func boss(_ o: [String: JSONValue], _ id: ContentID) throws -> BossData {
        let stats = try (o["stats"] ?? .null).decode(BossStats.self)
        let dice = try (o["dice"] ?? .null).decode([ContentID].self)
        guard let rawPhases = o["phases"]?.arrayValue else { throw ParseFailure("boss.phases must be an array") }
        var phases: [BossPhase] = []
        for (p, raw) in rawPhases.enumerated() {
            guard let po = raw.objectValue else { throw ParseFailure("boss.phases[\(p)] must be an object") }
            for key in po.keys.sorted() where !BossPhase.keys.contains(key) { error("CV-03", id, "unknown field 'boss.phases[\(p)].\(key)'") }
            var phase = BossPhase(atHPPct: nil, addDice: [], addStats: [:], effects: [])
            if let a = po["atHPPct"] { phase.atHPPct = try a.decode(NumberRef.self) }
            if let d = po["addDice"] { phase.addDice = try d.decode([ContentID].self) }
            if let s = po["addStats"] { phase.addStats = try s.decode([String: Double].self) }
            if let e = po["effects"] {
                guard let arr = e.arrayValue else { throw ParseFailure("boss.phases[\(p)].effects must be an array") }
                phase.effects = arr.enumerated().compactMap { effect($1, at: "boss.phases[\(p)].effects[\($0)]", id) }
            }
            phases.append(phase)
        }
        return BossData(stats: stats, dice: dice, phases: phases)
    }

    private mutating func pet(_ o: [String: JSONValue], _ id: ContentID) throws -> PetData? {
        let role = try (o["role"] ?? .null).decode(PetRole.self)
        guard let raw = o["ability"] else { throw ParseFailure("missing 'pet.ability'") }
        guard let ability = effect(raw, at: "pet.ability", id) else { return nil }
        return PetData(role: role, ability: ability)
    }

    struct ParseFailure: Error, CustomStringConvertible {
        let description: String
        init(_ d: String) { description = d }
    }

    private mutating func typed(_ kind: ContentKind, _ payload: JSONValue, _ id: ContentID) -> KindData? {
        let allowed: Set<String>
        switch kind {
        case .die: allowed = DieData.keys
        case .enemy: allowed = EnemyData.keys
        case .stage: allowed = StageData.keys
        case .face: allowed = FaceData.keys
        case .combo, .rite: allowed = ComboData.keys
        case .boss: allowed = BossData.keys
        case .gearBase: allowed = GearBaseData.keys
        case .gear: allowed = GearData.keys
        case .pet: allowed = PetData.keys
        case .event: allowed = EventData.keys
        default: return nil
        }
        guard let o = payload.objectValue else { error("CV-03", id, "'\(kind.rawValue)' must be an object"); return nil }
        for key in o.keys.sorted() where !allowed.contains(key) { error("CV-03", id, "unknown field '\(kind.rawValue).\(key)'") }
        do {
            switch kind {
            case .die: return .die(try payload.decode(DieData.self))
            case .enemy: return .enemy(try payload.decode(EnemyData.self))
            case .stage: return .stage(try payload.decode(StageData.self))
            case .face: return .face(try payload.decode(FaceData.self))
            case .combo, .rite: return .combo(try payload.decode(ComboData.self))
            case .boss: return .boss(try boss(o, id))
            case .gearBase: return .gearBase(try payload.decode(GearBaseData.self))
            case .gear: return .gear(try payload.decode(GearData.self))
            case .pet: return try pet(o, id).map(KindData.pet)
            case .event: return .event(try event(o))
            default: return nil
            }
        } catch {
            self.error("CV-03", id, "invalid '\(kind.rawValue)' data: \(Self.describe(error))")
            return nil
        }
    }

    static func describe(_ error: Error) -> String {
        switch error {
        case DecodingError.keyNotFound(let key, let ctx):
            return "missing '\((ctx.codingPath + [key]).map(\.stringValue).joined(separator: "."))'"
        case DecodingError.typeMismatch(_, let ctx), DecodingError.valueNotFound(_, let ctx), DecodingError.dataCorrupted(let ctx):
            return "wrong value at '\(ctx.codingPath.map(\.stringValue).joined(separator: "."))': \(ctx.debugDescription)"
        default:
            return "\(error)"
        }
    }
}
