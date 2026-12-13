// Combat content schema (Fase 4, step 1): bosses with phases, gear bases and unique gear, pets, and the argument
// schema of every combat effect and condition (TECH §6.3, DECISION_LOG F4-21, F4-38..F4-45).
//
// Only the shape of the content is defined and validated here (CV-17, CV-18). What the numbers do in a fight is
// built in steps 3–8 (StatModifierStack, EffectResolver, StrikeResolver, CombatEngine, BossRules).

/// Whose trigger an effect listens to (F4-21). `opponent`: the trigger of the other side, e.g. `onPotionUsed` of
/// the hero for `trait.potion_leech`. Effects always act from the owner's point of view.
public enum EffectSubject: String, Sendable, Equatable, CaseIterable {
    case owner = "self", opponent
}

// MARK: Bosses (F4-44)

/// Fixed boss stats. HP and ATK are derived from the stage pool (D21, BALANCING §7.4), never stored in content.
public struct BossStats: Codable, Sendable, Equatable {
    public var def: Int
    public var evasion: Double
    public var speed: Double
}

/// One boss phase. `phases[0]` is phase 1 (no threshold); later phases start at `atHPPct` of max HP, at the next
/// round start (F4-22). Phase effects are active only during their phase; `addDice` and `addStats` stay from the
/// transition on. The generic phase 3 (Asniveau ≥ 6, BALANCING §7.4) keeps the effects of the last content phase.
public struct BossPhase: Sendable, Equatable {
    public var atHPPct: NumberRef?
    public var addDice: [ContentID]
    /// Additive stat changes from this phase on (`def`, `evasion`, `speed`).
    public var addStats: [String: Double]
    public var effects: [EffectSpec]

    static let keys: Set<String> = ["atHPPct", "addDice", "addStats", "effects"]
    public static let stats: Set<String> = ["def", "evasion", "speed"]
}

public struct BossData: Sendable, Equatable {
    public var stats: BossStats
    public var dice: [ContentID]
    public var phases: [BossPhase]

    static let keys: Set<String> = ["stats", "dice", "phases"]
}

// MARK: Gear (F4-45)

public enum GearSlot: String, Codable, Sendable, CaseIterable {
    case weapon, shield, gloves, boots
}

/// Archetype rule (BALANCING §4.3): the strong stat ×1,2, the weak stat ×0,8 (HP/Evasion ×1,1/×0,9).
public struct GearArchetype: Codable, Sendable, Equatable {
    public var strong: String?
    public var weak: String?
}

public struct GearBaseData: Codable, Sendable, Equatable {
    public var slot: GearSlot
    /// The stat of the primary line (BALANCING §4.2); nil when the primary is an effect (Dolk: crit range).
    public var primary: String?
    public var archetype: GearArchetype?

    static let keys: Set<String> = ["slot", "primary", "archetype"]
}

/// A named gear piece on a base (unique legendaries, CATALOG §8.2). Slot, primary and archetype come from the base.
public struct GearData: Codable, Sendable, Equatable {
    public var base: ContentID

    static let keys: Set<String> = ["base"]
}

// MARK: Pets (F4-43)

public enum PetRole: String, Codable, Sendable, CaseIterable {
    case damage, control, heal, counter, dice, element
}

/// A pet: passive lines in `effects`, one ability that fires only when ready and then waits `balance.cooldown`
/// rounds. Every combat starts with the ability ready (F4-28).
public struct PetData: Sendable, Equatable {
    public var role: PetRole
    public var ability: EffectSpec

    static let keys: Set<String> = ["role", "ability"]
}

// MARK: Argument schema (CV-18)

public enum CombatSchema {
    /// Triggers whose actor is one side, so `subject: "opponent"` can name the other one (F4-21). Roll triggers are
    /// already side-absolute (`onCombatRoll` = the hero's roll, `onEnemyRoll` = the enemy's roll), and round or
    /// combat boundaries belong to both sides.
    public static let actorTriggers: Set<String> = [
        "onFaceRolled", "onNaturalMax", "onCombo", "onStrike", "onHit", "onCrit", "onMiss", "onEcho", "onCounter",
        "onDamageTaken", "onShieldGained", "onShieldBroken", "onSelfDamage", "onKill", "onPotionUsed", "onLowHP",
        "onReroll", "onElementApplied", "onStatusTick",
    ]

