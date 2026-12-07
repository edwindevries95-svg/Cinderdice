import Foundation

// The saved state of the events (Fase 5 step 5.6-3; DECISION_LOG F5-78 E2, F5-81, F5-85, F5-91). Everything is an
// optional v3 field, absent while there is nothing to save, so existing saves and fixtures keep their bytes:
// - `pendingEvent`: the event the hero landed on, in phase `event` (fase ⇔ veld). Its options and gold costs are not
//   saved: they are read from the current content when the hero chooses (V2); a save whose event has no legal option
//   any more is incompatible (`RunContentCheck`).
// - `eventCycles`: the cycle of each pool (`EventCycleState`); a pool with nothing drawn is not saved, and neither is
//   the field when both pools are empty.
// - `curses`: the active curses of the Ketenvloek with the floors they still last (1 or 2; F5-81, F5-86); never empty
//   and never with 0 floors.
// Every new object decodes strictly (V4): an unknown key is a decoding error, so the save is incompatible (P-1).

/// Strict keys of the event fields (F5-91, V4; the rule of F5-55 and F5-63).
enum SavedKeys {
    struct Unknown: Swift.Error, CustomStringConvertible {
        let what: String
        let keys: [String]
        var description: String { "unknown keys in \(what): \(keys.joined(separator: ", ")) (F5-91)" }
    }

    /// Throws a decoding error when `raw` is not an object or holds a key outside `allowed`.
    static func check(_ raw: JSONValue, _ allowed: Set<String>, _ what: String, _ decoder: Decoder) throws {
        guard let object = raw.objectValue else {
            throw DecodingError.typeMismatch(JSONValue.self, .init(codingPath: decoder.codingPath, debugDescription: "\(what) is not an object"))
        }
        let unknown = object.keys.sorted().filter { !allowed.contains($0) }
        guard unknown.isEmpty else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "\(Unknown(what: what, keys: unknown))"))
        }
    }
}

/// The event in progress (F5-78 E2): which event, on which tile, from which pool, and where in the event the hero is.
public struct PendingEvent: Codable, Equatable, Sendable {
    /// Where the hero is in the event (V1).
    public enum Node: Codable, Equatable, Sendable {
        /// Choosing one of the event's options.
        case options
        /// De Oude Smid B (F5-80 E10): after the reshape, the engraving of the same die (or skipping it at the limit).
        case engrave(die: DieIID)

        static let optionsKeys: Set<String> = ["kind"]
        static let engraveKeys: Set<String> = ["kind", "die"]
        private enum CodingKeys: String, CodingKey { case kind, die }

        public init(from decoder: Decoder) throws {
            let raw = try JSONValue(from: decoder)
            guard let kind = raw["kind"]?.stringValue else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "pendingEvent.node without a kind"))
            }
            switch kind {
            case "options":
                try SavedKeys.check(raw, Self.optionsKeys, "pendingEvent.node", decoder)
                self = .options
            case "engrave":
                try SavedKeys.check(raw, Self.engraveKeys, "pendingEvent.node", decoder)
                guard let die = raw["die"] else {
                    throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "pendingEvent.node engrave without a die"))
                }
                self = .engrave(die: try die.decode(DieIID.self))
            default:
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "pendingEvent.node has an unknown kind: \(kind)"))
            }
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            switch self {
            case .options:
                try c.encode("options", forKey: .kind)
            case .engrave(let die):
                try c.encode("engrave", forKey: .kind)
                try c.encode(die, forKey: .die)
            }
        }
    }

    public var event: ContentID
    /// The board index of the Voorteken or Onheil tile.
    public var tile: Int
    public var pool: EventPool
    public var node: Node

    public init(event: ContentID, tile: Int, pool: EventPool, node: Node = .options) {
        self.event = event; self.tile = tile; self.pool = pool; self.node = node
    }

    static let keys: Set<String> = ["event", "tile", "pool", "node"]

    /// The tile of each pool: Voorteken gives a good event, Onheil a bad one (F5-04).
    public static func tile(of pool: EventPool) -> ContentID { pool == .good ? "tile.omen" : "tile.doom" }

    /// The only event with an engraving node (V1, F5-80 E10).
    public static let engravingEvent: ContentID = "event.old_smith"

    private struct Stored: Decodable { var event: ContentID; var tile: Int; var pool: EventPool; var node: Node }

    public init(from decoder: Decoder) throws {
        let raw = try JSONValue(from: decoder)
        try SavedKeys.check(raw, Self.keys, "pendingEvent", decoder)
        let s = try raw.decode(Stored.self)
        event = s.event; tile = s.tile; pool = s.pool; node = s.node
    }
}

/// The cycles of both pools (F5-04, F5-88). A pool with nothing drawn is absent (nil).
public struct EventCycles: Codable, Equatable, Sendable {
    public internal(set) var good: EventCycleState?
    public internal(set) var bad: EventCycleState?

    init(good: EventCycleState? = nil, bad: EventCycleState? = nil) { self.good = good; self.bad = bad }

    static let keys: Set<String> = ["good", "bad"]

    private struct Stored: Decodable { var good: EventCycleState?; var bad: EventCycleState? }

    public init(from decoder: Decoder) throws {
        let raw = try JSONValue(from: decoder)
        try SavedKeys.check(raw, Self.keys, "eventCycles", decoder)
        let s = try raw.decode(Stored.self)
        good = s.good; bad = s.bad
    }

    /// The cycle of `pool`; an absent pool reads as empty.
    func cycle(_ pool: EventPool) -> EventCycleState {
        (pool == .good ? good : bad) ?? EventCycleState()
    }

    /// The pools as saved, in pool order.
    var saved: [(pool: EventPool, state: EventCycleState)] {
        EventPool.allCases.compactMap { pool in (pool == .good ? good : bad).map { (pool, $0) } }
    }
}

extension RunState {
    /// The cycle of `pool` (empty when not saved). Setting it keeps the save canonical: an empty pool is removed, and
    /// `eventCycles` itself when both pools are empty (F5-91).
    func eventCycle(_ pool: EventPool) -> EventCycleState { eventCycles?.cycle(pool) ?? EventCycleState() }

    mutating func setEventCycle(_ pool: EventPool, _ state: EventCycleState) {
        var cycles = eventCycles ?? EventCycles()
        switch pool {
        case .good: cycles.good = state.isEmpty ? nil : state
        case .bad: cycles.bad = state.isEmpty ? nil : state
        }
        eventCycles = cycles.good == nil && cycles.bad == nil ? nil : cycles
    }
}

/// An active curse (F5-81): the modifier and the floor increases it still lasts.
public struct RunCurse: Codable, Equatable, Sendable {
    public var modifier: ContentID
    /// 1 or 2; a curse at 0 is removed from the save (F5-81, F5-86).
    public var floorsLeft: Int

    public init(modifier: ContentID, floorsLeft: Int) { self.modifier = modifier; self.floorsLeft = floorsLeft }

    /// The floors a new curse lasts, and a second one refreshes to (F5-81, F5-86 b).
    public static let floors = 2

    static let keys: Set<String> = ["modifier", "floorsLeft"]

    private struct Stored: Decodable { var modifier: ContentID; var floorsLeft: Int }

    public init(from decoder: Decoder) throws {
        let raw = try JSONValue(from: decoder)
        try SavedKeys.check(raw, Self.keys, "curses[\(decoder.codingPath.last?.intValue ?? 0)]", decoder)
        let s = try raw.decode(Stored.self)
        modifier = s.modifier; floorsLeft = s.floorsLeft
    }
}
