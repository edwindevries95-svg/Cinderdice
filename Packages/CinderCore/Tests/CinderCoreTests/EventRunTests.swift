import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.6-5: the events played by the RunManager (F5-78..F5-81, F5-88..F5-91, F5-95). UT-EVT-16..UT-EVT-24:
/// the landing on the Voorteken and the Onheil, the empty pool (B-6), the cycles, the legal actions per node (the
/// temporary Thief filter of B-3 is gone since 5.6-6), all twelve events and their options, the curses (B-4) and their coupling (B-5), the
/// Crucible's narrow event source (B-1), the Kaars choice on the Voorteken (B-2), and save and resume in every node.
/// Step 5.6-7 (F5-97, V-2): DT-05 in the run, an event choice does not change the next movement or combat rolls.
/// Everything is written in temporary directories only.
final class EventRunTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }
    let saveName = "active_run.json"

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-event-run-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func json(_ run: RunState) throws -> String { try JSONValue.encode(run).canonicalString() }

    // MARK: States

    /// A run with a generated board (phase `awaitingRoll`); the default seed's board holds both the Voorteken and the Onheil.
    func boardRun(seed: UInt64 = 0x56_0301, database: ContentDatabase? = nil) throws -> RunState {
        let database = database ?? db
        var m = try RunManager(run: try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                                          stage: "stage.gravefields", meta: .empty, database: database,
                                                          balance: balance),
                               database: database, balance: balance)
        _ = try m.apply(.beginRun)
        return m.run
    }

    func tile(_ pool: EventPool, _ run: RunState) throws -> Int {
        try XCTUnwrap(run.board.tiles.firstIndex(of: PendingEvent.tile(of: pool)), "\(pool) tile on the board")
    }

    /// A board run in which every option of every event is legal: wounded, gold for every cost, room for potion charges
    /// and Graveertekens, one blessing and one common gear piece.
    func richRun(seed: UInt64 = 0x56_0301) throws -> RunState {
        var run = try boardRun(seed: seed)
        run.hero.hp = max(2, maxHP(run) / 2)
        run.hero.gold = 200
        run.hero.potionCharges = 0
        run.hero.engravingTokens = 0
        run.hero.blessings = [try XCTUnwrap(readyBlessings().first)]
        var scratch = run
        let gear = try GearFactory(database: db, balance: balance).make(floor: 1, stage: 1, &scratch, minimumRarity: .common)
        run.hero.gear[try XCTUnwrap(db[gear.defID]?.gearBaseData?.slot).rawValue] = gear
        XCTAssertEqual(run.invariantViolations() + run.contentViolations(database: db, balance: balance), [])
        return run
    }

    /// `run` on the tile of the event's pool in phase `event`, node `options`, with the cycle the draw would leave.
    func inEvent(_ event: ContentID, _ base: RunState) throws -> RunState {
        let spec = try XCTUnwrap(EventRules.contentSpec(event, in: db))
        var run = base
        let index = try tile(spec.pool, run)
        run.board.position = index
        run.phase = .event
        run.pendingEvent = PendingEvent(event: event, tile: index, pool: spec.pool, node: .options)
        run.setEventCycle(spec.pool, EventCycleState(used: [event], last: event))
        XCTAssertEqual(run.invariantViolations() + run.contentViolations(database: db, balance: balance), [], "\(event)")
        return run
    }

    func maxHP(_ run: RunState) -> Int { StatModifierStack(database: db, balance: balance).hero(run).combatStats.maxHP }

    func readyBlessings() -> [ContentID] {
        db.definitions.keys.sorted().filter { db[$0]?.kind == .bless && db[$0]!.isReady }
    }

    /// The ready events of the content (the twelve CORE events).
    var readyEvents: [ContentID] { db.definitions.keys.sorted().filter { db[$0]?.kind == .event && db[$0]!.isReady } }

    /// The content with `events` back as stubs, the hash unchanged (as in `EventSaveTests`).
    func stubbed(_ events: [ContentID]) -> ContentDatabase {
        var defs = db.definitions
        for id in events { defs[id]!.status = .stub }
        return ContentDatabase(profile: db.profile, packs: db.packs, definitions: defs, localization: db.localization,
                               locOrigin: db.locOrigin, tags: db.tags, deprecated: db.deprecated, contentHash: db.contentHash)
    }

    /// The streams other than `events`.
    func others(_ rng: RNGStreams) -> [RNGStream: SeededRNG] {
        Dictionary(uniqueKeysWithValues: RNGStream.allCases.filter { $0 != .events }.map { ($0, rng.state(of: $0)) })
    }

    /// The events the landing may draw, computed here from the content: ready, of the pool, with a legal option (P4).
    func allowed(_ pool: EventPool, _ run: RunState, _ database: ContentDatabase? = nil) throws -> [ContentID] {
        let database = database ?? db
        let rules = EventRules(database: database, balance: balance)
        return try database.definitions.keys.sorted().compactMap { id -> ContentID? in
            guard let spec = EventRules.contentSpec(id, in: database), spec.pool == pool else { return nil }
            return try rules.legalChoices(spec, in: run).isEmpty ? nil : id
        }
    }

    // MARK: UT-EVT-16 The landing

    /// Landing on the Voorteken or the Onheil draws one allowed event of its pool from stream `events` (exactly the draw
    /// `EventCycle` makes), writes the cycle back and opens phase `event`, node `options`. No other stream changes.
    func test_UT_EVT_16_landingOnAnEventTileDrawsOneEventOfItsPool() throws {
        var checked: [EventPool: Int] = [:]
        for pool in EventPool.allCases {
            for seed in UInt64(0x56_5001)...UInt64(0x56_5010) {
                let before = try boardRun(seed: seed)
                guard let index = before.board.tiles.firstIndex(of: PendingEvent.tile(of: pool)) else { continue }
                checked[pool, default: 0] += 1
                let m = try RunManager(run: before, database: db, balance: balance)
                var run = before
                let events = try m.land(on: index, &run)

                var cycle = before.eventCycle(pool)
                var rng = before.rng
                let expected = try XCTUnwrap(EventCycle.draw(from: try allowed(pool, before), cycle: &cycle, rng: &rng))
                let pending = PendingEvent(event: expected, tile: index, pool: pool, node: .options)
                XCTAssertEqual(events, [.tileReached(index: index, tile: PendingEvent.tile(of: pool)), .eventStarted(pending)])
                XCTAssertEqual(run.phase, .event)
                XCTAssertEqual(run.pendingEvent, pending)
                XCTAssertEqual(run.eventCycle(pool), cycle)
                XCTAssertEqual(run.eventCycle(pool).last, expected)
                XCTAssertEqual(run.rng, rng, "exactly the one draw of EventCycle")
                XCTAssertNotEqual(run.rng.state(of: .events), before.rng.state(of: .events))
                XCTAssertEqual(others(run.rng), others(before.rng), "only events")
                XCTAssertEqual(run.eventCycle(pool == .good ? .bad : .good), before.eventCycle(pool == .good ? .bad : .good))
                XCTAssertEqual(db[expected]?.eventData?.pool, pool)
                XCTAssertEqual(run.invariantViolations() + run.contentViolations(database: db, balance: balance), [])
            }
            XCTAssertGreaterThanOrEqual(checked[pool] ?? 0, 6, "\(pool): enough boards with the tile")
        }
    }

    // MARK: UT-EVT-17 No allowed event (B-6, P4)

    /// Without an allowed event the tile does nothing: no draw, no pending event, the phase stays `awaitingRoll` and the
    /// run is unchanged (F5-95 B-6). Also when the only events of the pool have no legal option (F5-89 P4).
    func test_UT_EVT_17_withoutAnAllowedEventTheTileDoesNothing() throws {
        let good = readyEvents.filter { db[$0]?.eventData?.pool == .good }
        // (a) No ready event in the pool.
        let none = stubbed(good)
        let before = try boardRun(database: none)
        let index = try tile(.good, before)
        var run = before
        let events = try RunManager(run: before, database: none, balance: balance).land(on: index, &run)
        XCTAssertEqual(events, [.tileReached(index: index, tile: PendingEvent.tile(of: .good))])
        XCTAssertEqual(run, before, "nothing changes, nothing is drawn")
        XCTAssertEqual(run.phase, .awaitingRoll)
        // (b) Only De Zingende Put is ready and neither of its options can have an effect (P4).
        let onlyWell = stubbed(good.filter { $0 != "event.singing_well" })
        var full = try boardRun(database: onlyWell)
        full.hero.potionCharges = full.hero.potionCapacity
        full.hero.engravingTokens = balance.caps.engravingTokensMax
        XCTAssertEqual(try allowed(.good, full, onlyWell), [])
        var landed = full
        XCTAssertEqual(try RunManager(run: full, database: onlyWell, balance: balance).land(on: index, &landed).count, 1)
        XCTAssertEqual(landed, full)
        // With room for a potion charge the well is drawn.
        full.hero.potionCharges = 0
        landed = full
        _ = try RunManager(run: full, database: onlyWell, balance: balance).land(on: index, &landed)
        XCTAssertEqual(landed.pendingEvent?.event, "event.singing_well")
    }

    // MARK: UT-EVT-18 Cycles

    /// Repeated landings: one draw per landing, every allowed event once per cycle, and a new cycle never starts with the
    /// last event of the old one (F5-88).
    func test_UT_EVT_18_landingsFollowTheCycleWithoutRepeats() throws {
        for pool in EventPool.allCases {
            var run = try richRun()
            let index = try tile(pool, run)
            let allowedNow = try allowed(pool, run)
            // Step 5.8 (F5-126): Schaduw Groeit is the seventh bad event.
            XCTAssertEqual(allowedNow.count, pool == .good ? 6 : 7, "\(pool): every event of the pool is allowed in the rich run")
            var draws: [ContentID] = []
            for _ in 0..<(3 * allowedNow.count) {
                let m = try RunManager(run: run, database: db, balance: balance)
                var cycle = run.eventCycle(pool)
                var rng = run.rng
                let expected = EventCycle.draw(from: allowedNow, cycle: &cycle, rng: &rng)
                _ = try m.land(on: index, &run)
                XCTAssertEqual(run.pendingEvent?.event, expected)
                XCTAssertEqual(run.rng, rng, "one draw per landing")
                draws.append(try XCTUnwrap(run.pendingEvent?.event))
                // Back to the board without choosing: the next landing sees the same allowed events.
                run.pendingEvent = nil
                run.phase = .awaitingRoll
            }
            let n = allowedNow.count
            for k in 0..<3 {
                XCTAssertEqual(Set(draws[(k * n)..<((k + 1) * n)]), Set(allowedNow), "\(pool) cycle \(k): every event once")
                if k > 0 { XCTAssertNotEqual(draws[k * n], draws[k * n - 1], "\(pool): no repeat across cycles") }
            }
        }
    }

    // MARK: UT-EVT-19 Legal actions

    /// In phase `event` the legal actions are exactly the `EventRules` choices of the node (node `options`: every legal
    /// option, Diefstal B too since 5.6-6; node `engrave`: the engraving choices of the pending die). An illegal action
    /// changes nothing, also not the streams.
    func test_UT_EVT_19_theLegalActionsAreTheEventChoicesOfTheNode() throws {
        let rich = try richRun()
        let rules = EventRules(database: db, balance: balance)
        for event in readyEvents {
            let run = try inEvent(event, rich)
            let spec = try XCTUnwrap(EventRules.contentSpec(event, in: db))
            let expected = try rules.legalChoices(spec, in: run)
            if event == "event.thief" { XCTAssertEqual(expected, [.option(0), .option(1)]) }
            XCTAssertEqual(try RunManager(run: run, database: db, balance: balance).legalActions(),
                           expected.map(GameAction.resolveEvent), "\(event)")
        }
        // Node `engrave`: only the pending die.
        var smith = try inEvent("event.old_smith", rich)
        let dice = rules.rowDice(smith).map(\.iid)
        XCTAssertGreaterThan(dice.count, 1)
        smith.pendingEvent!.node = .engrave(die: dice[1])
        let engrave = try RunManager(run: smith, database: db, balance: balance).legalActions()
        XCTAssertEqual(engrave, try rules.engraveChoices(die: dice[1], in: smith).map(GameAction.resolveEvent))
        XCTAssertFalse(engrave.contains(.resolveEvent(.engrave(die: dice[0], face: 0))))
        // Illegal actions change nothing.
        var m = try RunManager(run: try inEvent("event.thief", rich), database: db, balance: balance)
        let before = m.run
        for action: GameAction in [.resolveEvent(.option(2)), .resolveEvent(.upgradeGear(slot: "weapon")),
                                   .rollMovement, .skipChoice, .melt(die: dice[0]), .engrave(die: dice[0], face: 0)] {
            XCTAssertThrowsError(try m.apply(action), "\(action)") { error in
                XCTAssertEqual(error as? RunManager.Error, .illegalAction(action, phase: .event))
            }
            XCTAssertEqual(try json(m.run), try json(before), "\(action) changes nothing")
        }
        var board = try RunManager(run: rich, database: db, balance: balance)
        XCTAssertThrowsError(try board.apply(.resolveEvent(.option(0))))
        XCTAssertEqual(board.run, rich)
    }

    // MARK: UT-EVT-20 The twelve events

    /// Every legal option of every event, played through the RunManager from the rich run: the effect, the gold (from the
    /// content, `EventGold`), the streams (only `events`), the next phase and the follow-up node or phase played to the
    /// board (Diefstal B: to the Thief fight, step 5.6-6). Every option key is played.
    func test_UT_EVT_20_everyOptionOfEveryEventIsPlayedToTheBoard() throws {
        let rich = try richRun()
        var played: Set<String> = []
        for event in readyEvents {
            let start = try inEvent(event, rich)
            let spec = try XCTUnwrap(EventRules.contentSpec(event, in: db))
            let legal = try RunManager(run: start, database: db, balance: balance).legalActions()
            XCTAssertFalse(legal.isEmpty, "\(event)")
            for action in legal {
                guard case .resolveEvent(let choice) = action else { return XCTFail("\(action)") }
                var m = try RunManager(run: start, database: db, balance: balance)
                let events = try m.apply(action)
                let after = m.run
                let label = "\(event) \(choice)"
                XCTAssertEqual(events.first, .eventChosen(event: event, choice: choice), label)
                XCTAssertEqual(others(after.rng), others(start.rng), "\(label): only events")
                let gold = EventGold(action, before: start, database: db)
                XCTAssertEqual(after.hero.gold - start.hero.gold, gold.earned - gold.spent, label)
                XCTAssertEqual(after.stats.goldEarned - start.stats.goldEarned, gold.earned, label)
                let key: String
                switch choice {
                case .option(let i): key = spec.options[i].key
                case .upgradeGear: key = "a"
                default: key = "b"
                }
                played.insert("\(event).\(key)")

                switch (event.rawValue, key) {
                case ("event.candle_window", "a"):
                    XCTAssertEqual(after.phase, .choice, label)
                    let choice = try XCTUnwrap(after.pendingChoice)
                    XCTAssertEqual(choice.kind, .blessing)
                    XCTAssertEqual(choice.tile, start.pendingEvent!.tile, "the choice stays on the Voorteken (B-2)")
                    XCTAssertEqual(after.board.tiles[choice.tile], PendingEvent.tile(of: .good))
                    XCTAssertEqual(choice.options.count, Int(spec.numbers["blessings"]!))
                    XCTAssertTrue(Set(choice.options).isDisjoint(with: start.hero.blessings))
                    XCTAssertEqual(after.rng.state(of: .rewards), start.rng.state(of: .rewards), "drawn from events, not rewards")
                    for follow in [GameAction.choose(index: 0), .skipChoice] {
                        var c = m
                        _ = try c.apply(follow)
                        XCTAssertEqual(c.run.phase, .awaitingRoll, label)
                        XCTAssertEqual(c.run.hero.blessings.count, start.hero.blessings.count + (follow == .skipChoice ? 0 : 1))
                    }
                case ("event.forgotten_grave", _):
                    if after.phase == .reward {
                        let reward = try XCTUnwrap(after.pendingReward)
                        if key == "a" {
                            let gear = try XCTUnwrap(reward.gear)
                            XCTAssertGreaterThanOrEqual(RewardRules.rarityOrder.firstIndex(of: gear.rarity)!,
                                                        RewardRules.rarityOrder.firstIndex(of: .uncommon)!, label)
                        } else {
                            XCTAssertEqual(reward.dieOptions?.count, 1, label)
                        }
                        let legalReward = m.legalActions()
                        var c = m
                        _ = try c.apply(legalReward.contains(.discardGear) ? .discardGear : .skipDie)
                        XCTAssertEqual(c.run.phase, .awaitingRoll, label)
                    } else {
                        XCTAssertEqual(key, "b", label)
                        XCTAssertEqual(after.phase, .awaitingRoll, label)
                        XCTAssertLessThan(after.hero.hp, start.hero.hp, "\(label): the 50 % HP loss")
                    }
                case ("event.old_smith", "a"):
                    XCTAssertEqual(after.phase, .awaitingRoll, label)
                    guard case .upgradeGear(let slot) = choice else { return XCTFail(label) }
                    XCTAssertNotEqual(after.hero.gear[slot]?.rarity, start.hero.gear[slot]?.rarity, label)
                case ("event.old_smith", "b"):
                    guard case .reshape(let die, _, _) = choice else { return XCTFail(label) }
                    XCTAssertEqual(after.phase, .event, label)
                    XCTAssertEqual(after.pendingEvent?.node, .engrave(die: die), label)
                    XCTAssertEqual(after.rng, start.rng, "\(label): no draw")
                    let engrave = m.legalActions()
                    XCTAssertFalse(engrave.isEmpty)
                    var c = m
                    _ = try c.apply(engrave[0])
                    XCTAssertEqual(c.run.phase, .awaitingRoll, label)
                    XCTAssertNil(c.run.pendingEvent)
                    XCTAssertEqual(c.run.rng, start.rng, "\(label): the engraving draws nothing")
                    let engravings = { (r: RunState) in r.hero.dice.first { $0.iid == die }!.engravings.reduce(0, +) }
                    XCTAssertEqual(engravings(c.run), engravings(start) + 1, label)
                    played.insert("event.old_smith.b.engrave")
                case ("event.thief", "b"):
                    // Step 5.6-6 (F5-85): the gold is taken and the Thief fight starts in the same step.
                    XCTAssertEqual(after.phase, .combat, label)
                    XCTAssertNil(after.pendingEvent, label)
                    XCTAssertEqual(after.combat?.encounter, .thief, label)
                    XCTAssertEqual(after.combat?.enemy.id, EnemyFactory.thiefID, label)
                    XCTAssertEqual(after.combat?.stolenGold, gold.stolen, label)
                    XCTAssertTrue(events.contains(.combatStarted(enemy: EnemyFactory.thiefID)), label)
                case ("event.chain_curse", "a"):
                    XCTAssertEqual(after.phase, .awaitingRoll, label)
                    XCTAssertEqual(after.curses, [RunCurse(modifier: "modifier.curse_slow", floorsLeft: Int(spec.numbers["floors"]!))])
                    XCTAssertTrue(events.contains(.curseApplied(modifier: "modifier.curse_slow", floorsLeft: RunCurse.floors)))
                default:
                    XCTAssertEqual(after.phase, .awaitingRoll, label)
                    XCTAssertNil(after.pendingEvent, label)
                    XCTAssertNil(after.curses, label)
                }
                switch (event.rawValue, key) {
                case ("event.lost_pilgrim", "a"): XCTAssertGreaterThan(after.hero.hp, start.hero.hp, label)
                case ("event.singing_well", "a"): XCTAssertGreaterThan(after.hero.potionCharges, start.hero.potionCharges, label)
                case ("event.singing_well", "b"): XCTAssertGreaterThan(after.hero.engravingTokens, start.hero.engravingTokens, label)
                case ("event.toll_gate", "b"), ("event.ash_rain", "a"), ("event.withered_blessing", "b"):
                    XCTAssertLessThan(after.hero.hp, start.hero.hp, label)
                case ("event.shadow_grows", "a"):
                    // The rich run is on floor 1: below `fromFloor` the shadow cannot grow, so the hero loses HP (F5-126).
                    XCTAssertLessThan(after.hero.hp, start.hero.hp, label)
                    XCTAssertEqual(after.board.shadows, start.board.shadows, label)
                case ("event.withered_blessing", "a"): XCTAssertEqual(after.hero.blessings.count, start.hero.blessings.count - 1, label)
                case ("event.crooked_dice", "a"): XCTAssertNotEqual(after.hero.dice, start.hero.dice, label)
                case ("event.thief", "a"), ("event.thief", "b"): XCTAssertEqual(gold.stolen, 50, label)
                case ("event.toll_gate", "a"), ("event.chain_curse", "b"), ("event.crooked_dice", "b"): XCTAssertGreaterThan(gold.paid, 0, label)
                default: break
                }
                if after.phase != .event { XCTAssertNil(after.pendingEvent, label) }
            }
        }
        var expected: Set<String> = ["event.old_smith.b.engrave"]
        for (event, keys) in EventRules.handlers { for key in keys { expected.insert("\(event).\(key)") } }
        XCTAssertEqual(played, expected, "every option, Diefstal B too (5.6-6)")
    }

    // MARK: UT-EVT-21 Curses (B-4, B-5)

    /// De Ketenvloek A writes the curse with the floors of its record; a second one refreshes it to 2 and does not stack;
    /// the countdown removes it after two floor increases; the hero's stack stays without the curse (its effect is a
    /// combat modifier at combat start, step 5.6-6, UT-EVT-26). B-5: the record's
    /// `floors` equals `RunCurse.floors` in every profile.
    func test_UT_EVT_21_theChainCurseIsWrittenRefreshedAndCountedDown() throws {
        let rich = try richRun()
        var m = try RunManager(run: try inEvent("event.chain_curse", rich), database: db, balance: balance)
        _ = try m.apply(.resolveEvent(.option(0)))
        XCTAssertEqual(m.run.curses, [RunCurse(modifier: "modifier.curse_slow", floorsLeft: 2)])
        // Refreshed, not stacked (F5-86 b).
        var refreshed = try inEvent("event.chain_curse", rich)
        refreshed.curses = [RunCurse(modifier: "modifier.curse_slow", floorsLeft: 1)]
        var r = try RunManager(run: refreshed, database: db, balance: balance)
        let events = try r.apply(.resolveEvent(.option(0)))
        XCTAssertEqual(r.run.curses, [RunCurse(modifier: "modifier.curse_slow", floorsLeft: 2)])
        XCTAssertEqual(events.last, .curseApplied(modifier: "modifier.curse_slow", floorsLeft: 2))
        // The countdown (F5-81): 2 → 1 → gone; without a curse nothing happens.
        var run = m.run
        XCTAssertEqual(m.countDownCurses(&run), .cursesCountedDown(remaining: [RunCurse(modifier: "modifier.curse_slow", floorsLeft: 1)]))
        XCTAssertEqual(run.curses, [RunCurse(modifier: "modifier.curse_slow", floorsLeft: 1)])
        XCTAssertEqual(m.countDownCurses(&run), .cursesCountedDown(remaining: []))
        XCTAssertNil(run.curses, "a curse at 0 is removed, and the list with it")
        XCTAssertNil(m.countDownCurses(&run))
        XCTAssertNil(run.curses)
        // The stack is unchanged: the Speed −0.2 is a modifier of the fight, written at combat start (5.6-6, F5-96 D-4).
        let stack = StatModifierStack(database: db, balance: balance)
        XCTAssertEqual(stack.hero(m.run).combatStats, stack.hero(rich).combatStats)
        // B-5: the coupling of the record and the save rule.
        for profile in [RulesetProfile.core, .expanded, .lab] {
            let database = try PackLoader.load(profile: profile).database
            let spec = try XCTUnwrap(EventRules.contentSpec("event.chain_curse", in: database))
            XCTAssertEqual(spec.numbers["floors"], Double(RunCurse.floors), "\(profile): balance.floors = RunCurse.floors")
        }
    }

    // MARK: UT-EVT-22 The Crucible's event source (B-1)

    /// In phase `event` the Crucible allows `rearrange`, `curse` and the engraving source `event`; the free and token
    /// engravings, melting, chiselling, inlaying and pruning stay on the board; the source `event` works only in phase
    /// `event`. The Smeltkroes is no action in phase `event`.
    func test_UT_EVT_22_theCrucibleHasANarrowSourceForPhaseEvent() throws {
        let crucible = Crucible(database: db, balance: balance)
        let rich = try richRun()
        let event = try inEvent("event.old_smith", rich)
        let die = try XCTUnwrap(event.hero.dice.first { $0.location.area == .row }).iid
        var copy = event
        XCTAssertNoThrow(try crucible.rearrange(die, 0, 5, in: &copy))
        copy = event
        XCTAssertNoThrow(try crucible.curse(die, face: 0, in: &copy))
        copy = event
        XCTAssertNoThrow(try crucible.engrave(die, face: 0, source: .event, in: &copy))
        for source in [Crucible.EngravingSource.free, .token] {
            copy = event
            XCTAssertThrowsError(try crucible.engrave(die, face: 0, source: source, in: &copy)) {
                XCTAssertEqual($0 as? CrucibleError, .notOnBoard(.event))
            }
        }
        copy = event
        XCTAssertThrowsError(try crucible.engrave(die, face: 0, source: .shop, in: &copy)) { XCTAssertEqual($0 as? CrucibleError, .notInShop(.event)) }
        let refused: [(String, (inout RunState) throws -> Void)] = [
            ("melt", { _ = try crucible.melt(die, in: &$0) }),
            ("chisel", { try crucible.chisel(die, face: 0, to: "face.shield", in: &$0) }),
            ("inlay", { try crucible.inlay(die, face: 0, element: "face.fire", in: &$0) }),
            ("prune", { _ = try crucible.prune(die, in: &$0) }),
        ]
        for (name, operation) in refused {
            copy = event
            XCTAssertThrowsError(try operation(&copy), name) { XCTAssertEqual($0 as? CrucibleError, .notOnBoard(.event), name) }
            XCTAssertEqual(copy, event, "\(name) changes nothing")
        }
        // The source `event` outside phase `event`.
        for phase in [RunPhase.awaitingRoll, .choice, .shop, .reward, .combat] {
            var outside = rich
            outside.phase = phase
            XCTAssertThrowsError(try crucible.engrave(die, face: 0, source: .event, in: &outside)) {
                XCTAssertEqual($0 as? CrucibleError, .notInEvent(phase))
            }
        }
        // `rearrange` and `curse` keep their board rule elsewhere.
        for phase in [RunPhase.shop, .reward, .combat, .movementPreview] {
            var outside = rich
            outside.phase = phase
            XCTAssertThrowsError(try crucible.rearrange(die, 0, 5, in: &outside))
            XCTAssertThrowsError(try crucible.curse(die, face: 0, in: &outside))
        }
        // No Smeltkroes action in phase `event`.
        let legal = try RunManager(run: event, database: db, balance: balance).legalActions()
        XCTAssertTrue(legal.allSatisfy { if case .resolveEvent = $0 { return true }; return false })
    }

    // MARK: UT-EVT-23 The Kaars choice on the Voorteken (B-2)

    /// A blessing choice may lie on the Zegenschrijn or the Voorteken; not on the Onheil, and a Smeltkroes choice still
    /// only on the Smeltkroes.
    func test_UT_EVT_23_aBlessingChoiceMayLieOnTheVoorteken() throws {
        let run = try boardRun()
        let option = try XCTUnwrap(readyBlessings().first)
        func choiceRun(_ kind: PendingChoice.Kind, on tile: Int) -> RunState {
            var r = run
            r.phase = .choice
            r.pendingChoice = PendingChoice(kind: kind, tile: tile, options: kind == .blessing ? [option] : [])
            return r
        }
        let omen = try tile(.good, run), doom = try tile(.bad, run)
        XCTAssertEqual(choiceRun(.blessing, on: omen).contentViolations(database: db, balance: balance), [])
        XCTAssertEqual(choiceRun(.blessing, on: doom).contentViolations(database: db, balance: balance), ["a blessing choice on tile.doom"])
        XCTAssertEqual(choiceRun(.crucible, on: omen).contentViolations(database: db, balance: balance), ["a crucible choice on tile.omen"])
        if let shrine = run.board.tiles.firstIndex(of: TileRules.blessingShrine) {
            XCTAssertEqual(choiceRun(.blessing, on: shrine).contentViolations(database: db, balance: balance), [])
        }
    }

    // MARK: UT-EVT-24 Save and resume in every node

    /// A save in every event state (node `options` of each event, node `engrave`, the Kaars choice, the Graf reward)
    /// loads through the SaveManager, offers the same legal actions and continues byte-identically (the options are not
    /// saved, F5-91 V1).
    func test_UT_EVT_24_everyEventStateIsSavedAndResumedExactly() throws {
        let rich = try richRun()
        var states: [(String, RunState)] = []
        for event in readyEvents { states.append((event.rawValue, try inEvent(event, rich))) }
        var smith = try RunManager(run: try inEvent("event.old_smith", rich), database: db, balance: balance)
        _ = try smith.apply(try XCTUnwrap(smith.legalActions().first { if case .resolveEvent(.reshape) = $0 { return true }; return false }))
        states.append(("engrave node", smith.run))
        var candle = try RunManager(run: try inEvent("event.candle_window", rich), database: db, balance: balance)
        _ = try candle.apply(.resolveEvent(.option(0)))
        states.append(("kaars choice", candle.run))
        var grave = try RunManager(run: try inEvent("event.forgotten_grave", rich), database: db, balance: balance)
        _ = try grave.apply(.resolveEvent(.option(0)))
        states.append(("graf reward", grave.run))
        XCTAssertEqual(states.map { $0.1.phase }.suffix(3), [.event, .choice, .reward])
        for (label, run) in states {
            let saves = manager(label.replacingOccurrences(of: " ", with: "_"))
            try saves.save(run, as: saveName)
            let loaded = try XCTUnwrap(try saves.load(RunState.self, from: saveName, database: db, balance: balance))
            XCTAssertEqual(loaded.document, run, label)
            XCTAssertEqual(loaded.notes.filter { if case .incompatible = $0 { return true }; return false }.count, 0, label)
            let straight = try RunManager(run: run, database: db, balance: balance)
            let resumed = try RunManager(run: loaded.document, database: db, balance: balance)
            XCTAssertEqual(resumed.legalActions(), straight.legalActions(), label)
            for action in straight.legalActions().prefix(3) {
                var a = straight, b = resumed
                XCTAssertEqual(try a.apply(action), try b.apply(action), "\(label) \(action)")
                XCTAssertEqual(try json(a.run), try json(b.run), "\(label) \(action)")
            }
        }
    }

    // MARK: DT-05 in the run (step 5.6-7, V-2)

    /// DT-05: an event choice does not change the next rolls. For every option of every ready event (from the same rich
    /// state), played to the board through its follow-up nodes (De Oude Smid's second node, the Kaars choice, the reward
    /// of Vergeten Graf; always the first legal action): every stream other than `events` stays as before the event, the
    /// next 20 combat draws are the same, and on the board the next movement roll is the same for every option.
    /// Diefstal B ends in the Thief fight: its first combat draws are the same as without the event.
    func test_DT_05_anEventChoiceDoesNotChangeTheNextRolls() throws {
        let rich = try richRun()
        var startRNG = rich.rng
        let combatDraws = startRNG.with(.combat) { rng in (0..<20).map { _ in rng.next() } }
        var movementRoll: [RunEvent]?, pendingMove: PendingMove?
        var onBoard = 0, inFight = 0
        for event in readyEvents {
            let start = try inEvent(event, rich)
            for action in try RunManager(run: start, database: db, balance: balance).legalActions() {
                let label = "\(event) \(action)"
                var m = try RunManager(run: start, database: db, balance: balance)
                _ = try m.apply(action)
                var follow = 0
                while m.run.phase != .awaitingRoll && m.run.combat == nil {
                    let next = try XCTUnwrap(m.legalActions().first, label)
                    _ = try m.apply(next)
                    follow += 1
                    XCTAssertLessThan(follow, 5, label)
                }
                XCTAssertEqual(others(m.run.rng), others(start.rng), "\(label): only events was drawn")
                var rng = m.run.rng
                XCTAssertEqual(rng.with(.combat) { r in (0..<20).map { _ in r.next() } }, combatDraws, "\(label): the same combat draws")
                if m.run.combat != nil {
                    XCTAssertEqual(m.run.combat?.encounter, .thief, label)
                    inFight += 1
                    continue
                }
                let roll = try m.apply(.rollMovement)
                if let movementRoll {
                    XCTAssertEqual(roll, movementRoll, "\(label): the same movement roll")
                    XCTAssertEqual(m.run.pendingMove, pendingMove, label)
                } else {
                    movementRoll = roll
                    pendingMove = m.run.pendingMove
                }
                onBoard += 1
            }
        }
        print("DT-05 (events): \(onBoard) options played to the board, \(inFight) into the Thief fight")
        XCTAssertGreaterThan(onBoard, readyEvents.count)
        XCTAssertEqual(inFight, 1, "Diefstal B")
    }
}
