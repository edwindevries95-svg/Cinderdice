import Foundation

// ShopGenerator (Fase 5 step 5.5-3; DECISION_LOG F5-59, F5-62, F5-70): the offer of a shop visit and the Peddler's
// reroll, pure and internal. Nothing here is wired into the run yet: the RunManager (5.5-6) opens the shop on a
// landing and keeps the offer in `pendingShop` (`PendingShop(offer:tile:)`, saved since step 5.5-4).
//
// Every draw comes from the stream `shop` and from no other stream (F5-62, F5-65). Fixed draw order: first the die
// slots in slot order (per slot: rarity, then the search of F5-50 without a draw, then the index), then the gear slots
// in slot order (per slot: rarity → slot → base → bonus lines, F5-39). The die pool and the rarity rule are those of a
// die drop (F5-42, F5-50, F5-56); no stone twice in one offer. At the Night Market a common gear piece becomes uncommon
// without an extra draw (F5-59, W5). The generator works on a copy of the run and writes it back only when everything
// succeeded, so an error never leaves a half-changed run (like the RewardGenerator).

/// A die slot of the offer. `die` is nil when the slot lapsed: no stone was left in the pool (F5-50).
public struct ShopDieSlot: Codable, Equatable, Sendable {
    public var die: ContentID?
    /// The catalog price of the die (F5-61); 0 for an empty slot.
    public var basePrice: Int
    public var sold: Bool
}

/// A gear slot of the offer: a concrete gear piece with its base price (`economy.gearPrice` of its final rarity).
public struct ShopGearSlot: Codable, Equatable, Sendable {
    public var gear: GearInstance
    public var basePrice: Int
    public var sold: Bool
}

/// The offer of one shop visit (F5-59), with the factors of the visit read once when the shop opened (F5-63).
/// The engraving service is always offered; its price follows from `factors` and the chosen die (F5-60, F5-61).
struct ShopOffer: Equatable, Sendable {
    let kind: ShopKind
    let factors: ShopPriceFactors
    var dice: [ShopDieSlot]
    var gear: [ShopGearSlot]
    /// One potion charge at the Peddler; none at the Night Market (F5-59, W2).
    let potion: Bool
}

struct ShopGenerator {
    let database: ContentDatabase
    let balance: BalanceConfig

    enum Error: Swift.Error, Equatable {
        case unknownStage(ContentID)
        /// The Night Market has no reroll (F5-59, F5-62).
        case rerollNotAllowed(ShopKind)
    }

    /// The only stream of the shop (F5-62).
    static let stream: RNGStream = .shop

    /// Die slots per kind (F5-59, W2): Peddler 2, Night Market 3. Design numbers, no BalanceConfig key (F5-61: no new
    /// balance key in 5.5).
    static func dieSlots(_ kind: ShopKind) -> Int {
        switch kind {
        case .peddler: return 2 // lint: allow "2 stenen" of the Peddler (F5-59, W2); no BalanceConfig key
        case .nightMarket: return 3 // lint: allow "3 stenen" of the Night Market (F5-59, W2); no BalanceConfig key
        }
    }

    /// Gear slots of both kinds (F5-59, W2).
    static let gearSlots = 3 // lint: allow "3 gear" of both shops (F5-59, W2); no BalanceConfig key

    /// The lowest gear rarity of `kind`: uncommon at the Night Market ("ongewoon+", gear only), none at the Peddler.
    static func minimumGearRarity(_ kind: ShopKind) -> Rarity? { kind == .nightMarket ? .uncommon : nil }

    /// The offer of a new visit to `kind` on the run's floor and Stage. Draws only from `shop`.
    func open(_ kind: ShopKind, _ run: inout RunState) throws -> ShopOffer {
        let order = try stageOrder(run)
        var work = run
        let dice = try drawDice(count: Self.dieSlots(kind), exclude: [], floor: work.floor, &work)
        var gear: [ShopGearSlot] = []
        for _ in 0..<Self.gearSlots { gear.append(try drawGear(kind, floor: work.floor, stage: order, &work)) }
        let empty = ShopDieSlot(die: nil, basePrice: 0, sold: false)
        let slots = dice + Array(repeating: empty, count: Self.dieSlots(kind) - dice.count)
        let offer = ShopOffer(kind: kind, factors: ShopPricing.factors(for: kind, balance: balance), dice: slots, gear: gear,
                              potion: kind == .peddler)
        run = work
        return offer
    }

    /// The Peddler's reroll (F5-62, W11): every die and gear slot that is not sold is drawn again, empty die slots
    /// included; sold slots stay as they are, and a new stone is never one that is already in the offer (sold or just
    /// drawn, F5-70). The potion, the service and the factors do not change. Draws only from `shop`. The price and
    /// the reroll count are the RunManager's (5.5-6).
    func reroll(_ offer: ShopOffer, _ run: inout RunState) throws -> ShopOffer {
        guard offer.kind == .peddler else { throw Error.rerollNotAllowed(offer.kind) }
        let order = try stageOrder(run)
        var work = run, next = offer
        let open = offer.dice.indices.filter { !offer.dice[$0].sold }
        let sold = Set(offer.dice.filter(\.sold).compactMap(\.die))
        let drawn = try drawDice(count: open.count, exclude: sold, floor: work.floor, &work)
        for (n, index) in open.enumerated() {
            next.dice[index] = n < drawn.count ? drawn[n] : ShopDieSlot(die: nil, basePrice: 0, sold: false)
        }
        for index in offer.gear.indices where !offer.gear[index].sold {
            next.gear[index] = try drawGear(offer.kind, floor: work.floor, stage: order, &work)
        }
        run = work
        return next
    }

    // MARK: Draws

    /// `count` stones of the die-drop pool (F5-42, F5-50, F5-56), none twice and none in `exclude`. A slot without a
    /// stone left lapses; since the exclusions only grow, the lapsed slots are always the last ones.
    private func drawDice(count: Int, exclude: Set<ContentID>, floor: Int, _ run: inout RunState) throws -> [ShopDieSlot] {
        let factory = DieDropFactory(database: database, balance: balance)
        let ids = try factory.options(floor: floor, pool: factory.pool(run.ruleset), &run, count: count, exclude: exclude,
                                      stream: Self.stream)
        return try ids.map { id in
            guard let def = database[id] else { throw ShopPricing.Error.noDiePrice(id) }
            return ShopDieSlot(die: id, basePrice: try ShopPricing.dieBasePrice(def), sold: false)
        }
    }

    private func drawGear(_ kind: ShopKind, floor: Int, stage: Int, _ run: inout RunState) throws -> ShopGearSlot {
        let gear = try GearFactory(database: database, balance: balance)
            .make(floor: floor, stage: stage, &run, minimumRarity: Self.minimumGearRarity(kind), stream: Self.stream)
        return ShopGearSlot(gear: gear, basePrice: try ShopPricing.gearBasePrice(gear.rarity, balance: balance), sold: false)
    }

    /// The order of the run's Stage, as the RewardGenerator reads it; an unknown or not ready Stage is an error before
    /// any draw.
    private func stageOrder(_ run: RunState) throws -> Int {
        guard let stage = database[run.stageID], stage.isReady, let order = stage.stageData?.order else {
            throw Error.unknownStage(run.stageID)
        }
        return order
    }
}
