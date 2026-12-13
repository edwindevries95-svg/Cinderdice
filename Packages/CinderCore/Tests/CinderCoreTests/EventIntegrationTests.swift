import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.6-5: the events in whole runs (integration and regression, F5-88..F5-91, F5-95). Whole runs in the
/// profiles core and expanded with two policies, audited after every step (INT-EVT-01): phase `event` ⇔ `pendingEvent`,
/// a started event is the last of its cycle, `events` is drawn only by a landing that starts an event and by an event
/// choice (which draws from nothing else), the curses are counted down exactly at a floor increase (B-4), and the coverage
/// property: every reachable event state is valid for the save checks, has
/// a legal action, and loads to the same legal actions. INT-EVT-02: saved and resumed after every step equals playing
/// straight through. INT-EVT-03: same seed, same run. Since step 5.6-6 (F5-85, F5-86, F5-96) the audit also follows the
/// Thief fight (Diefstal B is offered, starts the fight with `stolenGold` in the same step, a won fight pays back once at
/// `finishCombat`) and the Ketenvloek at every combat start (the hero's curse modifier exactly while a curse is active).
/// Step 5.6-7 (F5-97): INT-EVT-04, a crash at every event step (landing, event choice, `finishCombat` of a Thief fight)
/// never pays, takes, repays or draws twice; INT-EVT-05, stream independence per step (only `events` shifted before
/// every step, and every other stream shifted before every event choice).
/// Everything is written in temporary directories only.
final class EventIntegrationTests: XCTestCase {
    var dir: URL!
    struct World { let profile: RulesetProfile; let ruleset: Ruleset; let db: ContentDatabase; let balance: BalanceConfig }
    static let worlds: [World] = [RulesetProfile.core, .expanded].map { profile in
        World(profile: profile, ruleset: profile == .core ? .core : .expanded,
              db: try! PackLoader.load(profile: profile).database, balance: try! BalanceConfig.load(profile: profile))
    }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-event-int-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String) -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func json(_ run: RunState) throws -> String { try JSONValue.encode(run).canonicalString() }

    enum Policy: String, CaseIterable {
        /// Always the first legal action.
        case first
        /// A fixed spread over the legal actions from the step number.
        case mixed

        func pick(_ legal: [GameAction], step: Int) -> GameAction? {
            guard !legal.isEmpty else { return nil }
            switch self {
            case .first: return legal[0]
            case .mixed: return legal[(step &* 7 &+ step / 3) % legal.count]
            }
        }
    }

    func newRun(_ w: World, seed: UInt64) throws -> RunManager {
        let run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: w.ruleset,
                                        stage: "stage.gravefields", meta: .empty, database: w.db, balance: w.balance)
        return try RunManager(run: run, database: w.db, balance: w.balance)
    }

    struct Tally {
        var started: [ContentID: Int] = [:]
        var chosen: Set<String> = []
        var eventStates = 0
        var countdowns = 0
        var curseWrites = 0
        var thiefStates = 0
        var roundTrips = 0
        var thiefFights = 0
        var thiefOutcomes: [CombatOutcome: Int] = [:]
        var cursedFights = 0

        mutating func merge(_ o: Tally) {
            started.merge(o.started, uniquingKeysWith: +); chosen.formUnion(o.chosen)
            eventStates += o.eventStates; countdowns += o.countdowns; curseWrites += o.curseWrites
            thiefStates += o.thiefStates; roundTrips += o.roundTrips
            thiefFights += o.thiefFights; thiefOutcomes.merge(o.thiefOutcomes, uniquingKeysWith: +); cursedFights += o.cursedFights
        }
    }

    /// Audits one step (see the class comment).
    func audit(_ w: World, _ action: GameAction, before: RunState, after: RunState, events: [RunEvent], legalAfter: [GameAction],
               saves: SaveManager?, _ t: inout Tally, _ label: String) throws {
        XCTAssertEqual(after.phase == .event, after.pendingEvent != nil, label)
        let started = events.compactMap { e -> PendingEvent? in if case .eventStarted(let p) = e { return p }; return nil }
        XCTAssertLessThanOrEqual(started.count, 1, label)
        let eventsDrawn = after.rng.state(of: .events) != before.rng.state(of: .events)
        if case .resolveEvent(let choice) = action {
            XCTAssertEqual(before.phase, .event, label)
            for stream in RNGStream.allCases where stream != .events {
                XCTAssertEqual(after.rng.state(of: stream), before.rng.state(of: stream), "\(label): an event choice draws no \(stream)")
            }
            let pending = before.pendingEvent!
            let key: String
            switch choice {
            case .option(let i): key = w.db[pending.event]!.eventData!.options[i].key
            case .upgradeGear: key = "a"
            case .reshape: key = "b"
            case .engrave, .skipEngraving: key = "b.engrave"
            }
            t.chosen.insert("\(pending.event).\(key)")
        } else {
            XCTAssertEqual(eventsDrawn, !started.isEmpty, "\(label): events is drawn only when an event starts")
        }
        if let pending = started.first {
            XCTAssertEqual(after.pendingEvent, pending, label)
            XCTAssertEqual(pending.node, .options, label)
            XCTAssertEqual(after.board.tiles[pending.tile], PendingEvent.tile(of: pending.pool), label)
            XCTAssertEqual(after.board.position, pending.tile, label)
            XCTAssertEqual(after.eventCycle(pending.pool).last, pending.event, label)
            XCTAssertTrue(after.eventCycle(pending.pool).used.contains(pending.event), label)
            XCTAssertEqual(w.db[pending.event]?.eventData?.pool, pending.pool, label)
            t.started[pending.event, default: 0] += 1
        }
        // Curses (B-4): counted down exactly at a floor increase; written only by De Ketenvloek A.
        let newFloor = events.contains { if case .newFloor = $0 { return true }; return false }
        let written = events.contains { if case .curseApplied = $0 { return true }; return false }
        if newFloor {
            let expected = (before.curses ?? []).compactMap { c in c.floorsLeft > 1 ? RunCurse(modifier: c.modifier, floorsLeft: c.floorsLeft - 1) : nil }
            XCTAssertEqual(after.curses ?? [], expected, label)
            XCTAssertEqual(events.contains { if case .cursesCountedDown = $0 { return true }; return false }, before.curses != nil, label)
            if before.curses != nil { t.countdowns += 1 }
        } else if written {
            XCTAssertEqual(action, .resolveEvent(.option(0)), label)
            XCTAssertEqual(before.pendingEvent?.event, EventRules.chainCurse, label)
            XCTAssertEqual(after.curses?.first { $0.modifier == EventRules.chainCurseModifier }?.floorsLeft, RunCurse.floors, label)
            t.curseWrites += 1
        } else {
            XCTAssertEqual(after.curses, before.curses, "\(label): curses change only at a floor increase or by the Ketenvloek")
        }
        // The coverage property (save checks ⇔ execution): every event state is valid, has a legal action, and a fresh
        // RunManager (as after loading) offers the same; through the SaveManager the save loads to the same actions.
        if after.phase == .event {
            t.eventStates += 1
            XCTAssertEqual(after.invariantViolations() + after.contentViolations(database: w.db, balance: w.balance), [], label)
            XCTAssertFalse(legalAfter.isEmpty, "\(label): an event never gets stuck")
            XCTAssertEqual(try RunManager(run: after, database: w.db, balance: w.balance).legalActions(), legalAfter, label)
            if after.pendingEvent?.event == "event.thief" {
                t.thiefStates += 1
                XCTAssertTrue(legalAfter.contains(.resolveEvent(.option(1))), "\(label): Diefstal B is offered (5.6-6)")
            }
            if let saves {
                try saves.save(after, as: "event_state.json")
                let loaded = try XCTUnwrap(try saves.load(RunState.self, from: "event_state.json", database: w.db, balance: w.balance))
                XCTAssertEqual(loaded.document, after, label)
                XCTAssertEqual(try RunManager(run: loaded.document, database: w.db, balance: w.balance).legalActions(), legalAfter, label)
                t.roundTrips += 1
            }
        }
        // Step 5.6-6: the Thief fight starts only by Diefstal B, in that step, with the stolen gold (F5-85).
        if after.combat?.encounter == .thief, before.combat == nil {
            XCTAssertEqual(action, .resolveEvent(.option(1)), label)
            XCTAssertEqual(before.pendingEvent?.event, "event.thief", label)
            XCTAssertEqual(after.combat?.stolenGold, EventGold(action, before: before, database: w.db).stolen, label)
            XCTAssertEqual(after.combat?.enemy.id, EnemyFactory.thiefID, label)
            t.thiefFights += 1
        }
        if action == .finishCombat, before.combat?.encounter == .thief, case .ended(let outcome) = before.combat?.cursor {
            t.thiefOutcomes[outcome, default: 0] += 1
            let repaid = events.compactMap { e -> Int? in if case .thiefRepaid(let g, let b) = e { return g + b }; return nil }
            XCTAssertEqual(repaid, outcome == .victory ? [before.combat!.stolenGold! + 20] : [], label)
            XCTAssertNil(after.pendingReward, "\(label): the Thief never gives the normal reward")
        }
        // Step 5.6-6: every fight starts with the Ketenvloek modifier exactly while a curse is active (F5-81, D-4).
        if after.combat != nil, before.combat == nil {
            let cursed = after.curses?.contains { $0.modifier == EventRules.chainCurseModifier } == true
            XCTAssertEqual(after.combat!.hero.modifiers.filter { $0.source.id == EventRules.chainCurseModifier }.count,
                           cursed ? 1 : 0, label)
            if cursed { t.cursedFights += 1 }
        }
    }

    func play(_ w: World, _ m: inout RunManager, _ policy: Policy, saves: SaveManager?, label: String,
              maxSteps: Int = 6000) throws -> (Tally, [RunEvent]) {
        var t = Tally()
        var all: [RunEvent] = []
        var step = 0
        while step < maxSteps, let action = policy.pick(m.legalActions(), step: step) {
            let before = m.run
            let events = try m.apply(action)
            try audit(w, action, before: before, after: m.run, events: events, legalAfter: m.legalActions(), saves: saves, &t,
                      "\(label) step \(step) \(action)")
            all += events
            step += 1
        }
        XCTAssertLessThan(step, maxSteps, "\(label): the run ends")
        XCTAssertNotEqual(m.run.phase, .event, "\(label): a run never ends inside an event")
        return (t, all)
    }

    // MARK: INT-EVT-01

    /// Whole runs, 2 profiles × 2 policies × 10 seeds, audited after every step; every ready event was started, every
    /// option was chosen (Diefstal B since 5.6-6), curses were written and counted down, fights started cursed, Thief
    /// fights were fought, and every event state round-tripped.
    func test_INT_EVT_01_wholeRunsPassTheEventAuditAfterEveryStep() throws {
        var total = Tally()
        var runs = 0
        for w in Self.worlds {
            for policy in Policy.allCases {
                for seed in UInt64(0x56_5101)...UInt64(0x56_510A) {
                    var m = try newRun(w, seed: seed)
                    let (t, _) = try play(w, &m, policy, saves: manager("\(w.profile)-\(policy)-\(seed)"),
                                          label: "\(w.profile) \(policy) seed \(seed)")
                    total.merge(t)
                    runs += 1
                }
            }
        }
        print("INT-EVT-01: \(runs) runs; started \(total.started.sorted { $0.key < $1.key }.map { "\($0.key.rawValue)=\($0.value)" }); "
              + "\(total.eventStates) event states, \(total.roundTrips) round trips, \(total.thiefStates) Thief states; "
              + "chosen \(total.chosen.sorted()); \(total.curseWrites) curses written, \(total.countdowns) countdowns; "
              + "\(total.thiefFights) Thief fights \(total.thiefOutcomes.map { "\($0.key.rawValue)=\($0.value)" }.sorted()), "
              + "\(total.cursedFights) cursed fights")
        let ready = Self.worlds[0].db.definitions.keys.filter { Self.worlds[0].db[$0]?.kind == .event && Self.worlds[0].db[$0]!.isReady }
        XCTAssertEqual(Set(total.started.keys), Set(ready), "every ready event was started")
        XCTAssertGreaterThan(total.curseWrites, 0)
        XCTAssertGreaterThan(total.countdowns, 0)
        XCTAssertGreaterThan(total.thiefStates, 0)
        XCTAssertEqual(total.roundTrips, total.eventStates)
        XCTAssertTrue(total.chosen.contains("event.thief.b"))
        XCTAssertGreaterThan(total.thiefFights, 0)
        XCTAssertGreaterThan(total.cursedFights, 0)
    }

    // MARK: INT-EVT-02

    /// Saved and resumed (fresh SaveManager, freshly loaded content and balance) after every step, also inside an event
    /// and in its follow-up phases, gives the same events and the byte-identical run as playing straight through.
    func test_INT_EVT_02_straightEqualsSavedAndResumedAfterEveryStep() throws {
        var eventSaves = 0
        for w in Self.worlds {
            for seed in [UInt64(0x56_5201), 0x56_5202] {
                var straight = try newRun(w, seed: seed)
                var straightEvents: [RunEvent] = []
                var step = 0
                while step < 6000, let action = Policy.mixed.pick(straight.legalActions(), step: step) {
                    straightEvents += try straight.apply(action)
                    step += 1
                }
                let saves = manager("resume-\(w.profile)-\(seed)")
                var m = try newRun(w, seed: seed)
                try m.persist(to: saves)
                var resumedEvents: [RunEvent] = []
                step = 0
                while true {
                    let db = try PackLoader.load(profile: w.profile).database
                    let balance = try BalanceConfig.load(profile: w.profile)
                    var resumed = try XCTUnwrap(try RunManager.resume(from: manager("resume-\(w.profile)-\(seed)"),
                                                                       database: db, balance: balance)).0
                    if resumed.run.phase == .event { eventSaves += 1 }
                    guard let action = Policy.mixed.pick(resumed.legalActions(), step: step) else { m = resumed; break }
                    resumedEvents += try resumed.apply(action, savingTo: saves)
                    step += 1
                    XCTAssertLessThan(step, 6000)
                }
                XCTAssertEqual(resumedEvents, straightEvents, "\(w.profile) seed \(seed)")
                XCTAssertEqual(try json(m.run), try json(straight.run), "\(w.profile) seed \(seed)")
            }
        }
        print("INT-EVT-02: \(eventSaves) saves in phase event")
        XCTAssertGreaterThan(eventSaves, 0)
    }

    // MARK: INT-EVT-03

    /// The same seed gives the same run and the same events (also the events drawn); another seed another run.
    func test_INT_EVT_03_sameSeedSameRunOtherSeedOtherRun() throws {
        for w in Self.worlds {
            var a = try newRun(w, seed: 0x56_5301), b = try newRun(w, seed: 0x56_5301), c = try newRun(w, seed: 0x56_5302)
            let (_, ea) = try play(w, &a, .mixed, saves: nil, label: "\(w.profile) a")
            let (_, eb) = try play(w, &b, .mixed, saves: nil, label: "\(w.profile) b")
            let (_, ec) = try play(w, &c, .mixed, saves: nil, label: "\(w.profile) c")
            XCTAssertEqual(ea, eb)
            XCTAssertEqual(try json(a.run), try json(b.run))
            XCTAssertNotEqual(ea, ec)
            XCTAssertTrue(ea.contains { if case .eventStarted = $0 { return true }; return false }, "\(w.profile): events were played")
        }
    }

    // MARK: INT-EVT-04

    /// The event steps of a run (step 5.6-7, V-3): a landing that starts an event, every event choice (also the second
    /// node of De Oude Smid and Diefstal B, which starts the Thief fight) and `finishCombat` of a Thief fight. The reward
    /// and choice phases after an event are covered by INT-RWD-03.
    enum EventStepKind: String, CaseIterable { case landing, choice, thiefFinish }

    func eventStep(_ action: GameAction, before: RunState, events: [RunEvent]) -> (EventStepKind, ContentID)? {
        if let started = events.compactMap({ e -> ContentID? in if case .eventStarted(let p) = e { return p.event }; return nil }).first {
            return (.landing, started)
        }
        if case .resolveEvent = action, let pending = before.pendingEvent { return (.choice, pending.event) }
        if action == .finishCombat, before.combat?.encounter == .thief { return (.thiefFinish, EventRules.thief) }
        return nil
    }

    /// The runs of INT-EVT-04 (V-4): both profiles, both policies, extra seeds so that every ready event is crashed.
    /// Step 5.7 extended the seeds from 0x56_7401…0x56_7406 to …0x56_740C: the minigames changed the runs, and 0x56_740C
    /// is the first seed again whose Thief fight is finished. No seed or policy was replaced. F5-138 extended them to
    /// …0x56_7411 (HP 48/54 and the larger blessing pool of F5-134/F5-136 changed the runs; 0x56_7411 is the first seed
    /// again whose Thief fight is finished).
    static let crashSeeds: [UInt64] = Array(UInt64(0x56_7401)...UInt64(0x56_7411))

    /// A crash while saving every event step of whole runs, rotating over the write steps (as INT-SHOP-03). Before the step
    /// the run is on disk; after the "death" the disk holds either the step before (not durable) or the step after
    /// (durable), never anything in between; a step that was not durable is applied once more, a durable one is not. At
    /// every crash the gold, `goldEarned`, the stream `events`, the cycles and the curses end exactly as after one
    /// application: never paid, taken, repaid or drawn twice. Every run ends byte-identical to the run without crashes.
    func test_INT_EVT_04_aCrashAtEveryEventStepNeverPaysOrDrawsTwice() throws {
        let writeSteps = SaveManager.WriteStep.allCases
        var crashes = 0, durable = 0, notDurable = 0, runs = 0
        var hit: [String: Int] = [:], kinds: [EventStepKind: Int] = [:], crashed: [ContentID: Int] = [:]
        for w in Self.worlds {
            for policy in Policy.allCases {
                for seed in Self.crashSeeds {
                    let label = "\(w.profile) \(policy) seed \(seed)"
                    var straight = try newRun(w, seed: seed)
                    var step = 0
                    while step < 6000, let action = policy.pick(straight.legalActions(), step: step) {
                        _ = try straight.apply(action)
                        step += 1
                    }
                    let sub = "crash-\(w.profile)-\(policy)-\(seed)"
                    var m = try newRun(w, seed: seed)
                    step = 0
                    while step < 6000, let action = policy.pick(m.legalActions(), step: step) {
                        var probe = m
                        let probeEvents = try probe.apply(action)
                        guard let (kind, event) = eventStep(action, before: m.run, events: probeEvents) else {
                            m = probe
                            step += 1
                            continue
                        }
                        let stepLabel = "\(label) step \(step) \(kind) \(event.rawValue) \(action)"
                        try m.persist(to: manager(sub))                               // the step before is on disk
                        let onDisk = m.run
                        var reference = m
                        let referenceEvents = try reference.apply(action)
                        XCTAssertEqual(referenceEvents, probeEvents, stepLabel)
                        let crashAt = writeSteps[crashes % writeSteps.count]
                        var failing = manager(sub)
                        failing.faultInjection = { if $0 == crashAt { throw CocoaError(.fileWriteUnknown) } }
                        var lost = m
                        XCTAssertThrowsError(try lost.apply(action, savingTo: failing), stepLabel) {
                            XCTAssertNotNil($0 as? RunManager.SaveFailed, stepLabel)
                        }
                        XCTAssertEqual(lost.run, reference.run, "\(stepLabel): committed in memory once")
                        crashes += 1
                        hit["\(crashAt)", default: 0] += 1
                        kinds[kind, default: 0] += 1
                        crashed[event, default: 0] += 1

                        // The process dies; what is on disk?
                        var (resumed, _) = try XCTUnwrap(try RunManager.resume(from: manager(sub), database: w.db, balance: w.balance))
                        let isBefore = resumed.run == onDisk, isAfter = resumed.run == reference.run
                        XCTAssertTrue(isBefore != isAfter, "\(stepLabel) \(crashAt): exactly the step before or after is on disk")
                        if isBefore {
                            notDurable += 1
                            XCTAssertEqual(try resumed.apply(action, savingTo: manager(sub)), referenceEvents,
                                           "\(stepLabel) \(crashAt): applied once now")
                        } else {
                            durable += 1
                            try resumed.persist(to: manager(sub))                      // durable: never applied again
                        }
                        // Exactly one application.
                        XCTAssertEqual(resumed.run.hero.gold, reference.run.hero.gold, "\(stepLabel) \(crashAt): gold once")
                        XCTAssertEqual(resumed.run.stats.goldEarned, reference.run.stats.goldEarned, "\(stepLabel) \(crashAt)")
                        XCTAssertEqual(resumed.run.rng.state(of: .events), reference.run.rng.state(of: .events),
                                       "\(stepLabel) \(crashAt): events drawn once")
                        XCTAssertEqual(resumed.run.eventCycles, reference.run.eventCycles, "\(stepLabel) \(crashAt)")
                        XCTAssertEqual(resumed.run.curses, reference.run.curses, "\(stepLabel) \(crashAt)")
                        XCTAssertEqual(resumed.run, reference.run, "\(stepLabel) \(crashAt)")
                        m = resumed
                        step += 1
                    }
                    XCTAssertEqual(try json(m.run), try json(straight.run), label)
                    runs += 1
                }
            }
        }
        print("INT-EVT-04: \(runs) runs, \(crashes) crashes at event steps (\(durable) durable, \(notDurable) not durable); "
              + "per write step \(hit.sorted { $0.key < $1.key }); per kind \(kinds.map { "\($0.key.rawValue)=\($0.value)" }.sorted()); "
              + "per event \(crashed.sorted { $0.key < $1.key }.map { "\($0.key.rawValue)=\($0.value)" })")
        XCTAssertEqual(hit.count, writeSteps.count, "every write step was hit")
        XCTAssertGreaterThan(durable, 0)
        XCTAssertGreaterThan(notDurable, 0)
        XCTAssertGreaterThan(kinds[.landing] ?? 0, 0, "a crash at a landing")
        XCTAssertGreaterThan(kinds[.choice] ?? 0, 0, "a crash at an event choice")
        // Reached with the extra seeds (V-4): every ready event and the end of a Thief fight were crashed.
        XCTAssertEqual(Set(crashed.keys), Self.readyEvents, "every ready event was crashed")
        XCTAssertGreaterThan(kinds[.thiefFinish] ?? 0, 0, "a crash at the end of a Thief fight")
    }

    // MARK: INT-EVT-05

    /// The ready events of the core content (the twelve CORE events; the same in expanded).
    static let readyEvents = Set(worlds[0].db.definitions.keys.filter { worlds[0].db[$0]?.kind == .event && worlds[0].db[$0]!.isReady })

    /// The other streams (not `events`).
    static let otherStreams = RNGStream.allCases.filter { $0 != .events }

    func shifted(_ run: RunState, _ stream: RNGStream, by n: Int = 997) -> RunState {
        var run = run
        run.rng.with(stream) { rng in for _ in 0..<n { _ = rng.next() } }
        return run
    }

    /// Stream independence per step (step 5.6-7, V-1 option A), in whole runs of both profiles and both policies.
    /// (a) Before **every** step a copy with only `events` shifted plays the same step: the legal actions are the same;
    /// after a landing that starts an event only the drawn event, the cycles and `events` may differ; after an event
    /// choice every other stream is the same; after any other step (also `finishCombat` of a Thief fight) the run is
    /// identical apart from `events`. (b) Before every event choice each other stream is shifted in turn: the choice
    /// gives the same events and the same run apart from that stream. So `events` feeds no other stream, and an event
    /// choice depends on no other stream.
    func test_INT_EVT_05_theEventsStreamFeedsNoOtherStream() throws {
        var landings = 0, choices = 0, otherSteps = 0, shifts: [RNGStream: Int] = [:], chosen: Set<ContentID> = []
        for w in Self.worlds {
            for policy in Policy.allCases {
                // Seeds 1-3 always; since step 5.8 (shadows change the runs from floor 5) further seeds follow, up to
                // 12, until a choice of every ready event was compared.
                for seed in UInt64(0x56_7501)...UInt64(0x56_750C) where seed <= 0x56_7503 || chosen != Self.readyEvents {
                    var m = try newRun(w, seed: seed)
                    var step = 0
                    while step < 6000, let action = policy.pick(m.legalActions(), step: step) {
                        let label = "\(w.profile) \(policy) seed \(seed) step \(step) \(action)"
                        let before = m.run
                        var reference = m
                        let referenceEvents = try reference.apply(action)
                        let kind = eventStep(action, before: before, events: referenceEvents)?.0

                        // (a) only `events` shifted before the step.
                        var a = try RunManager(run: shifted(before, .events), database: w.db, balance: w.balance)
                        XCTAssertEqual(a.legalActions(), m.legalActions(), label)
                        _ = try a.apply(action)
                        for stream in Self.otherStreams {
                            XCTAssertEqual(a.run.rng.state(of: stream), reference.run.rng.state(of: stream), "\(label): \(stream)")
                        }
                        switch kind {
                        case .landing?:
                            landings += 1
                            XCTAssertEqual(a.run.phase, .event, label)
                            var masked = a.run
                            masked.rng.with(.events) { $0 = reference.run.rng.state(of: .events) }
                            masked.pendingEvent = reference.run.pendingEvent
                            masked.eventCycles = reference.run.eventCycles
                            XCTAssertEqual(masked, reference.run, "\(label): a landing differs only in the event drawn")
                        case .choice?:
                            choices += 1
                            chosen.insert(before.pendingEvent!.event)
                        case .thiefFinish?, nil:
                            otherSteps += 1
                            var masked = a.run
                            masked.rng.with(.events) { $0 = reference.run.rng.state(of: .events) }
                            XCTAssertEqual(masked, reference.run, "\(label): only events differs")
                        }

                        // (b) before an event choice, each other stream shifted in turn.
                        if kind == .choice {
                            for stream in Self.otherStreams {
                                var b = try RunManager(run: shifted(before, stream), database: w.db, balance: w.balance)
                                XCTAssertEqual(try b.apply(action), referenceEvents, "\(label): \(stream) shifted")
                                var masked = b.run
                                masked.rng.with(stream) { $0 = reference.run.rng.state(of: stream) }
                                XCTAssertEqual(masked, reference.run, "\(label): the choice does not depend on \(stream)")
                                shifts[stream, default: 0] += 1
                            }
                        }
                        m = reference
                        step += 1
                    }
                    XCTAssertLessThan(step, 6000)
                }
            }
        }
        print("INT-EVT-05: \(landings) landings, \(choices) event choices, \(otherSteps) other steps compared; "
              + "shifts per stream \(shifts.map { "\($0.key)=\($0.value)" }.sorted()); chosen \(chosen.map(\.rawValue).sorted())")
        XCTAssertGreaterThan(landings, 0)
        XCTAssertGreaterThan(choices, 0)
        XCTAssertGreaterThan(otherSteps, 0)
        for stream in Self.otherStreams { XCTAssertEqual(shifts[stream], choices, "\(stream) shifted before every choice") }
        XCTAssertEqual(chosen, Self.readyEvents, "a choice of every ready event was compared")
    }
}
