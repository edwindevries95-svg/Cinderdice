import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.5-6 (F5-59..F5-63, F5-67, F5-76): the shops in the run. Landing on the active Smous (floor 3, 6, 9) or
/// on the Night Market (every floor) opens a visit; in phase `shop` the RunManager buys dice, gear, the potion charge and
/// engravings, rerolls the Peddler and leaves, each as one committed and saved step. UT-SHOP-07..12 and DT-05 in the
/// run; regular movement, resuming and saved visits from step 5.5-4. Everything is written in temporary directories only.
final class ShopRunTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }
    let saveName = "active_run.json"

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-shop-run-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    // MARK: Helpers

    /// A run on `floor` with `gold`, in phase `movementPreview`, whose confirmed move lands on the tile of `kind`
    /// without passing de Poort. `prepare` changes the run before the move (e.g. its dice).
    func landing(_ kind: ShopKind, floor: Int, gold: Int = 2000, seed: UInt64 = 0x55_0601,
                 prepare: (inout RunState) throws -> Void = { _ in }) throws -> (m: RunManager, target: Int) {
        for s in seed..<(seed + 64) {
            var m = try RunManager(run: try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(s), ruleset: .expanded,
                                                              stage: "stage.gravefields", meta: .empty, database: db, balance: balance),
                                   database: db, balance: balance)
            _ = try m.apply(.beginRun)
            _ = try m.apply(.rollMovement)
            var r = m.run
            let target = try XCTUnwrap(r.board.tiles.firstIndex(of: kind.tile))
            let total = r.pendingMove!.roll.movementTotal
            guard total <= target else { continue }
            r.floor = floor
            r.hero.gold = gold
            r.board.position = target - total
            try prepare(&r)
            return (try RunManager(run: r, database: db, balance: balance), target)
        }
        throw XCTSkip("no seed lands on \(kind)")
    }

    /// A run in phase `shop` at `kind` on `floor`.
    func opened(_ kind: ShopKind, floor: Int = 3, gold: Int = 2000, seed: UInt64 = 0x55_0601,
                prepare: (inout RunState) throws -> Void = { _ in }) throws -> RunManager {
        var (m, _) = try landing(kind, floor: floor, gold: gold, seed: seed, prepare: prepare)
        _ = try m.apply(.confirmMovement)
        XCTAssertEqual(m.run.phase, .shop, "\(kind) floor \(floor)")
        return m
    }

    func violations(_ run: RunState) -> [String] { run.invariantViolations() + run.contentViolations(database: db, balance: balance) }

    /// The price of the formula of F5-61, computed independently of `ShopPricing` (inflation 10 %, the Night Market
    /// ×3/2; one rounding, half up for positive prices): base × m/2 × (10 + k)/10 with m = 2 or 3.
    static func expected(base: Int, k: Int, _ kind: ShopKind) -> Int {
        let m = kind == .nightMarket ? 3 : 2
        let numerator = base * m * (10 + k), denominator = 20
        return (2 * numerator + denominator) / (2 * denominator)
    }

    /// The engraving price: 30 × (3/2)^n × m/2 × (10 + k)/10, one rounding.
    static func expectedEngraving(n: Int, k: Int, _ kind: ShopKind) -> Int {
        let m = kind == .nightMarket ? 3 : 2
        var power3 = 1, power2 = 1
        for _ in 0..<n { power3 *= 3; power2 *= 2 }
        let numerator = 30 * power3 * m * (10 + k), denominator = 20 * power2
        return (2 * numerator + denominator) / (2 * denominator)
    }

    /// The legal actions of a visit, computed from the rules of F5-60..F5-62 and F5-76 (prices by `expected`).
    func expectedActions(_ run: RunState) throws -> [GameAction] {
        let shop = try XCTUnwrap(run.pendingShop)
        let gold = run.hero.gold, k = shop.purchases
        var out: [GameAction] = []
        for (i, slot) in shop.dice.enumerated() where slot.die != nil && !slot.sold && Self.expected(base: slot.basePrice, k: k, shop.kind) <= gold {
            var copy = run
            if (try? DiceLoadout(database: db, balance: balance).acquire(slot.die!, in: &copy)) != nil { out.append(.buyDie(index: i)) }
        }
        for (i, slot) in shop.gear.enumerated() where !slot.sold && Self.expected(base: slot.basePrice, k: k, shop.kind) <= gold {
            out.append(.buyGear(index: i))
        }
        if shop.kind == .peddler && !shop.potionSold && run.hero.potionCharges < run.hero.potionCapacity
            && Self.expected(base: 35, k: k, shop.kind) <= gold { out.append(.buyPotion) }
        for die in run.hero.dice.sorted(by: { $0.iid < $1.iid }) {
            let resolved = try ResolvedDie(die, database: db)
            guard resolved.data.isEngravable, resolved.totalEngravings < 3,
                  Self.expectedEngraving(n: resolved.totalEngravings, k: k, shop.kind) <= gold else { continue }
            for face in 0..<6 where resolved.rawValue(face) < 9 { out.append(.buyEngraving(die: die.iid, face: face)) }
        }
        let anythingLeft = shop.dice.contains { !$0.sold } || shop.gear.contains { !$0.sold }
        if shop.kind == .peddler && anythingLeft && 10 + 5 * shop.rerolls <= gold { out.append(.rerollShop) }
        return out + [.leaveShop]
    }

    func assertIllegal(_ m: RunManager, _ action: GameAction, _ label: String = "", file: StaticString = #filePath, line: UInt = #line) {
        var copy = m
        XCTAssertThrowsError(try copy.apply(action), "\(action) \(label)", file: file, line: line) {
            XCTAssertEqual($0 as? RunManager.Error, .illegalAction(action, phase: m.run.phase), file: file, line: line)
        }
        XCTAssertEqual(copy.run, m.run, "\(action) \(label): nothing changed", file: file, line: line)
    }

    // MARK: UT-SHOP-07 — which landing opens a shop

    /// The Smous opens on exactly the floors 3, 6 and 9 and works as the Stille Weg on every other floor; the Night
    /// Market opens on every floor (F5-02, F5-67). The visit is the ShopGenerator's offer, drawn from `shop` only, with
    /// nothing sold and k = r = 0; every other stream is unchanged.
    func test_UT_SHOP_07_landingOpensTheActiveSmousAndTheNightMarket() throws {
        var opened: [ShopKind: [Int]] = [:]
        for kind in ShopKind.allCases {
            for floor in 1...balance.structure.floorsPerStage {
                var (m, target) = try landing(kind, floor: floor)
                let before = m.run
                let events = try m.apply(.confirmMovement)
                if kind == .nightMarket || floor % 3 == 0 {
                    var replay = before
                    replay.board.position = target; replay.pendingMove = nil; replay.phase = .awaitingRoll; replay.turn += 1
                    let offer = try ShopGenerator(database: db, balance: balance).open(kind, &replay)
                    let shop = PendingShop(offer: offer, tile: target)
                    replay.pendingShop = shop
                    replay.phase = .shop
                    XCTAssertEqual(events.suffix(2), [.tileReached(index: target, tile: kind.tile), .shopOpened(shop)], "\(kind) \(floor)")
                    XCTAssertEqual(m.run, replay, "\(kind) \(floor): the move and the offer, nothing else")
                    XCTAssertEqual([shop.purchases, shop.rerolls], [0, 0])
                    XCTAssertFalse(shop.potionSold || shop.dice.contains(where: \.sold) || shop.gear.contains(where: \.sold))
                    XCTAssertNotEqual(m.run.rng.state(of: .shop), before.rng.state(of: .shop))
                    for stream in RNGStream.allCases where stream != .shop {
                        XCTAssertEqual(m.run.rng.state(of: stream), before.rng.state(of: stream), "\(kind) \(floor): \(stream)")
                    }
                    XCTAssertEqual(m.legalActions().last, .leaveShop)
                    opened[kind, default: []].append(floor)
                } else {
                    XCTAssertEqual(events.last, .tileReached(index: target, tile: kind.tile), "\(kind) \(floor)")
                    XCTAssertNil(m.run.pendingShop)
                    XCTAssertEqual(m.run.rng, before.rng, "\(kind) \(floor): the Stille Weg draws nothing")
                    XCTAssertEqual(m.legalActions(), [.rollMovement])
                }
                XCTAssertEqual(violations(m.run), [])
            }
        }
        XCTAssertEqual(opened[.peddler], [3, 6, 9])
        XCTAssertEqual(opened[.nightMarket], Array(1...balance.structure.floorsPerStage))
    }

    /// Passing a shop tile opens nothing (F5-59): a move that ends one tile further never opens the shop and never
    /// draws from `shop`.
    func test_UT_SHOP_07_passingAShopOpensNothing() throws {
        var checked = 0
        for kind in ShopKind.allCases {
            var (m, target) = try landing(kind, floor: 3)
            var r = m.run
            guard r.pendingMove!.roll.movementTotal >= 2, target + 1 < r.board.tiles.count,
                  ![TileRules.gate, ShopKind.peddler.tile, ShopKind.nightMarket.tile].contains(r.board.tiles[target + 1]) else { continue }
            r.board.position += 1   // the same roll now ends one tile past the shop
            m = try RunManager(run: r, database: db, balance: balance)
            let events = try m.apply(.confirmMovement)
            XCTAssertTrue(events.contains(.movement(.passed(index: target))), "\(kind): \(events)")
            XCTAssertFalse(events.contains { if case .shopOpened = $0 { return true }; return false }, "\(kind)")
            XCTAssertNil(m.run.pendingShop)
            XCTAssertNotEqual(m.run.phase, .shop)
            XCTAssertEqual(m.run.rng.state(of: .shop), r.rng.state(of: .shop), "\(kind): passing draws nothing from shop")
            checked += 1
        }
        XCTAssertEqual(checked, 2)
    }

    /// Every landing is a new visit (F5-59): after leaving, landing on the Night Market again draws a new offer from
    /// the current `shop` stream, with k = r = 0 and nothing sold; the first price is the k = 0 price again.
    func test_UT_SHOP_07_everyLandingIsANewVisit() throws {
        var m = try opened(.nightMarket, floor: 2)
        let first = try XCTUnwrap(m.run.pendingShop)
        _ = try m.apply(.buyGear(index: 0))
        XCTAssertEqual(m.run.pendingShop?.purchases, 1)
        _ = try m.apply(.leaveShop)
        _ = try m.apply(.rollMovement)
        var r = m.run
        let total = r.pendingMove!.roll.movementTotal
        r.board.position = (first.tile - total + r.board.tiles.count) % r.board.tiles.count
        r.hero.gold = 2000
        m = try RunManager(run: r, database: db, balance: balance)
        let before = m.run
        let events = try m.apply(.confirmMovement)
        let second = try XCTUnwrap(m.run.pendingShop)
        XCTAssertEqual(events.last, .shopOpened(second))
        XCTAssertEqual([second.purchases, second.rerolls], [0, 0])
        XCTAssertFalse(second.gear.contains(where: \.sold) || second.dice.contains(where: \.sold))
        XCTAssertNotEqual(second.gear, first.gear, "a new offer")
        XCTAssertNotEqual(m.run.rng.state(of: .shop), before.rng.state(of: .shop))
        let gold = m.run.hero.gold
        let paid = try m.apply(.buyGear(index: 0))
        let slot = try XCTUnwrap(db[second.gear[0].gear.defID]?.gearBaseData?.slot)
        XCTAssertEqual(paid, [.gearPurchased(slot: slot, gear: second.gear[0].gear, replaced: before.hero.gear[slot.rawValue],
                                             price: Self.expected(base: second.gear[0].basePrice, k: 0, .nightMarket))])
        XCTAssertEqual(m.run.hero.gold, gold - Self.expected(base: second.gear[0].basePrice, k: 0, .nightMarket))
    }

    // MARK: UT-SHOP-08 — legal actions

    /// The legal actions follow the rules of F5-60..F5-62 and F5-76, for both kinds, several seeds and amounts of
    /// gold (none, a little, plenty); leaving is always legal and last; every other shop action throws and changes
    /// nothing.
    func test_UT_SHOP_08_legalActionsFollowTheRules() throws {
        var seen: Set<String> = []
        for kind in ShopKind.allCases {
            for seed: UInt64 in [0x55_0601, 0x55_0611, 0x55_0621] {
                for gold in [0, 9, 10, 30, 45, 80, 2000] {
                    // One seed with room for a potion charge (a new hero starts with full charges).
                    let m = try opened(kind, gold: gold, seed: seed) { if seed == 0x55_0611 { $0.hero.potionCharges = 0 } }
                    let legal = m.legalActions()
                    XCTAssertEqual(legal, try expectedActions(m.run), "\(kind) seed \(seed) gold \(gold)")
                    XCTAssertEqual(legal.last, .leaveShop)
                    if gold == 0 { XCTAssertEqual(legal, [.leaveShop], "\(kind): no gold, only leaving") }
                    for action in legal { seen.insert("\(action)".components(separatedBy: "(").first!) }
                    let die = m.run.hero.dice[0].iid
                    let probes: [GameAction] = [.buyDie(index: 0), .buyDie(index: 2), .buyDie(index: 3), .buyGear(index: 0), .buyGear(index: 3),
                                                .buyPotion, .buyEngraving(die: die, face: 0), .buyEngraving(die: DieIID(999), face: 0),
                                                .buyEngraving(die: die, face: 6), .rerollShop, .rollMovement, .confirmMovement,
                                                .equipGear, .skipChoice, .finishCombat]
                    for action in probes where !legal.contains(action) { assertIllegal(m, action, "\(kind) \(gold)") }
                }
            }
        }
        XCTAssertEqual(seen, ["buyDie", "buyGear", "buyPotion", "buyEngraving", "rerollShop", "leaveShop"])
    }

    /// The exact limit of the gold: an item is legal with exactly its price and not with one gold less.
    func test_UT_SHOP_08_exactlyThePriceIsEnough() throws {
        for kind in ShopKind.allCases {
            let probe = try opened(kind)
            let shop = try XCTUnwrap(probe.run.pendingShop)
            let price = Self.expected(base: shop.gear[0].basePrice, k: 0, kind)
            XCTAssertTrue(try opened(kind, gold: price).legalActions().contains(.buyGear(index: 0)), "\(kind)")
            let short = try opened(kind, gold: price - 1)
            XCTAssertFalse(short.legalActions().contains(.buyGear(index: 0)), "\(kind)")
            assertIllegal(short, .buyGear(index: 0))
            if kind == .peddler {
                XCTAssertTrue(try opened(kind, gold: 10).legalActions().contains(.rerollShop))
                XCTAssertFalse(try opened(kind, gold: 9).legalActions().contains(.rerollShop))
            }
        }
    }

    /// `noRoom` (F5-60, W7): with every die place taken no die can be bought; gear can.
    func test_UT_SHOP_08_noRoomForADie() throws {
        for kind in ShopKind.allCases {
            let m = try opened(kind) { r in
                let loadout = DiceLoadout(database: self.db, balance: self.balance)
                while (try? loadout.acquire("die.bone", in: &r)) != nil {}
            }
            let legal = m.legalActions()
            XCTAssertFalse(legal.contains { if case .buyDie = $0 { return true }; return false }, "\(kind)")
            XCTAssertTrue(legal.contains(.buyGear(index: 0)), "\(kind)")
            XCTAssertEqual(legal, try expectedActions(m.run))
            for i in 0..<ShopGenerator.dieSlots(kind) { assertIllegal(m, .buyDie(index: i)) }
        }
    }

    /// The potion (F5-60, W8): only at the Peddler, at most one per visit, never at full capacity.
    func test_UT_SHOP_08_oneMorePotionChargeAtMost() throws {
        var m = try opened(.peddler) { $0.hero.potionCharges = 0 }
        XCTAssertTrue(m.legalActions().contains(.buyPotion))
        let charges = m.run.hero.potionCharges
        XCTAssertEqual(try m.apply(.buyPotion), [.potionPurchased(price: 35)])
        XCTAssertEqual(m.run.hero.potionCharges, charges + 1)
        XCTAssertTrue(m.run.hero.potionCharges < m.run.hero.potionCapacity, "room for another charge")
        XCTAssertFalse(m.legalActions().contains(.buyPotion), "one per visit")
        assertIllegal(m, .buyPotion)

        let full = try opened(.peddler) { $0.hero.potionCharges = $0.hero.potionCapacity }
        XCTAssertFalse(full.legalActions().contains(.buyPotion), "full capacity")
        assertIllegal(full, .buyPotion)
        let market = try opened(.nightMarket) { $0.hero.potionCharges = 0 }
        XCTAssertFalse(market.legalActions().contains(.buyPotion), "no potion at the Night Market")
        assertIllegal(market, .buyPotion)
    }

    /// The engraving limits of the Crucible (F5-60, W9): a die with 3 engravings and a face at 9 cannot be engraved;
    /// the other faces and dice can. The engraving service is unlimited per visit.
    func test_UT_SHOP_08_engravingLimits() throws {
        var m = try opened(.peddler) { r in
            r.hero.dice[0].engravings = [1, 1, 1, 0, 0, 0]
            r.hero.dice[1].faceOverrides["2"] = FaceSpec(value: 9, special: nil)
        }
        let full = m.run.hero.dice[0].iid, high = m.run.hero.dice[1].iid
        let legal = m.legalActions()
        XCTAssertEqual(legal, try expectedActions(m.run))
        XCTAssertFalse(legal.contains { if case .buyEngraving(full, _) = $0 { return true }; return false })
        XCTAssertFalse(legal.contains(.buyEngraving(die: high, face: 2)))
        XCTAssertTrue(legal.contains(.buyEngraving(die: high, face: 3)))
        assertIllegal(m, .buyEngraving(die: full, face: 4))
        assertIllegal(m, .buyEngraving(die: high, face: 2))
        // Three engravings on one die in one visit, each a purchase; then the die is full.
        for face in [3, 3, 4] { _ = try m.apply(.buyEngraving(die: high, face: face)) }
        XCTAssertEqual(m.run.pendingShop?.purchases, 3)
        XCTAssertFalse(m.legalActions().contains { if case .buyEngraving(high, _) = $0 { return true }; return false })
    }

    /// A sold item is gone; with every die and gear slot sold the Peddler has nothing to reroll (F5-76); leaving stays.
    func test_UT_SHOP_08_soldAndNothingLeftToReroll() throws {
        var m = try opened(.peddler)
        _ = try m.apply(.buyGear(index: 0))
        XCTAssertFalse(m.legalActions().contains(.buyGear(index: 0)))
        assertIllegal(m, .buyGear(index: 0))
        XCTAssertTrue(m.legalActions().contains(.rerollShop))

        var r = m.run
        for i in r.pendingShop!.dice.indices where r.pendingShop!.dice[i].die != nil { r.pendingShop!.dice[i].sold = true }
        for i in r.pendingShop!.gear.indices { r.pendingShop!.gear[i].sold = true }
        r.pendingShop!.purchases = 5
        if r.pendingShop!.dice.allSatisfy({ $0.sold }) {
            let all = try RunManager(run: r, database: db, balance: balance)
            XCTAssertFalse(all.legalActions().contains(.rerollShop), "nothing left to reroll")
            assertIllegal(all, .rerollShop)
            XCTAssertEqual(all.legalActions(), try expectedActions(all.run))
            XCTAssertEqual(all.legalActions().last, .leaveShop)
        } else {
            XCTFail("the offer of this seed has an empty die slot; choose another seed")
        }
        // An empty (lapsed) die slot is not sold: with only that slot left the reroll stays legal (F5-70).
        var lapsed = r
        lapsed.pendingShop!.dice[1] = ShopDieSlot(die: nil, basePrice: 0, sold: false)
        let one = try RunManager(run: lapsed, database: db, balance: balance)
        XCTAssertTrue(one.legalActions().contains(.rerollShop))
    }

    /// The Crucible's source `shop` (F5-76): the engraving service works only in phase `shop`, and in phase `shop` every
    /// other die operation (and a free or token engraving) stays refused.
    func test_UT_SHOP_08_theCrucibleServesTheShopOnly() throws {
        let crucible = Crucible(database: db, balance: balance)
        let shopRun = try opened(.peddler).run
        let die = shopRun.hero.dice[0].iid
        var r = shopRun
        try crucible.engrave(die, face: 0, source: .shop, in: &r)
        XCTAssertEqual(r.hero.dice[0].engravings[0], shopRun.hero.dice[0].engravings[0] + 1)
        XCTAssertEqual(r.hero.gold, shopRun.hero.gold, "the price is the RunManager's")
        for (label, op) in [("free", { (x: inout RunState) in try crucible.engrave(die, face: 0, source: .free, in: &x) }),
                            ("token", { (x: inout RunState) in try crucible.engrave(die, face: 0, source: .token, in: &x) }),
                            ("rearrange", { (x: inout RunState) in try crucible.rearrange(die, 0, 1, in: &x) }),
                            ("melt", { (x: inout RunState) in _ = try crucible.melt(die, in: &x) }),
                            ("curse", { (x: inout RunState) in _ = try crucible.curse(die, face: 0, in: &x) })] {
            var copy = shopRun
            XCTAssertThrowsError(try op(&copy), label) { XCTAssertEqual($0 as? CrucibleError, .notOnBoard(.shop), label) }
            XCTAssertEqual(copy, shopRun, label)
        }
        var board = shopRun
        board.phase = .awaitingRoll; board.pendingShop = nil
        for phase in [RunPhase.awaitingRoll, .choice, .combat, .reward] {
            var copy = board
            copy.phase = phase
            XCTAssertThrowsError(try crucible.engrave(die, face: 0, source: .shop, in: &copy), "\(phase)") {
                XCTAssertEqual($0 as? CrucibleError, .notInShop(phase))
            }
        }
    }

    // MARK: Purchases

    /// What every purchase does (F5-60): the die is placed by `DiceLoadout.acquire` (origin `run`), the gear equipped
    /// at once (the old piece is gone), the potion charge added, the face engraved; the price is taken from the gold,
    /// the slot is sold and k grows by 1; `goldEarned` does not change (F5-64). Leaving ends the visit.
    func test_UT_SHOP_08_purchasesDoWhatTheySay() throws {
        var m = try opened(.peddler) { $0.hero.potionCharges = 0 }
        let start = m.run
        let shop = try XCTUnwrap(start.pendingShop)
        var k = 0

        let dieSlot = try XCTUnwrap(shop.dice.firstIndex { $0.die != nil })
        var gold = m.run.hero.gold
        let dieEvents = try m.apply(.buyDie(index: dieSlot))
        let price0 = Self.expected(base: shop.dice[dieSlot].basePrice, k: k, .peddler)
        XCTAssertEqual(dieEvents, [.diePurchased(shop.dice[dieSlot].die!, iid: DieIID(start.nextDieIID), price: price0)])
        let bought = try XCTUnwrap(m.run.hero.dice.last)
        XCTAssertEqual([bought.defID.rawValue, bought.origin.rawValue], [shop.dice[dieSlot].die!.rawValue, DieOrigin.run.rawValue])
        var copy = start
        _ = try DiceLoadout(database: db, balance: balance).acquire(shop.dice[dieSlot].die!, in: &copy)
        XCTAssertEqual(bought.location, copy.hero.dice.last?.location, "placed by DiceLoadout.acquire")
        XCTAssertEqual(m.run.hero.gold, gold - price0)
        XCTAssertTrue(m.run.pendingShop!.dice[dieSlot].sold)
        k += 1

        gold = m.run.hero.gold
        let gear = shop.gear[2].gear
        let slot = try XCTUnwrap(db[gear.defID]?.gearBaseData?.slot)
        let old = m.run.hero.gear[slot.rawValue]
        let price1 = Self.expected(base: shop.gear[2].basePrice, k: k, .peddler)
        XCTAssertEqual(try m.apply(.buyGear(index: 2)), [.gearPurchased(slot: slot, gear: gear, replaced: old, price: price1)])
        XCTAssertEqual(m.run.hero.gear[slot.rawValue], gear, "equipped at once")
        XCTAssertEqual(m.run.hero.gold, gold - price1)
        k += 1

        gold = m.run.hero.gold
        let price2 = Self.expected(base: 35, k: k, .peddler)
        XCTAssertEqual(try m.apply(.buyPotion), [.potionPurchased(price: price2)])
        XCTAssertEqual(m.run.hero.potionCharges, 1)
        XCTAssertEqual(m.run.hero.gold, gold - price2)
        k += 1

        let die = try XCTUnwrap(m.legalActions().compactMap { a -> (DieIID, Int)? in
            if case .buyEngraving(let d, let f) = a { return (d, f) }; return nil
        }.first)
        let index = m.run.hero.dice.firstIndex { $0.iid == die.0 }!
        let engravings = m.run.hero.dice[index].engravings
        let n = engravings.reduce(0, +)
        gold = m.run.hero.gold
        let price3 = Self.expectedEngraving(n: n, k: k, .peddler)
        XCTAssertEqual(try m.apply(.buyEngraving(die: die.0, face: die.1)), [.engravingPurchased(die: die.0, face: die.1, price: price3)])
        var plusOne = engravings; plusOne[die.1] += 1
        XCTAssertEqual(m.run.hero.dice[index].engravings, plusOne)
        XCTAssertEqual(m.run.hero.gold, gold - price3)
        k += 1

        XCTAssertEqual(m.run.pendingShop?.purchases, k)
        XCTAssertEqual(m.run.stats.goldEarned, start.stats.goldEarned, "spent gold is never earned gold (F5-64)")
        XCTAssertEqual(m.run.hero.gold, start.hero.gold - price0 - price1 - price2 - price3)
        XCTAssertEqual(m.run.rng, start.rng, "purchases draw nothing")

        XCTAssertEqual(try m.apply(.leaveShop), [.shopLeft])
        XCTAssertEqual(m.run.phase, .awaitingRoll)
        XCTAssertNil(m.run.pendingShop)
        XCTAssertEqual(m.run.hero.gold, start.hero.gold - price0 - price1 - price2 - price3, "leaving is free")
        XCTAssertEqual(m.legalActions(), [.rollMovement])
        XCTAssertEqual(violations(m.run), [])
    }

    // MARK: UT-SHOP-09 — inflation

    /// Inflation per purchase in the visit, engravings included; a reroll costs 10, 15, 20 and does not count (F5-61).
    func test_UT_SHOP_09_inflationPerPurchaseNotPerReroll() throws {
        var m = try opened(.peddler) { $0.hero.potionCharges = 0 }
        var paid: [Int] = [], expected: [Int] = []
        func price(_ events: [RunEvent]) -> Int { RewardIntegrationTests.spent(events) }

        let s0 = m.run.pendingShop!
        paid.append(price(try m.apply(.buyGear(index: 0)))); expected.append(Self.expected(base: s0.gear[0].basePrice, k: 0, .peddler))
        paid.append(price(try m.apply(.rerollShop))); expected.append(10)
        paid.append(price(try m.apply(.buyPotion))); expected.append(Self.expected(base: 35, k: 1, .peddler))
        let die = m.run.hero.dice[0]
        let n = die.engravings.reduce(0, +)
        paid.append(price(try m.apply(.buyEngraving(die: die.iid, face: 0)))); expected.append(Self.expectedEngraving(n: n, k: 2, .peddler))
        paid.append(price(try m.apply(.buyEngraving(die: die.iid, face: 1)))); expected.append(Self.expectedEngraving(n: n + 1, k: 3, .peddler))
        paid.append(price(try m.apply(.rerollShop))); expected.append(15)
        paid.append(price(try m.apply(.rerollShop))); expected.append(20)
        let s1 = m.run.pendingShop!
        paid.append(price(try m.apply(.buyGear(index: 1)))); expected.append(Self.expected(base: s1.gear[1].basePrice, k: 4, .peddler))
        XCTAssertEqual(paid, expected)
        XCTAssertEqual(m.run.pendingShop?.purchases, 5)
        XCTAssertEqual(m.run.pendingShop?.rerolls, 3)
        print("UT-SHOP-09: paid \(paid)")
    }

    // MARK: UT-SHOP-10 — the Night Market

    /// The Night Market multiplies every price by 1.5 (dice, gear, engravings) and never rerolls (F5-59, F5-61).
    func test_UT_SHOP_10_theNightMarketMultipliesEverythingAndNeverRerolls() throws {
        for seed: UInt64 in [0x55_0601, 0x55_0611] {
            var m = try opened(.nightMarket, seed: seed)
            let shop = m.run.pendingShop!
            XCTAssertEqual(shop.factors.marketMilli, 1500)
            XCTAssertFalse(m.legalActions().contains(.rerollShop))
            assertIllegal(m, .rerollShop)
            var k = 0
            if let i = shop.dice.firstIndex(where: { $0.die != nil }) {
                XCTAssertEqual(RewardIntegrationTests.spent(try m.apply(.buyDie(index: i))), Self.expected(base: shop.dice[i].basePrice, k: k, .nightMarket))
                k += 1
            }
            for i in shop.gear.indices {
                XCTAssertEqual(RewardIntegrationTests.spent(try m.apply(.buyGear(index: i))), Self.expected(base: shop.gear[i].basePrice, k: k, .nightMarket))
                k += 1
                XCTAssertFalse(m.legalActions().contains(.rerollShop))
            }
            let die = m.run.hero.dice[0]
            let n = die.engravings.reduce(0, +)
            XCTAssertEqual(RewardIntegrationTests.spent(try m.apply(.buyEngraving(die: die.iid, face: 5))), Self.expectedEngraving(n: n, k: k, .nightMarket))
            XCTAssertEqual(m.run.pendingShop?.rerolls, 0)
        }
        // The table of F5-61 at the Night Market: engraving n = 0 → 45, gear uncommon → 75, Bone → 38 (k = 0).
        XCTAssertEqual([Self.expectedEngraving(n: 0, k: 0, .nightMarket), Self.expected(base: 50, k: 0, .nightMarket),
                        Self.expected(base: 25, k: 0, .nightMarket), Self.expectedEngraving(n: 2, k: 2, .nightMarket)], [45, 75, 38, 122])
    }

    // MARK: UT-SHOP-11 — one saved step per action; crash recovery

    /// Every shop action is one saved step: after each, a fresh SaveManager loads exactly the committed run; a crash at
    /// every `WriteStep` of every action kind leaves either the run before or after the action on disk, and finishing
    /// from there gives the straight run: the purchase is never processed twice (F5-65).
    func test_UT_SHOP_11_everyActionIsOneSavedStepAndACrashNeverBuysTwice() throws {
        let start = try opened(.peddler) { $0.hero.potionCharges = 0 }
        let die = start.run.hero.dice[0].iid
        let plan: [GameAction] = [.buyDie(index: 0), .rerollShop, .buyGear(index: 1), .buyPotion, .buyEngraving(die: die, face: 2),
                                  .rerollShop, .leaveShop]
        // Straight, saving after every action.
        var straight = start
        try straight.persist(to: manager("straight"))
        for action in plan {
            XCTAssertTrue(straight.legalActions().contains(action), "\(action)")
            _ = try straight.apply(action, savingTo: manager("straight"))
            XCTAssertFalse(straight.hasUnsavedState)
            let (loaded, _) = try XCTUnwrap(try RunManager.resume(from: manager("straight"), database: db, balance: balance))
            XCTAssertEqual(loaded.run, straight.run, "\(action): saved as committed")
        }
        // A crash at every write step of every action.
        var crashes = 0
        for (i, action) in plan.enumerated() {
            var before = start
            for a in plan.prefix(i) { _ = try before.apply(a) }
            var after = before
            let expectedEvents = try after.apply(action)
            for step in SaveManager.WriteStep.allCases {
                let sub = "crash-\(i)-\(step)"
                var m = before
                try m.persist(to: manager(sub))
                var failing = manager(sub)
                failing.faultInjection = { if $0 == step { throw CocoaError(.fileWriteUnknown) } }
                XCTAssertThrowsError(try m.apply(action, savingTo: failing)) {
                    XCTAssertEqual(($0 as? RunManager.SaveFailed)?.events, expectedEvents, "\(action) \(step)")
                }
                XCTAssertEqual(m.run, after.run, "\(action) \(step): committed in memory once")
                switch action {
                case .buyDie, .buyGear, .buyPotion, .leaveShop:
                    XCTAssertFalse(m.legalActions().contains(action), "\(action) \(step): not offered again")
                default: break   // a reroll and an engraving may be bought again, at the next price
                }
                var (loaded, _) = try XCTUnwrap(try RunManager.resume(from: manager(sub), database: db, balance: balance))
                if loaded.run == before.run {
                    _ = try loaded.apply(action)   // the save holds the run before: the action is applied once now
                }
                XCTAssertEqual(loaded.run, after.run, "\(action) \(step): exactly one purchase")
                XCTAssertEqual(loaded.run.hero.gold, after.run.hero.gold, "\(action) \(step): paid once")
                crashes += 1
            }
        }
        XCTAssertEqual(crashes, plan.count * SaveManager.WriteStep.allCases.count)
    }

    /// Straight play equals saving and resuming with fresh objects after every shop step, also for the visit itself
    /// (offer, prices, k, r and the RNG state, F5-65).
    func test_UT_SHOP_11_straightEqualsSavedAndResumed() throws {
        for kind in ShopKind.allCases {
            var straight = try opened(kind)
            var resumed = straight
            var step = 0
            while straight.run.phase == .shop, step < 40 {
                let legal = straight.legalActions()
                let action = legal[(step * 5 + 3) % legal.count]
                _ = try straight.apply(action)
                let sub = "\(kind)-\(step)"
                _ = try resumed.apply(action, savingTo: manager(sub))
                let world = (try PackLoader.load(profile: .expanded).database, try BalanceConfig.load(profile: .expanded))
                let (fresh, notes) = try XCTUnwrap(try RunManager.resume(from: manager(sub), database: world.0, balance: world.1))
                XCTAssertEqual(notes, [])
                XCTAssertEqual(fresh.run, straight.run, "\(kind) step \(step)")
                XCTAssertEqual(fresh.legalActions(), straight.legalActions(), "\(kind) step \(step)")
                resumed = fresh
                step += 1
            }
            XCTAssertEqual(straight.run.phase, .awaitingRoll, "\(kind): left in the end")
        }
    }

    // MARK: UT-SHOP-12 — draws

    /// A purchase, an engraving and leaving draw nothing; a reroll draws only from `shop` and only the slots that are
    /// not sold, exactly as the ShopGenerator does on a copy; the potion, the factors and k stay (F5-62).
    func test_UT_SHOP_12_onlyTheRerollDrawsAndOnlyFromShop() throws {
        var m = try opened(.peddler)
        _ = try m.apply(.buyDie(index: 1))
        _ = try m.apply(.buyGear(index: 0))
        let before = m.run
        let shop = before.pendingShop!
        var replay = before
        let offer = try ShopGenerator(database: db, balance: balance).reroll(shop.offer, &replay)
        let events = try m.apply(.rerollShop)
        let after = try XCTUnwrap(m.run.pendingShop)
        XCTAssertEqual(events, [.shopRerolled(price: 10, shop: after)])
        XCTAssertEqual(after.dice, offer.dice)
        XCTAssertEqual(after.gear, offer.gear)
        XCTAssertEqual(after.dice[1], shop.dice[1], "the sold die stays")
        XCTAssertEqual(after.gear[0], shop.gear[0], "the sold gear stays")
        XCTAssertNotEqual(after.gear[1], shop.gear[1], "an unsold slot is drawn again")
        XCTAssertEqual([after.purchases, after.rerolls], [shop.purchases, shop.rerolls + 1])
        XCTAssertEqual(after.factors, shop.factors)
        XCTAssertEqual([after.potion, after.potionSold], [shop.potion, shop.potionSold])
        XCTAssertEqual(m.run.rng, replay.rng, "the reroll draws exactly what the generator draws")
        for stream in RNGStream.allCases where stream != .shop {
            XCTAssertEqual(m.run.rng.state(of: stream), before.rng.state(of: stream), "\(stream)")
        }
        XCTAssertEqual(m.run.hero.gold, before.hero.gold - 10)
        for action in [GameAction.buyGear(index: 1), .buyEngraving(die: m.run.hero.dice[0].iid, face: 0), .leaveShop] {
            let rng = m.run.rng
            _ = try m.apply(action)
            XCTAssertEqual(m.run.rng, rng, "\(action) draws nothing")
        }
    }

    // MARK: DT-05 in the run

    /// DT-05: rerolls in a visit do not change the next rolls (F5-62): after leaving, the run with five rerolls and the
    /// run without differ only in the `shop` stream, the gold and the offer; the next movement roll and every later
    /// combat draw are the same.
    func test_DT_05_aRerollInTheRunDoesNotChangeTheNextRolls() throws {
        let start = try opened(.peddler)
        var rerolled = start, plain = start
        for _ in 0..<5 { _ = try rerolled.apply(.rerollShop) }
        _ = try rerolled.apply(.leaveShop)
        _ = try plain.apply(.leaveShop)
        for stream in RNGStream.allCases where stream != .shop {
            XCTAssertEqual(rerolled.run.rng.state(of: stream), plain.run.rng.state(of: stream), "\(stream)")
        }
        XCTAssertNotEqual(rerolled.run.rng.state(of: .shop), plain.run.rng.state(of: .shop))
        XCTAssertEqual(rerolled.run.hero.gold, plain.run.hero.gold - (10 + 15 + 20 + 25 + 30))
        let a = try rerolled.apply(.rollMovement), b = try plain.apply(.rollMovement)
        XCTAssertEqual(a, b, "the same movement roll")
        XCTAssertEqual(rerolled.run.pendingMove, plain.run.pendingMove)
        var combatA = rerolled.run.rng, combatB = plain.run.rng
        let drawsA = combatA.with(.combat) { rng in (0..<20).map { _ in rng.next() } }
        let drawsB = combatB.with(.combat) { rng in (0..<20).map { _ in rng.next() } }
        XCTAssertEqual(drawsA, drawsB, "the same combat draws")
    }

    // MARK: Saved visits (step 5.5-4) and regular play

    /// A visit saved in the format of step 5.5-4 (sold items, k = 4, r = 2) loads unchanged and is played on from its
    /// saved values: the prices use k = 4, the reroll costs 20, sold slots and the bought potion stay unavailable.
    func test_SV_31_aSavedVisitIsPlayedOnFromItsSavedValues() throws {
        var run = try opened(.peddler).run
        run.pendingShop!.dice[0].sold = true
        run.pendingShop!.gear[1].sold = true
        run.pendingShop!.potionSold = true
        run.pendingShop!.purchases = 4
        run.pendingShop!.rerolls = 2
        XCTAssertEqual(violations(run), [])
        let m = manager()
        try m.save(run, as: saveName)
        var (resumed, notes) = try XCTUnwrap(try RunManager.resume(from: m, database: db, balance: balance))
        XCTAssertEqual(notes, [])
        XCTAssertEqual(resumed.run, run, "loaded as saved; nothing drawn")
        let legal = resumed.legalActions()
        XCTAssertEqual(legal, try expectedActions(run))
        XCTAssertFalse(legal.contains(.buyDie(index: 0)) || legal.contains(.buyGear(index: 1)) || legal.contains(.buyPotion))
        XCTAssertEqual(RewardIntegrationTests.spent(try resumed.apply(.rerollShop, savingTo: m)), 20)
        let gear = resumed.run.pendingShop!.gear[0]
        XCTAssertEqual(RewardIntegrationTests.spent(try resumed.apply(.buyGear(index: 0), savingTo: m)),
                       Self.expected(base: gear.basePrice, k: 4, .peddler))
        _ = try resumed.apply(.leaveShop, savingTo: m)
        let again = try XCTUnwrap(try RunManager.resume(from: m, database: db, balance: balance))
        XCTAssertEqual(again.0.run, resumed.run)
        XCTAssertEqual(again.0.legalActions(), [.rollMovement])
    }

    /// A saved visit keeps its saved factors: a later change of the economy balance does not change its prices
    /// (F5-63); only the existing balance-hash note appears.
    func test_SV_31_aSavedVisitKeepsItsPricesAfterABalanceChange() throws {
        let run = try opened(.peddler) { $0.hero.potionCharges = 0 }.run
        let m = manager()
        try m.save(run, as: saveName)
        let changed = try balance.with {
            $0.economy.inflationPerPurchase = 0.5
            $0.economy.shopRerollBase = 99
            $0.economy.potionChargePrice = 70
        }
        var (resumed, notes) = try XCTUnwrap(try RunManager.resume(from: m, database: db, balance: changed))
        XCTAssertEqual(notes, [.balanceHashChanged(saved: balance.hash, current: changed.hash)])
        XCTAssertEqual(resumed.legalActions(), try expectedActions(run))
        XCTAssertEqual(RewardIntegrationTests.spent(try resumed.apply(.rerollShop)), 10)
        XCTAssertEqual(RewardIntegrationTests.spent(try resumed.apply(.buyPotion)), 35)
        let gear = resumed.run.pendingShop!.gear[0]
        XCTAssertEqual(RewardIntegrationTests.spent(try resumed.apply(.buyGear(index: 0))), Self.expected(base: gear.basePrice, k: 1, .peddler))
        XCTAssertEqual(resumed.run.pendingShop?.factors, ShopPricing.factors(for: .peddler, balance: balance), "the saved factors")
    }

    /// Regular movement stays as it was: landing on every other tile and passing de Poort never opens a shop, and a
    /// whole run with a bot that always leaves at once differs from no shop only in the `shop` stream draws.
    func test_regularMovementIsUnchanged() throws {
        for seed in UInt64(0x55_0631)...UInt64(0x55_0636) {
            var m = try RunManager(run: try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                                              stage: "stage.gravefields", meta: .empty, database: db, balance: balance),
                                   database: db, balance: balance)
            var steps = 0, visits = 0
            while steps < 4000, case let legal = m.legalActions(), !legal.isEmpty {
                let action: GameAction = legal.contains(.leaveShop) ? .leaveShop
                    : legal.contains(.skipChoice) ? .skipChoice
                    : legal.contains(.discardGear) ? .discardGear
                    : legal.contains(.skipDie) ? .skipDie : legal[0]
                let before = m.run
                let events = try m.apply(action)
                let opened = events.contains { if case .shopOpened = $0 { return true }; return false }
                if opened {
                    visits += 1
                    let shop = m.run.pendingShop!
                    XCTAssertEqual(action, .confirmMovement)
                    XCTAssertTrue(shop.kind == .nightMarket || m.run.floor % 3 == 0, "the Smous only on 3, 6, 9")
                    XCTAssertEqual(m.run.board.position, shop.tile)
                } else if action != .rerollShop {
                    XCTAssertEqual(m.run.rng.state(of: .shop), before.rng.state(of: .shop), "seed \(seed) step \(steps): \(action)")
                }
                XCTAssertEqual(m.run.phase == .shop, m.run.pendingShop != nil)
                steps += 1
            }
            XCTAssertLessThan(steps, 4000)
            print("regular movement seed \(seed): \(steps) steps, \(visits) shop visits, floor \(m.run.floor)")
        }
    }
}
