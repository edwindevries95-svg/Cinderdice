import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.6-2: the pure event rules (F5-78..F5-83, F5-89). UT-EVT-06..15 on rule level; the RunManager (5.6-5)
/// and the thief's fight and the chain curse (5.6-6) add the run level. The specs carry the catalog values (CATALOG
/// §11, F5-89 P1). Expected values are computed here with integer arithmetic, independent of the implementation.
final class EventRulesTests: XCTestCase {
    typealias Profile = (profile: RulesetProfile, ruleset: Ruleset, db: ContentDatabase, balance: BalanceConfig)
    static let core: Profile = (.core, .core, try! PackLoader.load(profile: .core).database, try! BalanceConfig.load(profile: .core))
    static let expanded: Profile = (.expanded, .expanded, try! PackLoader.load(profile: .expanded).database,
                                    try! BalanceConfig.load(profile: .expanded))
    static let seeds: [UInt64] = Array(1...200)

    // MARK: Catalog specs (CATALOG §11)

    static func spec(_ id: ContentID, _ pool: EventPool, _ options: [(String, Int)], _ numbers: [String: Double] = [:]) -> EventSpec {
        EventSpec(id: id, pool: pool, options: options.map { EventSpec.Option(key: $0.0, goldCost: $0.1) }, numbers: numbers)
    }
    static let pilgrim = spec("event.lost_pilgrim", .good, [("a", 0), ("b", 0)], ["healPct": 0.2, "gold": 30])
    static let candle = spec("event.candle_window", .good, [("a", 0)], ["blessings": 2])
    static let grave = spec("event.forgotten_grave", .good, [("a", 0), ("b", 0)], ["dieChance": 0.5, "hpLossPct": 0.15])
    static let well = spec("event.singing_well", .good, [("a", 0), ("b", 0)], ["potionCharges": 1, "tokens": 1])
    static let smith = spec("event.old_smith", .good, [("a", 0), ("b", 0)])
    static let raven = spec("event.raven_gift", .good, [("a", 0)], ["gold": 25])
    static let toll = spec("event.toll_gate", .bad, [("a", 30), ("b", 0)], ["hpLossPct": 0.15])
    static let chain = spec("event.chain_curse", .bad, [("a", 0), ("b", 50)], ["floors": 2])
    static let ash = spec("event.ash_rain", .bad, [("a", 0)], ["hpLossPct": 0.1])
    static let thief = spec("event.thief", .bad, [("a", 0), ("b", 0)], ["goldLossPct": 0.25, "winBonus": 20])
    static let withered = spec("event.withered_blessing", .bad, [("a", 0), ("b", 0)], ["hpLossPct": 0.2])
    static let crooked = spec("event.crooked_dice", .bad, [("a", 0), ("b", 40)])
    /// Step 5.8 (F5-126): Schaduw Groeit, the seventh bad event.
    static let grows = spec("event.shadow_grows", .bad, [("a", 0)], ["fromFloor": 3, "hpLossPct": 0.1])
    static let good = [pilgrim, candle, grave, well, smith, raven]
    static let bad = [toll, chain, ash, thief, withered, crooked, grows]

    // MARK: Helpers

    func rules(_ p: Profile = core) -> EventRules { EventRules(database: p.db, balance: p.balance) }

