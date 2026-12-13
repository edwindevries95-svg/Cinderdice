import Foundation
import XCTest
@testable import CinderCore
@testable import CinderSession

/// The combat screen (P2-5, F5-115, F5-119): UT-CBT-01..11. The arena only reads the run and the EventPlayer; these tests play
/// whole runs with fights at speed 1× and look at the screen at every moment of the playback.
final class CombatScreenTests: SessionTestCase, @unchecked Sendable {

    /// What one played step looked like.
    struct Moment {
        let screen: CombatScreen?
        let current: EventPlayer.Item?
        let run: RunState
        let legal: [GameAction]
    }

    /// Plays runs with `SessionPolicy`; in a fight it performs the screen's automatic action when there is one. After
    /// every action it plays the events item by item (start, middle, end) and calls `look` at each moment, with the
    /// mark of the step and whether the step's first item has not played yet.
    @MainActor
    private func play(seeds: [UInt64], actions: Int = 240,
                      _ look: (GameSession, Moment, StepMark?, _ atStart: Bool) throws -> Void) throws {
        let w = try world()
        for policy in SessionPolicy.allCases {
            for seed in seeds {
                let store = saves("cbt\(policy.rawValue)\(seed)")
                let session = session(w, store, speed: .x1)
                try session.startNewRun(seed: RunSeed(seed), runID: Self.runID)
                for step in 0..<actions {
                    let action: GameAction
                    if let auto = session.combatScreen?.automatic {
                        action = auto
                    } else if let picked = policy.pick(session.legalActions.filter { $0 != .combatStep }, step: step)
                                ?? policy.pick(session.legalActions, step: step) {
                        action = picked
                    } else { break }
                    session.perform(action)
                    XCTAssertNil(session.problem)
                    let mark = session.stepMarks.last
                    var first = true
                    try look(session, moment(session), mark, true)
                    while !session.player.isIdle {
                        if !first { try look(session, moment(session), mark, false) }
                        first = false
                        let start = session.player.now, end = session.player.currentEnd
                        session.player.advance(to: start + (end - start) / 2)
                        try look(session, moment(session), mark, false)
                        session.player.advance(to: end)
                    }
                    try look(session, moment(session), mark, false)
                }
            }
        }
    }

    @MainActor
    private func moment(_ session: GameSession) -> Moment {
        Moment(screen: session.combatScreen, current: session.player.current, run: try! XCTUnwrap(session.run),
               legal: session.legalActions)
    }

    // UT-CBT-01: once everything has played, the arena shows the engine's own values: hit points, max HP, round, the
    // last roll and rite of both sides, the pending decision and the outcome; without a fight there is no arena.
    @MainActor
    func test_UT_CBT_01_idleArenaIsTheEngine() async throws {
        var idle = 0
        try play(seeds: [1, 2]) { session, m, _, _ in
            guard session.player.isIdle else { return }
            guard let combat = m.run.combat else { XCTAssertNil(m.screen); return }
            let screen = try XCTUnwrap(m.screen)
            XCTAssertFalse(screen.isPlaying)
            XCTAssertEqual(screen.enemy, combat.enemy.id)
            XCTAssertEqual(screen.hero.hp, m.run.hero.hp)
            XCTAssertEqual(screen.hero.maxHP, combat.hero.stats.maxHP)
            XCTAssertEqual(screen.foe.hp, combat.enemy.hp)
            XCTAssertEqual(screen.foe.maxHP, combat.enemySide.stats.maxHP)
            XCTAssertEqual(screen.round, combat.round)
            XCTAssertEqual(screen.hero.dice, CombatScreen.values(combat.lastRolls.hero))
            XCTAssertEqual(screen.foe.dice, CombatScreen.values(combat.lastRolls.enemy))
            XCTAssertEqual(screen.hero.rite, combat.lastRolls.hero?.rite?.id)
            XCTAssertEqual(screen.foe.rite, combat.lastRolls.enemy?.rite?.id)
            XCTAssertEqual(screen.decision, combat.pendingDecision)
            if case .ended(let outcome) = combat.cursor { XCTAssertEqual(screen.outcome, outcome) } else { XCTAssertNil(screen.outcome) }
            XCTAssertNil(screen.rolling)
            idle += 1
        }
        XCTAssertGreaterThan(idle, 50, "idle fights were checked")
    }

