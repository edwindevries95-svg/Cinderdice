import Foundation

// Persistence (TECH §9, Fase 2 stap 6). Everything on disk is a `SaveEnvelope` around a JSON payload. Loading goes
// format → checksum → schema version → migration chain → normalization → deprecated-ID mapping → decode → invariants.

/// The kind of document in an envelope. A string so that tests (and later modules) can define their own kinds.
public struct SaveKind: RawRepresentable, Hashable, Codable, Sendable, CustomStringConvertible, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public var description: String { rawValue }

    public static let run: SaveKind = "run"
    public static let profile: SaveKind = "profile"
    public static let settings: SaveKind = "settings"
}

/// A type that can be stored by `SaveManager`.
public protocol SaveDocument: Codable, Sendable {
    static var saveKind: SaveKind { get }
    static var currentSchemaVersion: Int { get }
    /// Content hash the document was made with (stored in the envelope; a difference only gives a note).
    var envelopeContentHash: String? { get }
    /// Balance hash the document was made with (R-6: a difference only gives a note).
    var envelopeBalanceHash: String? { get }
    /// Fills defaults for optional parts after migration and before decoding (SV-12). Pure; must not remove data.
    static func normalize(_ payload: inout JSONValue)
    /// Domain invariants after decoding. Any violation makes the file count as corrupt.
    func invariantViolations() -> [String]
    /// Checks against the content and balance the save is loaded with (step 9.2). Any violation makes an intact file
    /// incompatible (P-1): kept, copied to `corrupt/`, backup tried; never normalised into another state.
    func contentViolations(database: ContentDatabase, balance: BalanceConfig?) -> [String]
}

public extension SaveDocument {
    var envelopeContentHash: String? { nil }
    var envelopeBalanceHash: String? { nil }
    static func normalize(_ payload: inout JSONValue) {}
    func invariantViolations() -> [String] { [] }
    func contentViolations(database: ContentDatabase, balance: BalanceConfig?) -> [String] { [] }
}

extension RunState: SaveDocument {
    public static var saveKind: SaveKind { .run }
    public var envelopeContentHash: String? { contentHash }
    public var envelopeBalanceHash: String? { balanceHash }

    /// SV-12: a missing or malformed `extensions` object loads as "no extension state"; unknown blobs are kept.
    public static func normalize(_ payload: inout JSONValue) {
        if payload["extensions"]?.objectValue == nil { payload["extensions"] = .object([:]) }
    }