    func newRun(_ p: Profile = core, seed: UInt64 = 1) throws -> RunState {
        try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: p.ruleset, stage: "stage.gravefields",
                              meta: .empty, database: p.db, balance: p.balance)
    }

    func maxHP(_ run: RunState, _ p: Profile = core) -> Int {
        StatModifierStack(database: p.db, balance: p.balance).hero(run).combatStats.maxHP
    }

    /// round(n × percent / 100), half away from zero, for n ≥ 0 (integer arithmetic).
    func pct(_ n: Int, _ percent: Int) -> Int { (n * percent * 2 + 100) / 200 }

    /// The six streams other than `events`.
    func others(_ rng: RNGStreams) -> [RNGStream: SeededRNG] {
        Dictionary(uniqueKeysWithValues: RNGStream.allCases.filter { $0 != .events }.map { ($0, rng.state(of: $0)) })
    }

    func gear(_ p: Profile, _ rarity: Rarity, seed: UInt64) throws -> GearInstance {
        var scratch = try newRun(p, seed: seed)
        return try GearFactory(database: p.db, balance: p.balance).make(floor: 1, stage: 1, &scratch, minimumRarity: rarity)
    }

    // MARK: UT-EVT-06 HP and gold

    func test_UT_EVT_06_hpLossIsAPercentOfMaxHPRoundedHalfAwayAndNeverBelowOne() throws {
        let r = rules()
        for (spec, percent) in [(Self.ash, 10), (Self.toll, 15), (Self.withered, 20)] {
            let lossChoice: EventChoice = spec.id == "event.ash_rain" ? .option(0) : .option(1)
            for hp in [1, 2, 5, 10, 30, 1000] {
                var run = try newRun()
                let max = maxHP(run)
                run.hero.hp = min(hp, max)
                let before = run.hero.hp
                XCTAssertEqual(try r.apply(lossChoice, of: spec, to: &run), .done)
                XCTAssertEqual(run.hero.hp, Swift.max(1, before - pct(max, percent)), "\(spec.id) hp \(before)")
            }
        }
    }

    func test_UT_EVT_06_aHalfOfMaxHPRoundsAwayFromZero() throws {
        // A max HP that gives real halves: 55 × 10 % = 5.5 → 6, 25 × 10 % = 2.5 → 3, 33 × 15 % = 4.95 → 5,
        // 25 × 15 % = 3.75 → 4, 33 × 20 % = 6.6 → 7. Rounding down would give 5, 2, 4, 3 and 6.
        for (maxHP, cases) in [(55, [(Self.ash, 6), (Self.toll, 8), (Self.withered, 11)]),
                               (25, [(Self.ash, 3), (Self.toll, 4), (Self.withered, 5)]),
                               (33, [(Self.ash, 3), (Self.toll, 5), (Self.withered, 7)])] {
            let balance = try Self.core.balance.with { $0.hero.maxHP = maxHP }
            let r = EventRules(database: Self.core.db, balance: balance)
            for (spec, loss) in cases {
                var run = try newRun()
                XCTAssertEqual(r.maxHP(run), maxHP)
                run.hero.hp = maxHP
                _ = try r.apply(spec.id == "event.ash_rain" ? .option(0) : .option(1), of: spec, to: &run)
                XCTAssertEqual(run.hero.hp, maxHP - loss, "\(spec.id) max HP \(maxHP)")
            }
        }
    }

    func test_UT_EVT_06_healIsAPercentOfMaxHPUpToMaxHP() throws {
        let r = rules()
        for hp in [1, 7, 20] {
            var run = try newRun()
            let max = maxHP(run)
            run.hero.hp = hp
            _ = try r.apply(.option(0), of: Self.pilgrim, to: &run)
            XCTAssertEqual(run.hero.hp, Swift.min(max, hp + pct(max, 20)), "hp \(hp)")
        }
        var run = try newRun()
        run.hero.hp = maxHP(run) - 1
        _ = try r.apply(.option(0), of: Self.pilgrim, to: &run)
        XCTAssertEqual(run.hero.hp, maxHP(run), "the heal stops at max HP")
    }

    func test_UT_EVT_06_theRoundingHasItsEdges() throws {
        // 25 % of the gold: half away from zero (0.5 → 1, 1.5 → 2, 2.5 → 3; 0.25 → 0, 0.75 → 1).
        let r = rules()
        for (gold, lost) in [(0, 0), (1, 0), (2, 1), (3, 1), (6, 2), (10, 3), (101, 25), (102, 26)] {
            var run = try newRun()
            run.hero.gold = gold
            XCTAssertEqual(try r.apply(.option(0), of: Self.thief, to: &run), .done)
            XCTAssertEqual(run.hero.gold, gold - lost, "gold \(gold)")
            XCTAssertEqual(run.stats.goldEarned, 0, "lost gold counts nowhere")
        }
    }

    func test_UT_EVT_06_eventGoldIsEarnedOutsideTheTriggerBudget() throws {
        let r = rules()
        for (spec, choice, gold) in [(Self.raven, EventChoice.option(0), 25), (Self.pilgrim, .option(1), 30)] {
            var run = try newRun()
            run.hero.gold = 7
            run.stats.goldEarned = 7
            let (budget, counters) = (run.budget, run.counters)
            XCTAssertEqual(try r.apply(choice, of: spec, to: &run), .done)
            XCTAssertEqual(run.hero.gold, 7 + gold)
            XCTAssertEqual(run.stats.goldEarned, 7 + gold)
            XCTAssertEqual(run.budget, budget, "outside the trigger budget")
            XCTAssertEqual(run.counters, counters)
        }
    }

    // MARK: UT-EVT-07 legality (E6, E7, P4)

    func test_UT_EVT_07_aGoldCostIsLegalOnlyWithEnoughGold() throws {
        let r = rules()
        for (spec, index, cost) in [(Self.toll, 0, 30), (Self.chain, 1, 50), (Self.crooked, 1, 40)] {
            var run = try newRun()
            run.hero.gold = cost - 1
            XCTAssertFalse(try r.legalChoices(spec, in: run).contains(.option(index)), "\(spec.id) with \(cost - 1)")
            XCTAssertThrowsError(try r.apply(.option(index), of: spec, to: &run))
            run.hero.gold = cost
            XCTAssertTrue(try r.legalChoices(spec, in: run).contains(.option(index)), "\(spec.id) with \(cost)")
            _ = try r.apply(.option(index), of: spec, to: &run)
            XCTAssertEqual(run.hero.gold, 0, "\(spec.id): the cost is paid")
        }
    }

    func test_UT_EVT_07_anOptionWithoutPossibleEffectIsNotLegal() throws {
        let r = rules()
        var run = try newRun()
        XCTAssertEqual(try r.legalChoices(Self.pilgrim, in: run), [.option(1)], "full HP: no heal")
        XCTAssertEqual(try r.legalChoices(Self.withered, in: run), [.option(1)], "no blessing to lose")
        XCTAssertFalse(try r.legalChoices(Self.smith, in: run).contains { if case .upgradeGear = $0 { return true }; return false },
                       "no gear to upgrade")
        run.hero.potionCharges = run.hero.potionCapacity
        XCTAssertEqual(try r.legalChoices(Self.well, in: run), [.option(1)], "potion charges full")
        run.hero.engravingTokens = Self.core.balance.caps.engravingTokensMax
        XCTAssertEqual(try r.legalChoices(Self.well, in: run), [], "both full")
        run.hero.potionCharges = 0
        XCTAssertEqual(try r.legalChoices(Self.well, in: run), [.option(0)], "tokens full")
        run.hero.hp = 1
        run.hero.blessings = ["bless.anvil"]
        XCTAssertEqual(try r.legalChoices(Self.pilgrim, in: run), [.option(0), .option(1)])
        XCTAssertEqual(try r.legalChoices(Self.withered, in: run), [.option(0), .option(1)])
    }

    func test_UT_EVT_07_everyBadEventThatCanBeDrawnHasALegalOption() throws {
        // Issue #43 (F5-90): an event is drawn only when it has a legal option now, in both pools. The worst state for
        // the options: no gold, no blessing, 1 HP, no die in the Slagrij. Five bad events keep a legal option; De
        // Scheve Teerling has none and is not drawn, so the cycle state does not change for it.
        let r = rules()
        var run = try newRun()
        run.hero.gold = 0
        run.hero.blessings = []
        run.hero.hp = 1
        for i in run.hero.dice.indices { run.hero.dice[i].location = .reserve(i) }
        let allowed = try r.allowed(Self.bad, pool: .bad, in: run)
        XCTAssertEqual(allowed, Self.bad.map(\.id).filter { $0 != "event.crooked_dice" }.sorted())
        for spec in Self.bad where allowed.contains(spec.id) {
            XCTAssertFalse(try r.legalChoices(spec, in: run).isEmpty, "\(spec.id)")
        }
        XCTAssertEqual(try r.legalChoices(Self.crooked, in: run), [])
        run.hero.gold = 40
        XCTAssertEqual(try r.legalChoices(Self.crooked, in: run), [.option(1)], "B with exactly 40 gold, never less")
        XCTAssertTrue(try r.allowed(Self.bad, pool: .bad, in: run).contains("event.crooked_dice"))
        // Drawing never gives the skipped event and leaves the cycle alone for it.
        run.hero.gold = 39
        let without = try r.allowed(Self.bad, pool: .bad, in: run)
        for seed in Self.seeds.prefix(50) {
            var rng = RNGStreams(seed: seed)
            var cycle = EventCycleState()
            for _ in 0..<(3 * without.count) {
                XCTAssertNotEqual(EventCycle.draw(from: without, cycle: &cycle, rng: &rng), "event.crooked_dice")
                XCTAssertFalse(cycle.used.contains("event.crooked_dice"))
            }
        }
    }

    func test_UT_EVT_07_everyDrawableEventHasALegalOptionInManyStates() throws {
        // Over many varied states: every event that `allowed` returns, in both pools, has a legal choice, and every
        // legal choice applies without an error.
        let r = rules()
        for seed in Self.seeds.prefix(60) {
            var run = try newRun(seed: seed)
            run.hero.gold = Int(seed % 7) * 10
            run.hero.hp = Int(seed % 5) + 1
            run.hero.potionCharges = Int(seed % 3) == 0 ? run.hero.potionCapacity : 0
            run.hero.engravingTokens = Int(seed % 2) == 0 ? Self.core.balance.caps.engravingTokensMax : 0
            run.hero.blessings = Array(Self.core.db.ready(.bless).map(\.id).prefix(Int(seed % 6)))
            if seed % 4 == 0 { for i in run.hero.dice.indices { run.hero.dice[i].location = .reserve(i) } }
            for pool in EventPool.allCases {
                let specs = Self.good + Self.bad
                for id in try r.allowed(specs, pool: pool, in: run) {
                    let spec = specs.first { $0.id == id }!
                    let choices = try r.legalChoices(spec, in: run)
                    XCTAssertFalse(choices.isEmpty, "seed \(seed) \(id)")
                    for choice in choices.prefix(20) {
                        var copy = run
                        XCTAssertNoThrow(try r.apply(choice, of: spec, to: &copy), "seed \(seed) \(id) \(choice)")
                    }
                }
            }
        }
    }

    func test_UT_EVT_07_aGoodEventWithoutLegalOptionIsNotAllowedAndNotDrawn() throws {
        // P4: Kaars in het Raam without an available blessing and Zingende Put with everything full are skipped; the
        // cycle state does not change for them.
        let r = rules()
        var run = try newRun()
        run.hero.blessings = Self.core.db.ready(.bless).map(\.id)
        run.hero.potionCharges = run.hero.potionCapacity
        run.hero.engravingTokens = Self.core.balance.caps.engravingTokensMax
        let allowed = try r.allowed(Self.good, pool: .good, in: run)
        XCTAssertFalse(allowed.contains("event.candle_window"))
        XCTAssertFalse(allowed.contains("event.singing_well"))
        XCTAssertTrue(allowed.contains("event.raven_gift"))
        XCTAssertEqual(try r.allowed(Self.good + Self.bad, pool: .good, in: run), allowed, "only the good pool")
        for seed in Self.seeds.prefix(50) {
            var rng = RNGStreams(seed: seed)
            var cycle = EventCycleState()
            for _ in 0..<(2 * allowed.count) {
                let id = EventCycle.draw(from: allowed, cycle: &cycle, rng: &rng)!
                XCTAssertTrue(allowed.contains(id))
                XCTAssertFalse(cycle.used.contains("event.candle_window") || cycle.used.contains("event.singing_well"))
            }
        }
        // Only skipped events left: nothing is drawn and the cycle stays as it is.
        var rng = RNGStreams(seed: 1)
        var cycle = EventCycleState(used: ["event.raven_gift"], last: "event.raven_gift")
        let (rngBefore, cycleBefore) = (rng, cycle)
        let onlySkipped = try r.allowed([Self.candle, Self.well], pool: .good, in: run)
        XCTAssertNil(EventCycle.draw(from: onlySkipped, cycle: &cycle, rng: &rng))
        XCTAssertEqual(rng, rngBefore)
        XCTAssertEqual(cycle, cycleBefore)
    }

    func test_UT_EVT_07_aSpecMustMatchItsHandler() throws {
        let r = rules()
        let run = try newRun()
        XCTAssertThrowsError(try r.legalChoices(EventRulesTests.spec("event.unknown", .bad, [("a", 0)]), in: run)) {
            XCTAssertEqual($0 as? EventRules.Error, .noHandler("event.unknown"))
        }
        XCTAssertThrowsError(try r.legalChoices(EventRulesTests.spec("event.toll_gate", .bad, [("b", 0), ("a", 30)]), in: run)) {
            XCTAssertEqual($0 as? EventRules.Error, .optionsMismatch("event.toll_gate"))
        }
        XCTAssertEqual(Set(EventRules.handlers.keys), Set((Self.good + Self.bad).map(\.id)), "thirteen events, Schaduw Groeit included since 5.8")
    }

    // MARK: UT-EVT-08 Pelgrim, Kraaiengift, Asregen, Tolpoort

    func test_UT_EVT_08_simpleEvents() throws {
        let r = rules()
        var run = try newRun()
        run.hero.gold = 40
        let max = maxHP(run)
        _ = try r.apply(.option(0), of: Self.toll, to: &run)
        XCTAssertEqual(run.hero.gold, 10)
        XCTAssertEqual(run.hero.hp, max, "paying costs no HP")
        _ = try r.apply(.option(0), of: Self.ash, to: &run)
        XCTAssertEqual(run.hero.hp, max - pct(max, 10))
        _ = try r.apply(.option(1), of: Self.pilgrim, to: &run)
        XCTAssertEqual(run.hero.gold, 40)
        _ = try r.apply(.option(0), of: Self.raven, to: &run)
        XCTAssertEqual(run.hero.gold, 65)
        XCTAssertEqual(run.stats.goldEarned, 55)
    }

    // MARK: UT-EVT-09 Zingende Put, Verdorde Zegen

    func test_UT_EVT_09_singingWellGivesOneChargeOrOneToken() throws {
        let r = rules()
        var run = try newRun()
        run.hero.potionCharges = 0
        _ = try r.apply(.option(0), of: Self.well, to: &run)
        XCTAssertEqual(run.hero.potionCharges, 1)
        _ = try r.apply(.option(1), of: Self.well, to: &run)
        XCTAssertEqual(run.hero.engravingTokens, 1)
        run.hero.potionCharges = run.hero.potionCapacity - 1
        _ = try r.apply(.option(0), of: Self.well, to: &run)
        XCTAssertEqual(run.hero.potionCharges, run.hero.potionCapacity)
        run.hero.engravingTokens = Self.core.balance.caps.engravingTokensMax - 1
        _ = try r.apply(.option(1), of: Self.well, to: &run)
        XCTAssertEqual(run.hero.engravingTokens, Self.core.balance.caps.engravingTokensMax)
    }

    func test_UT_EVT_09_witheredBlessingLosesOneUniformBlessing() throws {
        let r = rules()
        let owned = Array(Self.core.db.ready(.bless).map(\.id).prefix(4))
        var lost = Dictionary(uniqueKeysWithValues: owned.map { ($0, 0) })
        for seed in UInt64(1)...2000 {
            var run = try newRun(seed: seed)
            run.hero.blessings = owned
            _ = try r.apply(.option(0), of: Self.withered, to: &run)
            XCTAssertEqual(run.hero.blessings.count, owned.count - 1)
            lost[Set(owned).subtracting(run.hero.blessings).first!]! += 1
        }
        // χ² for df 3 at p = 0.001: 16.27.
        let chi = owned.reduce(0.0) { $0 + pow(Double(lost[$1]!) - 500, 2) / 500 }
        XCTAssertLessThan(chi, 16.27)
        var run = try newRun()
        run.hero.blessings = owned
        let hp = run.hero.hp
        _ = try r.apply(.option(1), of: Self.withered, to: &run)
        XCTAssertEqual(run.hero.blessings, owned)
        XCTAssertEqual(run.hero.hp, hp - pct(maxHP(run), 20))
    }

    // MARK: UT-EVT-10 Kaars in het Raam

    func test_UT_EVT_10_candleWindowOffersTwoBlessingsFromEvents() throws {
        let r = rules()
        let ready = Self.core.db.ready(.bless).map(\.id)
        for seed in Self.seeds {
            var run = try newRun(seed: seed)
            run.hero.blessings = [ready[0]]
            let before = run.rng
            guard case .offerBlessings(let options) = try r.apply(.option(0), of: Self.candle, to: &run) else {
                return XCTFail("seed \(seed)")
            }
            XCTAssertEqual(options.count, 2)
            XCTAssertEqual(Set(options).count, 2)
            XCTAssertFalse(options.contains(ready[0]), "never one already owned")
            XCTAssertTrue(Set(options).isSubset(of: ready))
            XCTAssertEqual(others(run.rng), others(before), "only events moves")
            XCTAssertEqual(run.hero.blessings, [ready[0]], "the choice follows in phase choice")
        }
        var run = try newRun()
        run.hero.blessings = Array(ready.dropLast())
        XCTAssertEqual(try r.apply(.option(0), of: Self.candle, to: &run), .offerBlessings([ready.last!]), "fewer when fewer are left")
    }

    // MARK: UT-EVT-11 Vergeten Graf

    func test_UT_EVT_11_graveGearIsAtLeastUncommon() throws {
        let r = rules()
        for seed in Self.seeds {
            var run = try newRun(seed: seed)
            let before = run.rng
            guard case .offerGear(let gear) = try r.apply(.option(0), of: Self.grave, to: &run) else { return XCTFail("seed \(seed)") }
            XCTAssertGreaterThanOrEqual(gear.rarity, .uncommon, "seed \(seed)")
            XCTAssertEqual(others(run.rng), others(before))
            XCTAssertTrue(run.hero.gear.isEmpty, "equip or discard follows in phase reward")
        }
    }

    func test_UT_EVT_11_graveDiggingIsAFairCoin() throws {
        let r = rules()
        var dice = 0, losses = 0
        for seed in UInt64(1)...1000 {
            var run = try newRun(seed: seed)
            let hp = run.hero.hp
            let before = run.rng
            switch try r.apply(.option(1), of: Self.grave, to: &run) {
            case .offerDie(let id):
                dice += 1
                XCTAssertEqual(Self.core.db[id]?.rarity, .rare, "core has a rare stone with unlock default")
                XCTAssertEqual(run.hero.hp, hp)
            case .done:
                losses += 1
                XCTAssertEqual(run.hero.hp, hp - pct(maxHP(run), 15))
            default: XCTFail("seed \(seed)")
            }
            XCTAssertEqual(others(run.rng), others(before))
        }
        XCTAssertEqual(dice + losses, 1000)
        XCTAssertLessThan(abs(dice - 500), 60, "50 % ± 3.8σ")
    }

    func test_UT_EVT_11_aGivenRarityReplacesTheRarityDraw() throws {
        // F5-89: `rarity` skips the rarity draw; the search of F5-50 starts there (down first, then up).
        let p = Self.core
        let dice = DieDropFactory(database: p.db, balance: p.balance)
        let commons = dice.pool(p.ruleset).filter { $0.rarity == .common }
        for seed in Self.seeds.prefix(50) {
            var run = try newRun(seed: seed)
            var expected = run.rng
            _ = expected.with(.events) { $0.nextInt(upperBound: commons.count) }
            let found = try dice.options(floor: 1, pool: commons, &run, count: 1, rarity: .rare, stream: .events)
            XCTAssertEqual(found.count, 1)
            XCTAssertTrue(commons.map(\.id).contains(found[0]), "no rare or uncommon in this pool: down to common")
            XCTAssertEqual(run.rng, expected, "only the index draw, no rarity draw")
        }
    }

    // MARK: UT-EVT-12 Oude Smid

    func test_UT_EVT_12_smithRaisesOneGearRarityAndDrawsItsLinesAgain() throws {
        let r = rules()
        for (from, to) in [(Rarity.common, Rarity.uncommon), (.uncommon, .rare)] {
            for seed in Self.seeds.prefix(40) {
                var run = try newRun(seed: seed)
                let item = try gear(Self.core, from, seed: seed)
                guard item.rarity == from else { continue }
                let slot = Self.core.db[item.defID]!.gearBaseData!.slot.rawValue
                run.hero.gear[slot] = item
                XCTAssertTrue(try r.legalChoices(Self.smith, in: run).contains(.upgradeGear(slot: slot)))
                let before = run.rng
                XCTAssertEqual(try r.apply(.upgradeGear(slot: slot), of: Self.smith, to: &run), .done)
                let new = run.hero.gear[slot]!
                XCTAssertEqual(new.rarity, to)
                XCTAssertEqual(new.defID, item.defID)
                XCTAssertEqual(new.lines.count, item.lines.count + Self.core.balance.rarity.bonusLines[to.rawValue]!
                               - Self.core.balance.rarity.bonusLines[from.rawValue]!)
                if let primary = Self.core.db[item.defID]!.gearBaseData!.primary { XCTAssertEqual(new.lines.first?.stat, primary) }
                XCTAssertEqual(others(run.rng), others(before))
            }
        }
        var run = try newRun()
        let rare = try gear(Self.core, .rare, seed: 3)
        run.hero.gear[Self.core.db[rare.defID]!.gearBaseData!.slot.rawValue] = rare
        XCTAssertFalse(try r.legalChoices(Self.smith, in: run).contains { if case .upgradeGear = $0 { return true }; return false },
                       "rare is the highest the smith reaches")
    }

    func test_UT_EVT_12_smithReshapesThenEngravesTheSameDie() throws {
        let r = rules()
        var run = try newRun()
        let die = r.rowDice(run)[0]
        let choices = try r.legalChoices(Self.smith, in: run).filter { if case .reshape = $0 { return true }; return false }
        XCTAssertEqual(choices.count, r.rowDice(run).count * 15, "every die of the Slagrij, every pair of faces")
        let crucible = Crucible(database: Self.core.db, balance: Self.core.balance)
        var expected = run
        try crucible.rearrange(die.iid, 0, 5, in: &expected)
        let before = run.rng
        XCTAssertEqual(try r.apply(.reshape(die: die.iid, faceA: 0, faceB: 5), of: Self.smith, to: &run), .smithEngrave(die: die.iid))
        XCTAssertEqual(run, expected)
        XCTAssertEqual(run.rng, before, "no draw")
        // Since 5.6-5 the free engraving of the second node uses the Crucible's event source, which works only in phase
        // `event` (F5-95 B-1); the RunManager is in that phase here.
        run.phase = .event
        expected.phase = .event
        let engrave = try r.engraveChoices(die: die.iid, in: run)
        XCTAssertFalse(engrave.contains(.skipEngraving(die: die.iid)), "skipping only when engraving is impossible")
        XCTAssertThrowsError(try r.applyEngraving(.skipEngraving(die: die.iid), to: &run))
        XCTAssertEqual(run, expected, "a refused choice changes nothing")
        XCTAssertEqual(try r.applyEngraving(engrave[0], to: &run), .done)
        guard case .engrave(_, let face) = engrave[0] else { return XCTFail() }
        XCTAssertEqual(run.hero.dice.first { $0.iid == die.iid }!.engravings[face], 1)
    }

    func test_UT_EVT_12_smithSkipsTheEngravingOnlyAtTheLimit() throws {
        let r = rules()
        var run = try newRun()
        let i = run.hero.dice.firstIndex { $0.location.area == .row }!
        run.hero.dice[i].engravings = [Self.core.balance.caps.engravingsPerDie, 0, 0, 0, 0, 0]
        let iid = run.hero.dice[i].iid
        XCTAssertEqual(try r.engraveChoices(die: iid, in: run), [.skipEngraving(die: iid)])
        let before = run
        XCTAssertThrowsError(try r.applyEngraving(.engrave(die: iid, face: 1), to: &run))
        XCTAssertEqual(run, before)
        XCTAssertEqual(try r.applyEngraving(.skipEngraving(die: iid), to: &run), .done)
        XCTAssertEqual(run, before, "skipping changes nothing")
    }

    // MARK: UT-EVT-13 De Scheve Teerling

    func test_UT_EVT_13_crookedDiceLowersTheHighestFaceOfOneRowDie() throws {
        let r = rules()
        let crucible = Crucible(database: Self.core.db, balance: Self.core.balance)
        var hits: [DieIID: Int] = [:]
        for seed in UInt64(1)...600 {
            var run = try newRun(seed: seed)
            let before = run
            _ = try r.apply(.option(0), of: Self.crooked, to: &run)
            let changed = run.hero.dice.indices.filter { run.hero.dice[$0] != before.hero.dice[$0] }
            XCTAssertEqual(changed.count, 1, "seed \(seed): exactly one die")
            let die = before.hero.dice[changed[0]]
            XCTAssertEqual(die.location.area, .row)
            hits[die.iid, default: 0] += 1
            let old = try crucible.resolve(before, die.iid).die, new = try crucible.resolve(run, die.iid).die
            let values = (0..<6).map { old.rawValue($0) }
            let face = values.firstIndex(of: values.max()!)!
            for f in 0..<6 { XCTAssertEqual(new.rawValue(f), values[f] - (f == face ? 1 : 0), "seed \(seed) face \(f)") }
            XCTAssertEqual(others(run.rng), others(before.rng))
        }
        let row = try r.rowDice(newRun())
        XCTAssertEqual(Set(hits.keys), Set(row.map(\.iid)), "every die of the Slagrij can be hit")
        XCTAssertEqual(hits.values.reduce(0, +), 600)
    }

    func test_UT_EVT_13_aTieGoesToTheLowestFace() throws {
        let r = rules()
        var run = try newRun()
        let row = r.rowDice(run)
        for d in run.hero.dice.indices where run.hero.dice[d].location.area == .row {
            run.hero.dice[d].faceOverrides = ["2": FaceSpec(value: 8, special: nil), "4": FaceSpec(value: 8, special: nil)]
        }
        let crucible = Crucible(database: Self.core.db, balance: Self.core.balance)
        for d in row { XCTAssertEqual(try r.highestFace(d.iid, run), 2) }
        let before = run
        _ = try r.apply(.option(0), of: Self.crooked, to: &run)
        let changed = run.hero.dice.first { die in die != before.hero.dice.first { $0.iid == die.iid }! }!
        XCTAssertEqual(try crucible.resolve(run, changed.iid).die.rawValue(2), 7)
        XCTAssertEqual(try crucible.resolve(run, changed.iid).die.rawValue(4), 8)
        var paid = before
        paid.hero.gold = 45
        _ = try r.apply(.option(1), of: Self.crooked, to: &paid)
        XCTAssertEqual(paid.hero.gold, 5)
        XCTAssertEqual(paid.hero.dice, before.hero.dice)
    }

    func test_UT_EVT_13_onlyDiceTheCurseCanLowerAreDrawn() throws {
        // Issue #43 (F5-90): A is legal only with at least one die in the Slagrij whose highest face really drops by 1,
        // and the draw is uniform over only those dice.
        let r = rules()
        var run = try newRun()
        let row = run.hero.dice.indices.filter { run.hero.dice[$0].location.area == .row }
        XCTAssertGreaterThanOrEqual(row.count, 2)
        let zero = FaceSpec(value: Self.core.balance.caps.faceValueMin, special: nil)
        let flat = Dictionary(uniqueKeysWithValues: (0..<6).map { (String($0), zero) })
        for i in row { run.hero.dice[i].faceOverrides = flat; run.hero.dice[i].engravings = [0, 0, 0, 0, 0, 0] }
        XCTAssertEqual(try r.curseTargets(run), [])
        XCTAssertFalse(try r.legalChoices(Self.crooked, in: run).contains(.option(0)), "no die can be lowered")
        // One die gets a face of 1 back: it is the only target, on every seed.
        run.hero.dice[row[1]].faceOverrides["3"] = FaceSpec(value: 1, special: nil)
        let target = run.hero.dice[row[1]].iid
        XCTAssertEqual(try r.curseTargets(run), [target])
        for seed in Self.seeds.prefix(50) {
            var copy = run
            copy.rng = RNGStreams(seed: seed)
            _ = try r.apply(.option(0), of: Self.crooked, to: &copy)
            XCTAssertEqual(copy.hero.dice[row[1]].faceOverrides["3"]?.value, 0, "seed \(seed)")
            for i in row where i != row[1] { XCTAssertEqual(copy.hero.dice[i], run.hero.dice[i]) }
        }
        // An engraving on a face of 0 also counts: the curse takes the engraving.
        run.hero.dice[row[0]].engravings = [0, 0, 1, 0, 0, 0]
        XCTAssertEqual(Set(try r.curseTargets(run)), Set([target, run.hero.dice[row[0]].iid]))
        var hits: [DieIID: Int] = [:]
        for seed in UInt64(1)...1000 {
            var copy = run
            copy.rng = RNGStreams(seed: seed)
            _ = try r.apply(.option(0), of: Self.crooked, to: &copy)
            let changed = row.filter { copy.hero.dice[$0] != run.hero.dice[$0] }
            XCTAssertEqual(changed.count, 1)
            hits[run.hero.dice[changed[0]].iid, default: 0] += 1
        }
        XCTAssertEqual(Set(hits.keys), Set([target, run.hero.dice[row[0]].iid]), "never a die the curse cannot lower")
        XCTAssertLessThan(abs(hits[target]! - 500), 60, "uniform over the two targets")
    }

    // MARK: UT-EVT-14 Ketenvloek and Diefstal (outcome level)

    func test_UT_EVT_14_chainCurseAndThiefGiveTheirOutcome() throws {
        let r = rules()
        var run = try newRun()
        run.hero.gold = 60
        let before = run
        XCTAssertEqual(try r.apply(.option(0), of: Self.chain, to: &run), .curse(modifier: "modifier.curse_slow", floors: 2))
        XCTAssertEqual(run, before, "the curse is applied by the run (5.6-3/5.6-6)")
        XCTAssertEqual(try r.apply(.option(1), of: Self.chain, to: &run), .done)
        XCTAssertEqual(run.hero.gold, 10)
        for (gold, stolen) in [(0, 0), (2, 1), (10, 3), (60, 15)] {
            var t = before
            t.hero.gold = gold
            XCTAssertEqual(try r.apply(.option(1), of: Self.thief, to: &t), .thiefFight(stolenGold: stolen), "gold \(gold)")
            XCTAssertEqual(t.hero.gold, gold - stolen, "taken first (F5-85)")
            XCTAssertEqual(t.stats.goldEarned, before.stats.goldEarned)
        }
    }

    // MARK: UT-EVT-15 RNG and transactions

    /// Every legal first-node choice of every event in a varied state, with the run before.
    func everyChoice(seed: UInt64) throws -> [(EventSpec, EventChoice, RunState)] {
        var run = try newRun(seed: seed)
        run.hero.gold = 100
        run.hero.hp = 5
        run.hero.potionCharges = 0
        run.hero.blessings = ["bless.anvil", "bless.ember"]
        let item = try gear(Self.core, .common, seed: seed)
        if item.rarity == .common { run.hero.gear[Self.core.db[item.defID]!.gearBaseData!.slot.rawValue] = item }
        return try (Self.good + Self.bad).flatMap { spec in try rules().legalChoices(spec, in: run).map { (spec, $0, run) } }
    }

    func test_UT_EVT_15_onlyEventsMovesAndOnlyRandomChoicesDraw() throws {
        let random: Set<ContentID> = ["event.candle_window", "event.forgotten_grave", "event.withered_blessing", "event.crooked_dice"]
        for seed in Self.seeds.prefix(20) {
            for (spec, choice, before) in try everyChoice(seed: seed) {
                var run = before
                _ = try rules().apply(choice, of: spec, to: &run)
                XCTAssertEqual(others(run.rng), others(before.rng), "\(spec.id) \(choice)")
                let upgrade: Bool = { if case .upgradeGear = choice { return true }; return false }()
                let draws = upgrade || spec.id == "event.forgotten_grave" || (random.contains(spec.id) && choice == .option(0))
                let drew = run.rng.state(of: .events) != before.rng.state(of: .events)
                XCTAssertEqual(drew, draws, "\(spec.id) \(choice)")
            }
        }
    }

    func test_UT_EVT_15_theSameStateGivesTheSameResult() throws {
        for seed in Self.seeds.prefix(20) {
            for (spec, choice, before) in try everyChoice(seed: seed) {
                var a = before, b = before
                XCTAssertEqual(try rules().apply(choice, of: spec, to: &a), try rules().apply(choice, of: spec, to: &b))
                XCTAssertEqual(a, b, "\(spec.id) \(choice)")
            }
        }
    }

    func test_UT_EVT_15_aFailedChoiceChangesNothing() throws {
        let r = rules()
        var run = try newRun()
        run.hero.gold = 100
        let before = run
        // Illegal choices.
        XCTAssertThrowsError(try r.apply(.option(2), of: Self.toll, to: &run))
        XCTAssertThrowsError(try r.apply(.upgradeGear(slot: "weapon"), of: Self.smith, to: &run))
        XCTAssertThrowsError(try r.apply(.engrave(die: DieIID(1), face: 0), of: Self.smith, to: &run))
        XCTAssertThrowsError(try r.apply(.option(0), of: Self.withered, to: &run))
        XCTAssertEqual(run, before)
        // An error after the cost was taken and before the effect: the cost is not taken either.
        let broken = EventRulesTests.spec("event.toll_gate", .bad, [("a", 30), ("b", 30)])
        XCTAssertThrowsError(try r.apply(.option(1), of: broken, to: &run)) {
            XCTAssertEqual($0 as? EventRules.Error, .missingNumber("event.toll_gate", "hpLossPct"))
        }
        XCTAssertEqual(run, before, "gold, HP and every stream unchanged")
        let brokenGrave = EventRulesTests.spec("event.forgotten_grave", .good, [("a", 0), ("b", 0)], ["dieChance": 0])
        XCTAssertThrowsError(try r.apply(.option(1), of: brokenGrave, to: &run))
        XCTAssertEqual(run, before, "also after a draw from events")
    }
}