    // UT-CBT-02: while a step plays, the arena starts from the values before the step (hit points, round; the enemy at
    // full health when the step started the fight) and follows the played events: after a strike, both sides show the
    // hit points of its trace; after a heal, a status tick or a potion, the side's new hit points.
    @MainActor
    func test_UT_CBT_02_hitPointsFollowThePlayback() async throws {
        var starts = 0, strikes = 0
        var before: (hero: Int, foe: Int)?
        try play(seeds: [1, 3]) { session, m, mark, atStart in
            guard let screen = m.screen, screen.isPlaying, let mark else { before = nil; return }
            if atStart && mark.firstSequence == session.player.current?.sequence {
                XCTAssertEqual(screen.hero.hp, mark.heroHP)
                XCTAssertEqual(screen.foe.hp, mark.enemyHP ?? screen.foe.maxHP)
                XCTAssertEqual(screen.round, mark.round)
                starts += 1
            }
            // The item that finished last decides the values.
            if let last = session.player.log.last, last.sequence >= mark.firstSequence, case .combat(let event) = last.event {
                switch event {
                case .strike(let trace) where trace.attacker == .hero:
                    XCTAssertEqual([screen.hero.hp, screen.foe.hp], [trace.attackerHPLeft, trace.defenderHPLeft]); strikes += 1
                case .strike(let trace) where trace.attacker == .enemy:
                    XCTAssertEqual([screen.foe.hp, screen.hero.hp], [trace.attackerHPLeft, trace.defenderHPLeft]); strikes += 1
                case .heal(let side, _, _, _, let hpLeft):
                    XCTAssertEqual(side == .hero ? screen.hero.hp : screen.foe.hp, hpLeft)
                case .statusTick(let tick):
                    XCTAssertEqual(tick.side == .hero ? screen.hero.hp : screen.foe.hp, tick.hpLeft)
                case .potion(let healed, _):
                    if let previous = before { XCTAssertEqual(screen.hero.hp, min(screen.hero.maxHP, previous.hero + healed)) }
                default: break
                }
            }
            XCTAssertTrue((0...screen.hero.maxHP).contains(screen.hero.hp))
            XCTAssertTrue((0...screen.foe.maxHP).contains(screen.foe.hp))
            if let last = session.player.log.last, case .combat(.potion) = last.event {} else {
                before = (screen.hero.hp, screen.foe.hp)
            }
        }
        XCTAssertGreaterThan(starts, 20, "steps were checked from their start")
        XCTAssertGreaterThan(strikes, 100, "strikes were checked")
    }

    // UT-CBT-03: the roll that plays shows its values and rite with its progress; before it has played, that side's
    // dice of the step are not shown; the strike that plays (or the last played one) is the arena's last strike.
    @MainActor
    func test_UT_CBT_03_rollsAndStrikesPlay() async throws {
        var rolls = 0, strikes = 0
        try play(seeds: [2]) { session, m, _, _ in
            guard let screen = m.screen, let current = m.current else { return }
            switch current.event {
            case .combat(.diceRolled(let side, let values, let rite)):
                let rolling = try XCTUnwrap(screen.rolling)
                XCTAssertEqual(rolling.side, side)
                XCTAssertEqual(rolling.values, values)
                XCTAssertEqual(rolling.rite, rite)
                XCTAssertTrue((0...1).contains(rolling.progress))
                XCTAssertEqual(side == .hero ? screen.hero.dice : screen.foe.dice, [], "the dice show once rolled")
                rolls += 1
            case .combat(.strike(let trace)):
                let strike = try XCTUnwrap(screen.lastStrike)
                XCTAssertEqual(strike.sequence, current.sequence)
                XCTAssertEqual(strike.trace, trace)
                XCTAssertTrue((0...1).contains(strike.progress))
                XCTAssertNil(screen.rolling)
                strikes += 1
            default:
                XCTAssertNil(screen.rolling)
                if let strike = screen.lastStrike {
                    XCTAssertEqual(strike.progress, 1)
                    let played = session.player.log.first { $0.sequence == strike.sequence }
                    XCTAssertEqual(played.flatMap { CombatScreen.strikeTrace($0.event) }, strike.trace)
                }
            }
        }
        XCTAssertGreaterThan(rolls, 20)
        XCTAssertGreaterThan(strikes, 20)
    }

