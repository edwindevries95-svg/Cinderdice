import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.8, the rest (F5-126): Schaduw Groeit (CATALOG §11, D30). UT-EVT-32 the rule: from floor 3 one shadow on
/// a free Bloedpad, drawn uniformly from stream `events`, up to the total cap (it may be the 5th, unlike the Poort shadow);
/// otherwise −10 % HP, never below 1, nothing drawn. UT-EVT-33 in the run: the RunManager reports `shadowPlaced`, the run
/// stays valid with five shadows, saves and loads, and a Poort passage places no 6th. UT-EVT-34 the event is drawn in real
/// runs. Expected values are computed here from the balance, independent of the implementation.
final class ShadowGrowsTests: XCTestCase {
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .core).database,
                                                                        try! BalanceConfig.load(profile: .core))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }
    let grows: ContentID = "event.shadow_grows"

    func rules() -> EventRules { EventRules(database: db, balance: balance) }
    func spec() throws -> EventSpec { try XCTUnwrap(EventRules.contentSpec(grows, in: db)) }

    /// A run with a generated board on `floor` (phase `awaitingRoll`).
    func boardRun(seed: UInt64 = 0x58_0326, floor: Int = 3) throws -> RunState {
        var m = try RunManager(run: try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .core,
                                                          stage: "stage.gravefields", meta: .empty, database: db, balance: balance),
                               database: db, balance: balance)
        _ = try m.apply(.beginRun)
        var run = m.run
        run.floor = floor
        run.stats.floorsCleared = floor - 1
        return run
    }

    func bloodPaths(_ run: RunState) -> [Int] { run.board.tiles.indices.filter { run.board.tiles[$0] == TileRules.bloodPath } }
    func maxHP(_ run: RunState) -> Int { StatModifierStack(database: db, balance: balance).hero(run).combatStats.maxHP }
    func others(_ rng: RNGStreams) -> [SeededRNG] { RNGStream.allCases.filter { $0 != .events }.map { rng.state(of: $0) } }

    // MARK: UT-EVT-32 — the rule

    func test_UT_EVT_32_theRecordGivesTheCatalogNumbers() throws {
        let spec = try spec()
        XCTAssertEqual(spec.pool, .bad)
        XCTAssertEqual(spec.options.map(\.key), ["a"])
        XCTAssertEqual(spec.options.map(\.goldCost), [0])
        XCTAssertEqual(spec.numbers, ["fromFloor": 3, "hpLossPct": 0.1])
        XCTAssertEqual(try rules().legalChoices(spec, in: try boardRun(floor: 1)), [.option(0)], "always one legal option")
        XCTAssertGreaterThan(balance.caps.shadowsTotalMax, balance.caps.shadowsOnBoardMax, "the event may give the 5th (D30)")
    }

    func test_UT_EVT_32_belowFloor3TheHeroLosesTenPercentAndNothingIsDrawn() throws {
        for floor in [1, 2] {
            var run = try boardRun(floor: floor)
            run.hero.hp = maxHP(run)
            let before = run
            XCTAssertEqual(try rules().apply(.option(0), of: try spec(), to: &run), .done)
            let loss = Int((Double(maxHP(before)) * 0.1).rounded(.toNearestOrAwayFromZero))
            XCTAssertEqual(run.hero.hp, before.hero.hp - loss, "floor \(floor)")
            XCTAssertEqual(run.board.shadows, before.board.shadows)
            XCTAssertEqual(run.rng, before.rng, "floor \(floor): no draw")
        }
        // Never below 1 HP.
        var low = try boardRun(floor: 2)
        low.hero.hp = 1
        _ = try rules().apply(.option(0), of: try spec(), to: &low)
        XCTAssertEqual(low.hero.hp, 1)
    }

    func test_UT_EVT_32_fromFloor3OneShadowGrowsOnAFreeBloodPathFromStreamEvents() throws {
        var chosen: Set<Int> = []
        var free: Set<Int> = []
        for seed in UInt64(1)...200 {
            var run = try boardRun(seed: 0x58_0326, floor: 3 + Int(seed % 8))
            run.rng = RNGStreams(seed: seed)
            let before = run
            let candidates = bloodPaths(before).filter { !before.board.shadows.contains($0) }
            XCTAssertFalse(candidates.isEmpty)
            free = Set(candidates)
            guard case .shadowPlaced(let tile) = try rules().apply(.option(0), of: try spec(), to: &run) else {
                return XCTFail("seed \(seed): no shadow")
            }
            XCTAssertTrue(candidates.contains(tile), "seed \(seed): a free Bloedpad")
            XCTAssertEqual(run.board.shadows, (before.board.shadows + [tile]).sorted())
            XCTAssertEqual(run.hero.hp, before.hero.hp, "no HP loss when the shadow grows")
            XCTAssertNotEqual(run.rng.state(of: .events), before.rng.state(of: .events), "drawn from events")
            XCTAssertEqual(others(run.rng), others(before.rng), "only events moves")
            // The draw is uniform in ascending index order: the same as one nextInt over the candidates.
            var expected = before.rng
            let index = expected.with(.events) { $0.nextInt(upperBound: candidates.count) }
            XCTAssertEqual(tile, candidates[index], "seed \(seed)")
            chosen.insert(tile)
        }
        XCTAssertEqual(chosen, free, "every free Bloedpad can get the shadow")
    }

    func test_UT_EVT_32_theFifthMayGrowButNotTheSixth() throws {
        var run = try boardRun(floor: 6)
        // A 6th free Bloedpad, so that the refusal below is the total cap and not a full board: other tiles (never
        // De Poort on 0) become Bloedpaden until there are more than the cap.
        for i in run.board.tiles.indices.reversed() where i != 0 && run.board.tiles[i] != TileRules.bloodPath
            && bloodPaths(run).count <= balance.caps.shadowsTotalMax {
            run.board.tiles[i] = TileRules.bloodPath
        }
        let paths = bloodPaths(run)
        XCTAssertGreaterThan(paths.count, balance.caps.shadowsTotalMax, "the test board has room for more shadows")
        run.board.shadows = Array(paths.prefix(balance.caps.shadowsOnBoardMax))
        guard case .shadowPlaced = try rules().apply(.option(0), of: try spec(), to: &run) else { return XCTFail("the 5th") }
        XCTAssertEqual(run.board.shadows.count, balance.caps.shadowsTotalMax)

        let full = run
        run.hero.hp = maxHP(run)
        let hp = run.hero.hp
        XCTAssertEqual(try rules().apply(.option(0), of: try spec(), to: &run), .done, "the total cap is reached")
        XCTAssertEqual(run.board.shadows, full.board.shadows)
        XCTAssertLessThan(run.hero.hp, hp)
        XCTAssertEqual(run.rng, full.rng, "nothing drawn")
    }

    func test_UT_EVT_32_withoutAFreeBloodPathTheHeroLosesHP() throws {
        var run = try boardRun(floor: 4)
        for i in bloodPaths(run) { run.board.tiles[i] = "tile.quiet_road" }
        XCTAssertEqual(bloodPaths(run), [])
        run.hero.hp = maxHP(run)
        let before = run
        XCTAssertEqual(try rules().apply(.option(0), of: try spec(), to: &run), .done)
        XCTAssertLessThan(run.hero.hp, before.hero.hp)
        XCTAssertEqual(run.board.shadows, [])
        XCTAssertEqual(run.rng, before.rng)
    }

    // MARK: UT-EVT-33 — in the run

    /// `run` on the Onheil in phase `event` with Schaduw Groeit pending.
    func inEvent(_ base: RunState) throws -> RunState {
        var run = base
        let index = try XCTUnwrap(run.board.tiles.firstIndex(of: PendingEvent.tile(of: .bad)), "an Onheil on the board")
        run.board.position = index
        run.phase = .event
        run.pendingEvent = PendingEvent(event: grows, tile: index, pool: .bad, node: .options)
        run.setEventCycle(.bad, EventCycleState(used: [grows], last: grows))
        XCTAssertEqual(run.invariantViolations() + run.contentViolations(database: db, balance: balance), [])
        return run
    }

    func test_UT_EVT_33_theRunManagerReportsTheShadowAndTheRunStaysValid() throws {
        var base = try boardRun(floor: 7)
        let paths = bloodPaths(base).filter { $0 != base.board.position }
        base.board.shadows = Array(paths.prefix(balance.caps.shadowsOnBoardMax)).sorted()
        let start = try inEvent(base)
        var m = try RunManager(run: start, database: db, balance: balance)
        XCTAssertEqual(m.legalActions(), [.resolveEvent(.option(0))])
        let events = try m.apply(.resolveEvent(.option(0)))
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events.first, .eventChosen(event: grows, choice: .option(0)))
        guard case .shadowPlaced(let tile)? = events.last else { return XCTFail("\(events)") }
        XCTAssertEqual(m.run.board.shadows, (start.board.shadows + [tile]).sorted())
        XCTAssertEqual(m.run.board.shadows.count, balance.caps.shadowsTotalMax)
        XCTAssertEqual(m.run.phase, .awaitingRoll)
        XCTAssertNil(m.run.pendingEvent)

        // Five shadows save and load (the invariant allows the total cap; the board cap is the Poort's placement rule).
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-shadow-grows-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let saves = SaveManager(directory: dir, appVersion: "test", clock: { SaveFixtures.savedAt })
        try m.persist(to: saves)
        let (loaded, _) = try XCTUnwrap(try RunManager.resume(from: saves, database: db, balance: balance))
        XCTAssertEqual(loaded.run, m.run)

        // A Poort passage onto a new floor places no 6th shadow (and no 5th on its own: the board cap is 4).
        var poort = m.run
        XCTAssertNil(ShadowDuelRules.placeShadow(&poort, balance: balance))
        XCTAssertEqual(poort, m.run, "nothing placed, nothing drawn")
    }

    // MARK: UT-EVT-34 — drawn in real runs

    func test_UT_EVT_34_realRunsDrawTheEventAndPlayBothOutcomes() throws {
        var grew = 0, hurt = 0
        for seed in RunSimulator.seeds(base: 0x58_0034, count: 120) {
            var m = try RunManager(run: try RunFactory.newRun(runID: RunSimulator.runID(for: seed), seed: RunSeed(seed), ruleset: .core,
                                                              stage: "stage.gravefields", meta: .empty, database: db, balance: balance),
                                   database: db, balance: balance)
            var bot = RandomBot(seed: seed)
            var steps = 0
            while !m.run.isEnded, steps < 20_000, let action = bot.pick(m.legalActions()) {
                let before = m.run
                let events = try m.apply(action)
                steps += 1
                guard case .resolveEvent = action, before.pendingEvent?.event == grows else { continue }
                if events.contains(where: { if case .shadowPlaced = $0 { return true }; return false }) {
                    XCTAssertGreaterThanOrEqual(before.floor, 3)
                    XCTAssertEqual(m.run.board.shadows.count, before.board.shadows.count + 1)
                    grew += 1
                } else {
                    XCTAssertEqual(m.run.board.shadows, before.board.shadows)
                    XCTAssertTrue(m.run.hero.hp < before.hero.hp || before.hero.hp == 1)
                    hurt += 1
                }
            }
            if grew > 0 && hurt > 0 { break }
        }
        XCTAssertGreaterThan(grew, 0, "a real run grew a shadow")
        XCTAssertGreaterThan(hurt, 0, "a real run lost HP instead")
    }
}
