import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.1: BoardGenerator and MovementResolver (UT-BRD, F5-01, F5-03, F5-12, F5-13).
/// Beacons and shadows (UT-BRD bakens ≤ 10, schaduwen ≤ 4/5) follow with steps 5.7 and 5.8.
final class BoardTests: XCTestCase {
    static let core: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .core).database,
                                                                       try! BalanceConfig.load(profile: .core))

    var db: ContentDatabase { Self.core.db }
    var balance: BalanceConfig { Self.core.balance }
    func generator(_ b: BalanceConfig? = nil) throws -> BoardGenerator {
        try BoardGenerator(database: db, balance: b ?? balance, ruleset: .core)
    }
    var resolver: MovementResolver { MovementResolver(balance: balance) }

    /// The states of every stream except `stream`.
    func others(_ rng: RNGStreams, except stream: RNGStream) -> [SeededRNG] {
        RNGStream.allCases.filter { $0 != stream }.map { rng.state(of: $0) }
    }

    /// χ² of observed counts against expected counts.
    func chiSquare(_ observed: [Int], _ expected: [Double]) -> Double {
        zip(observed, expected).reduce(0) { $0 + pow(Double($1.0) - $1.1, 2) / $1.1 }
    }

    // MARK: UT-BRD-01 — the movement roll

    /// 2d6 (core: the two default Padstenen, F3-4): sums 2…12 with the 2d6 distribution; only stream `movement` draws.
    func test_UT_BRD_01_movementRollIs2d6() throws {
        var run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(51), ruleset: .core,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        let pipeline = RollPipeline(database: db, balance: balance)
        let before = others(run.rng, except: .movement)
        let n = 36_000
        var counts = [Int](repeating: 0, count: 13)
        for _ in 0..<n {
            let roll = try pipeline.rollMovement(&run)
            XCTAssertEqual(roll.dice.count, 2)
            counts[roll.movementTotal] += 1
        }
        XCTAssertEqual(counts[0] + counts[1], 0)
        let ways = [0, 0, 1, 2, 3, 4, 5, 6, 5, 4, 3, 2, 1]
        let chi = chiSquare(Array(counts[2...12]), ways[2...12].map { Double($0) * Double(n) / 36 })
        XCTAssertLessThan(chi, 29.59, "χ² \(chi) (df 10, p = 0.001); counts \(counts)")
        XCTAssertEqual(others(run.rng, except: .movement), before, "the movement roll draws only from stream movement")
    }

    // MARK: UT-BRD-02 — wrap-around

    func test_UT_BRD_02_wrapAround() throws {
        let r = try resolver.move(from: 22, steps: 5, floor: 3)
        XCTAssertEqual(r.events, [.passed(index: 23), .completedFloor(3), .passed(index: 0), .passed(index: 1),
                                  .passed(index: 2), .landed(index: 3)])
        XCTAssertEqual(r.position, 3)
        XCTAssertEqual(r.floor, 4)
        XCTAssertFalse(r.reachedFinalGate)

        // Failure scenario: the largest sum from the last tile still wraps once and lands correctly.
        let max = try resolver.move(from: 23, steps: 12, floor: 1)
        XCTAssertEqual(max.position, 11)
        XCTAssertEqual(max.floor, 2)
        XCTAssertEqual(max.events.first, .completedFloor(1))
        XCTAssertEqual(max.events.filter { if case .completedFloor = $0 { return true }; return false }.count, 1)
    }

    // MARK: UT-BRD-03 — passing vs landing

    func test_UT_BRD_03_passingAndLanding() throws {
        let r = try resolver.move(from: 2, steps: 4, floor: 1)
        XCTAssertEqual(r.events, [.passed(index: 3), .passed(index: 4), .passed(index: 5), .landed(index: 6)])
        // Every move with steps > 0 below the last Poort ends with exactly one landing, as its last event.
        for from in 0..<24 {
            for steps in 1...12 {
                let m = try resolver.move(from: from, steps: steps, floor: 1)
                let landings = m.events.filter { if case .landed = $0 { return true }; return false }
                XCTAssertEqual(landings, [.landed(index: (from + steps) % 24)])
                XCTAssertEqual(m.events.last, .landed(index: m.position))
            }
        }
        XCTAssertEqual(try resolver.move(from: 5, steps: 0, floor: 1).events, [], "zero steps move nothing")
        XCTAssertThrowsError(try resolver.move(from: 5, steps: -1, floor: 1))
    }

    // MARK: UT-BRD-04 — de Poort completes the floor; the last Poort stops the move (F5-03, F5-12)

    func test_UT_BRD_04_gateCompletesTheFloor() throws {
        // Landing exactly on de Poort below the last floor: floor completed, then a landing on 0.
        let land = try resolver.move(from: 20, steps: 4, floor: 4)
        XCTAssertEqual(land.events, [.passed(index: 21), .passed(index: 22), .passed(index: 23), .completedFloor(4), .landed(index: 0)])
        XCTAssertEqual(land.floor, 5)

        // Last floor, remaining steps: stop at de Poort, the rest is dropped, the floor stays 10 (F5-03, F5-07).
        let pass = try resolver.move(from: 20, steps: 7, floor: 10)
        XCTAssertEqual(pass.events, [.passed(index: 21), .passed(index: 22), .passed(index: 23), .completedFloor(10),
                                     .stoppedAtFinalGate(droppedSteps: 3)])
        XCTAssertEqual(pass.position, 0)
        XCTAssertEqual(pass.floor, 10)
        XCTAssertTrue(pass.reachedFinalGate)

        // Last floor, exact landing (F5-12): the same rule, no landing event.
        let exact = try resolver.move(from: 20, steps: 4, floor: 10)
        XCTAssertEqual(exact.events, [.passed(index: 21), .passed(index: 22), .passed(index: 23), .completedFloor(10),
                                      .stoppedAtFinalGate(droppedSteps: 0)])
        XCTAssertEqual(exact.floor, 10)
        XCTAssertTrue(exact.reachedFinalGate)
        XCTAssertFalse(exact.events.contains(.landed(index: 0)))

        // A move on the last floor that does not reach de Poort is an ordinary move.
        let short = try resolver.move(from: 3, steps: 5, floor: 10)
        XCTAssertEqual(short.events.last, .landed(index: 8))
        XCTAssertFalse(short.reachedFinalGate)

        // There is no floor 11 (F5-07).
        XCTAssertThrowsError(try resolver.move(from: 0, steps: 3, floor: 11))
        XCTAssertThrowsError(try resolver.move(from: 24, steps: 3, floor: 1))
    }

    // MARK: UT-BRD-05 — refresh (F5-13)

    /// Each side tile except the Smous and the kept indices is redrawn independently with chance 0.5; nothing else changes.
    func test_UT_BRD_05_refreshHalfOfTheSideTiles() throws {
        let g = try generator()
        var rng = RNGStreams(seed: 0x5_1005)
        var layout = try g.generate(floor: 1, rng: &rng)
        let keep: Set<Int> = [1, 13]
        var redrawnTotal = 0, candidates = 0
        let floors = 4000
        for floor in 0..<floors {
            let before = layout
            let others = self.others(rng, except: .board)
            let (next, redrawn) = try g.refresh(layout, floor: floor % 10 + 1, keep: keep, rng: &rng)
            XCTAssertEqual(self.others(rng, except: .board), others, "refresh draws only from stream board")
            try g.validate(next)
            XCTAssertEqual(next.shopIndex, before.shopIndex)
            for i in 0..<24 where !redrawn.contains(i) { XCTAssertEqual(next.tiles[i], before.tiles[i], "index \(i) not redrawn") }
            XCTAssertTrue(Set(redrawn).isDisjoint(with: keep.union(g.cornerIndices).union([before.shopIndex])))
            redrawnTotal += redrawn.count
            candidates += g.sideIndices.filter { $0 != before.shopIndex && !keep.contains($0) }.count
            layout = next
        }
        let fraction = Double(redrawnTotal) / Double(candidates)
        XCTAssertEqual(fraction, balance.structure.sideTileRefreshPct, accuracy: 0.01, "fraction \(fraction)")
    }

    // MARK: UT-BRD-06 — corners and weighted side tiles

    func test_UT_BRD_06_cornersAndWeights() throws {
        let g = try generator()
        XCTAssertEqual(g.cornerIndices, [0, 6, 12, 18])
        XCTAssertEqual(g.sideIndices.count, 20)
        let weights = balance.tileWeights.core
        let total = weights.values.reduce(0, +)
        var counts: [ContentID: Int] = [:]
        var draws = 0
        for seed in 0..<3000 {
            var rng = RNGStreams(seed: UInt64(seed))
            let layout = try g.generate(floor: 1, rng: &rng)
            XCTAssertEqual(g.cornerIndices.map { layout.tiles[$0] }, BoardGenerator.cornerTiles)
            for i in g.sideIndices where i != layout.shopIndex {
                counts[layout.tiles[i], default: 0] += 1
                draws += 1
            }
        }
        XCTAssertEqual(Set(counts.keys.map(\.rawValue)), Set(weights.keys), "only tiles from tileWeights.core")
        for (id, w) in weights.sorted(by: { $0.key < $1.key }) {
            let share = Double(counts[ContentID(id)] ?? 0) / Double(draws)
            XCTAssertEqual(share, w / total, accuracy: 0.01, id)
        }
    }

    /// Failure scenarios: a weighted tile that is not a tile in the content, a board that is not a square, a broken layout.
    func test_UT_BRD_06_invalidConfiguration() throws {
        let unknown = try balance.with { $0.tileWeights.core["tile.nowhere"] = 5 }
        XCTAssertThrowsError(try generator(unknown)) { XCTAssertEqual($0 as? BoardError, .unknownTile("tile.nowhere")) }
        let notATile = try balance.with { $0.tileWeights.core["enemy.ash_wraith"] = 5 }
        XCTAssertThrowsError(try generator(notATile)) { XCTAssertEqual($0 as? BoardError, .unknownTile("enemy.ash_wraith")) }
        XCTAssertThrowsError(try generator(try balance.with { $0.structure.boardSize = 26 }))

        let g = try generator()
        var rng = RNGStreams(seed: 7)
        let layout = try g.generate(floor: 1, rng: &rng)
        var movedCorner = layout
        movedCorner.tiles.swapAt(0, 1)
        XCTAssertThrowsError(try g.validate(movedCorner))
        var secondShop = layout
        secondShop.tiles[g.sideIndices.first { $0 != layout.shopIndex }!] = BoardGenerator.shopTile
        XCTAssertThrowsError(try g.validate(secondShop))
        var wrongShop = layout
        wrongShop.shopIndex = 6
        XCTAssertThrowsError(try g.validate(wrongShop))
    }

    // MARK: UT-BRD-07 — the Smous (F5-01)

    /// One uniform draw over the 20 side tiles, never a corner, exactly one Smous, and it stays through every refresh.
    func test_UT_BRD_07_shopPosition() throws {
        let g = try generator()
        var counts = [Int: Int]()
        let n = 4000
        for seed in 0..<n {
            var rng = RNGStreams(seed: UInt64(seed) &* 0x9E37_79B9)
            var layout = try g.generate(floor: 1, rng: &rng)
            XCTAssertFalse(g.cornerIndices.contains(layout.shopIndex))
            counts[layout.shopIndex, default: 0] += 1
            let shop = layout.shopIndex
            if seed < 200 {
                for floor in 2...10 {
                    layout = try g.refresh(layout, floor: floor, rng: &rng).layout
                    XCTAssertEqual(layout.shopIndex, shop)
                    XCTAssertEqual(layout.tiles.indices.filter { layout.tiles[$0] == BoardGenerator.shopTile }, [shop])
                }
            }
        }
        XCTAssertEqual(Set(counts.keys), Set(g.sideIndices))
        let observed = g.sideIndices.map { counts[$0] ?? 0 }
        let chi = chiSquare(observed, Array(repeating: Double(n) / 20, count: 20))
        XCTAssertLessThan(chi, 43.82, "χ² \(chi) (df 19, p = 0.001)")
    }

    // MARK: Determinism

    /// Same seed ⇒ same board, same refreshes, same move; only stream `board` advances for the board.
    func test_UT_BRD_sameSeedSameBoard() throws {
        let g = try generator()
        func play(_ seed: UInt64) throws -> [BoardLayout] {
            var rng = RNGStreams(seed: seed)
            var layout = try g.generate(floor: 1, rng: &rng)
            var all = [layout]
            for floor in 2...10 {
                layout = try g.refresh(layout, floor: floor, rng: &rng).layout
                all.append(layout)
            }
            return all
        }
        XCTAssertEqual(try play(42), try play(42))
        XCTAssertNotEqual(try play(42), try play(43))
        var rng = RNGStreams(seed: 42)
        let before = others(rng, except: .board)
        _ = try g.generate(floor: 1, rng: &rng)
        XCTAssertEqual(others(rng, except: .board), before)
        XCTAssertEqual(try resolver.move(from: 17, steps: 9, floor: 6), try resolver.move(from: 17, steps: 9, floor: 6))
    }
}
