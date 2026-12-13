import Foundation

// Savegame schema v3 (Fase 5 step 5.2, F5-05: board generation, movement preview; grows until step 5.11, F5-14).
// Before: schema v2 (TECH §7; v1 in Fase 2, v2 in Fase 4 step 2: CombatState v2, TriggerBudget, resource counters,
// run-permanent stat gains and concrete gear lines; migration v1 → v2 in Persistence/Migrations). These are data
// definitions: the systems that change them during play (board, combat, shops) are built in Fase 3–5.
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
    /// The rolled stat lines as concrete values (v2), so a drop never changes after a balance update (R-1, R-2).
    public var lines: [GearLine]

    public init(defID: ContentID, rarity: Rarity, affixes: [ContentID] = [], lines: [GearLine] = []) {
        self.defID = defID; self.rarity = rarity; self.affixes = affixes; self.lines = lines
    }
}

/// One stat line on a gear piece, in thousandths (R-2): ATK +3 = 3000, Crit +3 % = 30.
public struct GearLine: Codable, Equatable, Sendable {
    public var stat: String
    public var amountMilli: Int
    public init(stat: String, amountMilli: Int) { self.stat = stat; self.amountMilli = amountMilli }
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
    /// Run-permanent stat gains (statUp, Ziel/As counters on stats …) per stat, in thousandths (v2, R-2).
    public var statGainsMilli: [String: Int]
}

public struct BoardState: Codable, Equatable, Sendable {
    /// Tile ID per board index (filled by the BoardGenerator in Fase 5).
    public var tiles: [ContentID]
    public var position: Int
    public var beacons: [Int]
    public var shadows: [Int]
    /// v3: index of the Smous (F5-01). `nil` = no generated board yet: a new run, or a run migrated from v2 whose board
    /// was never generated (F5-16). The RunManager's `beginRun` generates the board (F5-10, F5-15).
    public var shopIndex: Int?

    public init(tiles: [ContentID], position: Int, beacons: [Int], shadows: [Int], shopIndex: Int? = nil) {
        self.tiles = tiles; self.position = position; self.beacons = beacons; self.shadows = shadows; self.shopIndex = shopIndex
    }

    /// True once the BoardGenerator made this board (v3).
    public var isGenerated: Bool { shopIndex != nil }
}

/// v3: a movement roll waiting for confirmation (phase `movementPreview`, GAME_DESIGN §4.2).
public struct PendingMove: Codable, Equatable, Sendable {
    public var roll: RollResult
    public init(roll: RollResult) { self.roll = roll }
}

/// v3 (step 5.3): a choice on a tile waiting for the player (phase `choice`, F5-09). Skipping is always allowed (F5-19).
public struct PendingChoice: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// Zegenschrijn: choose one of `options` (ready blessings the hero does not have; F5-18).
        case blessing
        /// Smeltkroes: one die operation (free engraving, rearranging, melting; F5-21); `options` is empty.
        case crucible
    }
    public var kind: Kind
    /// The board index of the tile that offers the choice.
    public var tile: Int
    public var options: [ContentID]
    public init(kind: Kind, tile: Int, options: [ContentID] = []) { self.kind = kind; self.tile = tile; self.options = options }
}

/// v3 (step 5.4-5, F5-31): a combat reward waiting for the player's choice (phase `reward`). It holds the drawn values
/// as they are (F5-34): the gear offer as a concrete `GearInstance` and the die options as ContentIDs in draw order.
/// Never gold: that was granted in `finishCombat` already (F5-32). Loading draws and computes nothing.
public struct PendingReward: Codable, Equatable, Sendable {
    /// The gear offer; nil without a gear drop, or once the gear choice is made (F5-43: gear first, then the die).
    public var gear: GearInstance?
    /// The die options in draw order; nil without a die drop with options.
    public var dieOptions: [ContentID]?
    public init(gear: GearInstance? = nil, dieOptions: [ContentID]? = nil) { self.gear = gear; self.dieOptions = dieOptions }