    // UT-CBT-04: the fight plays by itself: `automatic` is `combatStep` exactly when everything has played, no decision
    // waits and the step is legal; the buttons are the legal decision options and the finish, each once, never
    // `combatStep`, and none while the fight plays.
    @MainActor
    func test_UT_CBT_04_theFightPlaysByItself() async throws {
        var autos = 0, decisions = 0, finishes = 0
        try play(seeds: [1, 2, 3]) { session, m, _, _ in
            guard let screen = m.screen, let combat = m.run.combat else { return }
            let fight = m.legal.filter {
                if case .combatDecide = $0 { return true }
                return $0 == .finishCombat
            }
            if screen.isPlaying {
                XCTAssertNil(screen.automatic)
                XCTAssertTrue(screen.actions.isEmpty)
                XCTAssertNil(screen.decision)
                return
            }
            XCTAssertEqual(screen.actions, fight)
            XCTAssertEqual(Set(screen.actions.map { "\($0)" }).count, screen.actions.count)
            XCTAssertFalse(screen.actions.contains(.combatStep))
            let expected: GameAction? = combat.pendingDecision == nil && m.legal.contains(.combatStep) ? .combatStep : nil
            XCTAssertEqual(screen.automatic, expected)
            if screen.automatic != nil { autos += 1 }
            if let decision = screen.decision {
                XCTAssertEqual(screen.actions.compactMap { if case .combatDecide(let o) = $0 { return o } else { return nil } },
                               decision.options)
                decisions += 1
            }
            if screen.actions.contains(.finishCombat) { XCTAssertNotNil(screen.outcome); finishes += 1 }
        }
        XCTAssertGreaterThan(autos, 50)
        XCTAssertGreaterThan(decisions, 0, "a decision point was offered")
        XCTAssertGreaterThan(finishes, 0, "an ended fight was offered its finish")
    }

    // UT-CBT-05: the step marks are kept per step: the first sequence of the step's events and the values before it.
    @MainActor
    func test_UT_CBT_05_stepMarks() async throws {
        let w = try world()
        let session = session(w, saves("cbt05"), speed: .x1)
        try session.startNewRun(seed: RunSeed(4), runID: Self.runID)
        XCTAssertTrue(session.stepMarks.isEmpty)
        for step in 0..<120 {
            guard let action = session.combatScreen?.automatic ?? SessionPolicy.mixed.pick(session.legalActions, step: step) else { break }
            let before = session.run!
            let first = session.player.enqueuedCount
            session.perform(action)
            let mark = try XCTUnwrap(session.stepMarks.last)
            XCTAssertEqual(mark, StepMark(firstSequence: first, heroHP: before.hero.hp, enemyHP: before.combat?.enemy.hp,
                                          round: before.combat?.round ?? 0))
            XCTAssertLessThanOrEqual(session.stepMarks.count, 16)
            session.player.skip()
        }
        // An illegal request leaves no mark.
        let count = session.stepMarks.count
        session.perform(.finishCombat)
        if session.problem != nil { XCTAssertEqual(session.stepMarks.count, count) }
    }