    /// Kinds that may use `custom(id)` (TECH §6.3, F4-21): bosses, events, and `trait.flee`.
    public static let customKinds: Set<ContentKind> = [.boss, .event, .trait, .relic, .gear, .gearBase]

    /// Keys of `modifyStrike` (F4-39).
    public static let modifyStrikeKeys: Set<String> = ["mult", "add", "crit", "noStrike", "echoValueMult", "ignoreDef",
                                                         "naturalCritLifestealMult"]
    public static let critModes: Set<String> = ["force", "natural"]
    public static let removeTimings: Set<String> = ["thisRound", "nextRound"]

    /// Effects that may be written as a bare number (`{"heal": 5}` = `{"heal": {"amount": 5}}`).
    static let numberShorthand: Set<String> = ["heal", "gainGold", "gainPotionCharge", "gainEmber"]
}

/// Checks argument values of combat effects and conditions. Reports messages; the validator attaches the rule.
struct CombatArgumentChecker {
    let def: ContentDefinition
    let balance: BalanceConfig?
    var problems: [String] = []

    init(_ def: ContentDefinition, balance: BalanceConfig?) { self.def = def; self.balance = balance }

    private mutating func fail(_ m: String) { problems.append(m) }

    /// A number argument: literal, `{key}` (from `balance` of the record) or `@path` (BalanceConfig).
    @discardableResult
    mutating func number(_ args: JSONValue, _ key: String, required: Bool = true, in range: ClosedRange<Double>? = nil,
                         whole: Bool = false, nonZero: Bool = false) -> Double? {
        guard let raw = args[key] else { if required { fail("needs '\(key)'") }; return nil }
        guard let ref = try? raw.decode(NumberRef.self) else { fail("'\(key)' must be a number, '{key}' or '@balance.path'"); return nil }
        let value: Double?
        switch ref {
        case .literal(let d): value = d
        case .placeholder(let k): value = def.balance[k]?.doubleValue      // a missing key is CV-05
            if def.balance[k] != nil && value == nil { fail("balance.\(k) must be a number") }
        case .balance(let p):
            value = balance?.value(at: p)?.doubleValue
            if balance != nil && value == nil { fail("BalanceConfig has no number at '\(p)'") }
        }
        guard let v = value else { return nil }
        if let range, !range.contains(v) { fail("'\(key)' = \(v) is outside \(range.lowerBound)…\(range.upperBound)") }
        if whole && v != v.rounded() { fail("'\(key)' must be a whole number") }
        if nonZero && v == 0 { fail("'\(key)' must not be 0") }
        return v
    }

    mutating func keys(_ args: JSONValue, allowed: Set<String>) {
        guard let o = args.objectValue else { fail("arguments must be an object"); return }
        for k in o.keys.sorted() where !allowed.contains(k) { fail("unknown argument '\(k)'") }
    }

    /// Exactly one of `options` must be present.
    mutating func exactlyOne(_ args: JSONValue, of options: [String]) -> String? {
        let present = options.filter { args[$0] != nil }
        if present.count != 1 { fail("needs exactly one of \(options.joined(separator: ", "))"); return nil }
        return present[0]
    }

    mutating func stat(_ args: JSONValue) {
        guard let s = args["stat"]?.stringValue else { fail("needs a 'stat'"); return }
        if !Vocabulary.stats.contains(s) { fail("unknown stat '\(s)'") }
    }