    /// The keys a saved reward may hold, at every level (F5-55). Only for `pendingReward`: the rest of the save keeps
    /// its own load rules, and `GearInstance` in `hero.gear` is decoded as before.
    static let keys: Set<String> = ["gear", "dieOptions"]
    static let gearKeys: Set<String> = ["defID", "rarity", "affixes", "lines"]
    static let lineKeys: Set<String> = ["stat", "amountMilli"]

    struct UnknownKeys: Swift.Error, CustomStringConvertible {
        let paths: [String]
        var description: String { "unknown keys in pendingReward: \(paths.joined(separator: ", ")) (F5-55)" }
    }

    /// The keys of `raw` that a saved reward may not hold, as paths below `pendingReward`.
    static func unknownKeys(_ raw: JSONValue) -> [String] {
        var out: [String] = []
        func check(_ value: JSONValue?, _ allowed: Set<String>, _ path: String) {
            guard let object = value?.objectValue else { return }   // a wrong type fails in the decoding itself
            for key in object.keys.sorted() where !allowed.contains(key) { out.append(path.isEmpty ? key : "\(path).\(key)") }
        }
        check(raw, keys, "")
        check(raw["gear"], gearKeys, "gear")
        for (i, line) in (raw["gear"]?["lines"]?.arrayValue ?? []).enumerated() { check(line, lineKeys, "gear.lines[\(i)]") }
        return out
    }

    /// Decoding refuses unknown keys (F5-55): a reward is only loaded as it was drawn, never with a key that is then
    /// dropped silently. The error makes the save incompatible (P-1).
    public init(from decoder: Decoder) throws {
        let raw = try JSONValue(from: decoder)
        guard raw.objectValue != nil else {
            throw DecodingError.typeMismatch(PendingReward.self, .init(codingPath: decoder.codingPath, debugDescription: "pendingReward is not an object"))
        }
        let unknown = Self.unknownKeys(raw)
        guard unknown.isEmpty else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "\(UnknownKeys(paths: unknown))"))
        }
        // As the synthesized decoding: a missing key or `null` is absent.
        func present(_ key: String) -> JSONValue? {
            guard let value = raw[key], value != .null else { return Optional<JSONValue>.none }
            return value
        }
        gear = try present("gear").map { try $0.decode(GearInstance.self) }
        dieOptions = try present("dieOptions").map { try $0.decode([ContentID].self) }
    }
}

/// v3 (step 5.5-4, F5-63): a shop visit in progress (phase `shop`). It holds everything the visit prices and offers
/// with, as it was drawn and read when the shop opened (W13): the offer with a base price per item, which slots are
/// sold, the purchases k and rerolls r of this visit, and the factors of the visit. Prices are always computed from
/// these values (`ShopPricing`), never from a newer BalanceConfig; loading draws and computes nothing.
public struct PendingShop: Codable, Equatable, Sendable {
    public var kind: ShopKind
    /// The board index of the shop tile the hero landed on.
    public var tile: Int
    /// The factors of the visit, read once when the shop opened (F5-63).
    public var factors: ShopPriceFactors
    /// The die slots in slot order: Peddler 2, Night Market 3 (F5-59); an empty slot has no `die` (F5-70).
    public var dice: [ShopDieSlot]
    /// The gear slots in slot order (3, F5-59).
    public var gear: [ShopGearSlot]
    /// One potion charge is offered: only at the Peddler (F5-59, W2).
    public var potion: Bool
    /// The potion charge of this visit is bought (at most one per visit, F5-60, W8).
    public var potionSold: Bool
    /// Purchases in this visit (k of the inflation, F5-61): dice, gear, the potion and every engraving.
    public var purchases: Int
    /// Rerolls in this visit (r of the reroll price, F5-61); always 0 at the Night Market.
    public var rerolls: Int

    /// A new visit with a fresh offer: nothing sold, no purchase, no reroll.
    init(offer: ShopOffer, tile: Int) {
        kind = offer.kind; self.tile = tile; factors = offer.factors; dice = offer.dice; gear = offer.gear
        potion = offer.potion; potionSold = false; purchases = 0; rerolls = 0
    }