    // UT-CBT-06: reading the arena changes nothing (run, legal actions, save); a resumed session (no marks, nothing
    // to play) shows the engine's values, the same as the first session once everything has played.
    @MainActor
    func test_UT_CBT_06_readingChangesNothingAndResumes() async throws {
        let w = try world()
        let store = saves("cbt06")
        let session = session(w, store, speed: .x1)
        try session.startNewRun(seed: RunSeed(5), runID: Self.runID)
        var fights = 0
        for step in 0..<200 {
            guard let action = session.combatScreen?.automatic ?? SessionPolicy.first.pick(session.legalActions, step: step) else { break }
            session.perform(action)
            guard session.run?.combat != nil else { session.player.skip(); continue }
            let run = session.run, legal = session.legalActions, saved = try bytes(store)
            _ = session.combatScreen
            XCTAssertEqual(session.run, run)
            XCTAssertEqual(session.legalActions, legal)
            XCTAssertEqual(try bytes(store), saved)
            session.player.skip()
            let shown = try XCTUnwrap(session.combatScreen)
            let resumed = self.session(w, try copy(store, as: "cbt06r\(step)"), speed: .x1)
            XCTAssertTrue(resumed.resume())
            let again = try XCTUnwrap(resumed.combatScreen)
            XCTAssertEqual([again.hero, again.foe], [shown.hero, shown.foe])
            XCTAssertEqual(again.round, shown.round)
            XCTAssertEqual(again.decision, shown.decision)
            XCTAssertEqual(again.outcome, shown.outcome)
            XCTAssertEqual(again.actions, shown.actions)
            XCTAssertEqual(again.automatic, shown.automatic)
            fights += 1
            if fights >= 12 { break }
        }
        XCTAssertGreaterThan(fights, 5)
    }

