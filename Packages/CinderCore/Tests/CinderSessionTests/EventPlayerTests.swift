import Foundation
import XCTest
@testable import CinderCore
@testable import CinderSession

/// UT-EVP-01..05 (P2-2, F5-107): the EventPlayer plays the engine's events in order, with the fixed durations of
/// EventTiming (S-2) at 1×, 2×, 4× and instantly, and never changes the run.
final class EventPlayerTests: SessionTestCase, @unchecked Sendable {
    static let roll: RunEvent = .movementRolled(total: 7)                  // 600 ms
    static let landing: RunEvent = .movement(.landed(index: 3))            // 400 ms
    static let round: RunEvent = .combat(.roundStarted(round: 1))          // 250 ms
    static let silent: RunEvent = .combat(.suppressed(trigger: "onKill"))  // 0 ms

    func ms(_ n: Int64) -> Duration { .milliseconds(n) }

    // MARK: UT-EVP-01 — order

    @MainActor
    func test_UT_EVP_01_eventsPlayInTheEnginesOrder() async throws {
        let first: [RunEvent] = [.boardGenerated(shopIndex: 4), Self.roll, Self.landing]
        let second: [RunEvent] = [Self.round, .combat(.roundEnded(round: 1)), Self.silent, .combatGold(5)]
        let p = EventPlayer(speed: .x1)
        p.enqueue(first)
        p.advance(to: ms(500))
        p.enqueue(second)
        var t: Int64 = 500
        while !p.isIdle && t < 10_000 { t += 37; p.advance(to: ms(t)) }
        XCTAssertTrue(p.isIdle)
        XCTAssertEqual(p.log.map(\.event), PlayedEvent.items(first + second))
        XCTAssertEqual(p.log.map(\.sequence), Array(0..<7))

        // The events of real steps, fights included, in the engine's order at every speed.
        let w = try world()
        for speed in EventPlayer.Speed.allCases {
            let s = session(w, saves("s-\(speed)"), speed: speed)
            try s.startNewRun(seed: RunSeed(0x5E5_0701), runID: Self.runID)
            var reference = try reference(w, try XCTUnwrap(s.run))
            var expected: [PlayedEvent] = []
            var time: Int64 = 0
            for step in 0..<120 {
                guard let action = SessionPolicy.first.pick(s.legalActions, step: step) else { break }
                expected += PlayedEvent.items(try reference.apply(action))
                s.perform(action)
                time += 150
                s.player.advance(to: ms(time))
            }
            s.player.advance(to: .seconds(100_000))
            XCTAssertTrue(s.player.isIdle)
            XCTAssertEqual(s.player.log.map(\.event), expected, "\(speed)")
            XCTAssertTrue(expected.contains { if case .combat = $0 { return true }; return false }, "a fight was played")
        }
    }

    // MARK: UT-EVP-02 — durations and speeds

    @MainActor
    func test_UT_EVP_02_theFixedDurationsAtEverySpeed() async throws {
        XCTAssertEqual(EventTiming.duration(of: .run(Self.roll)), ms(600))
        XCTAssertEqual(EventTiming.duration(of: .run(Self.landing)), ms(400))
        XCTAssertEqual(EventTiming.duration(of: .run(.combatGold(3))), ms(400))
        XCTAssertEqual(EventTiming.duration(of: .run(.rewardOffered(PendingReward(gear: nil, dieOptions: [])))), ms(400))
        XCTAssertEqual(EventTiming.duration(of: PlayedEvent.combat(.diceRolled(side: .hero, values: [1, 2], rite: nil))), ms(600))
        XCTAssertEqual(EventTiming.duration(of: PlayedEvent.combat(.roundStarted(round: 1))), ms(250))
        XCTAssertEqual(EventTiming.duration(of: PlayedEvent.combat(.roundEnded(round: 1))), ms(250))
        XCTAssertEqual(EventTiming.duration(of: PlayedEvent.combat(.suppressed(trigger: "x"))), .zero)

        for (speed, factor) in [(EventPlayer.Speed.x1, Int64(1)), (.x2, 2), (.x4, 4)] {
            let p = EventPlayer(speed: speed)
            p.enqueue([Self.roll, Self.landing, Self.round, Self.silent])
            let ends = [ms(600) / factor, ms(1000) / factor, ms(1250) / factor]
            for (i, end) in ends.enumerated() {
                p.advance(to: end - .nanoseconds(1))
                XCTAssertEqual(p.log.count, i, "\(speed): item \(i) still plays just before \(end)")
                p.advance(to: end)
                XCTAssertEqual(p.log.count, i == 2 ? 4 : i + 1, "\(speed): item \(i) ends at \(end) (the silent one with it)")
            }
            XCTAssertTrue(p.isIdle)
        }

        let instant = EventPlayer(speed: .instant)
        instant.enqueue([Self.roll, Self.landing, Self.round])
        XCTAssertTrue(instant.isIdle, "instant plays everything at once")
        XCTAssertEqual(instant.log.count, 3)
    }

