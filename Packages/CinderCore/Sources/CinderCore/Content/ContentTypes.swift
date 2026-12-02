// Basic content identity types (CONTENT_CATALOG §0, TECH §4.2).

/// The kinds of content. The raw value is the ID prefix (`die.bone` → `.die`). CATALOG §0.3.
public enum ContentKind: String, Codable, CaseIterable, Sendable, Comparable {
    case stage, tile, enemy, boss, trait, die, face, combo, rite
    case bless, gear, gearBase, gearSet, affix, relic, pet, event, upgrade
    case meta, heirloom, ascension, modifier, start, ach, lore, daily, lab

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// Name of the pack file for this kind (`die` → `die.json`).
    public var fileName: String { rawValue + ".json" }
}

/// `<kind>.<snake_name>` with optional sub-namespaces (`gear.weapon.bone_cleaver`, `die.enemy.d6`). CATALOG §0.2.
public struct ContentID: Hashable, Codable, Sendable, Comparable, CustomStringConvertible, ExpressibleByStringLiteral {
    public let rawValue: String

    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }

    public init(from decoder: Decoder) throws { rawValue = try decoder.singleValueContainer().decode(String.self) }
    public func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(rawValue) }

    public var description: String { rawValue }
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// The kind encoded in the prefix, or nil if the prefix is not a known kind.
    public var kind: ContentKind? {
        guard let dot = rawValue.firstIndex(of: ".") else { return nil }
        return ContentKind(rawValue: String(rawValue[..<dot]))
    }

    /// Format check: a known kind prefix, then one or more lowercase snake_case segments separated by dots.
    public var isWellFormed: Bool {
        let parts = rawValue.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2, kind != nil else { return false }
        for part in parts.dropFirst() {
            guard let first = part.first, first.isLetter || first.isNumber else { return false }
            for ch in part where !(("a"..."z").contains(ch) || ("0"..."9").contains(ch) || ch == "_") { return false }
        }
        return true
    }

    /// Strings inside content that look like IDs (used for reference checks). Loc keys are excluded.
    public static func looksLikeReference(_ s: String) -> Bool {
        let id = ContentID(s)
        return id.isWellFormed && !s.hasSuffix(".name") && !s.hasSuffix(".desc") && !s.hasSuffix(".flavor")
    }
}

/// Content packs (TECH §4.1). The catalog calls the expansion pack `exp`; files and code use `expansion`.
public enum PackID: String, Codable, CaseIterable, Sendable, Comparable {
    case core, expansion, lab

    /// Load order and allowed reference direction: a pack may reference itself and packs with a lower order.
    public var order: Int { switch self { case .core: 0; case .expansion: 1; case .lab: 2 } }
    public static func < (a: Self, b: Self) -> Bool { a.order < b.order }
}

/// Origin label (GAME_DESIGN §0): verified Heroll, reported Heroll, assumption, Cinderdice design, experimental.
public enum Origin: String, Codable, CaseIterable, Sendable {
    case heroll = "H", herollReported = "H?", assumption = "A", cinderdice = "X", experimental = "E"
}

public enum Rarity: String, Codable, CaseIterable, Sendable, Comparable {
    case common, uncommon, rare, legendary, mythic
    public static func < (a: Self, b: Self) -> Bool { allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)! }
}

/// Implementation status of a content record.
/// - `stub`: the ID, kind, pack and Dutch name exist (taken over from the catalog); kind-specific data and
///   effects follow in the development phase that builds the system. Excluded from every gameplay pool.
/// - `ready`: fully specified and strictly validated (all fields, EN + NL texts, effects, balance).
public enum ContentStatus: String, Codable, CaseIterable, Sendable {
    case stub, ready
}

/// Supported languages (D17).
public enum Language: String, Codable, CaseIterable, Sendable {
    case en, nl
}