    public func invariantViolations() -> [String] {
        var v: [String] = []
        if schemaVersion != Self.currentSchemaVersion { v.append("schemaVersion \(schemaVersion) ≠ \(Self.currentSchemaVersion)") }
        if hero.hp < 0 { v.append("hero.hp < 0") }
        if hero.gold < 0 { v.append("hero.gold < 0") }
        if hero.potionCharges < 0 || hero.potionCharges > hero.potionCapacity { v.append("potionCharges outside 0...capacity") }
        if hero.combatSlots < 1 { v.append("combatSlots < 1") }
        if floor < 1 { v.append("floor < 1") }
        let iids = hero.dice.map(\.iid.rawValue)
        if Set(iids).count != iids.count { v.append("duplicate die iids") }
        if let maxIID = iids.max(), maxIID >= nextDieIID { v.append("nextDieIID \(nextDieIID) ≤ existing iid \(maxIID)") }
        for die in hero.dice where die.engravings.count != 6 || die.engravings.contains(where: { $0 < 0 }) {
            v.append("\(die.iid): engravings must be six values ≥ 0")
        }
        let locations = hero.dice.map(\.location)
        if Set(locations).count != locations.count { v.append("two dice share a location") }
        let rowCount = hero.dice.filter { $0.location.area == .row }.count
        if rowCount > hero.combatSlots { v.append("\(rowCount) dice in the row but only \(hero.combatSlots) slots") }
        if phase == .combat && combat == nil { v.append("phase combat without combat state") }
        // Step 9.4: a fight is finished in one step (combat removed and phase set together); never half.
        if combat != nil && phase != .combat { v.append("combat state in phase \(phase.rawValue)") }
        if stats.combatsWon < 0 || stats.floorsCleared < 0 || stats.goldEarned < 0 || stats.highestStrike < 0 {
            v.append("negative statistic")
        }
        if let combat { v += combat.invariantViolations(heroHP: hero.hp) }
        // v3 (step 5.2): the movement preview holds exactly one movement roll, and only on a generated board.
        if (phase == .movementPreview) != (pendingMove != nil) { v.append("phase \(phase.rawValue) with\(pendingMove == nil ? "out" : "") a pending move") }
        if let move = pendingMove, move.roll.context != .movement { v.append("pending move is a \(move.roll.context) roll") }
        if pendingMove != nil && !board.isGenerated { v.append("a pending move without a generated board") }
        // v3 (step 5.3): a tile choice is pending exactly in phase `choice`, on a generated board, for a tile on it.
        if (phase == .choice) != (pendingChoice != nil) { v.append("phase \(phase.rawValue) with\(pendingChoice == nil ? "out" : "") a pending choice") }
        if let choice = pendingChoice {
            if !board.isGenerated { v.append("a pending choice without a generated board") }
            if !board.tiles.indices.contains(choice.tile) { v.append("pending choice for tile \(choice.tile) outside the board") }
            if Set(choice.options).count != choice.options.count { v.append("pending choice with a repeated option") }
            switch choice.kind {
            case .blessing: if choice.options.isEmpty { v.append("a blessing choice without options") }
            case .crucible: if !choice.options.isEmpty { v.append("a crucible choice with options") }
            }
        }
        // v3 (step 5.4-5, F5-31): a combat reward is pending exactly in phase `reward` and offers something: gear, die
        // options or both. Die options are different and at most `DieDropFactory.optionCount` (F5-42 c); a gear offer
        // names each stat once with a positive amount. Nothing is recomputed (F5-34).
        if (phase == .reward) != (pendingReward != nil) { v.append("phase \(phase.rawValue) with\(pendingReward == nil ? "out" : "") a pending reward") }
        if let reward = pendingReward {
            if reward.gear == nil && reward.dieOptions == nil { v.append("a pending reward without gear or die options") }
            if let options = reward.dieOptions {
                if options.isEmpty { v.append("a pending reward with an empty list of die options") }
                if options.count > DieDropFactory.optionCount { v.append("\(options.count) die options > \(DieDropFactory.optionCount)") }
                if Set(options).count != options.count { v.append("a pending reward with a repeated die option") }
            }
            if let gear = reward.gear {
                let stats = gear.lines.map(\.stat)
                if Set(stats).count != stats.count { v.append("reward gear names a stat twice") }
                for line in gear.lines where line.amountMilli <= 0 { v.append("reward gear line \(line.stat) is not positive") }
                if Set(gear.affixes).count != gear.affixes.count { v.append("reward gear with a repeated affix") }
            }
        }
        if board.tiles.isEmpty {
            if board.position != 0 { v.append("board position \(board.position) without tiles") }
            if board.shopIndex != nil { v.append("a Smous index without tiles") }
        } else {
            if !board.tiles.indices.contains(board.position) { v.append("board position \(board.position) outside the board") }
            if let shop = board.shopIndex, !board.tiles.indices.contains(shop) || board.tiles[shop] != BoardGenerator.shopTile {
                v.append("the Smous index \(shop) does not hold the Smous")
            }
        }
        if budget.counts.values.contains(where: { $0 < 0 }) { v.append("negative budget count") }
        let r = counters.resources
        if r.goldFromTriggersThisFloor < 0 || r.lastWakeUsed < 0 || r.statStepsThisFloor.values.contains(where: { $0 < 0 }) {
            v.append("negative resource counter")
        }
        return v
    }
}

extension ProfileState: SaveDocument {
    public static var saveKind: SaveKind { .profile }

    public func invariantViolations() -> [String] {
        var v: [String] = []
        if schemaVersion != Self.currentSchemaVersion { v.append("schemaVersion \(schemaVersion) ≠ \(Self.currentSchemaVersion)") }
        if embers < 0 || relicShards < 0 { v.append("negative currency") }
        if training.values.contains(where: { $0 < 0 }) { v.append("negative training level") }
        if relics.values.contains(where: { $0 < 1 }) { v.append("owned relic with fewer than one star") }
        for id in relicLoadout where relics[id.rawValue] == nil { v.append("relic \(id) in loadout but not owned") }
        let slots = heirlooms.map(\.slot)
        if Set(slots).count != slots.count { v.append("duplicate heirloom slot") }
        return v
    }
}

extension Settings: SaveDocument {
    public static var saveKind: SaveKind { .settings }

    public func invariantViolations() -> [String] {
        var v: [String] = []
        if schemaVersion != Self.currentSchemaVersion { v.append("schemaVersion \(schemaVersion) ≠ \(Self.currentSchemaVersion)") }
        for (name, x) in [("masterVolume", masterVolume), ("musicVolume", musicVolume), ("effectsVolume", effectsVolume),
                          ("decisionHPThreshold", decisionHPThreshold)] where !(0...1).contains(x) {
            v.append("\(name) outside 0...1")
        }
        return v
    }
}
