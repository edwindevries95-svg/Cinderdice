// Declarative schema for the dice systems (Fase 3; CONTENT_CATALOG §5–§6, TECH §5.4, §7.2).
//
// Special die behaviour is a closed vocabulary here, never `if id == ...` in code: a die names its `rule`, its
// `counters`, its context-specific faces and whether it can be engraved; the systems read only these fields.

/// A number in content: a literal, a `{placeholder}` from the record's `balance` block, or `@path` into
/// BalanceConfig (e.g. `@caps.soulMax`). Keeps every tunable value in one configurable place.
public enum NumberRef: Codable, Sendable, Equatable, CustomStringConvertible {
    case literal(Double)
    case placeholder(String)
    case balance(String)

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let d = try? c.decode(Double.self) { self = .literal(d); return }
        let s = try c.decode(String.self)
        if s.hasPrefix("{") && s.hasSuffix("}") && s.count > 2 {
            self = .placeholder(String(s.dropFirst().dropLast()))
        } else if s.hasPrefix("@") && s.count > 1 {
            self = .balance(String(s.dropFirst()))
        } else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "expected a number, '{key}' or '@balance.path', got '\(s)'")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .literal(let d): try c.encode(d)
        case .placeholder(let k): try c.encode("{\(k)}")
        case .balance(let p): try c.encode("@\(p)")
        }
    }

    /// Resolves against the record's balance block and BalanceConfig. Nil if the key or path does not exist.
    public func resolve(record: [String: JSONValue], balance: BalanceConfig?) -> Double? {
        switch self {
        case .literal(let d): return d
        case .placeholder(let k): return record[k]?.doubleValue
        case .balance(let p): return balance?.value(at: p)?.doubleValue
        }
    }

    public var description: String {
        switch self {
        case .literal(let d): return "\(d)"
        case .placeholder(let k): return "{\(k)}"
        case .balance(let p): return "@\(p)"
        }
    }
}

/// Special pipeline behaviour of a die (GAME_DESIGN §5.3 step 3, CATALOG §5.3). Closed set.
public enum DieRule: String, Codable, Sendable, CaseIterable {
    /// Value = highest base value of the other combat dice (no mirrors, twins or rolled wildcards); only
    /// mirrors in the row → rolls its own faces.
    case mirror
    /// One roll, counts as two dice for combinations; slot cost ≥ 2.
    case twin
    /// Value + (round − `balance.roundPivot`), bounded by the face value caps.
    case hourglass
    /// May fill one missing value of a straight (once per straight, even with several prisms).
    case prism

    /// Balance keys a rule needs in the record's `balance` block.
    public var requiredBalanceKeys: [String] {
        switch self {
        case .hourglass: return ["roundPivot"]
        case .mirror, .twin, .prism: return []
        }
    }
}

/// A per-instance counter of a die (stored in `DieInstance.counters`).
public struct CounterSpec: Codable, Sendable, Equatable {
    public enum Scope: String, Codable, Sendable {
        /// The counter value is added to every face (Zielensteen).
        case allFaces
        /// One counter per face, stored as `"<name>.<face>"`; `max` caps the total (Assteen).
        case perFace
        /// Bookkeeping only (e.g. gold paid this combat); does not change face values.
        case none
    }
    public var scope: Scope
    public var max: NumberRef
}

/// What a special face is, so systems can act on the role instead of the ID (CATALOG §5.1).
public enum FaceRole: String, Codable, Sendable, CaseIterable {
    case plain, shield, crown, wild, element, curse, rite
}

// MARK: Combinations

/// Where a combination is detected (D11): Slagrites on the Slagrij, Wegrites on the movement roll.
public enum ComboContext: String, Codable, Sendable { case combat, movement }

/// Which dice a combination scores with: the matching dice only, or every die in the roll.
public enum ComboScoring: String, Codable, Sendable { case matched, all }

/// A combination pattern (closed set; CATALOG §6). Parameters live in `n` and `values`.
public struct ComboPattern: Codable, Sendable, Equatable, CustomStringConvertible {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        /// Always matches (Losse Slag).
        case none
        /// `n` equal values.
        case ofAKind
        /// Two different values, each at least twice.
        case twoPair
        /// Three of one value and two of another.
        case fullHouse
        /// `n` consecutive values (0 counts, no wrap-around).
        case straight
        /// At least `n` dice, all even (0 is even).
        case allEven
        /// At least `n` dice, all odd.
        case allOdd
        /// Sum equal to / at least / at most `n`.
        case sumEq, sumGte, sumLte
        /// Contains this multiset of values (e.g. [1, 1]).
        case contains
    }

    public var kind: Kind
    public var n: Int?
    public var values: [Int]?

    public init(_ kind: Kind, n: Int? = nil, values: [Int]? = nil) { self.kind = kind; self.n = n; self.values = values }

    private enum CodingKeys: String, CodingKey { case kind = "type", n, values }

    /// The least number of dice that can ever match, or nil if the parameters are invalid.
    public var minimumDice: Int? {
        switch kind {
        case .none: return 1
        case .ofAKind, .straight: return n.flatMap { (2...6).contains($0) ? $0 : nil }
        case .twoPair: return 4
        case .fullHouse: return 5
        case .allEven, .allOdd: return n.flatMap { $0 >= 1 ? $0 : nil }
        case .sumEq, .sumGte, .sumLte: return n.flatMap { $0 >= 0 ? 1 : nil }
        case .contains:
            guard let v = values, !v.isEmpty, v.allSatisfy({ (0...9).contains($0) }) else { return nil }
            return v.count
        }
    }

    public var description: String {
        var s = kind.rawValue
        if let n { s += "(\(n))" }
        if let values { s += "\(values)" }
        return s
    }
}

/// Kind payload of `combo.*` (Slagrites) and `rite.*` (Wegrites).
public struct ComboData: Codable, Sendable, Equatable {
    public var context: ComboContext
    public var pattern: ComboPattern
    /// Higher wins ties (GAME_DESIGN §5.5); for Wegrites the priority order of CATALOG §6.2.
    public var rank: Int
    public var minDice: Int
    public var scoring: ComboScoring

    static let keys: Set<String> = ["context", "pattern", "rank", "minDice", "scoring"]
}