    // UT-CBT-07: a step replayed from its mark ends on the engine's values: with every item of the step played and one
    // neutral combat item still waiting, the arena shows the engine's hit points and round (strikes, heals, status
    // ticks and potions included; a passed Poort heals before the fight); the outcome shows only once the end has played; a roll shows the player's progress;
    // once everything has played, the last strike belongs to the current fight (none before its first strike).
    @MainActor
    func test_UT_CBT_07_replayEndsOnTheEngine() async throws {
        let w = try world()
        var replays = 0, ticks = 0, potions = 0, ends = 0, rolls = 0, freshFights = 0
        for policy in SessionPolicy.allCases {
            for seed: UInt64 in 1...8 {
                let session = session(w, saves("cbt07\(policy.rawValue)\(seed)"), speed: .x1)
                try session.startNewRun(seed: RunSeed(seed), runID: Self.runID)
                for step in 0..<400 {
                    guard let action = session.combatScreen?.automatic
                            ?? policy.pick(session.legalActions.filter { $0 != .combatStep }, step: step)
                            ?? policy.pick(session.legalActions, step: step) else { break }
                    session.perform(action)
                    XCTAssertNil(session.problem)
                    // Play item by item; a roll halfway shows half of its progress.
                    while !session.player.isIdle {
                        let start = session.player.now, end = session.player.currentEnd
                        session.player.advance(to: start + (end - start) / 2)
                        if let current = session.player.current, case .combat(.diceRolled) = current.event,
                           let rolling = session.combatScreen?.rolling {
                            XCTAssertEqual(rolling.progress, 0.5, accuracy: 0.02)
                            rolls += 1
                        }
                        session.player.advance(to: end)
                    }
                    guard let run = session.run, let combat = run.combat, let mark = session.stepMarks.last else { continue }
                    let log = session.player.log
                    let items = log.filter { $0.sequence >= mark.firstSequence }
                    guard items.contains(where: { CombatScreen.isCombat($0.event) }), let last = log.last else { continue }

                    // The whole step played, a neutral item waits: the engine's values.
                    let neutral = EventPlayer.Item(sequence: last.sequence + 1, event: .combat(.suppressed(trigger: "test")))
                    let replay = try XCTUnwrap(CombatScreen(run: run, legal: session.legalActions, marks: [mark], played: log,
                                                            current: nil, currentProgress: 0, pending: [neutral]))
                    XCTAssertTrue(replay.isPlaying)
                    XCTAssertEqual(replay.hero.hp, run.hero.hp)
                    XCTAssertEqual(replay.foe.hp, combat.enemy.hp)
                    XCTAssertEqual(replay.round, combat.round)
                    replays += 1
                    // A status tick (none happen this early in a run): the side shows the tick's hit points.
                    for side in [RollSide.hero, .enemy] where ticks < 20 {
                        let hpLeft = max(1, (side == .hero ? replay.hero.hp : replay.foe.hp) - 3)
                        let tick = EventPlayer.Item(sequence: last.sequence + 1, event: .combat(.statusTick(tick: StatusTick(
                            side: side, status: "burn", stacks: 1, damage: 3, absorbed: 0, hpLeft: hpLeft))))
                        let ticked = try XCTUnwrap(CombatScreen(run: run, legal: session.legalActions, marks: [mark],
                                                                played: log + [tick], current: nil, currentProgress: 0,
                                                                pending: [EventPlayer.Item(sequence: last.sequence + 2,
                                                                                           event: neutral.event)]))
                        XCTAssertEqual(side == .hero ? ticked.hero.hp : ticked.foe.hp, hpLeft)
                        XCTAssertEqual(side == .hero ? ticked.foe.hp : ticked.hero.hp,
                                       side == .hero ? replay.foe.hp : replay.hero.hp)
                        ticks += 1
                    }
                    for item in items {
                        if case .combat(.potion) = item.event { potions += 1 }
                    }

                    // The outcome waits for the end: every prefix of the step shows it only once the end is played.
                    if case .ended(let outcome) = combat.cursor {
                        for cut in items.indices {
                            let played = log.filter { $0.sequence < items[cut].sequence }
                            let screen = try XCTUnwrap(CombatScreen(run: run, legal: session.legalActions, marks: [mark],
                                                                    played: played, current: nil, currentProgress: 0,
                                                                    pending: Array(items[cut...]) + [neutral]))
                            let endPlayed = items[..<cut].contains { if case .combat(.combatEnded) = $0.event { return true } else { return false } }
                            XCTAssertEqual(screen.outcome, endPlayed ? outcome : nil)
                        }
                        ends += 1
                    }

                    // Idle: the last strike is one of this fight.
                    let idle = try XCTUnwrap(session.combatScreen)
                    let started = log.last { if case .run(.combatStarted) = $0.event { return true } else { return false } }
                    if let started {
                        let strikes = log.filter { $0.sequence > started.sequence && CombatScreen.strikeTrace($0.event) != nil }
                        XCTAssertEqual(idle.lastStrike?.sequence, strikes.last?.sequence)
                        if strikes.isEmpty, log.contains(where: { $0.sequence < started.sequence && CombatScreen.strikeTrace($0.event) != nil }) {
                            freshFights += 1
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(replays, 100, "steps were replayed")
        XCTAssertGreaterThan(ticks, 10, "status ticks were replayed")
        XCTAssertGreaterThan(ends, 5, "ended fights were checked")
        XCTAssertGreaterThan(rolls, 20, "rolls were checked halfway")
        XCTAssertGreaterThan(freshFights, 0, "a new fight did not show the strike of an old one")
        print("UT-CBT-07 replays \(replays) ticks \(ticks) potions \(potions) ends \(ends) rolls \(rolls) fresh \(freshFights)")
    }

    // UT-CBT-08: the last strike stays shown while a step plays: at every moment the arena's last strike is the strike
    // that plays, otherwise the last played strike of the current fight (after its start), never one of an older fight
    // and never none while this fight has had a strike; so "Why?" stays available between the strikes. A step that
    // starts a new fight shows no strike of the old one.
    @MainActor
    func test_UT_CBT_08_theLastStrikeStaysBetweenSteps() async throws {
        var checked = 0, between = 0, fresh = 0
        try play(seeds: [1, 2]) { session, m, mark, atStart in
            guard let screen = m.screen else { return }
            let log = session.player.log
            let start = log.last { if case .run(.combatStarted) = $0.event { return true } else { return false } }
            let fight = log.filter { $0.sequence > (start?.sequence ?? -1) }
            let played = fight.last { CombatScreen.strikeTrace($0.event) != nil }
            if let current = m.current, let trace = CombatScreen.strikeTrace(current.event) {
                XCTAssertEqual(screen.lastStrike?.sequence, current.sequence)
                XCTAssertEqual(screen.lastStrike?.trace, trace)
            } else {
                XCTAssertEqual(screen.lastStrike?.sequence, played?.sequence)
                XCTAssertEqual(screen.lastStrike?.progress ?? 1, 1)
                if screen.isPlaying, let mark, let played, played.sequence < mark.firstSequence { between += 1 }
            }
            checked += 1
            // A step that starts a new fight and plays on in it (synthetic: today the start ends its step) shows no
            // strike of the old fight.
            if fresh < 20, let mark, let run = session.run, run.combat != nil, let old = played, let last = log.last {
                let started = EventPlayer.Item(sequence: last.sequence + 1, event: .run(.combatStarted(enemy: screen.enemy)))
                let next = EventPlayer.Item(sequence: last.sequence + 2, event: .combat(.roundStarted(round: 1)))
                let newFight = try XCTUnwrap(CombatScreen(run: run, legal: session.legalActions, marks: [mark],
                                                          played: log + [started], current: nil, currentProgress: 0,
                                                          pending: [next]))
                XCTAssertNil(newFight.lastStrike, "the strike \(old.sequence) belongs to the old fight")
                fresh += 1
            }
        }
        XCTAssertGreaterThan(checked, 500)
        XCTAssertEqual(fresh, 20, "new fights within a step were checked")
        XCTAssertGreaterThan(between, 50, "moments of a step before its own strike kept the earlier strike")
    }

    // UT-CBT-09: every die the arena shows carries the kind of the engine's die (F5-119): once played, each side's dice
    // are those of its saved roll, in roll order; a rolling side too; a fist (no dice in the row) has no kinds. The hero's
    // kinds are the dice of the hero's row.
    @MainActor
    func test_UT_CBT_09_theArenaKnowsWhichDieIsWhich() async throws {
        var checked = 0, rolling = 0
        try play(seeds: [1, 2, 3]) { session, m, _, _ in
            guard let screen = m.screen, let combat = m.run.combat else { return }
            for (side, view, saved) in [(RollSide.hero, screen.hero, combat.lastRolls.hero), (.enemy, screen.foe, combat.lastRolls.enemy)] {
                if let ids = view.diceIDs {
                    XCTAssertEqual(ids.count, view.dice.count, "\(side)")
                    XCTAssertEqual(ids, saved?.roll.dice.map(\.defID), "\(side)")
                    checked += 1
                } else {
                    XCTAssertTrue(view.dice.isEmpty || saved?.roll.dice.count != view.dice.count, "\(side)")
                }
            }
            if let ids = screen.hero.diceIDs {
                let row = Set(m.run.hero.dice.filter { $0.location.area == .row }.map(\.defID))
                XCTAssertTrue(Set(ids).isSubset(of: row), "hero dice come from the row")
            }
            if let roll = screen.rolling, let ids = roll.diceIDs {
                XCTAssertEqual(ids.count, roll.values.count)
                rolling += 1
            }
            if session.player.isIdle {
                XCTAssertEqual(screen.hero.diceIDs, CombatScreen.ids(combat.lastRolls.hero, count: screen.hero.dice.count))
            }
        }
        XCTAssertGreaterThan(checked, 100)
        XCTAssertGreaterThan(rolling, 10)
        XCTAssertNil(CombatScreen.ids(nil, count: 2))
    }

    // UT-CBT-10: each side's statuses are the engine's (id, stacks, rounds left) after every step; once everything has
    // played, its shield is the engine's too (F5-119).
    @MainActor
    func test_UT_CBT_10_statusesAndShieldAreTheEngines() async throws {
        var withShield = 0, idle = 0
        var sample: RunState?
        // F5-138 added seed 32: HP 48/54 and the larger blessing pool of F5-134/F5-136 changed the runs, and seeds 1–6
        // no longer meet a shield; 32 is the first seed after them that does. No seed replaced.
        try play(seeds: [1, 2, 3, 4, 5, 6, 32]) { session, m, _, _ in
            guard let screen = m.screen, let combat = m.run.combat else { return }
            for (view, side) in [(screen.hero, combat.hero), (screen.foe, combat.enemySide)] {
                XCTAssertEqual(view.statuses.map(\.status), side.statuses.map(\.status))
                XCTAssertEqual(view.statuses.map(\.stacks), side.statuses.map(\.stacks))
                XCTAssertEqual(view.statuses.map(\.roundsLeft), side.statuses.map(\.roundsLeft))
                XCTAssertGreaterThanOrEqual(view.shield, 0)
                if session.player.isIdle { XCTAssertEqual(view.shield, side.shield) }
                if view.shield > 0 { withShield += 1 }
            }
            XCTAssertLessThanOrEqual(screen.phase, combat.enemy.phase)
            XCTAssertGreaterThanOrEqual(screen.phase, 1)
            if session.player.isIdle {
                XCTAssertEqual(screen.phase, combat.enemy.phase)
                idle += 1
                if sample == nil { sample = m.run }
            }
        }
        XCTAssertGreaterThan(idle, 20)
        XCTAssertGreaterThan(withShield, 0)

        // The walks above meet no status, so one of their fights is given one: Schroei on the enemy, a shield on the hero.
        var run = try XCTUnwrap(sample)
        let scorch = try JSONDecoder().decode(StatusInstance.self,
                                              from: Data(#"{"status": "scorch", "stacks": 2, "roundsLeft": 3}"#.utf8))
        run.combat?.enemySide.statuses = [scorch]
        run.combat?.hero.shield = 7
        let screen = try XCTUnwrap(CombatScreen(run: run, legal: [], marks: [], played: [], current: nil,
                                                currentProgress: 0, pending: []))
        XCTAssertEqual(screen.foe.statuses, [CombatStatusView(status: "scorch", stacks: 2, roundsLeft: 3)])
        XCTAssertEqual(screen.hero.shield, 7)
        XCTAssertEqual(screen.hero.statuses.map(\.status), run.combat?.hero.statuses.map(\.status))
    }

    // UT-CBT-11: a boss's change of phase that waits in the player is not shown before it plays: the arena keeps the
    // phase it came from; once played (or with nothing waiting) it shows the engine's phase (F5-120).
    @MainActor
    func test_UT_CBT_11_aPhaseChangeShowsWhenItPlays() async throws {
        var sample: RunState?
        try play(seeds: [1]) { session, m, _, _ in
            if sample == nil, session.player.isIdle, m.run.combat != nil { sample = m.run }
        }
        var run = try XCTUnwrap(sample)
        run.combat?.enemy.phase = 2
        let change = EventPlayer.Item(sequence: 900,
                                      event: .combat(.bossPhase(from: 1, to: 2, addedDice: [], addedModifiers: [])))
        let waiting = try XCTUnwrap(CombatScreen(run: run, legal: [], marks: [], played: [], current: nil,
                                                 currentProgress: 0, pending: [change]))
        XCTAssertEqual(waiting.phase, 1)
        let playing = try XCTUnwrap(CombatScreen(run: run, legal: [], marks: [], played: [], current: change,
                                                 currentProgress: 0.5, pending: []))
        XCTAssertEqual(playing.phase, 1)
        let played = try XCTUnwrap(CombatScreen(run: run, legal: [], marks: [], played: [change], current: nil,
                                                currentProgress: 0, pending: []))
        XCTAssertEqual(played.phase, 2)
    }
}
