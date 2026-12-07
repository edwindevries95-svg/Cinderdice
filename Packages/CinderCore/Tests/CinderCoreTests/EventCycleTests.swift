import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.6-1: the pure event selection (F5-04, F5-47, F5-88). UT-EVT-01..05; the event rules (5.6-2) and the
/// RunManager (5.6-5) add the other UT-EVT IDs.
final class EventCycleTests: XCTestCase {
    static let good: [ContentID] = ["event.candle_window", "event.forgotten_grave", "event.lost_pilgrim",
                                    "event.old_smith", "event.raven_gift", "event.singing_well"]
    static let bad: [ContentID] = ["event.ash_rain", "event.chain_curse", "event.crooked_dice",
                                   "event.thief", "event.toll_gate", "event.withered_blessing"]
    static let seeds: [UInt64] = Array(0..<300)

    /// Draws `count` events in a row from the same allowed list.
    func draws(_ count: Int, from allowed: [ContentID], cycle: inout EventCycleState, rng: inout RNGStreams) -> [ContentID] {
        (0..<count).map { _ in EventCycle.draw(from: allowed, cycle: &cycle, rng: &rng)! }
    }

    /// The other six streams of `rng`.
    func others(_ rng: RNGStreams) -> [RNGStream: SeededRNG] {
        Dictionary(uniqueKeysWithValues: RNGStream.allCases.filter { $0 != .events }.map { ($0, rng.state(of: $0)) })
    }

    // MARK: UT-EVT-01 no repetition within a cycle

    func test_UT_EVT_01_everyAllowedEventOncePerCycle() {
        for seed in Self.seeds {
            var rng = RNGStreams(seed: seed)
            var cycle = EventCycleState()
            let sequence = draws(4 * Self.good.count, from: Self.good, cycle: &cycle, rng: &rng)
            for c in 0..<4 {
                let one = sequence[(c * Self.good.count)..<((c + 1) * Self.good.count)]
                XCTAssertEqual(Set(one), Set(Self.good), "seed \(seed), cycle \(c): every event exactly once")
            }
        }
    }

    func test_UT_EVT_01_usedAndLastFollowTheCycle() {
        var rng = RNGStreams(seed: 7)
        var cycle = EventCycleState()
        var seen: [ContentID] = []
        for _ in Self.good {
            let id = EventCycle.draw(from: Self.good, cycle: &cycle, rng: &rng)!
            seen.append(id)
            XCTAssertEqual(cycle.last, id)
            XCTAssertEqual(cycle.used, SortedSet(seen))
        }
    }

    func test_UT_EVT_01_theOrderOfTheAllowedListDoesNotMatter() {
        for seed in Self.seeds.prefix(50) {
            var a = RNGStreams(seed: seed), b = a
            var ca = EventCycleState(), cb = EventCycleState()
            let shuffled = Array(Self.good.reversed()) + [Self.good[0]]
            XCTAssertEqual(draws(9, from: Self.good, cycle: &ca, rng: &a), draws(9, from: shuffled, cycle: &cb, rng: &b))
            XCTAssertEqual(ca, cb)
            XCTAssertEqual(a, b)
        }
    }

    // MARK: UT-EVT-02 a new cycle does not start with the last event

    func test_UT_EVT_02_aNewCycleNeverStartsWithTheLastEvent() {
        for seed in Self.seeds {
            var rng = RNGStreams(seed: seed)
            var cycle = EventCycleState()
            let sequence = draws(5 * Self.bad.count, from: Self.bad, cycle: &cycle, rng: &rng)
            for c in 1..<5 {
                let start = c * Self.bad.count
                XCTAssertNotEqual(sequence[start], sequence[start - 1], "seed \(seed), cycle \(c)")
            }
        }
    }

    func test_UT_EVT_02_theNewCycleStartsWithOnlyItsFirstEventUsed() {
        var rng = RNGStreams(seed: 11)
        var cycle = EventCycleState()
        _ = draws(Self.bad.count, from: Self.bad, cycle: &cycle, rng: &rng)
        XCTAssertEqual(cycle.used.count, Self.bad.count)
        let first = EventCycle.draw(from: Self.bad, cycle: &cycle, rng: &rng)!
        XCTAssertEqual(cycle.used, [first])
        XCTAssertEqual(cycle.last, first)
    }

