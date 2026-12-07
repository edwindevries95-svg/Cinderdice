import Foundation

// EventCycle (Fase 5 step 5.6-1; DECISION_LOG F5-04, F5-47, F5-78, F5-83, F5-88): which event a Voorteken or an
// Onheil gives, pure and internal. Nothing here is wired into the run yet: the RunManager calls it on a landing in
// step 5.6-5, and the cycle state is saved in `RunState.eventCycles` from step 5.6-3.
//
// One cycle per pool (Voorteken = good, Onheil = bad; the pools are disjoint, F5-04 reading 1). The caller passes the
// events of the pool that are allowed right now (`ready` in the run's profile and their condition met, F5-04 reading 2).
// - Within a cycle no event comes twice: the candidates are the allowed events that are not in `used`.
// - When no candidate is left, a new cycle starts: `used` is emptied and the last event of the previous cycle is not a
//   candidate, unless it is the only allowed event (then it repeats, without an error; F5-04 reading 4).
// - Exactly one uniform draw from the stream `events`, also with a single candidate (F5-47, F5-88).
// - An ID in `used` or `last` that is no longer allowed is ignored, never cleaned up (F5-88): it blocks nothing and the
//   state is never recomputed.
// - No allowed event: the result is nil, nothing is drawn and nothing changes.
// The function works on copies of the cycle and the streams and writes both back only at the end.

/// The two event pools (F5-04): the Voorteken draws from the good events, the Onheil from the bad ones. Public since
/// step 5.6-3: it is saved in `RunState.pendingEvent` and `RunState.eventCycles`.
public enum EventPool: String, Codable, CaseIterable, Sendable {
    case good, bad
}

/// The selection state of one pool (F5-04): the events used in the current cycle and the last event drawn. Public and
/// saved since step 5.6-3 (`RunState.eventCycles`, F5-91); only `EventCycle.draw` changes it.
public struct EventCycleState: Codable, Equatable, Sendable {
    public internal(set) var used: SortedSet<ContentID>
    public internal(set) var last: ContentID?

    init(used: SortedSet<ContentID> = [], last: ContentID? = nil) {
        self.used = used
        self.last = last
    }

    /// A pool with nothing drawn in this cycle; it is not saved (F5-91).
    var isEmpty: Bool { used.storage.isEmpty && last == nil }

    /// The keys a saved pool may hold (F5-91, V4).
    static let keys: Set<String> = ["used", "last"]

    private struct Stored: Decodable { var used: SortedSet<ContentID>; var last: ContentID? }

    /// Decoding refuses unknown keys (F5-91, V4): the error makes the save incompatible (P-1).
    public init(from decoder: Decoder) throws {
        let raw = try JSONValue(from: decoder)
        try SavedKeys.check(raw, Self.keys, "eventCycles.\(decoder.codingPath.last?.stringValue ?? "pool")", decoder)
        let s = try raw.decode(Stored.self)
        used = s.used; last = s.last
    }
}

enum EventCycle {
    /// The only stream of the event selection (F5-04 reading 3).
    static let stream: RNGStream = .events

    /// Draws the next event of one pool from `allowed` and advances `cycle` and the stream `events` of `rng`.
    /// Returns nil, without drawing or changing anything, when no event is allowed.
    static func draw(from allowed: [ContentID], cycle: inout EventCycleState, rng: inout RNGStreams) -> ContentID? {
        // A fixed order, whatever order the caller used, so the same state always gives the same event.
        let pool = Set(allowed).sorted()
        guard !pool.isEmpty else { return nil }

        var next = cycle
        var candidates = pool.filter { !next.used.contains($0) }
        if candidates.isEmpty {
            // Every allowed event was used: a new cycle, not starting with the last event where possible.
            next.used = []
            candidates = pool.filter { $0 != next.last }
            if candidates.isEmpty { candidates = pool }
        }

        var streams = rng
        let index = streams.with(stream) { $0.nextInt(upperBound: candidates.count) }
        let chosen = candidates[index]
        next.used.insert(chosen)
        next.last = chosen

        cycle = next
        rng = streams
        return chosen
    }
}
