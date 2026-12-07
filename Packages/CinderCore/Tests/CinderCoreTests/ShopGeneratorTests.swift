import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.5-3: the ShopGenerator (F5-59, F5-62, F5-70). UT-SHOP-04 (draw order replayed), UT-SHOP-05 (only the
/// stream `shop`), UT-SHOP-06 (offer rules) and DT-05 on the level of the generator. The RunManager (5.5-6) adds the
/// run-level cases.
final class ShopGeneratorTests: XCTestCase {
    typealias Profile = (profile: RulesetProfile, ruleset: Ruleset, db: ContentDatabase, balance: BalanceConfig)
    static let profiles: [Profile] = [(RulesetProfile.core, Ruleset.core), (.expanded, .expanded)].map {
        ($0.0, $0.1, try! PackLoader.load(profile: $0.0).database, try! BalanceConfig.load(profile: $0.0))
    }
    static let seeds: [UInt64] = [0x55_0301, 0x55_0302, 0x55_0303, 0xC1D3_2026, 11, 12]

    func newRun(_ p: Profile, seed: UInt64, floor: Int = 3) throws -> RunState {
        var run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: p.ruleset,
                                        stage: "stage.gravefields", meta: .empty, database: p.db, balance: p.balance)
        run.floor = floor
        return run
    }

    static func json<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try! encoder.encode(value), as: UTF8.self)
    }

    /// The run without its RNG, to show that nothing else changes.
    static func withoutRNG(_ run: RunState, _ rng: RNGStreams) -> String {
        var copy = run
        copy.rng = rng
        return json(copy)
    }

    // MARK: Independent replay of the draw order (F5-62)

    /// Replays the die slots on a copy of the stream: per slot one rarity (legendary → rare), the search of F5-50 over
    /// the pool without the stones already in the offer or excluded, then one index if a stone was found.
    func replayDice(_ p: Profile, count: Int, exclude: Set<ContentID>, floor: Int, _ rng: inout SeededRNG) throws -> [ContentID] {
        let row = try RewardRules.rarityRow(floor: floor, balance: p.balance)
        let pool = DieDropFactory(database: p.db, balance: p.balance).pool(p.ruleset)
        var offered: [ContentID] = []
        for _ in 0..<count {
            var rarity = RewardRules.rarityOrder[rng.weightedIndex([row.common, row.uncommon, row.rare, row.legendary])]
            if rarity == .legendary { rarity = .rare }
            let order: [Rarity] = {
                let all: [Rarity] = [.common, .uncommon, .rare, .legendary]
                let i = all.firstIndex(of: rarity)!
                return Array(all[...i].reversed()) + Array(all[(i + 1)...])
            }()
            for r in order {
                let stones = pool.filter { $0.rarity == r && !offered.contains($0.id) && !exclude.contains($0.id) }
                if stones.isEmpty { continue }
                offered.append(stones[rng.nextInt(upperBound: stones.count)].id)
                break
            }
        }
        return offered
    }

    /// Replays one gear slot: rarity (legendary → rare, at the Night Market common → uncommon), slot, base, lines.
    func replayGear(_ p: Profile, _ kind: ShopKind, floor: Int, stage: Int, _ rng: inout SeededRNG) throws -> GearInstance {
        let factory = GearFactory(database: p.db, balance: p.balance)
        let row = try RewardRules.rarityRow(floor: floor, balance: p.balance)
        var rarity = RewardRules.rarityOrder[rng.weightedIndex([row.common, row.uncommon, row.rare, row.legendary])]
        if rarity == .legendary { rarity = .rare }
        if kind == .nightMarket && rarity == .common { rarity = .uncommon }
        let slot = GearSlot.allCases[rng.nextInt(upperBound: GearSlot.allCases.count)]
        let bases = p.db.ready(.gearBase).filter { $0.gearBaseData?.slot == slot && $0.requires.isSubset(of: p.ruleset.flags) }
        let base = bases[rng.nextInt(upperBound: bases.count)]
        let primary = base.gearBaseData?.primary
        var lines: [GearLine] = []
        if let primary { lines.append(GearLine(stat: primary, amountMilli: try factory.amountMilli(primary, rarity: rarity, floor: floor, stage: stage))) }
        var pool = StatKey.allCases.map(\.rawValue).filter { p.balance.gear.base[$0] != nil && $0 != primary }
        let n = p.balance.rarity.bonusLines[rarity.rawValue]!
        for i in 0..<n { pool.swapAt(i, i + rng.nextInt(upperBound: pool.count - i)) }
        for stat in pool.prefix(n) {
            lines.append(GearLine(stat: stat, amountMilli: try factory.amountMilli(stat, rarity: rarity, floor: floor, stage: stage)))
        }
        return GearInstance(defID: base.id, rarity: rarity, lines: lines)
    }

    // MARK: UT-SHOP-04 — draw order

    func test_UT_SHOP_04_openReplaysTheFixedDrawOrder() throws {
        for p in Self.profiles {
            let generator = ShopGenerator(database: p.db, balance: p.balance)
            for seed in Self.seeds {
                for floor in 1...10 {
                    for kind in ShopKind.allCases {
                        var run = try newRun(p, seed: seed, floor: floor)
                        var rng = run.rng.state(of: .shop)
                        let offer = try generator.open(kind, &run)
                        let dice = try replayDice(p, count: ShopGenerator.dieSlots(kind), exclude: [], floor: floor, &rng)
                        let gear = try (0..<ShopGenerator.gearSlots).map { _ in try replayGear(p, kind, floor: floor, stage: 1, &rng) }
                        let label = "\(p.profile) \(seed) f\(floor) \(kind)"
                        XCTAssertEqual(offer.dice.compactMap(\.die), dice, label)
                        XCTAssertEqual(offer.gear.map(\.gear), gear, label)
                        XCTAssertEqual(run.rng.state(of: .shop), rng, "\(label): exactly these draws, in this order")
                    }
                }
            }
        }
    }

    func test_UT_SHOP_04_rerollReplaysOnlyTheUnsoldSlots() throws {
        for p in Self.profiles {
            let generator = ShopGenerator(database: p.db, balance: p.balance)
            for seed in Self.seeds {
                for pattern in 0..<32 {   // every combination of sold flags over 2 dice + 3 gear
                    var run = try newRun(p, seed: seed, floor: pattern % 10 + 1)
                    var offer = try generator.open(.peddler, &run)
                    for i in offer.dice.indices { offer.dice[i].sold = pattern & (1 << i) != 0 }
                    for i in offer.gear.indices { offer.gear[i].sold = pattern & (1 << (i + 2)) != 0 }
                    var rng = run.rng.state(of: .shop)
                    let next = try generator.reroll(offer, &run)

                    let openDice = offer.dice.indices.filter { !offer.dice[$0].sold }
                    let sold = Set(offer.dice.filter(\.sold).compactMap(\.die))
                    let dice = try replayDice(p, count: openDice.count, exclude: sold, floor: run.floor, &rng)
                    var gear: [Int: GearInstance] = [:]
                    for i in offer.gear.indices where !offer.gear[i].sold { gear[i] = try replayGear(p, .peddler, floor: run.floor, stage: 1, &rng) }
                    let label = "\(p.profile) \(seed) pattern \(pattern)"
                    XCTAssertEqual(run.rng.state(of: .shop), rng, "\(label): only the unsold slots draw, dice first")
                    for i in offer.dice.indices {
                        if offer.dice[i].sold { XCTAssertEqual(next.dice[i], offer.dice[i], "\(label): sold die stays") }
                        else { XCTAssertEqual(next.dice[i].die, dice[openDice.firstIndex(of: i)!], label); XCTAssertFalse(next.dice[i].sold) }
                    }
                    for i in offer.gear.indices {
                        if offer.gear[i].sold { XCTAssertEqual(next.gear[i], offer.gear[i], "\(label): sold gear stays") }
                        else { XCTAssertEqual(next.gear[i].gear, gear[i], label); XCTAssertFalse(next.gear[i].sold) }
                    }
                    XCTAssertEqual(next.potion, offer.potion)
                    XCTAssertEqual(next.factors, offer.factors)
                }
            }
        }
    }

    // MARK: UT-SHOP-05 — only the stream `shop`

    func test_UT_SHOP_05_openAndRerollMoveOnlyShop() throws {
        for p in Self.profiles {
            let generator = ShopGenerator(database: p.db, balance: p.balance)
            for seed in Self.seeds {
                for floor in [1, 3, 6, 9, 10] {
                    for kind in ShopKind.allCases {
                        var run = try newRun(p, seed: seed, floor: floor)
                        let original = run, before = run.rng
                        var offer = try generator.open(kind, &run)
                        if kind == .peddler {
                            offer.dice[0].sold = true
                            offer = try generator.reroll(offer, &run)
                            _ = try generator.reroll(offer, &run)
                        }
                        for stream in RNGStream.allCases where stream != .shop {
                            XCTAssertEqual(run.rng.state(of: stream), before.state(of: stream), "\(p.profile) \(seed) \(kind): \(stream) moved")
                        }
                        XCTAssertNotEqual(run.rng.state(of: .shop), before.state(of: .shop))
                        XCTAssertEqual(Self.withoutRNG(run, before), Self.json(original), "nothing but the RNG changes")
                    }
                }
            }
        }
    }

    /// A reroll with everything sold draws nothing; a Night Market reroll is an error before any draw; an unknown
    /// Stage is an error before any draw and leaves the run as it was (transactional).
    func test_UT_SHOP_05_noDrawWithoutWork() throws {
        let p = Self.profiles[0]
        let generator = ShopGenerator(database: p.db, balance: p.balance)
        var run = try newRun(p, seed: 0x55_0305)
        var offer = try generator.open(.peddler, &run)
        for i in offer.dice.indices { offer.dice[i].sold = true }
        for i in offer.gear.indices { offer.gear[i].sold = true }
        let before = run
        XCTAssertEqual(try generator.reroll(offer, &run), offer)
        XCTAssertEqual(Self.json(run), Self.json(before), "all sold: no draw")

        let night = try generator.open(.nightMarket, &run)
        let beforeNight = run
        XCTAssertThrowsError(try generator.reroll(night, &run)) {
            XCTAssertEqual($0 as? ShopGenerator.Error, .rerollNotAllowed(.nightMarket))
        }
        XCTAssertEqual(Self.json(run), Self.json(beforeNight))

        run.stageID = ContentID("stage.unknown")
        let beforeStage = run
        for kind in ShopKind.allCases {
            XCTAssertThrowsError(try generator.open(kind, &run)) { XCTAssertEqual($0 as? ShopGenerator.Error, .unknownStage(ContentID("stage.unknown"))) }
        }
        XCTAssertThrowsError(try generator.reroll(offer, &run))
        XCTAssertEqual(Self.json(run), Self.json(beforeStage), "an error changes nothing")
    }

    /// DT-05 on the level of the generator: opening and rerolling do not change the next combat or movement roll.
    func test_DT_05_shopDoesNotShiftTheNextCombatOrMovementRoll() throws {
        for p in Self.profiles {
            let generator = ShopGenerator(database: p.db, balance: p.balance)
            for seed in Self.seeds {
                var untouched = try newRun(p, seed: seed)
                var shopped = untouched
                var offer = try generator.open(.peddler, &shopped)
                for _ in 0..<5 { offer = try generator.reroll(offer, &shopped) }
                _ = try generator.open(.nightMarket, &shopped)
                for stream in [RNGStream.combat, .movement, .rewards, .board, .events, .minigame] {
                    let a = (0..<20).map { _ in untouched.rng.with(stream) { $0.nextInt(upperBound: 1_000_000) } }
                    let b = (0..<20).map { _ in shopped.rng.with(stream) { $0.nextInt(upperBound: 1_000_000) } }
                    XCTAssertEqual(a, b, "\(p.profile) \(seed): \(stream)")
                }
            }
        }
    }

    func test_UT_SHOP_05_reproducible() throws {
        for p in Self.profiles {
            let generator = ShopGenerator(database: p.db, balance: p.balance)
            for kind in ShopKind.allCases {
                var a = try newRun(p, seed: 0x55_0306), b = try newRun(p, seed: 0x55_0306), c = try newRun(p, seed: 0x55_0307)
                let offerA = try generator.open(kind, &a), offerB = try generator.open(kind, &b), offerC = try generator.open(kind, &c)
                XCTAssertEqual(offerA, offerB)
                XCTAssertEqual(Self.json(a), Self.json(b))
                XCTAssertNotEqual(offerA, offerC, "another seed, another offer")
            }
        }
    }

    // MARK: UT-SHOP-06 — offer rules

    func test_UT_SHOP_06_offerRules() throws {
        for p in Self.profiles {
            let generator = ShopGenerator(database: p.db, balance: p.balance)
            let pool = Set(DieDropFactory(database: p.db, balance: p.balance).pool(p.ruleset).map(\.id))
            var peddlerRarities = Set<Rarity>(), nightRarities = Set<Rarity>()
            for seed in Self.seeds {
                for floor in 1...10 {
                    for kind in ShopKind.allCases {
                        var run = try newRun(p, seed: seed &+ UInt64(floor), floor: floor)
                        var offer = try generator.open(kind, &run)
                        var offers = [offer]
                        if kind == .peddler {
                            for step in 0..<6 {
                                offer.dice[step % offer.dice.count].sold = step % 3 == 0
                                offer.gear[step % offer.gear.count].sold = step % 2 == 0
                                offer = try generator.reroll(offer, &run)
                                offers.append(offer)
                            }
                        }
                        for o in offers {
                            let label = "\(p.profile) \(seed) f\(floor) \(kind)"
                            XCTAssertEqual(o.kind, kind)
                            XCTAssertEqual(o.dice.count, ShopGenerator.dieSlots(kind), label)
                            XCTAssertEqual(o.gear.count, 3, label)
                            XCTAssertEqual(o.potion, kind == .peddler, "potion only at the Peddler")
                            XCTAssertEqual(o.factors, ShopPricing.factors(for: kind, balance: p.balance))
                            let dice = o.dice.compactMap(\.die)
                            XCTAssertEqual(dice.count, Set(dice).count, "\(label): no stone twice, sold ones included")
                            XCTAssertEqual(dice.count, o.dice.count, "\(label): the pool is large enough, no lapse")
                            for slot in o.dice {
                                let def = try XCTUnwrap(slot.die.flatMap { p.db[$0] })
                                XCTAssertTrue(pool.contains(def.id), "\(label): \(def.id) from the drop pool")
                                XCTAssertNotEqual(def.id, ContentID("die.soul"))
                                XCTAssertTrue(def.requires.isDisjoint(with: DieDropFactory.systemsNotBuilt), "\(def.id): no element stone (F5-56)")
                                XCTAssertEqual(slot.basePrice, def.balance["price"]?.intValue, "catalog price")
                            }
                            for slot in o.gear {
                                XCTAssertNotEqual(slot.gear.rarity, .legendary, "F5-41")
                                XCTAssertEqual(slot.basePrice, try ShopPricing.gearBasePrice(slot.gear.rarity, balance: p.balance))
                                if kind == .nightMarket {
                                    XCTAssertGreaterThanOrEqual(slot.gear.rarity, .uncommon, "\(label): uncommon+")
                                    nightRarities.insert(slot.gear.rarity)
                                } else { peddlerRarities.insert(slot.gear.rarity) }
                            }
                        }
                    }
                }
            }
            XCTAssertTrue(peddlerRarities.contains(.common), "the Peddler does offer common gear")
            XCTAssertEqual(nightRarities, [.uncommon, .rare], "\(p.profile)")
        }
    }

    /// The Night Market raises common to uncommon without drawing the rarity again: from the same stream state the
    /// rarity, slot and base are the same draws as at the Peddler; only a common piece becomes uncommon, and its lines
    /// follow the final rarity (like legendary → rare, F5-41): the primary line plus the bonus lines of uncommon.
    func test_UT_SHOP_06_nightMarketRaisesCommonWithoutExtraDraw() throws {
        let p = Self.profiles[0]
        let factory = GearFactory(database: p.db, balance: p.balance)
        var raised = 0, kept = 0
        for seed in Self.seeds {
            for floor in 1...10 {
                var run = try newRun(p, seed: seed, floor: floor)
                for _ in 0..<10 {
                    var a = run, b = run
                    let peddler = try factory.make(floor: floor, stage: 1, &a, stream: .shop)
                    let night = try factory.make(floor: floor, stage: 1, &b, minimumRarity: .uncommon, stream: .shop)
                    XCTAssertEqual(night.defID, peddler.defID, "same rarity, slot and base draws")
                    if peddler.rarity == .common {
                        raised += 1
                        XCTAssertEqual(night.rarity, .uncommon)
                        let primary = p.db[night.defID]?.gearBaseData?.primary
                        XCTAssertEqual(night.lines.count, (primary == nil ? 0 : 1) + p.balance.rarity.bonusLines["uncommon"]!, "uncommon lines")
                        if let primary { XCTAssertEqual(night.lines.first?.stat, primary, "the primary line first") }
                    } else {
                        kept += 1
                        XCTAssertEqual(night, peddler, "uncommon or better: identical")
                        XCTAssertEqual(a.rng, b.rng, "identical draws")
                    }
                    run = a
                }
            }
        }
        XCTAssertGreaterThan(raised, 0)
        XCTAssertGreaterThan(kept, 0)
    }

    /// F5-70: a reroll fills an empty (lapsed) die slot like any unsold slot, and never offers a stone that is
    /// already in the offer. The lapse itself, with a pool too small, on the level of `DieDropFactory.options`.
    func test_UT_SHOP_06_emptySlotsAndExclusions() throws {
        let p = Self.profiles[0]
        let generator = ShopGenerator(database: p.db, balance: p.balance)
        var run = try newRun(p, seed: 0x55_0308)
        var offer = try generator.open(.peddler, &run)
        offer.dice[0].sold = true
        offer.dice[1] = ShopDieSlot(die: nil, basePrice: 0, sold: false)
        let next = try generator.reroll(offer, &run)
        XCTAssertEqual(next.dice[0], offer.dice[0])
        XCTAssertNotNil(next.dice[1].die, "the empty slot is drawn again")
        XCTAssertNotEqual(next.dice[1].die, offer.dice[0].die, "never the sold stone")

        typealias C = DieDropFactory.Candidate
        let factory = DieDropFactory(database: p.db, balance: p.balance)
        let tiny = [C(id: "die.a", rarity: .common), C(id: "die.b", rarity: .common), C(id: "die.c", rarity: .uncommon)]
        for seed in Self.seeds {
            var r = try newRun(p, seed: seed)
            let three = try factory.options(floor: 3, pool: tiny, &r, count: 3, stream: .shop)
            XCTAssertEqual(Set(three), ["die.a", "die.b", "die.c"])
            let excluded = try factory.options(floor: 3, pool: tiny, &r, count: 3, exclude: ["die.a", "die.c"], stream: .shop)
            XCTAssertEqual(excluded, ["die.b"], "two slots lapse, at the end")
            XCTAssertEqual(try factory.options(floor: 3, pool: tiny, &r, count: 2, exclude: ["die.a", "die.b", "die.c"], stream: .shop), [])
        }
    }
}
