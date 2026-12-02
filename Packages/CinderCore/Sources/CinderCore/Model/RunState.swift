import Foundation

// Savegame schema v1 (TECH §7). These are data definitions: Fase 2 creates, saves and loads them; the systems that
// change them during play (board, combat, shops) are built in Fase 3–5.
//
// Determinism rule: everything here must encode to the same canonical JSON for the same state. Sets are therefore
// encoded as sorted arrays, and dictionaries use String keys (canonical JSON sorts object keys).

/// A set that encodes as a sorted array.
public struct SortedSet<Element: Hashable & Comparable & Codable & Sendable>: Codable, Equatable, Sendable, Sequence, ExpressibleByArrayLiteral {
    public private(set) var storage: Set<Element>
    public init() { storage = [] }
    public init(_ elements: some Sequence<Element>) { storage = Set(elements) }
    public init(arrayLiteral elements: Element...) { storage = Set(elements) }
    public init(from decoder: Decoder) throws { storage = Set(try decoder.singleValueContainer().decode([Element].self)) }
    public func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(storage.sorted()) }
    public func makeIterator() -> IndexingIterator<[Element]> { storage.sorted().makeIterator() }
    public func contains(_ e: Element) -> Bool { storage.contains(e) }
    @discardableResult public mutating func insert(_ e: Element) -> Bool { storage.insert(e).inserted }
    public var count: Int { storage.count }
}

// MARK: Dice

/// Deterministic per-run die identifier (`d1`, `d2`, …) taken from `RunState.nextDieIID`.
public struct DieIID: Hashable, Codable, Sendable, Comparable, CustomStringConvertible {
    public let rawValue: Int
    public init(_ rawValue: Int) { self.rawValue = rawValue }
    public init(from decoder: Decoder) throws { rawValue = try decoder.singleValueContainer().decode(Int.self) }
    public func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(rawValue) }
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var description: String { "d\(rawValue)" }
}

/// Where a die is (GAME_DESIGN §5.1). Encoded as `{"area":"row","index":0}`.
public struct DieLocation: Hashable, Codable, Sendable {
    public enum Area: String, Codable, Sendable { case path, omen, row, reserve }
    public var area: Area
    public var index: Int
    public init(_ area: Area, _ index: Int = 0) { self.area = area; self.index = index }
    public static func row(_ i: Int) -> Self { .init(.row, i) }
    public static func reserve(_ i: Int) -> Self { .init(.reserve, i) }
    public static func path(_ i: Int) -> Self { .init(.path, i) }
    public static let omen = Self(.omen, 0)
}

public enum DieOrigin: String, Codable, Sendable { case start, run, heirloom }

/// A concrete die in a run (TECH §7.2). Stores the definition ID plus only the deviations from it.
public struct DieInstance: Codable, Equatable, Sendable, Identifiable {
    public var iid: DieIID
    public var defID: ContentID
    public var origin: DieOrigin
    /// Face index ("0"…"5") → replaced face (rearranged, chiselled, cursed).
    public var faceOverrides: [String: FaceSpec]
    /// Engravings per face index; sum ≤ caps.engravingsPerDie, face value ≤ caps.faceValueMax.
    public var engravings: [Int]
    /// EXP: element inlay.
    public var element: ElementInlay?
    public var counters: [String: Int]
    public var location: DieLocation

    public var id: DieIID { iid }

    public struct ElementInlay: Codable, Equatable, Sendable {
        public var face: Int
        /// ID of the element face (`face.fire`, `face.frost`, `face.storm`).
        public var element: String
    }

    public init(iid: DieIID, defID: ContentID, origin: DieOrigin, location: DieLocation,
                faceOverrides: [String: FaceSpec] = [:], engravings: [Int] = [0, 0, 0, 0, 0, 0],
                element: ElementInlay? = nil, counters: [String: Int] = [:]) {
        self.iid = iid; self.defID = defID; self.origin = origin; self.location = location
        self.faceOverrides = faceOverrides; self.engravings = engravings; self.element = element; self.counters = counters
    }
}

// MARK: Hero, board, meta snapshot

public struct StatusInstance: Codable, Equatable, Sendable {
    public var status: String
    public var stacks: Int
    public var roundsLeft: Int
}

public struct GearInstance: Codable, Equatable, Sendable {
    public var defID: ContentID
    public var rarity: Rarity
    public var affixes: [ContentID]
}

public struct HeroState: Codable, Equatable, Sendable {
    public var archetype: ContentID?
    public var hp: Int
    public var gold: Int
    public var potionCharges: Int
    public var potionCapacity: Int
    /// Graveertekens (D23), max caps.engravingTokensMax.
    public var engravingTokens: Int
    /// Gear by slot name (weapon, shield, gloves, boots).
    public var gear: [String: GearInstance]
    public var blessings: [ContentID]
    /// Tekens (EXP).
    public var upgrades: [ContentID]
    public var dice: [DieInstance]
    /// Active Slagrij slots (3 → 5/6, D19).
    public var combatSlots: Int
    public var statuses: [StatusInstance]
}

