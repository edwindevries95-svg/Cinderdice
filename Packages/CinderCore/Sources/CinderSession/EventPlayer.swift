import Observation
import CinderCore

/// Plays the events of the engine as a timed queue (TECH §10, P2-2). It holds no run and no reference to the engine:
/// it only shows what the engine already did, so it can never change the game (TR-6, UT-EVP-05). The UI state comes
/// from `GameSession.run`, which is the engine's state right after each step.
///
/// Time is passed in from outside (`advance(to:)`), so the player is deterministic: tests use fixed times, the app uses
/// `EventPlayerDriver` with a real clock.
@MainActor @Observable
public final class EventPlayer {
    public enum Speed: String, CaseIterable, Sendable {
        case x1, x2, x4, instant

        /// How many times faster than 1×; `nil` for `instant` (every item takes no time).
        var factor: Int? {
            switch self { case .x1: return 1; case .x2: return 2; case .x4: return 4; case .instant: return nil }
        }
    }

    /// An item with its sequence number (counted from 0 over the player's whole life).
    public struct Item: Equatable, Sendable {
        public let sequence: Int
        public let event: PlayedEvent
    }

    public private(set) var speed: Speed
    /// The item that is playing now.
    public private(set) var current: Item?
    /// The items that wait, in order.
    public private(set) var queue: [Item] = []
    /// The items that were played, in order.
    public private(set) var log: [Item] = []
    /// The last time passed to `advance(to:)`.
    public private(set) var now: Duration = .zero
    /// When the current item ends.
    public private(set) var currentEnd: Duration = .zero
    @ObservationIgnored private var nextSequence = 0

    public init(speed: Speed = .x1) { self.speed = speed }

    public var isIdle: Bool { current == nil && queue.isEmpty }

    /// How many items were ever enqueued: the sequence number the next item gets (P2-5).
    public var enqueuedCount: Int { nextSequence }

    /// Adds the events of one engine step, in the engine's order.
    public func enqueue(_ events: [RunEvent]) {
        for event in PlayedEvent.items(events) {
            queue.append(Item(sequence: nextSequence, event: event))
            nextSequence += 1
        }
        settle()
    }

    /// Moves time forward to `time`; an earlier time is ignored. Plays every item that ends by then.
    public func advance(to time: Duration) {
        guard time > now else { settle(); return }
        now = time
        settle()
    }

    /// Plays everything that is still waiting at once, in order.
    public func skip() {
        if let item = current { log.append(item) }
        log.append(contentsOf: queue)
        current = nil
        queue = []
        currentEnd = now
    }

    /// Changes the speed. The rest of the current item is scaled to the new speed from `now`.
    public func setSpeed(_ newSpeed: Speed) {
        guard newSpeed != speed else { return }
        if current != nil {
            let remaining = max(.zero, currentEnd - now)
            if let old = speed.factor, let new = newSpeed.factor {
                currentEnd = now + remaining * old / new
            } else {
                currentEnd = now
            }
        }
        speed = newSpeed
        settle()
    }

    /// The length of an item at the current speed.
    public func duration(of item: PlayedEvent) -> Duration {
        guard let factor = speed.factor else { return .zero }
        return EventTiming.duration(of: item) / factor
    }

    /// Finishes every item that has ended by `now`. An item that follows a finished one starts where that one ended
    /// (back to back, also when time jumped far ahead); an item that arrives while the player is idle starts at `now`.
    private func settle() {
        var chained = false
        while true {
            if let item = current {
                guard currentEnd <= now else { return }
                log.append(item)
                current = nil
                chained = true
            }
            guard !queue.isEmpty else { return }
            let next = queue.removeFirst()
            let start = chained ? currentEnd : now
            current = next
            currentEnd = start + duration(of: next.event)
        }
    }
}

/// Drives an EventPlayer with a clock: every frame it passes the time since `run()` started to `advance(to:)`. The app
/// uses `ContinuousClock`; tests use a manual clock, so no test waits for real time. The driver only moves time; it
/// never touches the run.
@MainActor
public final class EventPlayerDriver<C: Clock> where C.Duration == Duration {
    public let player: EventPlayer
    public let clock: C
    /// The time between two frames.
    public let frame: Duration

    public init(player: EventPlayer, clock: C, frame: Duration = .milliseconds(16)) {
        self.player = player; self.clock = clock; self.frame = frame
    }

    /// Runs until the task is cancelled (or the clock's sleep throws, which it does on cancellation).
    public func run() async {
        let start = clock.now
        let offset = player.now
        while !Task.isCancelled {
            player.advance(to: offset + start.duration(to: clock.now))
            do { try await clock.sleep(until: clock.now.advanced(by: frame), tolerance: nil) } catch { return }
        }
    }
}