    @MainActor
    func test_UT_EVP_02_timeJumpsAndIdlePausesKeepTheTimeline() async throws {
        let p = EventPlayer(speed: .x1)
        p.enqueue([Self.roll, Self.landing])
        p.advance(to: .seconds(10))
        XCTAssertTrue(p.isIdle, "a jump plays everything that ended")
        XCTAssertEqual(p.log.count, 2)
        p.enqueue([Self.roll])
        XCTAssertEqual(p.currentEnd, .seconds(10) + ms(600), "after a pause the next item starts at now, not in the past")
        p.advance(to: .seconds(9))
        XCTAssertEqual(p.now, .seconds(10), "an earlier time is ignored")
        XCTAssertFalse(p.isIdle)
    }

    @MainActor
    func test_UT_EVP_02_changingTheSpeedScalesTheRestOfTheItem() async throws {
        let p = EventPlayer(speed: .x1)
        p.enqueue([Self.roll, Self.landing])
        p.advance(to: ms(300))
        p.setSpeed(.x2)
        XCTAssertEqual(p.currentEnd, ms(450), "300 ms left at 1× is 150 ms at 2×")
        p.advance(to: ms(449))
        XCTAssertEqual(p.log.count, 0)
        p.advance(to: ms(450))
        XCTAssertEqual(p.log.count, 1)
        XCTAssertEqual(p.currentEnd, ms(650), "the next item plays at 2×: 200 ms")
        p.setSpeed(.x4)
        XCTAssertEqual(p.currentEnd, ms(550), "200 ms left at 2× is 100 ms at 4×")
        p.setSpeed(.x1)
        XCTAssertEqual(p.currentEnd, ms(850), "100 ms left at 4× is 400 ms at 1×")
        p.setSpeed(.instant)
        XCTAssertTrue(p.isIdle, "instant ends the current item at once")
        XCTAssertEqual(p.log.map(\.event), PlayedEvent.items([Self.roll, Self.landing]))
    }

    // MARK: UT-EVP-03 — skipping

    @MainActor
    func test_UT_EVP_03_skipPlaysTheRestAtOnceInOrder() async throws {
        let events: [RunEvent] = [Self.roll, Self.landing, Self.round, Self.silent, .combatGold(4)]
        let p = EventPlayer(speed: .x1)
        p.skip()
        XCTAssertTrue(p.isIdle, "skipping nothing does nothing")
        p.enqueue(events)
        p.advance(to: ms(700))
        XCTAssertEqual(p.log.count, 1)
        p.skip()
        XCTAssertTrue(p.isIdle)
        XCTAssertNil(p.current)
        XCTAssertEqual(p.log.map(\.event), PlayedEvent.items(events), "nothing lost, nothing reordered")
        p.enqueue([Self.landing])
        XCTAssertEqual(p.currentEnd, ms(1100), "a new item after skipping starts at now")
    }

    // MARK: UT-EVP-04 — the UI shows the engine's state