    /// CV-18 per effect. Effects outside the combat set (dice, board, economy beyond gold, EXP) are checked
    /// elsewhere (CV-15) or in their own phase.
    mutating func effect(_ name: String, _ rawArgs: JSONValue) {
        var args = rawArgs
        if CombatSchema.numberShorthand.contains(name), rawArgs.objectValue == nil {
            args = .object(["amount": rawArgs])
        }
        switch name {
        case "statAdd":
            keys(args, allowed: ["stat", "amount", "perPip"]); stat(args)
            number(args, "amount", nonZero: true)
            if let p = args["perPip"], p.boolValue == nil { fail("'perPip' must be true or false") }
        case "statMul":
            keys(args, allowed: ["stat", "amount"]); stat(args)
            number(args, "amount", in: -0.95...10, nonZero: true)
        case "heal":
            keys(args, allowed: ["amount"]); number(args, "amount", in: 0.0001...Double.greatestFiniteMagnitude)
        case "healPct":
            keys(args, allowed: ["pct"]); number(args, "pct", in: 0.0001...1)
        case "addShield":
            keys(args, allowed: ["amount", "pctMaxHP", "valueMult", "when"])
            if let w = args["when"], !(w.stringValue.map(CombatSchema.removeTimings.contains) ?? false) {
                fail("'when' must be thisRound or nextRound")
            }
            switch exactlyOne(args, of: ["amount", "pctMaxHP", "valueMult"]) {
            case "amount": number(args, "amount", in: 1...Double.greatestFiniteMagnitude)
            case "pctMaxHP": number(args, "pctMaxHP", in: 0.0001...1)
            case "valueMult": number(args, "valueMult", in: 0.0001...10)
            default: break
            }
        case "selfDamage":
            keys(args, allowed: ["amount", "pctMaxHP", "minHP"])
            switch exactlyOne(args, of: ["amount", "pctMaxHP"]) {
            case "amount": number(args, "amount", in: 1...Double.greatestFiniteMagnitude)
            case "pctMaxHP": number(args, "pctMaxHP", in: 0.0001...1)
            default: break
            }
            // F4-12: self-damage never brings below 1 HP, whatever the record says.
            if let m = args["minHP"], m.intValue.map({ $0 >= 1 }) != true { fail("'minHP' must be a whole number ≥ 1 (F4-12)") }
        case "gainGold":
            keys(args, allowed: ["amount", "perLastValue", "perPip"])
            if let k = exactlyOne(args, of: ["amount", "perLastValue", "perPip"]) { number(args, k, in: 1...Double.greatestFiniteMagnitude) }
        case "gainPotionCharge":
            keys(args, allowed: ["amount"]); number(args, "amount", in: 1...4, whole: true)
        case "bonusDamage":
            keys(args, allowed: ["amount", "atkMult"])
            if let k = exactlyOne(args, of: ["amount", "atkMult"]) { number(args, k, in: 0.0001...Double.greatestFiniteMagnitude) }
        case "dealDamage":
            keys(args, allowed: ["atkMult"]); number(args, "atkMult", in: 0.0001...10)
        case "modifyStrike":
            keys(args, allowed: CombatSchema.modifyStrikeKeys)
            if args.objectValue?.isEmpty ?? true { fail("needs at least one of \(CombatSchema.modifyStrikeKeys.sorted().joined(separator: ", "))") }
            if args["mult"] != nil { number(args, "mult", in: 0...10) }
            if args["add"] != nil { number(args, "add") }
            if args["echoValueMult"] != nil { number(args, "echoValueMult", in: 0.0001...10) }
            if let c = args["crit"], !(c.stringValue.map(CombatSchema.critModes.contains) ?? false) {
                fail("'crit' must be \(CombatSchema.critModes.sorted().map { "\"\($0)\"" }.joined(separator: " or "))")
            }
            if let n = args["noStrike"], n.boolValue != true { fail("'noStrike' must be true") }
            if let n = args["ignoreDef"], n.boolValue != true { fail("'ignoreDef' must be true") }
            if args["naturalCritLifestealMult"] != nil { number(args, "naturalCritLifestealMult", in: 1...5) }
        case "critRangeAdd":
            keys(args, allowed: ["amount"]); number(args, "amount", in: 1...5, whole: true)
        case "comboMultAdd":
            keys(args, allowed: ["amount"]); number(args, "amount", in: 0.0001...5)
        case "addEcho":
            keys(args, allowed: ["count"]); number(args, "count", required: false, in: 1...1, whole: true)
        case "removeEnemyDie":
            keys(args, allowed: ["count", "when"])
            number(args, "count", required: false, in: 1...3, whole: true)
            if let w = args["when"], !(w.stringValue.map(CombatSchema.removeTimings.contains) ?? false) {
                fail("'when' must be thisRound or nextRound")
            }
        case "applyStatus":
            guard args.stringValue == nil else { break }
            keys(args, allowed: ["status", "stacks", "rounds"])
            number(args, "stacks", required: false, in: 1...5, whole: true)
            number(args, "rounds", required: false, in: 1...10, whole: true)
        case "surviveLethal":
            keys(args, allowed: ["hp"]); number(args, "hp", in: 1...Double.greatestFiniteMagnitude, whole: true)
        case "custom":
            guard let o = args.objectValue else { fail("custom needs {\"id\": \"\(def.id)\", ...}"); break }
            if !CombatSchema.customKinds.contains(def.kind) { fail("custom is only allowed on boss, event, trait, relic and gear records") }
            if o["id"]?.stringValue != def.id.rawValue { fail("custom 'id' must be the record's own ID '\(def.id)' (F4-21)") }
            if let r = o["rule"], r.stringValue?.isEmpty ?? true { fail("'rule' must be a non-empty string") }
            for k in o.keys.sorted() where k != "id" && k != "rule" { number(args, k) }
        default:
            break
        }
    }

    /// CV-18 for conditions (recursive through and/or/not).
    mutating func condition(_ c: JSONValue) {
        guard let o = c.objectValue, o.count == 1, let (name, arg) = o.first else { return }   // CV-04 reports shape
        func int(_ v: JSONValue?, _ what: String, min: Int) -> Int? {
            guard let i = v?.intValue else { fail("\(name): '\(what)' must be a whole number"); return nil }
            if i < min { fail("\(name): '\(what)' must be ≥ \(min)") }
            return i
        }
        switch name {
        case "roundEvery":
            guard arg.objectValue != nil else { fail("roundEvery needs {\"n\": …, \"offset\": …}"); return }
            for k in arg.objectValue!.keys.sorted() where k != "n" && k != "offset" { fail("roundEvery: unknown argument '\(k)'") }
            let n = int(arg["n"], "n", min: 2)
            if let off = arg["offset"] {
                if let o = int(off, "offset", min: 0), let n, o >= n { fail("roundEvery: 'offset' must be below 'n'") }
            }
        case "strikeEvery":
            guard arg.objectValue != nil else { fail("strikeEvery needs {\"n\": …}"); return }
            for k in arg.objectValue!.keys.sorted() where k != "n" { fail("strikeEvery: unknown argument '\(k)'") }
            _ = int(arg["n"], "n", min: 2)
        case "roundGte", "floorGte":
            _ = int(arg, "value", min: 1)
        case "hpBelowPct", "hpAbovePct", "chance":
            if let p = arg.doubleValue { if !(0 < p && p < 1) { fail("\(name) must be between 0 and 1 (exclusive)") } }
            else if (try? arg.decode(NumberRef.self)) == nil { fail("\(name) must be a number") }
        case "comboAtLeast":
            if !(arg.stringValue.map { ContentID($0).kind == .combo } ?? false) { fail("comboAtLeast needs a combo.* ID") }
        case "valueIs":
            let values = arg.arrayValue ?? [arg]
            if values.isEmpty || !values.allSatisfy({ $0.intValue.map { (0...9).contains($0) } ?? false }) {
                fail("valueIs needs a value 0–9 or a non-empty list of them")
            }
        case "isBoss":
            if arg.boolValue == nil { fail("isBoss must be true or false") }
        case "tookNoDamage":
            if arg.boolValue != true { fail("tookNoDamage must be true") }
        case "and", "or":
            for part in arg.arrayValue ?? [] { condition(part) }
        case "not":
            condition(arg)
        default:
            break
        }
    }
}
