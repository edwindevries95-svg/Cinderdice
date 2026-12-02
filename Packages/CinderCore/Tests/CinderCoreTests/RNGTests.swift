import XCTest
@testable import CinderCore

final class RNGTests: XCTestCase {
    /// Reference vectors: SplitMix64 (seed 0) and xoshiro256** with state {1,2,3,4} from the reference C code.
    func test_UT_RNG_00_referenceVectors() {
        var sm = SplitMix64(seed: 0)
        XCTAssertEqual(sm.next(), 0xE220_A839_7B1D_CDAF)
        var x = SeededRNG(state: (1, 2, 3, 4))
        XCTAssertEqual([x.next(), x.next(), x.next(), x.next()], [11520, 0, 1_509_978_240, 1_215_971_899_390_074_240])
    }

    /// UT-RNG-01: the same seed gives the same sequence; a different seed a different one.
    func test_UT_RNG_01_reproducible() {
        var a = SeededRNG(seed: 42), b = SeededRNG(seed: 42), c = SeededRNG(seed: 43)
        let sa = (0..<1000).map { _ in a.next() }
        XCTAssertEqual(sa, (0..<1000).map { _ in b.next() })
        XCTAssertNotEqual(sa, (0..<1000).map { _ in c.next() })
    }

    /// UT-RNG-02 / DT-05: streams are independent; drawing from `shop` does not shift `combat`.
    func test_UT_RNG_02_streamsIndependent() {
        var plain = RNGStreams(seed: 7), busy = RNGStreams(seed: 7)
        for _ in 0..<57 { _ = busy.with(.shop) { $0.next() } }
        _ = busy.with(.rewards) { $0.nextInt(upperBound: 6) }
        let a = plain.with(.combat) { rng in (0..<20).map { _ in rng.nextInt(in: 1...6) } }
        let b = busy.with(.combat) { rng in (0..<20).map { _ in rng.nextInt(in: 1...6) } }
        XCTAssertEqual(a, b)
        let seeds = Set(RNGStream.allCases.map { RNGStreams.derive(7, $0.rawValue) })
        XCTAssertEqual(seeds.count, RNGStream.allCases.count, "every stream must get its own seed")
    }

    /// UT-RNG-03: the generator state survives Codable round-trips mid-sequence.
    func test_UT_RNG_03_codableState() throws {
        var streams = RNGStreams(seed: 99)
        _ = streams.with(.combat) { rng in (0..<13).map { _ in rng.next() } }
        let data = try JSONEncoder().encode(streams)
        var restored = try JSONDecoder().decode(RNGStreams.self, from: data)
        XCTAssertEqual(restored, streams)
        XCTAssertEqual(streams.with(.combat) { $0.next() }, restored.with(.combat) { $0.next() })
    }

    /// UT-RNG-04: d6 rolls are uniform (chi-square, 6 bins, 600k rolls; 99.9% critical value 20.52 for 5 dof).
    func test_UT_RNG_04_uniformity() {
        var rng = SeededRNG(seed: 2026)
        var bins = [Int](repeating: 0, count: 6)
        let n = 600_000
        for _ in 0..<n { bins[rng.nextInt(upperBound: 6)] += 1 }
        let expected = Double(n) / 6
        let chi2 = bins.reduce(0.0) { $0 + pow(Double($1) - expected, 2) / expected }
        XCTAssertLessThan(chi2, 20.52, "bins: \(bins)")
        var r2 = SeededRNG(seed: 1)
        for _ in 0..<10_000 {
            let d = r2.nextDouble()
            XCTAssert(d >= 0 && d < 1)
            let v = r2.nextInt(in: 3...5)
            XCTAssert((3...5).contains(v))
        }
    }

    func test_weightedIndex_and_shuffle_areDeterministic() {
        var a = SeededRNG(seed: 5), b = SeededRNG(seed: 5)
        var arrA = Array(0..<20), arrB = Array(0..<20)
        a.shuffle(&arrA); b.shuffle(&arrB)
        XCTAssertEqual(arrA, arrB)
        XCTAssertEqual(arrA.sorted(), Array(0..<20))
        var counts = [0, 0, 0]
        var r = SeededRNG(seed: 8)
        for _ in 0..<30_000 { counts[r.weightedIndex([1, 0, 2])] += 1 }
        XCTAssertEqual(counts[1], 0)
        XCTAssertEqual(Double(counts[2]) / Double(counts[0]), 2.0, accuracy: 0.1)
    }

    func test_seedCode_roundTrip() {
        var rng = SeededRNG(seed: 3)
        for v in [UInt64(0), 1, .max, 0x0123_4567_89AB_CDEF] + (0..<200).map({ _ in rng.next() }) {
            let seed = RunSeed(v)
            XCTAssertEqual(RunSeed(code: seed.code), seed, seed.code)
            XCTAssertEqual(RunSeed(code: seed.code.lowercased().replacingOccurrences(of: "-", with: "")), seed)
        }
        XCTAssertEqual(RunSeed(UInt64.max).code, "FZZZ-ZZZZ-ZZZZ-Z")
        XCTAssertNil(RunSeed(code: "GZZZ-ZZZZ-ZZZZ-Z"), "overflow must be rejected")
        XCTAssertNil(RunSeed(code: "ABC"))
        XCTAssertNil(RunSeed(code: "UUUU-UUUU-UUUU-U"), "U is not in the Crockford alphabet")
    }

    /// DT-07: the daily seed depends only on the date.
    func test_DT_07_dailySeed() {
        XCTAssertEqual(RunSeed.daily(year: 2026, month: 12, day: 2), RunSeed.daily(year: 2026, month: 12, day: 2))
        XCTAssertNotEqual(RunSeed.daily(year: 2026, month: 12, day: 2), RunSeed.daily(year: 2026, month: 12, day: 3))
        XCTAssertEqual(RunSeed.dayIndex(year: 2026, month: 1, day: 1), 0)
        XCTAssertEqual(RunSeed.dayIndex(year: 2026, month: 12, day: 31), 364)
        XCTAssertEqual(RunSeed.dayIndex(year: 2028, month: 3, day: 1), 365 + 365 + 31 + 29)
    }

    /// Golden value: guards against accidental algorithm changes (would break every save and replay).
    func test_golden_streamSequence() {
        var s = RNGStreams(seed: 20_261_202)
        let rolls = s.with(.combat) { rng in (0..<8).map { _ in rng.nextInt(in: 1...6) } }
        XCTAssertEqual(rolls, Self.goldenCombatRolls, "rolls were \(rolls)")
    }
    static let goldenCombatRolls = [6, 1, 5, 4, 2, 1, 3, 4] // recorded 2026-12-02 with Swift 6.0.3 (Linux)
}
