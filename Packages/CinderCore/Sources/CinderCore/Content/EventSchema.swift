import Foundation

// MARK: Events (F5-78 E1, F5-92)

/// The typed payload of an `event.*` record: its pool and its options in catalog order. The option labels stay in the
/// record's description ("A: … · B: …"); an option has only its key and its gold cost (F5-92 T2). The numbers of the
/// effects are in the record's `balance`; the effects themselves are in `EventRules` (CV-20 keeps both in line).
public struct EventData: Sendable, Equatable {
    public struct Option: Sendable, Equatable {
        /// The option key of the catalog ("a", "b").
        public var key: String
        /// Gold the option costs; 0 when the record gives none (F5-79 E6).
        public var goldCost: Int
    }

    public var pool: EventPool
    public var options: [Option]

    static let keys: Set<String> = ["pool", "options"]
    static let optionKeys: Set<String> = ["key", "goldCost"]
}

extension RecordParser {
    /// The `event` payload, parsed strictly: unknown keys, an unknown pool, an option without a key, a repeated key or a
    /// negative or fractional gold cost are schema errors (CV-03).
    func event(_ o: [String: JSONValue]) throws -> EventData {
        guard let poolName = o["pool"]?.stringValue else { throw ParseFailure("missing 'event.pool'") }
        guard let pool = EventPool(rawValue: poolName) else {
            throw ParseFailure("'event.pool' must be one of \(EventPool.allCases.map(\.rawValue)), got '\(poolName)'")
        }
        guard let rawOptions = o["options"]?.arrayValue else { throw ParseFailure("'event.options' must be an array") }
        guard !rawOptions.isEmpty else { throw ParseFailure("'event.options' may not be empty") }
        var options: [EventData.Option] = []
        for (i, raw) in rawOptions.enumerated() {
            let at = "event.options[\(i)]"
            guard let oo = raw.objectValue else { throw ParseFailure("'\(at)' must be an object") }
            if let unknown = oo.keys.sorted().first(where: { !EventData.optionKeys.contains($0) }) {
                throw ParseFailure("unknown field '\(at).\(unknown)'")
            }
            guard let key = oo["key"]?.stringValue, !key.isEmpty else { throw ParseFailure("'\(at).key' must be a non-empty string") }
            guard !options.contains(where: { $0.key == key }) else { throw ParseFailure("'\(at).key' repeats '\(key)'") }
            var cost = 0
            if let c = oo["goldCost"] {
                guard let whole = c.intValue, whole >= 0 else {
                    throw ParseFailure("'\(at).goldCost' must be a whole number ≥ 0, got \(c.canonicalString())")
                }
                cost = whole
            }
            options.append(.init(key: key, goldCost: cost))
        }
        return EventData(pool: pool, options: options)
    }
}
