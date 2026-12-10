import Foundation
import XCTest
@testable import CinderCore
@testable import CinderSession

// Support for CinderSessionTests (P2-2). The test classes are not `@MainActor` as a whole: on Linux the generated test
// list calls synchronous main-actor methods from a nonisolated context, which fails in a release build (the CI builds
// release). Every test is a `@MainActor func test_…() async` instead; the classes are `@unchecked Sendable` because they
// keep no shared mutable state (the temporary directory is set in `setUp` only).

/// Content, balance and app texts of P2's profile (`core`), loaded once.
struct SessionWorld: Sendable {
    let db: ContentDatabase
    let balance: BalanceConfig
    let texts: SessionTexts

    static let shared: SessionWorld? = {
        guard let content = try? GameSession.loadContent(), let texts = try? SessionTexts.bundled() else { return nil }
        return SessionWorld(db: content.database, balance: content.balance, texts: texts)
    }()
}

/// The two action policies of the existing integration tests (EventIntegrationTests.Policy), repeated here because a
/// test target cannot use another test target's code.
enum SessionPolicy: String, CaseIterable {
    case first, mixed
    func pick(_ legal: [GameAction], step: Int) -> GameAction? {
        guard !legal.isEmpty else { return nil }
        switch self {
        case .first: return legal[0]
        case .mixed: return legal[(step &* 7 &+ step / 3) % legal.count]
        }
    }
}

/// Simulates a crash at one write step of the next save, once (SaveManager.faultInjection, SV-04).
final class FaultSwitch: @unchecked Sendable {
    struct Crash: Error {}
    private let lock = NSLock()
    private var armed: SaveManager.WriteStep?
    private(set) var fired = 0

    func arm(_ step: SaveManager.WriteStep) { lock.lock(); armed = step; lock.unlock() }
    func disarm() { lock.lock(); armed = nil; lock.unlock() }
    func check(_ step: SaveManager.WriteStep) throws {
        lock.lock()
        defer { lock.unlock() }
        guard armed == step else { return }
        armed = nil
        fired += 1
        throw Crash()
    }
}

/// A clock that only moves when a test moves it; sleepers wake up when their deadline is reached.
final class ManualClock: Clock, @unchecked Sendable {
    struct Instant: InstantProtocol {
        var offset: Duration
        func advanced(by duration: Duration) -> Instant { Instant(offset: offset + duration) }
        func duration(to other: Instant) -> Duration { other.offset - offset }
        static func < (a: Instant, b: Instant) -> Bool { a.offset < b.offset }
    }

    private let lock = NSLock()
    private var current = Instant(offset: .zero)
    private var sleepers: [(deadline: Instant, continuation: CheckedContinuation<Void, Error>)] = []

    var now: Instant { lock.lock(); defer { lock.unlock() }; return current }
    var minimumResolution: Duration { .zero }
    var sleeperCount: Int { lock.lock(); defer { lock.unlock() }; return sleepers.count }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            lock.lock()
            if deadline <= current {
                lock.unlock()
                continuation.resume()
            } else {
                sleepers.append((deadline, continuation))
                lock.unlock()
            }
        }
    }

    func advance(by duration: Duration) {
        lock.lock()
        current = current.advanced(by: duration)
        let now = current
        let due = sleepers.filter { $0.deadline <= now }
        sleepers.removeAll { $0.deadline <= now }
        lock.unlock()
        for sleeper in due { sleeper.continuation.resume() }
    }
}

class SessionTestCase: XCTestCase, @unchecked Sendable {
    static let runID = UUID(uuidString: "5E551000-0000-4000-8000-000000000022")!
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-session-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let dir { try? FileManager.default.removeItem(at: dir) }
    }

    func world() throws -> SessionWorld { try XCTUnwrap(SessionWorld.shared, "content, balance and app texts of profile core") }

    /// A save directory below the test's directory, with the fixed test clock; `fault` simulates crashes.
    func saves(_ sub: String, fault: FaultSwitch? = nil) -> SaveManager {
        var manager = SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
        if let fault { manager.faultInjection = { try fault.check($0) } }
        return manager
    }

    @MainActor
    func session(_ w: SessionWorld, _ saves: SaveManager, speed: EventPlayer.Speed = .instant) -> GameSession {
        GameSession(database: w.db, balance: w.balance, saves: saves, texts: w.texts, player: EventPlayer(speed: speed))
    }

    /// The run P2 starts, made directly by the engine (the reference for the session).
    func factoryRun(_ w: SessionWorld, seed: UInt64) throws -> RunState {
        try RunFactory.newRun(runID: Self.runID, seed: RunSeed(seed), ruleset: .core, stage: "stage.gravefields", meta: .empty,
                              database: w.db, balance: w.balance)
    }

    func reference(_ w: SessionWorld, _ run: RunState) throws -> RunManager {
        try RunManager(run: run, database: w.db, balance: w.balance)
    }

    func bytes(_ saves: SaveManager) throws -> Data { try Data(contentsOf: saves.url(GameSession.saveName)) }

    /// A copy of a save directory, so a second session can resume without touching the first one's files.
    func copy(_ saves: SaveManager, as sub: String) throws -> SaveManager {
        let target = dir.appendingPathComponent(sub)
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.copyItem(at: saves.directory, to: target)
        return self.saves(sub)
    }

    /// The events the player received after `count` items, as items.
    @MainActor
    func played(_ session: GameSession, after count: Int) -> [PlayedEvent] { session.player.log.dropFirst(count).map(\.event) }

    /// Yields until `condition` holds (bounded, so a broken driver fails instead of hanging).
    @MainActor
    func waitUntil(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<100_000 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("condition not reached", file: file, line: line)
    }
}