    func test_UT_EVT_02_twoAllowedEventsAlternate() {
        let two: [ContentID] = ["event.ash_rain", "event.toll_gate"]
        for seed in Self.seeds {
            var rng = RNGStreams(seed: seed)
            var cycle = EventCycleState()
            let sequence = draws(20, from: two, cycle: &cycle, rng: &rng)
            for i in 1..<sequence.count { XCTAssertNotEqual(sequence[i], sequence[i - 1], "seed \(seed), draw \(i)") }
        }
    }

    // MARK: UT-EVT-03 one or no allowed event

    func test_UT_EVT_03_oneAllowedEventRepeatsWithExactlyOneDrawEach() {
        let one: [ContentID] = ["event.raven_gift"]
        var rng = RNGStreams(seed: 3)
        var cycle = EventCycleState()
        for i in 0..<5 {
            var expected = rng
            _ = expected.with(.events) { $0.nextInt(upperBound: 1) }
            XCTAssertEqual(EventCycle.draw(from: one, cycle: &cycle, rng: &rng), "event.raven_gift", "draw \(i)")
            XCTAssertEqual(rng, expected, "draw \(i): exactly one draw from events (F5-88)")
            XCTAssertEqual(cycle, EventCycleState(used: ["event.raven_gift"], last: "event.raven_gift"))
        }
    }

    func test_UT_EVT_03_noAllowedEventDrawsAndChangesNothing() {
        for seed in Self.seeds.prefix(20) {
            var rng = RNGStreams(seed: seed)
            var cycle = EventCycleState()
            _ = draws(3, from: Self.good, cycle: &cycle, rng: &rng)
            let (rngBefore, cycleBefore) = (rng, cycle)
            XCTAssertNil(EventCycle.draw(from: [], cycle: &cycle, rng: &rng))
            XCTAssertEqual(rng, rngBefore, "no draw at all")
            XCTAssertEqual(cycle, cycleBefore, "the cycle is unchanged")
        }
    }

    // MARK: UT-EVT-04 the allowed list changes during a cycle

    func test_UT_EVT_04_anEventThatIsNoLongerAllowedIsSkipped() {
        let removed = Self.good[2]
        let rest = Self.good.filter { $0 != removed }
        for seed in Self.seeds {
            var rng = RNGStreams(seed: seed)
            var cycle = EventCycleState()
            let before = draws(2, from: Self.good, cycle: &cycle, rng: &rng)
            let after = draws(10, from: rest, cycle: &cycle, rng: &rng)
            XCTAssertFalse(after.contains(removed), "seed \(seed)")
            // The cycle ends once every still allowed event was used, whether the removed one was used or not.
            let remaining = Set(rest).subtracting(before)
            XCTAssertEqual(Set(after.prefix(remaining.count)), remaining, "seed \(seed)")
        }
    }

    func test_UT_EVT_04_staleUsedEntriesDoNotEndTheCycle() {
        // `used` holds two still allowed events and one that is no longer allowed: the cycle is not over (F5-88).
        let allowed: [ContentID] = ["event.ash_rain", "event.chain_curse", "event.toll_gate"]
        for seed in Self.seeds {
            var rng = RNGStreams(seed: seed)
            var cycle = EventCycleState(used: ["event.ash_rain", "event.chain_curse", "event.shadow_grows"], last: "event.chain_curse")
            XCTAssertEqual(EventCycle.draw(from: allowed, cycle: &cycle, rng: &rng), "event.toll_gate", "seed \(seed)")
            XCTAssertTrue(cycle.used.contains("event.shadow_grows"), "a stale entry is not cleaned up (F5-88)")
        }
    }

    func test_UT_EVT_04_aStaleLastEventExcludesNothing() {
        let allowed: [ContentID] = ["event.ash_rain", "event.toll_gate"]
        var first: Set<ContentID> = []
        for seed in Self.seeds {
            var rng = RNGStreams(seed: seed)
            var cycle = EventCycleState(used: ["event.ash_rain", "event.toll_gate"], last: "event.thief")
            first.insert(EventCycle.draw(from: allowed, cycle: &cycle, rng: &rng)!)
        }
        XCTAssertEqual(first, Set(allowed), "every allowed event can start the new cycle")
    }

