import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.7, block 1 (steps 3–5): the Bouwveld, the beacon gold and the Fortuinrad on the board (F5-99..F5-101).
/// UT-ENC-01..04, UT-BRD-08, PT-05 (beacons ≤ 10), the Gokkerskrocht before block 2, and the stream `minigame` in whole
/// runs (only that stream shifted). Expected values are computed here independently: the faces from a copy of the
/// stream, the beacon tiles by walking the board, the gold from the numbers of CATALOG §2, D30 and BALANCING §7.
/// Everything is written in temporary directories only.
final class MinigameTests: XCTestCase {
    var dir: URL!
    struct World { let profile: RulesetProfile; let ruleset: Ruleset; let db: ContentDatabase; let balance: BalanceConfig }
    static let worlds: [World] = [RulesetProfile.core, .expanded].map { profile in
        World(profile: profile, ruleset: profile == .core ? .core : .expanded,
              db: try! PackLoader.load(profile: profile).database, balance: try! BalanceConfig.load(profile: profile))
    }
    static var expanded: World { worlds[1] }
    var db: ContentDatabase { Self.expanded.db }
    var balance: BalanceConfig { Self.expanded.balance }

    static let builderField: ContentID = "tile.builder_field"
    static let fortuneWheel: ContentID = "tile.fortune_wheel"
    static let gamblersCrypt: ContentID = "tile.gamblers_crypt"
    /// The Bouwveld corner (GAME_DESIGN §4.1).
    static let builderIndex = 6

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-minigames-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func newRun(_ w: World = MinigameTests.expanded, seed: UInt64) throws -> RunManager {
        let run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: w.ruleset,
                                        stage: "stage.gravefields", meta: .empty, database: w.db, balance: w.balance)
        return try RunManager(run: run, database: w.db, balance: w.balance)
    }

    /// A run in movement preview whose roll ends on `target` without passing de Poort (the first seed from `seed` whose
    /// roll fits). `prepare` may change the run before the preview.
    func landing(at target: Int, tile: ContentID? = nil, seed: UInt64, prepare: (inout RunState) -> Void = { _ in }) throws -> RunManager {
        for s in seed..<(seed + 200) {
            var m = try newRun(seed: s)
            _ = try m.apply(.beginRun)
            _ = try m.apply(.rollMovement)
            var r = m.run
            let total = r.pendingMove!.roll.movementTotal
            guard total >= 1, total <= target else { continue }
            r.board.position = target - total
            if let tile { r.board.tiles[target] = tile }
            prepare(&r)
            return try RunManager(run: r, database: db, balance: balance)
        }
        throw XCTSkip("no seed lands on \(target)")
    }

    /// A side tile that is not the Smous, at least 6 tiles from de Poort, for the Fortuinrad.
    func wheelIndex(_ run: RunState) throws -> Int {
        let generator = try BoardGenerator(database: db, balance: balance, ruleset: run.ruleset)
        return try XCTUnwrap(generator.sideIndices.first { $0 >= 13 && $0 != run.board.shopIndex })
    }

    /// A Fortuinrad landing whose Lotsteen shows `face` (predicted from a copy of the stream `minigame`).
    func wheel(face: Int, from seed: UInt64 = 0x57_0001, prepare: (inout RunState) -> Void = { _ in }) throws -> RunManager {
        try wheelAndSeed(face: face, from: seed, prepare: prepare).0
    }

    func wheelAndSeed(face: Int, from seed: UInt64, prepare: (inout RunState) -> Void = { _ in }) throws -> (RunManager, UInt64) {
        for s in seed..<(seed + 400) {
            var m = try newRun(seed: s)
            _ = try m.apply(.beginRun)
            _ = try m.apply(.rollMovement)
            var r = m.run
            let target = try wheelIndex(r)
            r.board.position = target - r.pendingMove!.roll.movementTotal
            r.board.tiles[target] = Self.fortuneWheel
            prepare(&r)
            var copy = r.rng
            if copy.with(.minigame, { $0.nextInt(upperBound: 6) }) + 1 == face { return (try RunManager(run: r, database: db, balance: balance), s) }
        }
        throw XCTSkip("no seed shows face \(face)")
    }

    /// The streams other than `minigame` are unchanged from `before` to `after`.
    func assertOtherStreamsUnchanged(_ before: RunState, _ after: RunState, _ label: String = "") {
        for stream in RNGStream.allCases where stream != .minigame {
            XCTAssertEqual(after.rng.state(of: stream), before.rng.state(of: stream), "\(label) \(stream)")
        }
    }

    /// The tiles passed by `walk` without the landing tile.
    func passed(_ events: [RunEvent]) -> [Int] {
        events.compactMap { if case .movement(.passed(let i)) = $0 { return i }; return nil }
    }

    func beaconGold(_ events: [RunEvent]) -> [RunEvent] {
        events.filter { if case .beaconGold = $0 { return true }; return false }
    }

    // MARK: UT-ENC-01 — Bouwveld

    /// ⌊sum/2⌋ with at least 1 and at most 5 (CATALOG §2), for every sum of two dice and the edges.
    func test_UT_ENC_01_theBeaconCountIsHalfTheSumBetweenOneAndFive() {
        let expected = [0: 1, 1: 1, 2: 1, 3: 1, 4: 2, 5: 2, 6: 3, 7: 3, 8: 4, 9: 4, 10: 5, 11: 5, 12: 5, 18: 5, -1: 1]
        for (sum, count) in expected {
            XCTAssertEqual(MinigameRules.beaconCount(sum: sum, min: 1, max: 5), count, "sum \(sum)")
        }
    }

    /// Landing on the Bouwveld rolls the 2 Padstenen apart from stream `minigame` only (two draws, path faces 1–6, the
    /// pending move is not reused) and places ⌊sum/2⌋ beacons on the next tiles without one, from position + 1
    /// clockwise, skipping tiles that have one. The run is back on the board; nothing else changes.
    func test_UT_ENC_01_theBouwveldRollsTheTwoPadstenenAndPlacesBeacons() throws {
        var seen: Set<Int> = []
        for (k, seed) in [UInt64(0x57_0101), 0x57_0201, 0x57_0301, 0x57_0401].enumerated() {
            let existing = k.isMultiple(of: 2) ? [] : [7, 9]
            var m = try landing(at: Self.builderIndex, seed: seed) { $0.board.beacons = existing }
            let before = m.run
            XCTAssertEqual(before.board.tiles[Self.builderIndex], Self.builderField)
            let events = try m.apply(.confirmMovement)
            let after = m.run

            // The roll: exactly two draws from `minigame` (a copy of the stream predicts them), path faces 1–6.
            var stream = before.rng
            let draws = stream.with(.minigame) { r in [r.nextInt(upperBound: 6), r.nextInt(upperBound: 6)] }
            XCTAssertEqual(after.rng.state(of: .minigame), stream.state(of: .minigame), "two draws, nothing else")
            assertOtherStreamsUnchanged(before, after, "seed \(seed)")
            let built = try XCTUnwrap(events.compactMap { e -> ([Int], [Int])? in
                if case .beaconsBuilt(let roll, let placed) = e { return (roll, placed) }; return nil
            }.first)
            XCTAssertEqual(built.0.count, 2)
            XCTAssertTrue(built.0.allSatisfy { (1...6).contains($0) }, "\(built.0)")
            XCTAssertEqual(built.0, draws.map { $0 + 1 }, "the default Padstenen show their face 1–6 in order")
            seen.insert(built.0.reduce(0, +))

            // The tiles: from 7 clockwise, skipping 7 and 9 when they hold a beacon.
            let count = max(1, min(5, built.0.reduce(0, +) / 2))
            let free = (7..<24).filter { !existing.contains($0) }
            XCTAssertEqual(built.1, Array(free.prefix(count)), "seed \(seed)")
            XCTAssertEqual(after.board.beacons, (existing + built.1).sorted())
            XCTAssertEqual(events.last, .beaconsBuilt(roll: built.0, placed: built.1))
            XCTAssertEqual(events.dropLast().last, .tileReached(index: Self.builderIndex, tile: Self.builderField))

            // Nothing else: back on the board, no gold, no budget.
            XCTAssertEqual(after.phase, .awaitingRoll)
            XCTAssertEqual(m.legalActions(), [.rollMovement])
            XCTAssertEqual(after.hero, before.hero)
            XCTAssertEqual(after.stats, before.stats)
            XCTAssertEqual(after.counters, before.counters)
        }
        XCTAssertGreaterThan(seen.count, 1, "different sums were rolled")
    }

    /// The Voortekensteen (EXP) does not take part: only the two dice that move the hero are rolled.
    func test_UT_ENC_01_onlyTheDiceThatMoveAreRolled() throws {
        var m = try landing(at: Self.builderIndex, seed: 0x57_0501)
        let pipeline = RollPipeline(database: db, balance: balance)
        XCTAssertEqual(pipeline.movementDice(m.run).filter(\.countsForMovement).count, 2)
        let events = try m.apply(.confirmMovement)
        XCTAssertTrue(events.contains { if case .beaconsBuilt(let roll, _) = $0 { return roll.count == 2 }; return false })
    }

    // MARK: UT-ENC-02 — Bouwveld without room

    /// The cap of 10 and the free tiles (F5-100 M-5): with 10 beacons nothing is placed; with 8 at most 2; a full board
    /// places nothing; the Bouwveld itself is the last tile looked at.
    func test_UT_ENC_02_beaconTilesRespectTheCapAndTheFreeTiles() {
        let ten = Array(0..<10)
        XCTAssertEqual(MinigameRules.beaconTiles(from: 6, count: 5, beacons: ten, boardSize: 24, cap: 10), [])
        XCTAssertEqual(MinigameRules.beaconTiles(from: 6, count: 5, beacons: Array(0..<8), boardSize: 24, cap: 10), [8, 9])
        XCTAssertEqual(MinigameRules.beaconTiles(from: 22, count: 4, beacons: [23, 1], boardSize: 24, cap: 10), [0, 2, 3, 4],
                       "wrap-around past de Poort, de Poort itself allowed")
        XCTAssertEqual(MinigameRules.beaconTiles(from: 2, count: 5, beacons: [0, 1, 3], boardSize: 4, cap: 10), [2],
                       "the Bouwveld itself last")
        XCTAssertEqual(MinigameRules.beaconTiles(from: 2, count: 5, beacons: [0, 1, 2, 3], boardSize: 4, cap: 10), [],
                       "no free tile")
        XCTAssertEqual(MinigameRules.beaconTiles(from: 6, count: 0, beacons: [], boardSize: 24, cap: 10), [])
    }

    /// With 10 beacons the landing stays legal: the roll is made (stream `minigame`), nothing is placed, the run is
    /// back on the board.
    func test_UT_ENC_02_aFullBoardOfBeaconsPlacesNothing() throws {
        let ten = [0, 1, 2, 3, 4, 5, 7, 8, 9, 10]
        var m = try landing(at: Self.builderIndex, seed: 0x57_0601) { $0.board.beacons = ten }
        let before = m.run
        let events = try m.apply(.confirmMovement)
        XCTAssertTrue(events.contains { if case .beaconsBuilt(_, let placed) = $0 { return placed.isEmpty }; return false })
        XCTAssertEqual(m.run.board.beacons, ten)
        XCTAssertEqual(m.run.phase, .awaitingRoll)
        XCTAssertEqual(m.legalActions(), [.rollMovement])
        assertOtherStreamsUnchanged(before, m.run)
    }

    // MARK: UT-BRD-08 — beacon gold

    /// 5 × stageFactor[Stage], 0,5 up (F5-100 C-1): Stage 1–4 give 5, 10, 17, 23, read through the factor of the
    /// run's Stage (the Stage 2–4 records are stubs without an order, so the factor of Stage 1 is set to theirs).
    func test_UT_BRD_08_theBeaconGoldPerStage() throws {
        let run = try newRun(seed: 0x57_0701).run
        XCTAssertEqual(try MinigameRules.beaconGold(run, database: db, balance: balance), 5)
        for (factor, gold) in [(1.0, 5), (1.9, 10), (3.4, 17), (4.6, 23)] {
            let b = try balance.with { $0.scaling.stageFactor[0] = factor }
            XCTAssertEqual(try MinigameRules.beaconGold(run, database: db, balance: b), gold, "factor \(factor)")
        }
        XCTAssertEqual(balance.scaling.stageFactor, [1.0, 1.9, 3.4, 4.6])
        XCTAssertEqual(balance.economy.beaconGoldPerPass, 5)
    }

    /// Passing a beacon pays 5 gold per beacon, in walking order; landing on one pays nothing; the gold is earned and
    /// outside the trigger budget (also when the budget is full); no stream draws.
    func test_UT_BRD_08_passingABeaconPaysLandingDoesNot() throws {
        let cap = balance.economy.goldFromTriggersPerFloor
        var m = try landing(at: 12, seed: 0x57_0801) { r in
            r.counters.resources.goldFromTriggersThisFloor = cap
        }
        var r = m.run
        let walked = Array((r.board.position + 1)...12)
        XCTAssertGreaterThanOrEqual(walked.count, 1)
        let beacons = Array(walked.suffix(10))                     // the last tiles on the way and the landing tile
        r.board.beacons = beacons
        m = try RunManager(run: r, database: db, balance: balance)
        let before = m.run
        let events = try m.apply(.confirmMovement)
        let passedTiles = passed(events)
        XCTAssertEqual(passedTiles, Array(walked.dropLast()))
        let paid = passedTiles.filter { beacons.contains($0) }
        XCTAssertFalse(paid.isEmpty)
        XCTAssertEqual(beaconGold(events), paid.map { RunEvent.beaconGold(tile: $0, gold: 5) }, "in walking order")
        // Landing on de Nachtmarkt (corner 12) gives no gold of its own.
        XCTAssertEqual(m.run.board.tiles[12], "tile.night_market")
        XCTAssertEqual(m.run.hero.gold - before.hero.gold, 5 * paid.count)
        XCTAssertEqual(m.run.stats.goldEarned - before.stats.goldEarned, 5 * paid.count)
        XCTAssertEqual(m.run.counters.resources.goldFromTriggersThisFloor, cap, "outside the trigger budget")
        XCTAssertFalse(beaconGold(events).contains(.beaconGold(tile: 12, gold: 5)), "landing is no passage")
    }

    /// A beacon on de Poort pays when the hero passes it to the next floor (after the floor is completed), in the
    /// Stage's amount; without beacons on the way a move pays nothing.
    func test_UT_BRD_08_aBeaconOnDePoortPaysWhenPassed() throws {
        for s in UInt64(0x57_0901)..<UInt64(0x57_0A01) {
            var m = try newRun(seed: s)
            _ = try m.apply(.beginRun)
            _ = try m.apply(.rollMovement)
            var r = m.run
            let total = r.pendingMove!.roll.movementTotal
            guard total >= 2 else { continue }
            r.board.position = 24 - 1                               // land `total − 1` tiles past de Poort
            r.board.beacons = [0]
            var without = r
            without.board.beacons = []
            var a = try RunManager(run: r, database: db, balance: balance)
            var b = try RunManager(run: without, database: db, balance: balance)
            let eventsA = try a.apply(.confirmMovement), eventsB = try b.apply(.confirmMovement)
            let gate = try XCTUnwrap(eventsA.firstIndex(of: .movement(.passed(index: 0))))
            XCTAssertNotNil(eventsA[..<gate].firstIndex(of: .movement(.completedFloor(1))), "the floor first")
            XCTAssertEqual(eventsA[gate + 1], .beaconGold(tile: 0, gold: 5))
            XCTAssertEqual(beaconGold(eventsB), [])
            XCTAssertEqual(a.run.hero.gold - b.run.hero.gold, 5)
            XCTAssertEqual(a.run.stats.goldEarned - b.run.stats.goldEarned, 5)
            return
        }
        XCTFail("no seed")
    }

    // MARK: PT-05 — beacons ≤ 10

    /// After every action of whole runs (both profiles, two policies, eight seeds) the beacons are at most 10, distinct,
    /// sorted and on the board; and from every number of beacons 0…10 a Bouwveld landing places min(count, 10 − n).
    func test_PT_05_neverMoreThanTenBeacons() throws {
        var steps = 0, built = 0, maxSeen = 0
        for w in Self.worlds {
            for policy in EventIntegrationTests.Policy.allCases {
                for seed in UInt64(0x57_0B01)...UInt64(0x57_0B08) {
                    var m = try newRun(w, seed: seed)
                    var step = 0
                    while step < 6000, let action = policy.pick(m.legalActions(), step: step) {
                        let events = try m.apply(action)
                        let beacons = m.run.board.beacons
                        XCTAssertLessThanOrEqual(beacons.count, w.balance.caps.beaconsMax, "\(w.profile) \(policy) \(seed) \(step)")
                        XCTAssertEqual(beacons, Array(Set(beacons)).sorted())
                        XCTAssertTrue(beacons.allSatisfy { m.run.board.tiles.indices.contains($0) })
                        built += events.filter { if case .beaconsBuilt = $0 { return true }; return false }.count
                        maxSeen = max(maxSeen, beacons.count)
                        step += 1
                        steps += 1
                    }
                }
            }
        }
        print("PT-05: \(steps) steps, \(built) Bouwveld landings, at most \(maxSeen) beacons")
        XCTAssertGreaterThan(built, 0)

        var rng = SeededRNG(seed: 0x57_0C01)
        for n in 0...10 {
            for _ in 0..<5 {
                var pool = Array(0..<24).filter { $0 != Self.builderIndex }
                var beacons: [Int] = []
                for _ in 0..<n { beacons.append(pool.remove(at: rng.nextInt(upperBound: pool.count))) }
                var m = try landing(at: Self.builderIndex, seed: 0x57_0C01 + UInt64(n)) { $0.board.beacons = beacons.sorted() }
                let events = try m.apply(.confirmMovement)
                let (roll, placed) = try XCTUnwrap(events.compactMap { e -> ([Int], [Int])? in
                    if case .beaconsBuilt(let r, let p) = e { return (r, p) }; return nil
                }.first)
                XCTAssertEqual(placed.count, min(max(1, min(5, roll.reduce(0, +) / 2)), 10 - n), "n \(n)")
                XCTAssertLessThanOrEqual(m.run.board.beacons.count, 10)
                XCTAssertTrue(Set(placed).isDisjoint(with: beacons))
            }
        }
    }

    // MARK: UT-ENC-03 — Fortuinrad: gold and potion

    /// 1 = 10 gold, 5 = 30 gold (fixed, earned, outside the trigger budget, F5-101); one draw from `minigame` only.
    func test_UT_ENC_03_goldFaces() throws {
        for (face, gold) in [(1, 10), (5, 30)] {
            let cap = balance.economy.goldFromTriggersPerFloor
            var m = try wheel(face: face) { $0.counters.resources.goldFromTriggersThisFloor = cap }
            let before = m.run
            let events = try m.apply(.confirmMovement)
            XCTAssertEqual(events.last, .fortuneWheel(face: face, outcome: .gold(gold)))
            XCTAssertEqual(m.run.hero.gold - before.hero.gold, gold)
            XCTAssertEqual(m.run.stats.goldEarned - before.stats.goldEarned, gold)
            XCTAssertEqual(m.run.counters.resources.goldFromTriggersThisFloor, cap)
            XCTAssertEqual(m.run.phase, .awaitingRoll)
            var copy = before.rng
            _ = copy.with(.minigame) { $0.nextInt(upperBound: 6) }
            XCTAssertEqual(m.run.rng.state(of: .minigame), copy.state(of: .minigame), "one draw")
            assertOtherStreamsUnchanged(before, m.run)
        }
    }

    /// 2 = one potion charge up to the capacity; at full capacity the outcome lapses (no other gain, no new draw).
    func test_UT_ENC_03_potionFaceUpToTheCapacity() throws {
        var m = try wheel(face: 2) { $0.hero.potionCharges = 0 }
        var before = m.run
        var events = try m.apply(.confirmMovement)
        XCTAssertEqual(events.last, .fortuneWheel(face: 2, outcome: .potionCharges(1)))
        XCTAssertEqual(m.run.hero.potionCharges, 1)
        XCTAssertEqual(m.run.hero.gold, before.hero.gold)

        m = try wheel(face: 2) { $0.hero.potionCharges = $0.hero.potionCapacity }
        before = m.run
        events = try m.apply(.confirmMovement)
        XCTAssertEqual(events.last, .fortuneWheel(face: 2, outcome: .potionCharges(0)))
        XCTAssertEqual(m.run.hero, before.hero, "nothing is given")
        XCTAssertEqual(m.run.phase, .awaitingRoll)
        var copy = before.rng
        _ = copy.with(.minigame) { $0.nextInt(upperBound: 6) }
        XCTAssertEqual(m.run.rng.state(of: .minigame), copy.state(of: .minigame), "no new draw")
    }

    // MARK: UT-ENC-04 — Fortuinrad: gear, blessing, die

    /// 3 = gear of exactly common through phase `reward` (equip or discard), drawn from `minigame` only; `rewards`
    /// is untouched.
    func test_UT_ENC_04_commonGearFace() throws {
        for seed in [UInt64(0x57_0D01), 0x57_0E01, 0x57_0F01] {
            var m = try wheel(face: 3, from: seed)
            let before = m.run
            let events = try m.apply(.confirmMovement)
            let reward = try XCTUnwrap(m.run.pendingReward)
            XCTAssertEqual(reward.gear?.rarity, .common)
            XCTAssertNil(reward.dieOptions)
            XCTAssertEqual(m.run.phase, .reward)
            XCTAssertEqual(Set(m.legalActions()), [.equipGear, .discardGear])
            XCTAssertEqual(Array(events.suffix(2)), [.fortuneWheel(face: 3, outcome: .gear(.common)), .rewardOffered(reward)])
            assertOtherStreamsUnchanged(before, m.run, "seed \(seed)")
            XCTAssertEqual(m.run.contentViolations(database: db, balance: balance), [])
        }
    }

    /// 4 = blessings (1 of 2) through phase `choice` on the Fortuinrad, ready and not owned, from `minigame`; the save
    /// of that choice loads (RunContentCheck accepts the Fortuinrad). Without an available blessing the outcome lapses.
    func test_UT_ENC_04_blessingFace() throws {
        var m = try wheel(face: 4)
        let before = m.run
        let events = try m.apply(.confirmMovement)
        let choice = try XCTUnwrap(m.run.pendingChoice)
        XCTAssertEqual(choice.kind, .blessing)
        XCTAssertEqual(choice.tile, try wheelIndex(before))
        XCTAssertEqual(choice.options.count, 2)
        for id in choice.options {
            XCTAssertTrue(try XCTUnwrap(db[id]).isReady)
            XCTAssertFalse(before.hero.blessings.contains(id))
        }
        XCTAssertEqual(Array(events.suffix(2)), [.fortuneWheel(face: 4, outcome: .blessings(2)), .choiceOffered(choice)])
        XCTAssertEqual(m.legalActions(), [.choose(index: 0), .choose(index: 1), .skipChoice])
        assertOtherStreamsUnchanged(before, m.run)

        try m.persist(to: manager())
        let (resumed, notes) = try XCTUnwrap(try RunManager.resume(from: manager(), database: db, balance: balance))
        XCTAssertEqual(notes, [])
        XCTAssertEqual(resumed.run, m.run)
        var played = resumed
        XCTAssertEqual(try played.apply(.choose(index: 1)), [.blessingChosen(choice.options[1])])
        XCTAssertEqual(played.run.phase, .awaitingRoll)

        // Every blessing owned: nothing is offered, the outcome lapses.
        let all = db.all(.bless).filter { $0.isReady && $0.requires.isSubset(of: before.ruleset.flags) }.map(\.id)
        var n = try wheel(face: 4) { $0.hero.blessings = all }
        let lapsed = try n.apply(.confirmMovement)
        XCTAssertEqual(lapsed.last, .fortuneWheel(face: 4, outcome: .blessings(0)))
        XCTAssertNil(n.run.pendingChoice)
        XCTAssertEqual(n.run.phase, .awaitingRoll)
    }

    /// 6 = one draw of 2 (0 = die, 1 = gear, predicted from the stream): exactly one uncommon die to take or skip, or
    /// gear of exactly uncommon; both through phase `reward`, from `minigame` only.
    func test_UT_ENC_04_uncommonDieOrGearFace() throws {
        var branches: Set<Int> = []
        var seed: UInt64 = 0x57_1001
        while branches.count < 2, seed < 0x57_1001 + 3000 {
            var (m, used) = try wheelAndSeed(face: 6, from: seed)
            var copy = m.run.rng
            let branch = copy.with(.minigame) { r -> Int in _ = r.nextInt(upperBound: 6); return r.nextInt(upperBound: 2) }
            let before = m.run
            let events = try m.apply(.confirmMovement)
            let reward = try XCTUnwrap(m.run.pendingReward)
            // Independent reference on a copy: the face, the 50/50 draw and exactly one option (or one gear) from
            // `minigame`; the stream must end exactly there, not a draw more or less.
            var expected = before
            XCTAssertEqual(expected.rng.with(.minigame) { $0.nextInt(upperBound: 6) }, 5)
            XCTAssertEqual(expected.rng.with(.minigame) { $0.nextInt(upperBound: 2) }, branch)
            if branch == 0 {
                let factory = DieDropFactory(database: db, balance: balance)
                let options = try factory.options(floor: expected.floor, pool: factory.pool(expected.ruleset), &expected,
                                                  count: 1, rarity: .uncommon, stream: .minigame)
                XCTAssertEqual(reward.dieOptions, options)
            } else {
                let gear = try GearFactory(database: db, balance: balance)
                    .make(floor: expected.floor, stage: try MinigameRules.stageOrder(expected, database: db), &expected,
                          rarity: .uncommon, stream: .minigame)
                XCTAssertEqual(reward.gear, gear)
            }
            XCTAssertEqual(m.run.rng.state(of: .minigame), expected.rng.state(of: .minigame), "exactly one option drawn")
            if branch == 0 {
                let die = try XCTUnwrap(reward.dieOptions?.first)
                XCTAssertEqual(reward.dieOptions?.count, 1)
                XCTAssertNil(reward.gear)
                XCTAssertEqual(db[die]?.rarity, .uncommon)
                XCTAssertEqual(events.dropLast().last, .fortuneWheel(face: 6, outcome: .die))
                XCTAssertEqual(Set(m.legalActions()), [.takeDie(index: 0), .skipDie])
            } else {
                XCTAssertEqual(reward.gear?.rarity, .uncommon)
                XCTAssertNil(reward.dieOptions)
                XCTAssertEqual(events.dropLast().last, .fortuneWheel(face: 6, outcome: .gear(.uncommon)))
            }
            assertOtherStreamsUnchanged(before, m.run)
            XCTAssertEqual(m.run.contentViolations(database: db, balance: balance), [])
            branches.insert(branch)
            seed = used + 1                                        // the next search starts after the seed just used
        }
        XCTAssertEqual(branches, [0, 1], "both branches were reached")
    }

    /// The exact rarity of `GearFactory.make` draws no rarity; without it every existing call is bit-identical
    /// (F5-101 C-2).
    func test_UT_ENC_04_theFixedRarityDrawsNoRarity() throws {
        let factory = GearFactory(database: db, balance: balance)
        var a = try newRun(seed: 0x57_1101).run
        var b = a
        let c = a
        let plain = try factory.make(floor: 3, stage: 1, &a)
        let defaulted = try factory.make(floor: 3, stage: 1, &b, minimumRarity: nil, rarity: nil, stream: .rewards)
        XCTAssertEqual(plain, defaulted)
        XCTAssertEqual(a.rng, b.rng)
        for rarity: Rarity in [.common, .uncommon, .rare] {
            var run = c
            let gear = try factory.make(floor: 3, stage: 1, &run, rarity: rarity, stream: .minigame)
            XCTAssertEqual(gear.rarity, rarity)
            assertOtherStreamsUnchanged(c, run)
        }
        // One rarity draw fewer than the same call without it.
        var x = c, y = c
        _ = try factory.make(floor: 3, stage: 1, &x, stream: .minigame)
        _ = try factory.make(floor: 3, stage: 1, &y, rarity: .common, stream: .minigame)
        XCTAssertNotEqual(x.rng.state(of: .minigame), y.rng.state(of: .minigame))
    }

    // MARK: The Gokkerskrocht before block 2

    /// Ready since step 2, but until Eenentwintig is played (step 8) landing does nothing and draws nothing: only the
    /// move itself, as on the Stille Weg (UT-TILE-02; F5-103, uitvoeringspunt 1).
    func test_theGokkerskrochtDoesNothingBeforeEenentwintig() throws {
        let crypt = 18
        for seed in [UInt64(0x57_1201), 0x57_1301] {
            var m = try landing(at: crypt, seed: seed)
            XCTAssertEqual(m.run.board.tiles[crypt], Self.gamblersCrypt)
            XCTAssertTrue(try XCTUnwrap(db[Self.gamblersCrypt]).isReady)
            var before = m.run
            let events = try m.apply(.confirmMovement)
            XCTAssertEqual(events.last, .tileReached(index: crypt, tile: Self.gamblersCrypt))
            XCTAssertEqual(events.filter { if case .movement = $0 { return false }; return true },
                           [.tileReached(index: crypt, tile: Self.gamblersCrypt)], "no other effect")
            XCTAssertEqual(m.run.rng, before.rng, "no stream draws")
            before.board.position = crypt
            before.pendingMove = nil
            before.phase = .awaitingRoll
            before.turn += 1
            XCTAssertEqual(m.run, before, "only the move itself")
            XCTAssertEqual(m.legalActions(), [.rollMovement])
        }
    }

    // MARK: Stream `minigame` in whole runs

    func shifted(_ run: RunState, _ stream: RNGStream, by n: Int = 997) -> RunState {
        var run = run
        run.rng.with(stream) { rng in for _ in 0..<n { _ = rng.next() } }
        return run
    }

    func isMinigameLanding(_ events: [RunEvent]) -> Bool {
        events.contains { e in
            switch e { case .beaconsBuilt, .fortuneWheel: return true; default: return false }
        }
    }

    /// Whole runs of both profiles and both policies. (a) Before every step a copy with **only** `minigame` shifted
    /// plays the same step: the legal actions are the same, every other stream ends the same, and a step that plays no
    /// minigame ends identical apart from `minigame`. (b) Before every minigame landing that does not cross de Poort,
    /// each other stream is shifted in turn: the minigame events (roll, beacons, face, outcome) are the same. So
    /// `minigame` feeds no other stream and the minigames depend on no other stream.
    func test_theMinigameStreamFeedsNoOtherStream() throws {
        var landings = 0, otherSteps = 0, shifts: [RNGStream: Int] = [:]
        let others = RNGStream.allCases.filter { $0 != .minigame }
        for w in Self.worlds {
            for policy in EventIntegrationTests.Policy.allCases {
                for seed in UInt64(0x57_1301)...UInt64(0x57_1303) {
                    var m = try newRun(w, seed: seed)
                    var step = 0
                    while step < 6000, let action = policy.pick(m.legalActions(), step: step) {
                        let label = "\(w.profile) \(policy) seed \(seed) step \(step) \(action)"
                        let before = m.run
                        var reference = m
                        let referenceEvents = try reference.apply(action)

                        var a = try RunManager(run: shifted(before, .minigame), database: w.db, balance: w.balance)
                        XCTAssertEqual(a.legalActions(), m.legalActions(), label)
                        _ = try a.apply(action)
                        for stream in others {
                            XCTAssertEqual(a.run.rng.state(of: stream), reference.run.rng.state(of: stream), "\(label): \(stream)")
                        }
                        if isMinigameLanding(referenceEvents) {
                            landings += 1
                            let crosses = referenceEvents.contains { if case .newFloor = $0 { return true }; return false }
                            if !crosses {
                                let minigame = referenceEvents.filter { e in
                                    switch e { case .beaconsBuilt, .fortuneWheel, .beaconGold: return true; default: return false }
                                }
                                for stream in others {
                                    var b = try RunManager(run: shifted(before, stream), database: w.db, balance: w.balance)
                                    let shiftedEvents = try b.apply(action).filter { e in
                                        switch e { case .beaconsBuilt, .fortuneWheel, .beaconGold: return true; default: return false }
                                    }
                                    XCTAssertEqual(shiftedEvents, minigame, "\(label): \(stream) shifted")
                                    XCTAssertEqual(b.run.rng.state(of: .minigame), reference.run.rng.state(of: .minigame), label)
                                    shifts[stream, default: 0] += 1
                                }
                            }
                        } else {
                            otherSteps += 1
                            var masked = a.run
                            masked.rng.with(.minigame) { $0 = reference.run.rng.state(of: .minigame) }
                            XCTAssertEqual(masked, reference.run, "\(label): only minigame differs")
                        }
                        m = reference
                        step += 1
                    }
                    XCTAssertLessThan(step, 6000)
                }
            }
        }
        print("MINIGAME-STREAM: \(landings) minigame landings, \(otherSteps) other steps; shifts \(shifts.map { "\($0.key)=\($0.value)" }.sorted())")
        XCTAssertGreaterThan(landings, 0)
        XCTAssertGreaterThan(shifts.values.reduce(0, +), 0)
    }
}
