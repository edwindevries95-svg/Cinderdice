// Ruleset flags and profiles (GAME_DESIGN §0, §12; TECH §3.1).

/// EXPANSION feature flags. Content can `require` them (CATALOG §0.1).
public enum RulesetFlag: String, Codable, CaseIterable, Sendable, Comparable {
    case pathDice, emberRerolls, wayRites, omenDie, elements, extraContent, resonance
    case challenges, ascension, longTerm, diceControl, upgrades

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// Flags that must be on for this flag to be valid (GAME_DESIGN §12 "Afhankelijk van").
    public var dependencies: Set<RulesetFlag> {
        switch self {
        case .omenDie: [.pathDice, .wayRites]
        case .diceControl: [.pathDice]
        default: []
        }
    }
}

/// Experimental features (GAME_DESIGN §13), only in the `lab` profile.
public enum LabFeature: String, Codable, CaseIterable, Sendable, Comparable {
    case ritualStrike, routeChoice, tileOwnership, dice3D, endless, luckyShot, metaGear, classicTimeCombat
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// Ruleset profiles (D16). Players never pick one; the release runs `expanded`, `core` is the regression
/// baseline, `lab` is for debug builds. A playable "classic" mode is out of scope for the first release (D40).
public enum RulesetProfile: String, Codable, CaseIterable, Sendable {
    case core, expanded, lab

    /// Packs loaded for this profile (TECH §4.1).
    public var packs: [PackID] {
        switch self {
        case .core: [.core]
        case .expanded: [.core, .expansion]
        case .lab: [.core, .expansion, .lab]
        }
    }

    /// Flags that are on by default in this profile.
    public var defaultFlags: Set<RulesetFlag> {
        switch self {
        case .core: []
        case .expanded, .lab: Set(RulesetFlag.allCases)
        }
    }
}