    /// The offer as the ShopGenerator works with it (a reroll, 5.5-6).
    var offer: ShopOffer { ShopOffer(kind: kind, factors: factors, dice: dice, gear: gear, potion: potion) }

    /// The keys a saved visit may hold, at every level (F5-63, W14; the same rule as F5-55 for `pendingReward`). Only
    /// for `pendingShop`: the rest of the save keeps its own load rules.
    static let keys: Set<String> = ["kind", "tile", "factors", "dice", "gear", "potion", "potionSold", "purchases", "rerolls"]
    static let factorKeys: Set<String> = ["marketMilli", "inflationMilli", "engravingBase", "engravingGrowthMilli",
                                          "potionPrice", "rerollBase", "rerollStep"]
    static let dieSlotKeys: Set<String> = ["die", "basePrice", "sold"]
    static let gearSlotKeys: Set<String> = ["gear", "basePrice", "sold"]

    struct UnknownKeys: Swift.Error, CustomStringConvertible {
        let paths: [String]
        var description: String { "unknown keys in pendingShop: \(paths.joined(separator: ", ")) (F5-63)" }
    }

    /// The keys of `raw` that a saved visit may not hold, as paths below `pendingShop`.
    static func unknownKeys(_ raw: JSONValue) -> [String] {
        var out: [String] = []
        func check(_ value: JSONValue?, _ allowed: Set<String>, _ path: String) {
            guard let object = value?.objectValue else { return }   // a wrong type fails in the decoding itself
            for key in object.keys.sorted() where !allowed.contains(key) { out.append(path.isEmpty ? key : "\(path).\(key)") }
        }
        check(raw, keys, "")
        check(raw["factors"], factorKeys, "factors")
        for (i, slot) in (raw["dice"]?.arrayValue ?? []).enumerated() { check(slot, dieSlotKeys, "dice[\(i)]") }
        for (i, slot) in (raw["gear"]?.arrayValue ?? []).enumerated() {
            check(slot, gearSlotKeys, "gear[\(i)]")
            check(slot["gear"], PendingReward.gearKeys, "gear[\(i)].gear")
            for (j, line) in (slot["gear"]?["lines"]?.arrayValue ?? []).enumerated() {
                check(line, PendingReward.lineKeys, "gear[\(i)].gear.lines[\(j)]")
            }
        }
        return out
    }

    /// The synthesized decoding of the same fields, used once the keys are checked: a missing required key is an error,
    /// a missing or `null` optional (`die` of an empty slot) is absent.
    private struct Stored: Decodable {
        var kind: ShopKind, tile: Int, factors: ShopPriceFactors, dice: [ShopDieSlot], gear: [ShopGearSlot]
        var potion: Bool, potionSold: Bool, purchases: Int, rerolls: Int
    }

    /// Decoding refuses unknown keys (F5-63, W14): a visit is only loaded as it was saved, never with a key that is
    /// then dropped silently. The error makes the save incompatible (P-1).
    public init(from decoder: Decoder) throws {
        let raw = try JSONValue(from: decoder)
        guard raw.objectValue != nil else {
            throw DecodingError.typeMismatch(PendingShop.self, .init(codingPath: decoder.codingPath, debugDescription: "pendingShop is not an object"))
        }
        let unknown = Self.unknownKeys(raw)
        guard unknown.isEmpty else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "\(UnknownKeys(paths: unknown))"))
        }
        let s = try raw.decode(Stored.self)
        kind = s.kind; tile = s.tile; factors = s.factors; dice = s.dice; gear = s.gear
        potion = s.potion; potionSold = s.potionSold; purchases = s.purchases; rerolls = s.rerolls
    }
}

public struct HeirloomLoadout: Codable, Equatable, Sendable {
    public var slot: Int
    public var defID: ContentID
    public var engravings: [Int]
}

public struct RelicLoadoutEntry: Codable, Equatable, Sendable {
    public var defID: ContentID
    public var stars: Int

    public init(defID: ContentID, stars: Int) { self.defID = defID; self.stars = stars }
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