    func test_UT_EVT_04_anEventThatBecomesAllowedJoinsTheCurrentCycle() {
        let added: ContentID = "event.shadow_grows"
        for seed in Self.seeds {
            var rng = RNGStreams(seed: seed)
            var cycle = EventCycleState()
            let before = draws(3, from: Self.bad, cycle: &cycle, rng: &rng)
            let after = draws(Self.bad.count - 3 + 1, from: Self.bad + [added], cycle: &cycle, rng: &rng)
            XCTAssertEqual(Set(before + after), Set(Self.bad + [added]), "seed \(seed): one cycle over the larger pool")
        }
    }

    // MARK: UT-EVT-05 streams, independence, reproducibility, uniformity

    func test_UT_EVT_05_onlyTheEventsStreamMoves() {
        for seed in Self.seeds.prefix(50) {
            var rng = RNGStreams(seed: seed)
            let before = rng
            var cycle = EventCycleState()
            _ = draws(13, from: Self.good, cycle: &cycle, rng: &rng)
            XCTAssertEqual(others(rng), others(before), "seed \(seed): the six other streams are bit-identical")
            XCTAssertNotEqual(rng.state(of: .events), before.state(of: .events))
        }
    }

    func test_UT_EVT_05_theSameStateGivesTheSameEvent() {
        for seed in Self.seeds.prefix(50) {
            var rng = RNGStreams(seed: seed)
            var cycle = EventCycleState()
            _ = draws(4, from: Self.bad, cycle: &cycle, rng: &rng)
            var (r1, c1, r2, c2) = (rng, cycle, rng, cycle)
            XCTAssertEqual(draws(8, from: Self.bad, cycle: &c1, rng: &r1), draws(8, from: Self.bad, cycle: &c2, rng: &r2))
            XCTAssertEqual(r1, r2)
            XCTAssertEqual(c1, c2)
        }
    }

    func test_UT_EVT_05_theTwoCyclesAreIndependent() {
        for seed in Self.seeds {
            var rng = RNGStreams(seed: seed)
            var good = EventCycleState(), bad = EventCycleState()
            var goodSeq: [ContentID] = [], badSeq: [ContentID] = []
            for i in 0..<(2 * Self.good.count + 2 * Self.bad.count) {
                if i % 3 == 0 {
                    let before = good
                    badSeq.append(EventCycle.draw(from: Self.bad, cycle: &bad, rng: &rng)!)
                    XCTAssertEqual(good, before, "a bad draw leaves the good cycle alone")
                } else {
                    let before = bad
                    goodSeq.append(EventCycle.draw(from: Self.good, cycle: &good, rng: &rng)!)
                    XCTAssertEqual(bad, before, "a good draw leaves the bad cycle alone")
                }
            }
            for (seq, pool) in [(goodSeq, Self.good), (badSeq, Self.bad)] {
                for c in 0..<(seq.count / pool.count) {
                    XCTAssertEqual(Set(seq[(c * pool.count)..<((c + 1) * pool.count)]), Set(pool), "seed \(seed)")
                }
            }
        }
    }

    /// χ² of `counts` against an even spread; with df = counts.count − 1.
    func chiSquare(_ counts: [Int]) -> Double {
        let total = Double(counts.reduce(0, +)), expected = total / Double(counts.count)
        return counts.reduce(0) { $0 + pow(Double($1) - expected, 2) / expected }
    }

    func test_UT_EVT_05_theDrawIsUniform() {
        // Fixed seeds 0..<6000, so the statistic is the same on every run. Critical χ² for df 5 at p = 0.001: 20.52;
        // for df 4: 18.47.
        var first = Dictionary(uniqueKeysWithValues: Self.good.map { ($0, 0) })
        var restart = Dictionary(uniqueKeysWithValues: Self.good.map { ($0, 0) })
        var restartAfter = 0
        for seed in UInt64(0)..<6000 {
            var rng = RNGStreams(seed: seed)
            var cycle = EventCycleState()
            let sequence = draws(Self.good.count + 1, from: Self.good, cycle: &cycle, rng: &rng)
            first[sequence[0]]! += 1
            // The first draw of the second cycle, for the runs whose first cycle ended on the first event in ID order:
            // uniform over the five other events.
            if sequence[Self.good.count - 1] == Self.good[0] {
                restart[sequence[Self.good.count]]! += 1
                restartAfter += 1
            }
        }
        XCTAssertLessThan(chiSquare(Self.good.map { first[$0]! }), 20.52)
        XCTAssertEqual(restart[Self.good[0]], 0)
        XCTAssertGreaterThan(restartAfter, 500)
        XCTAssertLessThan(chiSquare(Self.good.dropFirst().map { restart[$0]! }), 18.47)
    }
}
