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
        // Step 5.9 (F5-07): a floor is cleared only by reaching its Poort, so never more floors than the run is on.
        if stats.floorsCleared > floor { v.append("floorsCleared \(stats.floorsCleared) > floor \(floor)") }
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
        // v3 (step 5.5-4, F5-63): a shop visit is pending exactly in phase `shop`, on a generated board, for a shop tile
        // of its kind. The shape follows the design rules (F5-59..F5-61, F5-70): the slot counts of the kind, no stone
        // twice, an empty slot neither priced nor sold, a potion only at the Peddler and bought at most once, no reroll
        // and only uncommon+ gear at the Night Market, the Peddler's market factor 1, and at least as many purchases
        // as sold items. Nothing is recomputed from content or BalanceConfig (F5-63).
        if (phase == .shop) != (pendingShop != nil) { v.append("phase \(phase.rawValue) with\(pendingShop == nil ? "out" : "") a pending shop") }
        if let shop = pendingShop { v += shopViolations(shop) }
        // v3 (step 5.6-3, F5-78 E2, F5-81, F5-91): an event is pending exactly in phase `event`; the cycles and curses
        // keep their canonical form (no empty pool, no empty list, no curse at 0 floors).
        if (phase == .event) != (pendingEvent != nil) { v.append("phase \(phase.rawValue) with\(pendingEvent == nil ? "out" : "") a pending event") }
        if let event = pendingEvent { v += eventViolations(event) }
        // v3 (step 5.7 block 2, F5-99 M-2, F5-106): a game of Eenentwintig is pending exactly in phase `minigame`.
        if (phase == .minigame) != (pendingMinigame != nil) { v.append("phase \(phase.rawValue) with\(pendingMinigame == nil ? "out" : "") a pending minigame") }
        if let game = pendingMinigame { v += minigameViolations(game) }
        if let cycles = eventCycles {
            if cycles.saved.isEmpty { v.append("eventCycles without a pool") }
            for (pool, state) in cycles.saved {
                if state.used.storage.isEmpty { v.append("eventCycles.\(pool.rawValue) with an empty cycle") }
                if let last = state.last {
                    if !state.used.contains(last) { v.append("eventCycles.\(pool.rawValue).last \(last) is not in used") }
                } else {
                    v.append("eventCycles.\(pool.rawValue) without last")
                }
            }
        }
        if let curses = curses {
            if curses.isEmpty { v.append("an empty list of curses") }
            for curse in curses where !(1...RunCurse.floors).contains(curse.floorsLeft) {
                v.append("curse \(curse.modifier) with \(curse.floorsLeft) floors left (1...\(RunCurse.floors))")
            }
            let modifiers = curses.map(\.modifier)
            if Set(modifiers).count != modifiers.count { v.append("a curse twice") }
            if modifiers != modifiers.sorted() { v.append("curses not in modifier order") }
        }
        if board.tiles.isEmpty {
            if board.position != 0 { v.append("board position \(board.position) without tiles") }
            if board.shopIndex != nil { v.append("a Smous index without tiles") }
        } else {
            if !board.tiles.indices.contains(board.position) { v.append("board position \(board.position) outside the board") }
            if let shop = board.shopIndex, !board.tiles.indices.contains(shop) || board.tiles[shop] != BoardGenerator.shopTile {
                v.append("the Smous index \(shop) does not hold the Smous")
            }
            for shadow in board.shadows where !board.tiles.indices.contains(shadow) { v.append("shadow on tile \(shadow) outside the board") }
        }
        // Step 5.8 (F5-121 S-2): the shadows are distinct board indices in ascending order (D30: never more than the
        // total cap; the board cap is the placement rule, the 5th comes only from `event.shadow_grows`).
        if board.shadows != board.shadows.sorted() || Set(board.shadows).count != board.shadows.count {
            v.append("shadows \(board.shadows) are not distinct and ascending")
        }
        // Step 5.8 (F5-121 S-6): a saved duel streak is at least 1.
        if let streak = duelStreak, streak < 1 { v.append("duelStreak \(streak) < 1") }
        if budget.counts.values.contains(where: { $0 < 0 }) { v.append("negative budget count") }
        let r = counters.resources
        if r.goldFromTriggersThisFloor < 0 || r.lastWakeUsed < 0 || r.statStepsThisFloor.values.contains(where: { $0 < 0 }) {
            v.append("negative resource counter")
        }
        return v
    }

    /// The invariants of a pending event (step 5.6-3, F5-91): on a generated board, on a Voorteken (good) or Onheil (bad)
    /// tile; an engraving node only for De Oude Smid, for a die in the Slagrij.
    func eventViolations(_ event: PendingEvent) -> [String] {
        var v: [String] = []
        if !board.isGenerated { v.append("a pending event without a generated board") }
        if !board.tiles.indices.contains(event.tile) {
            v.append("pending event on tile \(event.tile) outside the board")
        } else if board.tiles[event.tile] != PendingEvent.tile(of: event.pool) {
            v.append("pending \(event.pool.rawValue) event on tile \(event.tile), which holds \(board.tiles[event.tile]) and not \(PendingEvent.tile(of: event.pool))")
        }
        if case .engrave(let iid) = event.node {
            if event.event != PendingEvent.engravingEvent { v.append("an engraving node in \(event.event)") }
            if hero.dice.first(where: { $0.iid == iid })?.location.area != .row { v.append("an engraving node for \(iid), which is not a die in the Slagrij") }
        }
        return v
    }

    /// The invariants of a pending shop visit (step 5.5-4, F5-63).
    func shopViolations(_ shop: PendingShop) -> [String] {
        var v: [String] = []
        if !board.isGenerated { v.append("a pending shop without a generated board") }
        if !board.tiles.indices.contains(shop.tile) {
            v.append("pending shop for tile \(shop.tile) outside the board")
        } else if board.tiles[shop.tile] != shop.kind.tile {
            v.append("pending shop \(shop.kind.rawValue) on tile \(shop.tile), which holds \(board.tiles[shop.tile]) and not \(shop.kind.tile)")
        }
        if shop.dice.count != ShopGenerator.dieSlots(shop.kind) {
            v.append("\(shop.dice.count) die slots ≠ \(ShopGenerator.dieSlots(shop.kind)) for \(shop.kind.rawValue)")
        }
        if shop.gear.count != ShopGenerator.gearSlots { v.append("\(shop.gear.count) gear slots ≠ \(ShopGenerator.gearSlots)") }
        let dice = shop.dice.compactMap(\.die)
        if Set(dice).count != dice.count { v.append("a pending shop offers a stone twice") }
        for (i, slot) in shop.dice.enumerated() {
            if slot.basePrice < 0 { v.append("shop die slot \(i) has a negative price") }
            if slot.die == nil && (slot.basePrice != 0 || slot.sold) { v.append("empty shop die slot \(i) is priced or sold") }
        }
        for (i, slot) in shop.gear.enumerated() {
            if slot.basePrice < 0 { v.append("shop gear slot \(i) has a negative price") }
            let stats = slot.gear.lines.map(\.stat)
            if Set(stats).count != stats.count { v.append("shop gear slot \(i) names a stat twice") }
            for line in slot.gear.lines where line.amountMilli <= 0 { v.append("shop gear slot \(i) line \(line.stat) is not positive") }
            if Set(slot.gear.affixes).count != slot.gear.affixes.count { v.append("shop gear slot \(i) has a repeated affix") }
            if let minimum = ShopGenerator.minimumGearRarity(shop.kind), slot.gear.rarity < minimum {
                v.append("shop gear slot \(i) is \(slot.gear.rarity.rawValue) at the \(shop.kind.rawValue) (\(minimum.rawValue)+)")
            }
        }
        if shop.potion != (shop.kind == .peddler) { v.append("a potion offer at the \(shop.kind.rawValue) must be \(shop.kind == .peddler)") }
        if shop.potionSold && !shop.potion { v.append("a potion sold without a potion offer") }
        if shop.purchases < 0 || shop.rerolls < 0 { v.append("negative shop purchases or rerolls") }
        if shop.kind == .nightMarket && shop.rerolls != 0 { v.append("\(shop.rerolls) rerolls at the Night Market") }
        let sold = shop.dice.filter(\.sold).count + shop.gear.filter(\.sold).count + (shop.potionSold ? 1 : 0)
        if shop.purchases < sold { v.append("\(shop.purchases) shop purchases < \(sold) sold items") }
        let f = shop.factors
        if f.marketMilli <= 0 { v.append("shop market factor \(f.marketMilli) is not positive") }
        if shop.kind == .peddler && f.marketMilli != Milli.scale { v.append("the Peddler's market factor \(f.marketMilli) ≠ \(Milli.scale)") }
        if [f.inflationMilli, f.engravingBase, f.engravingGrowthMilli, f.potionPrice, f.rerollBase, f.rerollStep].contains(where: { $0 < 0 }) {
            v.append("a negative shop factor")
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
