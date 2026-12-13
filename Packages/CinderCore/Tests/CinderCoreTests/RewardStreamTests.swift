import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.5-2 (F5-62, F5-65, F5-69): the reward generators take the stream to draw from. With the default
/// stream `rewards` they behave exactly as before the refactor (pinned fingerprint); with `shop` only the stream `shop`
/// moves, with the same draws in the same order. Part of UT-SHOP-05; the ShopGenerator (5.5-3) adds the rest.
final class RewardStreamTests: XCTestCase {
    static let profiles: [(profile: RulesetProfile, ruleset: Ruleset, db: ContentDatabase, balance: BalanceConfig)] =
        [(RulesetProfile.core, Ruleset.core), (.expanded, .expanded)].map {
            ($0.0, $0.1, try! PackLoader.load(profile: $0.0).database, try! BalanceConfig.load(profile: $0.0))
        }
    static let seeds: [UInt64] = [0x55_0001, 0x55_0002, 0x55_0003, 0xC1D3_2026, 7]

    func newRun(_ p: (profile: RulesetProfile, ruleset: Ruleset, db: ContentDatabase, balance: BalanceConfig), seed: UInt64) throws -> RunState {
        try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: p.ruleset, stage: "stage.gravefields",
                              meta: .empty, database: p.db, balance: p.balance)
    }

    static func json<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try! encoder.encode(value), as: UTF8.self)
    }

    /// A transcript of reward draws through the default call sites (the stream `rewards`), with all seven stream
    /// states after every draw: `drawRarity` on floor 1–10, `GearFactory.make` and `lines`, `DieDropFactory.options`
    /// (pool and empty pool) and `RewardGenerator.generate` for a normal fight.
    func defaultTranscript() throws -> String {
        var out = ""
        for p in Self.profiles {
            let gear = GearFactory(database: p.db, balance: p.balance)
            let dice = DieDropFactory(database: p.db, balance: p.balance)
            let generator = RewardGenerator(database: p.db, balance: p.balance)
            for seed in Self.seeds {
                var run = try newRun(p, seed: seed)
                func log(_ label: String, _ value: String) { out += "\(p.profile) \(seed) \(label) \(value) \(Self.json(run.rng))\n" }
                for i in 0..<40 {
                    let floor = i % 10 + 1, stage = i % 4 + 1
                    log("rarity", try RewardRules.drawRarity(floor: floor, &run, balance: p.balance).rawValue)
                    log("gear", Self.json(try gear.make(floor: floor, stage: stage, &run)))
                    log("lines", Self.json(try gear.lines(primary: nil, rarity: .rare, floor: floor, stage: stage, &run)))
                    log("dice", Self.json(try dice.options(floor: floor, &run)))
                    log("dicePool", Self.json(try dice.options(floor: floor, pool: Array(dice.pool(run.ruleset).prefix(2)), &run)))
                    run.floor = floor
                    let reward = try generator.generate(encounter: .normal, &run)
                    log("reward", "\(reward.map { "\($0.gold) \(Self.json($0.gear)) \($0.dieOptions)" } ?? "nil")")
                }
            }
        }
        return out
    }

    /// The fingerprint of `defaultTranscript()`, taken on the code before the refactor (`d8cab47`). Any change in
    /// results, number or order of draws, or in any stream state changes it. Taken again after the gear chance of a
    /// normal fight went from 0,3 to 0,45 (F5-149, with the user's permission): gear drops more often, so the
    /// rewards and the draws after them differ. Taken again in Fase 6 (F6-4, with the user's permission): Torenschild and
    /// Kliefschild are ready bases (F6-2), so the shield slot draws from three bases.
    static let pinnedFingerprint = "42d92b6a50949846e0252f802939f0d2c7dbb513f196331479e27eaf68fb8cca"

    func test_UT_SHOP_05_defaultStreamIsBitIdentical() throws {
        let transcript = try defaultTranscript()
        let fingerprint = SHA256.hex(transcript)
        XCTAssertEqual(fingerprint, Self.pinnedFingerprint)
    }

    /// One call of every generator on a given stream, with its result as text.
    func calls(_ p: (profile: RulesetProfile, ruleset: Ruleset, db: ContentDatabase, balance: BalanceConfig))
        -> [(String, (inout RunState, RNGStream) throws -> String)] {
        let gear = GearFactory(database: p.db, balance: p.balance)
        let dice = DieDropFactory(database: p.db, balance: p.balance)
        return [
            ("drawRarity", { run, s in try RewardRules.drawRarity(floor: run.floor, &run, balance: p.balance, stream: s).rawValue }),
            ("make", { run, s in Self.json(try gear.make(floor: run.floor, stage: 1, &run, stream: s)) }),
            ("lines", { run, s in Self.json(try gear.lines(primary: "atk", rarity: .rare, floor: run.floor, stage: 2, &run, stream: s)) }),
            ("options", { run, s in Self.json(try dice.options(floor: run.floor, &run, stream: s)) }),
            ("optionsEmptyPool", { run, s in Self.json(try dice.options(floor: run.floor, pool: [], &run, stream: s)) }),
        ]
    }

    /// With `shop` only the stream `shop` moves: `rewards` and the other five streams keep their exact state.
    func test_UT_SHOP_05_shopStreamMovesOnlyShop() throws {
        for p in Self.profiles {
            for seed in Self.seeds {
                for floor in [1, 3, 6, 9, 10] {
                    for (name, call) in calls(p) {
                        var run = try newRun(p, seed: seed)
                        run.floor = floor
                        let original = run, before = run.rng
                        _ = try call(&run, .shop)
                        for stream in RNGStream.allCases where stream != .shop {
                            XCTAssertEqual(run.rng.state(of: stream), before.state(of: stream), "\(p.profile) \(seed) \(name): \(stream) moved")
                        }
                        XCTAssertNotEqual(run.rng.state(of: .shop), before.state(of: .shop), "\(name) draws from shop")
                        var rest = run
                        rest.rng = before
                        XCTAssertEqual(Self.json(rest), Self.json(original), "\(name): nothing but the RNG changes")
                    }
                }
            }
        }
    }

    /// The same draws in the same order on either stream: from equal stream states, `shop` gives the same result as
    /// `rewards` and ends in the same state (so the number of draws is equal), and the stream not used stays put.
    func test_UT_SHOP_05_sameDrawsOnEitherStream() throws {
        for p in Self.profiles {
            for seed in Self.seeds {
                for floor in 1...10 {
                    for (name, call) in calls(p) {
                        var viaRewards = try newRun(p, seed: seed)
                        viaRewards.floor = floor
                        let start = viaRewards.rng.state(of: .rewards)
                        var viaShop = viaRewards
                        viaShop.rng.with(.shop) { $0 = start }
                        let shopStart = viaRewards.rng.state(of: .shop)

                        let a = try call(&viaRewards, .rewards)
                        let b = try call(&viaShop, .shop)
                        XCTAssertEqual(a, b, "\(p.profile) \(seed) f\(floor) \(name): same result")
                        XCTAssertEqual(viaRewards.rng.state(of: .rewards), viaShop.rng.state(of: .shop),
                                       "\(name): same number and order of draws")
                        XCTAssertEqual(viaRewards.rng.state(of: .shop), shopStart, "\(name): shop untouched via rewards")
                        XCTAssertEqual(viaShop.rng.state(of: .rewards), start, "\(name): rewards untouched via shop")
                    }
                }
            }
        }
    }

    /// The explicit stream `rewards` is the default: every call site of the reward path keeps its draws.
    func test_UT_SHOP_05_explicitRewardsEqualsDefault() throws {
        for p in Self.profiles {
            let gear = GearFactory(database: p.db, balance: p.balance)
            let dice = DieDropFactory(database: p.db, balance: p.balance)
            for seed in Self.seeds {
                var a = try newRun(p, seed: seed), b = a
                for i in 0..<30 {
                    let floor = i % 10 + 1
                    XCTAssertEqual(try RewardRules.drawRarity(floor: floor, &a, balance: p.balance),
                                   try RewardRules.drawRarity(floor: floor, &b, balance: p.balance, stream: .rewards))
                    XCTAssertEqual(try gear.make(floor: floor, stage: i % 4 + 1, &a), try gear.make(floor: floor, stage: i % 4 + 1, &b, stream: .rewards))
                    XCTAssertEqual(try dice.options(floor: floor, &a), try dice.options(floor: floor, &b, stream: .rewards))
                    XCTAssertEqual(a.rng, b.rng)
                }
            }
        }
    }
}