    @MainActor
    func test_UT_EVP_04_theSessionShowsTheEngineStateWhilePlayingAndAfter() async throws {
        let w = try world()
        let s = session(w, saves("s"), speed: .x1)
        try s.startNewRun(seed: RunSeed(0x5E5_0741), runID: Self.runID)
        var reference = try reference(w, try XCTUnwrap(s.run))
        var busy = 0
        for step in 0..<80 {
            guard let action = SessionPolicy.mixed.pick(s.legalActions, step: step) else { break }
            let events = try reference.apply(action)
            s.perform(action)
            XCTAssertEqual(s.run, reference.run, "step \(step): the state is the engine's at once, not after the animation")
            XCTAssertEqual(s.legalActions, reference.legalActions(), "step \(step): the player does not hold the actions back")
            if !events.isEmpty && !s.player.isIdle { busy += 1 }
        }
        XCTAssertGreaterThan(busy, 10, "the player was still playing during most steps")
        let run = s.run
        s.player.advance(to: .seconds(100_000))
        XCTAssertTrue(s.player.isIdle)
        XCTAssertEqual(s.run, run, "when the player is done the UI shows the same engine state")
        XCTAssertEqual(s.run, reference.run)
    }

    // MARK: UT-EVP-05 — the player never changes the run

    @MainActor
    func test_UT_EVP_05_playingSkippingAndSpeedsNeverChangeTheRun() async throws {
        let w = try world()
        let saves = self.saves("s")
        let s = session(w, saves, speed: .x1)
        try s.startNewRun(seed: RunSeed(0x5E5_0751), runID: Self.runID)
        for step in 0..<60 {
            guard let action = SessionPolicy.mixed.pick(s.legalActions, step: step) else { break }
            s.perform(action)
            let run = s.run
            let legal = s.legalActions
            let file = try bytes(saves)
            let speeds: [EventPlayer.Speed] = [.x2, .x4, .x1]
            s.player.setSpeed(speeds[step % 3])
            s.player.advance(to: s.player.now + ms(Int64(step % 5) * 120))
            if step % 4 == 0 { s.player.skip() }
            XCTAssertEqual(s.run, run, "step \(step)")
            XCTAssertEqual(s.legalActions, legal, "step \(step)")
            XCTAssertEqual(try bytes(saves), file, "step \(step)")
        }
    }

    @MainActor
    func test_UT_EVP_05_theDriverOnlyMovesTimeAndStopsWhenCancelled() async throws {
        let clock = ManualClock()
        let p = EventPlayer(speed: .x1)
        p.enqueue([Self.roll, Self.landing])
        let driver = EventPlayerDriver(player: p, clock: clock, frame: ms(100))
        let task = Task { await driver.run() }
        await waitUntil { clock.sleeperCount == 1 }
        XCTAssertEqual(p.log.count, 0)
        for frame in 1...10 {
            clock.advance(by: ms(100))
            await waitUntil { clock.sleeperCount == 1 && p.now == ms(Int64(frame) * 100) }
            XCTAssertEqual(p.log.count, frame < 6 ? 0 : (frame < 10 ? 1 : 2), "at \(frame * 100) ms")
        }
        XCTAssertTrue(p.isIdle)
        task.cancel()
        clock.advance(by: ms(100))
        await task.value
        XCTAssertEqual(clock.sleeperCount, 0, "the driver stopped")
    }

    // The board scenes that need room to be seen play 1 400 ms at 1× (F5-119): the Fortuinrad, the Bouwveld's beacons
    // and a new floor's banner; the movement roll stays a roll.
    func test_boardScenesPlayLongerThanARoll() {
        XCTAssertEqual(EventTiming.duration(of: .run(.fortuneWheel(face: 3, outcome: .die))), ms(1400))
        XCTAssertEqual(EventTiming.duration(of: .run(.beaconsBuilt(roll: [2, 3], placed: [4, 9]))), ms(1400))
        XCTAssertEqual(EventTiming.duration(of: .run(.newFloor(floor: 2, redrawn: []))), ms(1400))
        XCTAssertEqual(EventTiming.duration(of: .run(Self.roll)), ms(600))
    }

    // A boss's entrance and its change of phase play as a board scene; a normal fight starts as a moment (F5-119).
    func test_bossMomentsPlayAsScenes() {
        XCTAssertEqual(EventTiming.duration(of: .run(.combatStarted(enemy: "boss.pale_toll"))), ms(1400))
        XCTAssertEqual(EventTiming.duration(of: .run(.combatStarted(enemy: "enemy.thief"))), ms(400))
        XCTAssertEqual(EventTiming.duration(of: PlayedEvent.combat(.bossPhase(from: 1, to: 2, addedDice: [], addedModifiers: []))),
                       ms(1400))
    }
}
