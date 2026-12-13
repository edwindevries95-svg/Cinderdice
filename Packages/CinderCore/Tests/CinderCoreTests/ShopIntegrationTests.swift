import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.5-7: the shops in whole runs (integration and regression, F5-59..F5-65, F5-76, F5-77). Whole runs from
/// `beginRun` to the end of the run (since step 5.9 the boss fight, or an earlier defeat) with four shop strategies, audited after every step by an audit of its own
/// (B2): prices are recomputed with an independent integer formula from the raw saved factors and the raw balance
/// values (not with `ShopPricing`), and every shop step is checked on the state before and after (gold, dice, gear,
/// potion charges, engravings, slots, k, r, every RNG stream), not on the events alone. INT-SHOP-01..05. Everything is
/// written in temporary directories only.
final class ShopIntegrationTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-shop-int-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func json(_ run: RunState) throws -> String { try JSONValue.encode(run).canonicalString() }

    // MARK: Strategies (B1)

    /// How a bot plays a shop; outside a shop `leave`, `buyer` and `reroller` take the first legal action and `mixed`
    /// spreads over the legal actions. Deterministic: the choice depends only on the legal actions, the visit and the
    /// step number.
    enum Strategy: String, CaseIterable {
        /// Leaves every shop at once.
        case leave
        /// Buys the first legal purchase (dice, gear, potion, engraving, in the order of `legalActions()`) until only
        /// leaving (and a reroll) is left, then leaves.
        case buyer
        /// At the Peddler first rerolls while that is legal, at most 2 times per visit; then as `buyer`.
        case reroller
        /// A fixed spread over the legal actions from the step number (also outside the shop).
        case mixed
        /// Step 5.6-5 (user decision, option 1): buys the potion as soon as it is legal, otherwise exactly as `buyer`.
        /// Only in INT-SHOP-01, so that `buyPotion` is covered without depending on one chance moment; it is not in
        /// `allCases`, so every other test plays the same four strategies as before.
        case potionFirst

        /// The four strategies of step 5.5-7; `potionFirst` is added by INT-SHOP-01 alone.
        static let allCases: [Strategy] = [.leave, .buyer, .reroller, .mixed]

        func pick(_ legal: [GameAction], _ run: RunState, step: Int) -> GameAction? {
            guard !legal.isEmpty else { return nil }
            if self == .mixed { return legal[(step &* 7 &+ step / 3) % legal.count] }
            guard run.phase == .shop, let shop = run.pendingShop else { return legal[0] }
            func firstPurchase() -> GameAction {
                legal.first { if case .rerollShop = $0 { return false }; return $0 != .leaveShop } ?? .leaveShop
            }
            switch self {
            case .leave: return .leaveShop
            case .buyer: return firstPurchase()
            case .reroller: return legal.contains(.rerollShop) && shop.rerolls < 2 ? .rerollShop : firstPurchase()
            case .potionFirst: return legal.contains(.buyPotion) ? .buyPotion : firstPurchase()
            case .mixed: preconditionFailure()
            }
        }
    }

    func newRun(seed: UInt64, shiftShop: Int = 0) throws -> RunManager {
        var run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        if shiftShop > 0 { run.rng.with(.shop) { rng in for _ in 0..<shiftShop { _ = rng.next() } } }
        return try RunManager(run: run, database: db, balance: balance)
    }

    // MARK: The independent price formula

    /// round(base × market × (1 + inflation × k)) with base = baseNumerator / baseDenominator and the factors in
    /// thousandths: numerator = baseNumerator × marketMilli × (1000 + inflationMilli × k), denominator =
    /// baseDenominator × 10⁶, rounded half up (all prices are positive). Plain `Int` arithmetic, no reduction, no
    /// `ExactPrice`: written for this audit, not taken from `ShopPricing`.
    static func price(_ baseNumerator: Int, _ baseDenominator: Int = 1, k: Int, _ f: ShopPriceFactors) -> Int {
        let numerator = baseNumerator * f.marketMilli * (1000 + f.inflationMilli * k)
        let denominator = baseDenominator * 1_000_000
        return (2 * numerator + denominator) / (2 * denominator)
    }

    /// The engraving price for a die with `n` engravings: engravingBase × (growth/1000)^n, then as `price`.
    static func engravingPrice(n: Int, k: Int, _ f: ShopPriceFactors) -> Int {
        var numerator = f.engravingBase, denominator = 1
        for _ in 0..<n { numerator *= f.engravingGrowthMilli; denominator *= 1000 }
        return price(numerator, denominator, k: k, f)
    }

    /// A balance fraction in thousandths, read here without `Milli`.
    static func thousandths(_ x: Double) -> Int { Int((x * 1000).rounded()) }

    // MARK: The audit

    /// What whole runs did in the shops.
    struct Tally {
        var visits: [ShopKind: Int] = [:]
        var peddlerFloors: Set<Int> = []
        var actions: [String: Int] = [:]
        /// Purchases per kind that cost exactly the expected price, and purchases per kind that cost nothing (must stay 0).
        var paid: [String: Int] = [:]
        var free: [String: Int] = [:]
        var goldPerKind: [String: Int] = [:]
        var spent = 0
        var earned = 0
        var rerolls = 0
        /// Step 5.6-5: gold that left in phase `event` (an option's cost or the Thief, `EventGold`); not shop gold.
        var eventSpent = 0
        /// Step 5.6-6: the stolen gold that won Thief fights gave back (neither earned nor spent).
        var eventReturned = 0

        mutating func merge(_ o: Tally) {
            visits.merge(o.visits, uniquingKeysWith: +); peddlerFloors.formUnion(o.peddlerFloors)
            actions.merge(o.actions, uniquingKeysWith: +); paid.merge(o.paid, uniquingKeysWith: +)
            free.merge(o.free, uniquingKeysWith: +); goldPerKind.merge(o.goldPerKind, uniquingKeysWith: +)
            spent += o.spent; earned += o.earned; rerolls += o.rerolls; eventSpent += o.eventSpent; eventReturned += o.eventReturned
        }
    }

    struct Played {
        var events: [RunEvent] = []
        var actions: [GameAction] = []
        var run: RunState
        var tally = Tally()
    }

    static func name(_ action: GameAction) -> String { "\(action)".components(separatedBy: "(").first! }

    /// Audits one step (INT-SHOP-01): a shop step on the state before and after; any other step spends nothing and
    /// draws from `shop` only when it opens a visit, which happens exactly on the active Smous and the Night Market.
    func audit(_ action: GameAction, before: RunState, after: RunState, events: [RunEvent], legal: [GameAction],
               _ t: inout Tally, _ label: String) {
        let goldDelta = after.hero.gold - before.hero.gold
        let earnedDelta = after.stats.goldEarned - before.stats.goldEarned
        XCTAssertGreaterThanOrEqual(earnedDelta, 0, label)
        t.earned += earnedDelta
        func otherStreamsUnchanged(_ what: String) {
            for stream in RNGStream.allCases where stream != .shop {
                XCTAssertEqual(after.rng.state(of: stream), before.rng.state(of: stream), "\(label): \(what) draws no \(stream)")
            }
        }

        if before.phase == .shop, let shop = before.pendingShop {
            let f = shop.factors
            XCTAssertEqual(earnedDelta, 0, "\(label): spending is never earned gold")
            XCTAssertEqual(legal.last, .leaveShop, label)
            // Legality from the independent prices: no legal purchase costs more than the gold; every unsold gear piece
            // the hero can pay is legal (gear has no other condition).
            for a in legal {
                switch a {
                case .buyDie(let i): XCTAssertLessThanOrEqual(Self.price(shop.dice[i].basePrice, k: shop.purchases, f), before.hero.gold, label)
                case .buyGear(let i): XCTAssertLessThanOrEqual(Self.price(shop.gear[i].basePrice, k: shop.purchases, f), before.hero.gold, label)
                case .buyPotion: XCTAssertLessThanOrEqual(Self.price(f.potionPrice, k: shop.purchases, f), before.hero.gold, label)
                case .rerollShop: XCTAssertLessThanOrEqual(f.rerollBase + f.rerollStep * shop.rerolls, before.hero.gold, label)
                default: break
                }
            }
            for (i, slot) in shop.gear.enumerated() where !slot.sold && Self.price(slot.basePrice, k: shop.purchases, f) <= before.hero.gold {
                XCTAssertTrue(legal.contains(.buyGear(index: i)), "\(label): gear \(i) is payable")
            }

            let next = after.pendingShop
            var expected: Int?
            switch action {
            case .buyDie(let i):
                let slot = shop.dice[i]
                expected = Self.price(slot.basePrice, k: shop.purchases, f)
                XCTAssertEqual(after.hero.dice.count, before.hero.dice.count + 1, label)
                let die = after.hero.dice.first { $0.iid == DieIID(before.nextDieIID) }
                XCTAssertEqual(die?.defID, slot.die, label)
                XCTAssertEqual(die?.origin, .run, label)
                XCTAssertEqual(next?.dice[i].sold, true, label)
            case .buyGear(let i):
                let slot = shop.gear[i]
                expected = Self.price(slot.basePrice, k: shop.purchases, f)
                let gearSlot = db[slot.gear.defID]?.gearBaseData?.slot
                XCTAssertNotNil(gearSlot, label)
                if let gearSlot { XCTAssertEqual(after.hero.gear[gearSlot.rawValue], slot.gear, "\(label): equipped at once") }
                XCTAssertEqual(next?.gear[i].sold, true, label)
            case .buyPotion:
                expected = Self.price(f.potionPrice, k: shop.purchases, f)
                XCTAssertEqual(shop.kind, .peddler, label)
                XCTAssertFalse(shop.potionSold, label)
                XCTAssertLessThan(before.hero.potionCharges, before.hero.potionCapacity, label)
                XCTAssertEqual(after.hero.potionCharges, before.hero.potionCharges + 1, label)
                XCTAssertEqual(next?.potionSold, true, label)
            case .buyEngraving(let iid, let face):
                let old = before.hero.dice.first { $0.iid == iid }, new = after.hero.dice.first { $0.iid == iid }
                let n = old?.engravings.reduce(0, +) ?? -1
                expected = Self.engravingPrice(n: n, k: shop.purchases, f)
                var plusOne = old?.engravings ?? []
                if plusOne.indices.contains(face) { plusOne[face] += 1 }
                XCTAssertEqual(new?.engravings, plusOne, label)
                XCTAssertLessThan(n, 3, label)
            case .rerollShop:
                let cost = f.rerollBase + f.rerollStep * shop.rerolls
                XCTAssertEqual(goldDelta, -cost, "\(label): reroll price")
                XCTAssertGreaterThan(cost, 0, label)
                XCTAssertEqual(shop.kind, .peddler, label)
                XCTAssertTrue(shop.dice.contains { !$0.sold } || shop.gear.contains { !$0.sold }, "\(label): something to reroll")
                XCTAssertEqual(next?.rerolls, shop.rerolls + 1, label)
                XCTAssertEqual(next?.purchases, shop.purchases, "\(label): a reroll is no purchase")
                for (i, slot) in shop.dice.enumerated() where slot.sold { XCTAssertEqual(next?.dice[i], slot, "\(label): sold die stays") }
                for (i, slot) in shop.gear.enumerated() where slot.sold { XCTAssertEqual(next?.gear[i], slot, "\(label): sold gear stays") }
                XCTAssertEqual(next?.potionSold, shop.potionSold, label)
                XCTAssertEqual(next?.factors, shop.factors, label)
                XCTAssertNotEqual(after.rng.state(of: .shop), before.rng.state(of: .shop), "\(label): a reroll draws from shop")
                otherStreamsUnchanged("a reroll")
                t.spent += cost
                t.rerolls += 1
            case .leaveShop:
                XCTAssertEqual(goldDelta, 0, "\(label): leaving is free")
                XCTAssertEqual(after.phase, .awaitingRoll, label)
                XCTAssertNil(after.pendingShop, label)
            default:
                XCTFail("\(label): \(action) in phase shop")
            }
            if let expected {
                // Paid and free purchases are counted apart (condition 2): a purchase must cost exactly its price.
                let kind = Self.name(action)
                XCTAssertGreaterThan(expected, 0, label)
                XCTAssertEqual(goldDelta, -expected, "\(label): \(kind) costs exactly its price")
                if goldDelta == -expected { t.paid[kind, default: 0] += 1 }
                if goldDelta == 0 { t.free[kind, default: 0] += 1 }
                t.goldPerKind[kind, default: 0] -= goldDelta
                t.spent -= goldDelta
                XCTAssertEqual(next?.purchases, shop.purchases + 1, "\(label): k + 1")
                XCTAssertEqual(next?.rerolls, shop.rerolls, label)
            }
            if action != .rerollShop { XCTAssertEqual(after.rng, before.rng, "\(label): \(action) draws nothing") }
            t.actions[Self.name(action), default: 0] += 1
        } else {
            // Outside a shop no shop gold is spent: every gold change is earned gold, except in phase `event` the
            // option's cost and what the Thief takes (step 5.6-5, `EventGold` from the content), and the stolen gold a
            // won Thief fight gives back at `finishCombat` (step 5.6-6), which is neither earned nor spent.
            let eventGold = EventGold(action, before: before, database: db)
            if before.phase != .event && before.combat?.encounter != .thief { XCTAssertEqual(eventGold, EventGold(), label) }
            if action.isEventChoice { XCTAssertEqual(earnedDelta, eventGold.earned, "\(label): event gold earned") }
            XCTAssertGreaterThanOrEqual(earnedDelta, eventGold.earned, "\(label): the Thief's bonus is earned")
            // Step 5.7 block 2 (F5-106 E-1): the bet of Eenentwintig is spent, the bet that comes back is returned and
            // only the profit (or the consolation gold) is earned. Counted with the event gold in the tally.
            let crypt = TwentyOneGold(action, before: before, events: events, database: db)
            if before.phase != .minigame { XCTAssertEqual(crypt, TwentyOneGold(), label) }
            if case .twentyOne = action { XCTAssertEqual(earnedDelta, crypt.earned, "\(label): Eenentwintig gold earned") }
            XCTAssertEqual(goldDelta, earnedDelta - eventGold.spent - crypt.spent + eventGold.returned + crypt.returned,
                           "\(label): \(action) spends no shop gold")
            t.eventSpent += eventGold.spent + crypt.spent
            t.eventReturned += eventGold.returned + crypt.returned
            let opened = events.compactMap { e -> PendingShop? in if case .shopOpened(let s) = e { return s }; return nil }
            let reached = events.compactMap { e -> (Int, ContentID)? in if case .tileReached(let i, let id) = e { return (i, id) }; return nil }
            XCTAssertLessThanOrEqual(opened.count, 1, label)
            // Which landing must open which shop, from the tile and the floor alone (F5-02: 3, 6, 9; F5-67).
            var mustOpen: ShopKind?
            if let (_, tile) = reached.last {
                if tile == "tile.night_market" { mustOpen = .nightMarket }
                if tile == "tile.shop" && [3, 6, 9].contains(after.floor) { mustOpen = .peddler }
            }
            XCTAssertEqual(opened.first?.kind, mustOpen, "\(label): floor \(after.floor), \(reached.map(\.1))")
            if let shop = opened.first {
                XCTAssertEqual(after.phase, .shop, label)
                XCTAssertEqual(after.pendingShop, shop, label)
                XCTAssertEqual(after.board.position, shop.tile, label)
                XCTAssertEqual(reached.last?.0, shop.tile, label)
                XCTAssertNotEqual(after.rng.state(of: .shop), before.rng.state(of: .shop), "\(label): opening draws from shop")
                for stream in [RNGStream.movement, .combat, .rewards, .events, .minigame] {
                    XCTAssertEqual(after.rng.state(of: stream), before.rng.state(of: stream), "\(label): opening draws no \(stream)")
                }
                // The new visit, against the raw balance (not `ShopPricing.factors`).
                let e = balance.economy
                XCTAssertEqual([shop.purchases, shop.rerolls], [0, 0], label)
                XCTAssertFalse(shop.potionSold || shop.dice.contains(where: \.sold) || shop.gear.contains(where: \.sold), label)
                XCTAssertEqual(shop.potion, shop.kind == .peddler, label)
                XCTAssertEqual(shop.dice.count, shop.kind == .peddler ? 2 : 3, label)
                XCTAssertEqual(shop.gear.count, 3, label)
                XCTAssertEqual(shop.factors.marketMilli, shop.kind == .peddler ? 1000 : Self.thousandths(e.nightMarketMult), label)
                XCTAssertEqual(shop.factors.inflationMilli, Self.thousandths(e.inflationPerPurchase), label)
                XCTAssertEqual(shop.factors.engravingGrowthMilli, Self.thousandths(e.engravingGrowth), label)
                XCTAssertEqual([shop.factors.engravingBase, shop.factors.potionPrice, shop.factors.rerollBase, shop.factors.rerollStep],
                               [e.engravingBase, e.potionChargePrice, e.shopRerollBase, e.shopRerollStep], label)
                for slot in shop.dice where slot.die != nil {
                    XCTAssertEqual(slot.basePrice, db[slot.die!]?.balance["price"]?.intValue, "\(label): catalog price")
                }
                let order: [Rarity] = [.common, .uncommon, .rare, .legendary]
                for slot in shop.gear {
                    XCTAssertNotEqual(slot.gear.rarity, .legendary, label)
                    if shop.kind == .nightMarket { XCTAssertNotEqual(slot.gear.rarity, .common, "\(label): uncommon+") }
                    XCTAssertEqual(slot.basePrice, e.gearPrice[order.firstIndex(of: slot.gear.rarity)!], label)
                }
                t.visits[shop.kind, default: 0] += 1
                if shop.kind == .peddler { t.peddlerFloors.insert(after.floor) }
            } else {
                XCTAssertEqual(after.rng.state(of: .shop), before.rng.state(of: .shop), "\(label): \(action) draws nothing from shop")
            }
        }
        XCTAssertEqual(after.phase == .shop, after.pendingShop != nil, label)
        XCTAssertEqual(after.invariantViolations() + after.contentViolations(database: db, balance: balance), [], label)
    }

    /// Plays a whole run with `strategy`, audited after every step.
    func play(_ m: inout RunManager, _ strategy: Strategy, label: String, maxSteps: Int = 6000) throws -> Played {
        var p = Played(run: m.run)
        let startGold = m.run.hero.gold
        var step = 0
        while step < maxSteps, case let legal = m.legalActions(), let action = strategy.pick(legal, m.run, step: step) {
            let before = m.run
            let events = try m.apply(action)
            audit(action, before: before, after: m.run, events: events, legal: legal, &p.tally, "\(label) step \(step) \(action)")
            p.events += events
            p.actions.append(action)
            step += 1
        }
        XCTAssertLessThan(step, maxSteps, "\(label): the run ends")
        XCTAssertEqual(m.legalActions(), [], label)
        // Gold over the whole run: start + earned − spent (spent from the independent prices) + returned (Thief).
        XCTAssertEqual(m.run.hero.gold, startGold + p.tally.earned - p.tally.spent - p.tally.eventSpent + p.tally.eventReturned,
                       "\(label): gold = start + earned − spent (shop and event) + returned")
        XCTAssertEqual(m.run.stats.goldEarned - p.run.stats.goldEarned, p.tally.earned, label)
        p.run = m.run
        return p
    }

    // MARK: INT-SHOP-01

    /// Whole runs, 33 seeds × 5 strategies (the four of 5.5-7 and, since 5.6-5, `potionFirst`), audited after every
    /// step: every step passes; the Smous opened only on 3, 6 and 9; both kinds were visited; every action was played;
    /// every kind of purchase was paid exactly its price and none was free. Step 5.7 extended the seeds from
    /// 0x55_7001…0x55_700C to …0x55_7013 (the minigames changed the runs; 0x55_7013 is the first seed again with a
    /// bought potion); F5-138 extended them to …0x55_7017 (HP 48/54 and the larger blessing pool of F5-134/F5-136
    /// changed the runs; 0x55_7017 is the first seed again with a bought potion); Fase 6 (F6-4, with the user's
    /// permission) extended them to …0x55_7021 (group fights and the four new enemies changed the runs; 0x55_7021 is the
    /// first seed again with a bought potion); no seed or strategy was replaced.
    func test_INT_SHOP_01_wholeRunsPassTheAuditAfterEveryStep() throws {
        var total = Tally()
        var lastPoort = 0, runs = 0   // lastPoort: runs that reached the boss fight (step 5.9)
        for strategy in Strategy.allCases + [.potionFirst] {
            for seed in UInt64(0x55_7001)...UInt64(0x55_7021) {
                var m = try newRun(seed: seed)
                let p = try play(&m, strategy, label: "\(strategy) seed \(seed)")
                // Step 5.9: every run ends; one that cleared every floor fought the boss (a victory only there).
                XCTAssertTrue(p.run.isEnded, "\(strategy) seed \(seed)")
                if p.run.stats.floorsCleared == balance.structure.floorsPerStage { lastPoort += 1 } else {
                    XCTAssertEqual(p.run.phase, .defeat, "\(strategy) seed \(seed)")
                }
                if strategy == .leave {
                    XCTAssertEqual(p.tally.spent, 0, "leave spends nothing")
                    XCTAssertEqual(Set(p.tally.actions.keys).subtracting(["leaveShop"]), [], "leave only leaves")
                }
                total.merge(p.tally)
                runs += 1
            }
        }
        print("INT-SHOP-01: \(runs) runs, \(lastPoort) reached the boss; visits \(total.visits.sorted { $0.key.rawValue < $1.key.rawValue }); "
              + "Smous on floors \(total.peddlerFloors.sorted()); actions \(total.actions.sorted { $0.key < $1.key }); "
              + "paid \(total.paid.sorted { $0.key < $1.key }), free \(total.free.sorted { $0.key < $1.key }); "
              + "gold per kind \(total.goldPerKind.sorted { $0.key < $1.key }); \(total.spent) spent, \(total.earned) earned")
        XCTAssertGreaterThan(lastPoort, 0)
        XCTAssertGreaterThan(total.visits[.peddler] ?? 0, 0)
        XCTAssertGreaterThan(total.visits[.nightMarket] ?? 0, 0)
        XCTAssertTrue(total.peddlerFloors.isSubset(of: [3, 6, 9]))
        for action in ["buyDie", "buyGear", "buyPotion", "buyEngraving", "rerollShop", "leaveShop"] {
            XCTAssertGreaterThan(total.actions[action] ?? 0, 0, "\(action) was played")
        }
        for kind in ["buyDie", "buyGear", "buyPotion", "buyEngraving"] {
            XCTAssertEqual(total.paid[kind], total.actions[kind], "every \(kind) was paid exactly")
            XCTAssertEqual(total.free[kind] ?? 0, 0, "no \(kind) was free")
            XCTAssertGreaterThan(total.goldPerKind[kind] ?? 0, 0, "gold was spent on \(kind)")
        }
    }

    // MARK: INT-SHOP-02

    /// Every strategy, saved and resumed (fresh SaveManager, freshly loaded content and balance) after every step, also
    /// in the middle of a visit, gives the same events and the byte-identical run as playing straight through.
    func test_INT_SHOP_02_straightEqualsSavedAndResumedAfterEveryStep() throws {
        var shopSaves = 0
        let freshDB = try PackLoader.load(profile: .expanded).database, freshBalance = try BalanceConfig.load(profile: .expanded)
        for strategy in Strategy.allCases {
            for seed in [UInt64(0x55_7101), 0x55_7102] {
                var straightManager = try newRun(seed: seed)
                let straight = try play(&straightManager, strategy, label: "\(strategy) seed \(seed) straight")
                let sub = "\(strategy)-\(seed)"
                var m = try newRun(seed: seed)
                var events: [RunEvent] = []
                var step = 0
                while case let legal = m.legalActions(), let action = strategy.pick(legal, m.run, step: step) {
                    XCTAssertEqual(action, straight.actions[step], "\(strategy) seed \(seed) step \(step)")
                    events += try m.apply(action, savingTo: manager(sub))
                    let (resumed, notes) = try XCTUnwrap(try RunManager.resume(
                        from: SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test"),
                        database: freshDB, balance: freshBalance))
                    XCTAssertEqual(notes, [])
                    XCTAssertEqual(try json(resumed.run), try json(m.run), "\(strategy) seed \(seed) step \(step)")
                    XCTAssertEqual(resumed.legalActions(), m.legalActions())
                    if m.run.phase == .shop { shopSaves += 1 }
                    m = resumed
                    step += 1
                }
                XCTAssertEqual(events, straight.events, "\(strategy) seed \(seed)")
                XCTAssertEqual(try json(m.run), try json(straight.run), "\(strategy) seed \(seed)")
            }
        }
        print("INT-SHOP-02: \(shopSaves) saves in phase shop")
        XCTAssertGreaterThan(shopSaves, 0, "the runs were saved and resumed in phase shop")
    }

    // MARK: INT-SHOP-03

    /// A crash while saving every shop step of two whole runs (opening a visit, every purchase, every reroll, leaving),
    /// rotating over the write steps. After the "death" the disk holds either the step before (not durable) or the step
    /// after (durable), never anything in between; a step that was not durable is applied once more, a durable step is
    /// not. At every crash the gold and the `shop` stream end exactly as after one application: no double payment and
    /// no double draw. Both runs end as the straight run. Since step 5.9 the last Poort leads to the boss and runs are
    /// shorter: the reroller plays seed 0x55_7203 (4 rerolls, 13 shop steps) instead of 0x55_7201 (one shop step, no
    /// reroll any more), chosen by playing the seeds 0x55_7201… with the user's permission (F5-128).
    func test_INT_SHOP_03_aCrashAtEveryShopStepNeverPaysOrDrawsTwice() throws {
        let writeSteps = SaveManager.WriteStep.allCases
        var crashes = 0, durable = 0, notDurable = 0
        var hit: [String: Int] = [:], kinds: [String: Int] = [:]
        for (seed, strategy) in [(UInt64(0x55_7203), Strategy.reroller), (0x55_7202, .mixed)] {
            var straightManager = try newRun(seed: seed)
            let straight = try play(&straightManager, strategy, label: "\(strategy) seed \(seed) straight")
            let sub = "crash-\(seed)"
            var m = try newRun(seed: seed)
            try m.persist(to: manager(sub))
            var step = 0
            while case let legal = m.legalActions(), let action = strategy.pick(legal, m.run, step: step) {
                var reference = m
                let referenceEvents = try reference.apply(action)
                let opens = referenceEvents.contains { if case .shopOpened = $0 { return true }; return false }
                guard m.run.phase == .shop || opens else {
                    _ = try m.apply(action, savingTo: manager(sub))
                    step += 1
                    continue
                }
                let label = "seed \(seed) step \(step) \(action)"
                let crashAt = writeSteps[crashes % writeSteps.count]
                var failing = manager(sub)
                failing.faultInjection = { if $0 == crashAt { throw CocoaError(.fileWriteUnknown) } }
                var lost = m
                XCTAssertThrowsError(try lost.apply(action, savingTo: failing), label) { XCTAssertNotNil($0 as? RunManager.SaveFailed) }
                XCTAssertEqual(lost.run, reference.run, "\(label): committed in memory once")
                crashes += 1
                hit["\(crashAt)", default: 0] += 1
                let kind = opens ? "open" : Self.name(action)
                kinds[kind.hasPrefix("buy") ? "purchase" : kind, default: 0] += 1

                // The process dies; what is on disk?
                var (resumed, _) = try XCTUnwrap(try RunManager.resume(from: manager(sub), database: db, balance: balance))
                let isBefore = resumed.run == m.run, isAfter = resumed.run == reference.run
                XCTAssertTrue(isBefore != isAfter, "\(label) \(crashAt): exactly the step before or after is on disk")
                if isBefore {
                    notDurable += 1
                    _ = try resumed.apply(action, savingTo: manager(sub))   // not durable: applied once now
                } else {
                    durable += 1
                    try resumed.persist(to: manager(sub))                   // durable: never applied again
                }
                // Exactly one application: the payment and the draw happened once.
                XCTAssertEqual(resumed.run.hero.gold, reference.run.hero.gold, "\(label) \(crashAt): paid once")
                XCTAssertEqual(resumed.run.rng.state(of: .shop), reference.run.rng.state(of: .shop), "\(label) \(crashAt): drawn once")
                XCTAssertEqual(resumed.run.pendingShop?.purchases, reference.run.pendingShop?.purchases, label)
                XCTAssertEqual(resumed.run, reference.run, "\(label) \(crashAt)")
                m = resumed
                step += 1
            }
            XCTAssertEqual(try json(m.run), try json(straight.run), "seed \(seed)")
        }
        print("INT-SHOP-03: \(crashes) crashes at shop steps (\(durable) durable, \(notDurable) not durable); "
              + "per write step \(hit.sorted { $0.key < $1.key }); per step \(kinds.sorted { $0.key < $1.key })")
        XCTAssertEqual(hit.count, writeSteps.count, "every write step was hit")
        XCTAssertGreaterThan(durable, 0)
        XCTAssertGreaterThan(notDurable, 0)
        for kind in ["open", "purchase", "rerollShop", "leaveShop"] { XCTAssertGreaterThan(kinds[kind] ?? 0, 0, "a crash at \(kind)") }
    }

    // MARK: INT-SHOP-04

    /// The same seed and strategy give byte-identical runs and events; another seed gives another run.
    func test_INT_SHOP_04_sameSeedSameRunOtherSeedOtherRun() throws {
        for strategy in Strategy.allCases {
            var a = try newRun(seed: 0x55_7301), b = try newRun(seed: 0x55_7301), c = try newRun(seed: 0x55_7302)
            let pa = try play(&a, strategy, label: "\(strategy) a"), pb = try play(&b, strategy, label: "\(strategy) b")
            let pc = try play(&c, strategy, label: "\(strategy) c")
            XCTAssertEqual(pa.events, pb.events, "\(strategy)")
            XCTAssertEqual(pa.actions, pb.actions, "\(strategy)")
            XCTAssertEqual(try json(pa.run), try json(pb.run), "\(strategy)")
            XCTAssertNotEqual(try json(pa.run), try json(pc.run), "\(strategy)")
        }
    }

    // MARK: INT-SHOP-05

    /// Stream independence: with every shop left at once, shifting only the stream `shop` before the run changes the
    /// offers and nothing else. The two runs are played in lockstep and after **every** step every other stream
    /// (board, movement, combat, rewards, events, minigame) is in the same state in both; the events are the same
    /// apart from the offers; at the end only the `shop` stream differs. Four runs.
    func test_INT_SHOP_05_theShopStreamFeedsNoOtherStream() throws {
        func withoutOffers(_ events: [RunEvent]) -> [RunEvent] {
            events.map { if case .shopOpened = $0 { return .shopLeft }; return $0 }   // the offer is replaced by a marker
        }
        var differentOffers = 0, visits = 0, stepsChecked = 0
        for seed in UInt64(0x55_7401)...UInt64(0x55_7404) {
            var a = try newRun(seed: seed), b = try newRun(seed: seed, shiftShop: 1000)
            XCTAssertNotEqual(a.run.rng.state(of: .shop), b.run.rng.state(of: .shop))
            var step = 0
            while case let legal = a.legalActions(), let action = Strategy.leave.pick(legal, a.run, step: step) {
                // In a shop the purchases differ with the offer; only leaving is played, and it is legal in both.
                if a.run.phase == .shop {
                    XCTAssertEqual(b.run.phase, .shop, "seed \(seed) step \(step)")
                    XCTAssertEqual(b.legalActions().last, .leaveShop, "seed \(seed) step \(step)")
                } else {
                    XCTAssertEqual(b.legalActions(), legal, "seed \(seed) step \(step)")
                }
                let ea = try a.apply(action), eb = try b.apply(action)
                XCTAssertEqual(withoutOffers(ea), withoutOffers(eb), "seed \(seed) step \(step)")
                if ea != eb { differentOffers += 1 }
                visits += ea.filter { if case .shopOpened = $0 { return true }; return false }.count
                for stream in RNGStream.allCases where stream != .shop {
                    XCTAssertEqual(a.run.rng.state(of: stream), b.run.rng.state(of: stream), "seed \(seed) step \(step): \(stream)")
                }
                XCTAssertEqual(a.run.hero, b.run.hero, "seed \(seed) step \(step)")
                stepsChecked += 1
                step += 1
            }
            XCTAssertEqual(b.legalActions(), [], "seed \(seed)")
            var ra = a.run
            ra.rng.with(.shop) { $0 = b.run.rng.state(of: .shop) }
            XCTAssertEqual(try json(ra), try json(b.run), "seed \(seed): only the shop stream differs")
            XCTAssertEqual(a.run.rng.state(of: .rewards), b.run.rng.state(of: .rewards), "seed \(seed): rewards bit-identical")
        }
        print("INT-SHOP-05: \(stepsChecked) steps compared, \(visits) visits, \(differentOffers) with another offer")
        XCTAssertGreaterThan(visits, 0)
        XCTAssertEqual(differentOffers, visits, "the shift changed every offer")
    }
}