public struct BoardState: Codable, Equatable, Sendable {
    /// Tile ID per board index (filled by the BoardGenerator in Fase 5).
    public var tiles: [ContentID]
    public var position: Int
    public var beacons: [Int]
    public var shadows: [Int]
}

public struct HeirloomLoadout: Codable, Equatable, Sendable {
    public var slot: Int
    public var defID: ContentID
    public var engravings: [Int]
}

public struct RelicLoadoutEntry: Codable, Equatable, Sendable {
    public var defID: ContentID
    public var stars: Int
}

/// Meta progression frozen at the start of a run (GAME_DESIGN §10, rule 2). Relics only arrive in a run this way (D39).
public struct MetaLoadout: Codable, Equatable, Sendable {
    public var training: [String: Int]
    public var heirlooms: [HeirloomLoadout]
    public var relics: [RelicLoadoutEntry]
    public var pet: PetLoadout?
    public var startOption: ContentID?

    public struct PetLoadout: Codable, Equatable, Sendable {
        public var defID: ContentID
        public var level: Int
    }

    public static let empty = MetaLoadout(training: [:], heirlooms: [], relics: [], pet: nil, startOption: nil)
}

/// Budget counters and values pending settlement.
public struct RunCounters: Codable, Equatable, Sendable {
    public var perFloor: [String: Int]
    public var perRun: [String: Int]
    /// Sintels and scherven earned in this run; only Settlement moves them to the profile (D39, TECH §7.4).
    public var pendingEmbers: Int
    public var pendingShards: Int
    public static let zero = RunCounters(perFloor: [:], perRun: [:], pendingEmbers: 0, pendingShards: 0)
}

public struct RunStatistics: Codable, Equatable, Sendable {
    public var combatsWon: Int
    public var floorsCleared: Int
    public var goldEarned: Int
    public var highestStrike: Int
    public static let zero = RunStatistics(combatsWon: 0, floorsCleared: 0, goldEarned: 0, highestStrike: 0)
}

/// Combat in progress (TECH §7.3). Fase 2 defines the persisted shape; the CombatEngine (Fase 4) fills it.
public struct CombatState: Codable, Equatable, Sendable {
    public enum Encounter: String, Codable, Sendable { case normal, shadow, champion, elite, boss }
    public var encounter: Encounter
    public var enemyID: ContentID
    public var enemyHP: Int
    public var round: Int
    public var heroShield: Int
    public var enemyShield: Int
    public var heroHealedThisRound: Int
    public var budgets: [String: Int]
}

/// Phase of the run state machine. Fase 5 adds the phases of the board loop (a schema migration bumps the version).
public enum RunPhase: String, Codable, Sendable { case awaitingRoll, combat, victory, defeat }

// MARK: RunState

public struct RunState: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var runID: UUID
    public var seed: RunSeed
    public var ruleset: Ruleset
    /// Content and balance the run was started with (warning on load if they differ; TECH §9).
    public var contentHash: String
    public var balanceHash: String
    public var rng: RNGStreams
    public var stageID: ContentID
    public var floor: Int
    public var turn: Int
    public var phase: RunPhase
    public var board: BoardState
    public var hero: HeroState
    public var metaSnapshot: MetaLoadout
    public var counters: RunCounters
    public var stats: RunStatistics
    public var combat: CombatState?
    public var nextDieIID: Int
    /// EXPANSION module state by extension ID (TECH §3.2); unknown or missing blobs load as defaults.
    public var extensions: [String: JSONValue]
}

// Ruleset sets must encode sorted (deterministic saves).
extension Ruleset {
    private enum CodingKeys: String, CodingKey { case profile, flags, lab, ascension, pureRun, daily }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(profile: try c.decode(RulesetProfile.self, forKey: .profile),
                  flags: Set(try c.decode([RulesetFlag].self, forKey: .flags)),
                  lab: Set(try c.decode([LabFeature].self, forKey: .lab)),
                  ascension: try c.decode(Int.self, forKey: .ascension),
                  pureRun: try c.decode(Bool.self, forKey: .pureRun),
                  daily: try c.decode(Bool.self, forKey: .daily))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(profile, forKey: .profile)
        try c.encode(flags.sorted(), forKey: .flags)
        try c.encode(lab.sorted(), forKey: .lab)
        try c.encode(ascension, forKey: .ascension)
        try c.encode(pureRun, forKey: .pureRun)
        try c.encode(daily, forKey: .daily)
    }
}