        public init(defID: ContentID, level: Int) { self.defID = defID; self.level = level }
    }

    public static let empty = MetaLoadout(training: [:], heirlooms: [], relics: [], pet: nil, startOption: nil)
}

/// Resource caps across sources (BALANCING §12): gold from triggers per floor, stat steps per source per floor,
/// Laatste Wake per run. Counted by the EffectResolver (Fase 4 step 4).
public struct ResourceCounters: Codable, Equatable, Sendable {
    public var goldFromTriggersThisFloor: Int
    /// Stat steps this floor per source (`EffectSource` description).
    public var statStepsThisFloor: [String: Int]
    public var lastWakeUsed: Int
    public static let zero = ResourceCounters(goldFromTriggersThisFloor: 0, statStepsThisFloor: [:], lastWakeUsed: 0)
}

/// Values pending settlement and resource caps. Per-effect budgets live in `RunState.budget` (v2).
public struct RunCounters: Codable, Equatable, Sendable {
    /// Sintels and scherven earned in this run; only Settlement moves them to the profile (D39, TECH §7.4).
    public var pendingEmbers: Int
    public var pendingShards: Int
    public var resources: ResourceCounters
    public static let zero = RunCounters(pendingEmbers: 0, pendingShards: 0, resources: .zero)
}

public struct RunStatistics: Codable, Equatable, Sendable {
    public var combatsWon: Int
    public var floorsCleared: Int
    public var goldEarned: Int
    public var highestStrike: Int
    public static let zero = RunStatistics(combatsWon: 0, floorsCleared: 0, goldEarned: 0, highestStrike: 0)
}

/// Phase of the run state machine (F5-09: a string enum; a phase with data has its own optional field, like `combat`).
/// v3 adds `movementPreview` (with `pendingMove`, step 5.2), `choice` (with `pendingChoice`, step 5.3), `reward` (with
/// `pendingReward`, step 5.4-5), `shop` (with `pendingShop`, step 5.5-4), `event` (with `pendingEvent`, step 5.6-3) and
/// `minigame` (with `pendingMinigame`, step 5.7 block 2);
/// later Fase 5 steps add theirs (F5-14: v3 grows until step 5.11).
public enum RunPhase: String, Codable, Sendable { case awaitingRoll, movementPreview, choice, reward, shop, event, minigame, combat, victory, defeat }

// MARK: RunState

public struct RunState: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 3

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
    /// Per-effect budgets of every scope, perStrike … perRun (TECH §6.4; v2, replaces RunCounters.perFloor/perRun).
    public var budget: TriggerBudget
    public var stats: RunStatistics
    public var combat: CombatState?
    /// v3: the confirmed-but-not-yet-walked movement roll; set exactly in phase `movementPreview`.
    public var pendingMove: PendingMove?
    /// v3 (step 5.3): the choice a tile offers; set exactly in phase `choice`.
    public var pendingChoice: PendingChoice?
    /// v3 (step 5.4-5): the combat reward waiting for a choice; set exactly in phase `reward` (F5-31).
    public var pendingReward: PendingReward?
    /// v3 (step 5.5-4): the shop visit in progress; set exactly in phase `shop` (F5-63).
    public var pendingShop: PendingShop?
    /// v3 (step 5.6-3): the event in progress; set exactly in phase `event` (F5-78 E2, F5-91).
    public var pendingEvent: PendingEvent?
    /// v3 (step 5.6-3): the cycle of each event pool; absent while both are empty (F5-78 E2, F5-91).
    public var eventCycles: EventCycles?
    /// v3 (step 5.6-3): the active curses of the Ketenvloek; absent without a curse (F5-81, F5-91).
    public var curses: [RunCurse]?
    /// v3 (step 5.7 block 2): the game of Eenentwintig in progress; set exactly in phase `minigame` (F5-99 M-2, F5-106).
    public var pendingMinigame: PendingMinigame?
    /// v3 (step 5.8, F5-121 S-6): the Duelkring's streak of won duels in a row; absent at 0 (no duel won yet, or the
    /// last duel was lost).
    public var duelStreak: Int?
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
