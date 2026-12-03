// Named, independent RNG streams (TECH §7.1). A shop reroll must never shift the next combat roll, so every
// context draws from its own stream, derived deterministically from the run seed and the stream name.

public enum RNGStream: String, Codable, CaseIterable, Sendable, Comparable {
    case board, movement, combat, rewards, events, shop, minigame
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

public struct RNGStreams: Codable, Equatable, Sendable {
    public let seed: UInt64
    private var streams: [RNGStream: SeededRNG]

    public init(seed: UInt64) {
        self.seed = seed
        var s: [RNGStream: SeededRNG] = [:]
        for stream in RNGStream.allCases { s[stream] = SeededRNG(seed: Self.derive(seed, stream.rawValue)) }
        streams = s
    }

    /// Stream seed = SplitMix64(seed XOR FNV-1a(name)). Stable across platforms and Swift versions.
    public static func derive(_ seed: UInt64, _ name: String) -> UInt64 {
        var sm = SplitMix64(seed: seed ^ FNV1a.hash64(name))
        return sm.next()
    }

    /// Runs `body` with exclusive access to one stream; the advanced state is stored back.
    public mutating func with<T>(_ stream: RNGStream, _ body: (inout SeededRNG) throws -> T) rethrows -> T {
        var rng = streams[stream]!
        defer { streams[stream] = rng }
        return try body(&rng)
    }

    public func state(of stream: RNGStream) -> SeededRNG { streams[stream]! }

    // Encoded with sorted stream names so that the JSON (and its checksum) is deterministic.
    private enum CodingKeys: String, CodingKey { case seed, streams }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let seedHex = try c.decode(String.self, forKey: .seed)
        guard let parsed = UInt64(seedHex, radix: 16) else {
            throw DecodingError.dataCorruptedError(forKey: .seed, in: c, debugDescription: "invalid seed \(seedHex)")
        }
        seed = parsed
        let raw = try c.decode([String: SeededRNG].self, forKey: .streams)
        // Strict (step 9.2): every stream must be there and no other. A missing stream is never started afresh from the
        // seed, because that would silently change every later draw; the save is incompatible instead (P-1). A stream
        // added in a later version comes with a migration that fills it.
        let known = Set(RNGStream.allCases.map(\.rawValue))
        let unknown = raw.keys.filter { !known.contains($0) }.sorted()
        guard unknown.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .streams, in: c, debugDescription: "unknown RNG streams \(unknown)")
        }
        var s: [RNGStream: SeededRNG] = [:]
        for stream in RNGStream.allCases {
            guard let state = raw[stream.rawValue] else {
                throw DecodingError.dataCorruptedError(forKey: .streams, in: c, debugDescription: "RNG stream '\(stream.rawValue)' is missing")
            }
            s[stream] = state
        }
        streams = s
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(SeededRNG.hex(seed), forKey: .seed)
        var raw: [String: SeededRNG] = [:]
        for (k, v) in streams { raw[k.rawValue] = v }
        try c.encode(raw, forKey: .streams)
    }
}

/// FNV-1a, 64 bit. Used for stable name hashing (never `Hasher`, which is randomly seeded per process).
public enum FNV1a {
    public static func hash64(_ string: String) -> UInt64 {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in string.utf8 {
            h ^= UInt64(byte)
            h = h &* 0x0000_0100_0000_01B3
        }
        return h
    }
}
