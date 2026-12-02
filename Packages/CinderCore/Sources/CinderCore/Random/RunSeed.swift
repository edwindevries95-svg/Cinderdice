// Seed management: human-readable seeds and the daily seed (DECISION_LOG D34).

/// A run seed. Shown to the player as 13 Crockford base32 characters (e.g. `7ZK3-M9QW-1XHT-R`), so a run can be
/// shared or replayed. The textual form is case-insensitive and ignores dashes; I/L→1 and O→0 are accepted.
public struct RunSeed: Hashable, Codable, Sendable, CustomStringConvertible {
    public let value: UInt64

    public init(_ value: UInt64) { self.value = value }

    private static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    /// 13 characters × 5 bits = 65 bits ≥ 64; the first character only uses its lowest 4 bits.
    public var code: String {
        var chars: [Character] = []
        var v = value
        for _ in 0..<13 {
            chars.append(Self.alphabet[Int(v & 31)])
            v >>= 5
        }
        let s = String(chars.reversed())
        let a = s.index(s.startIndex, offsetBy: 4), b = s.index(a, offsetBy: 4), c = s.index(b, offsetBy: 4)
        return "\(s[..<a])-\(s[a..<b])-\(s[b..<c])-\(s[c...])"
    }

    public var description: String { code }

    /// Encoded as its seed code (exact, readable, shareable).
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let code = try c.decode(String.self)
        guard let seed = RunSeed(code: code) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "invalid seed code \(code)")
        }
        self = seed
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(code)
    }

    /// Parses a seed code. Returns nil for invalid characters, wrong length or overflow.
    public init?(code: String) {
        var v: UInt64 = 0
        var count = 0
        for ch in code.uppercased() where ch != "-" && ch != " " {
            let normalized: Character = (ch == "I" || ch == "L") ? "1" : (ch == "O" ? "0" : ch)
            guard let digit = Self.alphabet.firstIndex(of: normalized) else { return nil }
            if count == 0 && digit > 15 { return nil } // would overflow 64 bits
            v = (v << 5) | UInt64(digit)
            count += 1
        }
        guard count == 13 else { return nil }
        value = v
    }

    /// Fresh seed for a new run. The entropy source is injected so that tests stay deterministic; the app
    /// passes `SystemRandomNumberGenerator` here and nowhere else (T2).
    public static func random<G: RandomNumberGenerator>(using generator: inout G) -> RunSeed {
        RunSeed(generator.next())
    }

    /// Daily seed (D34): derived from the local calendar date as YYYYMMDD. The same date gives the same seed on
    /// every machine and every version.
    public static func daily(year: Int, month: Int, day: Int) -> RunSeed {
        precondition((1...12).contains(month) && (1...31).contains(day), "invalid date")
        let ymd = year * 10_000 + month * 100 + day
        var sm = SplitMix64(seed: FNV1a.hash64("cinderdice.daily.\(ymd)"))
        return RunSeed(sm.next())
    }

    /// Index of the day since 2026-01-01 for rotations (Stage, companion). Proleptic Gregorian, no Foundation.
    public static func dayIndex(year: Int, month: Int, day: Int) -> Int {
        daysFromCivil(year, month, day) - daysFromCivil(2026, 1, 1)
    }

    /// Howard Hinnant's days_from_civil.
    static func daysFromCivil(_ y0: Int, _ m: Int, _ d: Int) -> Int {
        let y = m <= 2 ? y0 - 1 : y0
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }
}
