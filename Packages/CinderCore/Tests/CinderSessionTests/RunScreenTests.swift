import Foundation
import XCTest
@testable import CinderCore
@testable import CinderSession

/// The board screen (P2-4, F5-114, F5-116, F5-118, F5-119): UT-SCR-01..15. The screen only reads the run; these tests hold it against the
/// engine itself: the layout of the square board, the movement preview against `confirmMovement`, the HUD against the
/// run, the shop prices against the gold a purchase takes, the panel's buttons against `legalActions()`, and that
/// reading the screen changes nothing.
final class RunScreenTests: SessionTestCase, @unchecked Sendable {

    /// Plays runs of profile core with both policies and calls `visit` in every state before the next action.
    private func walk(_ w: SessionWorld, seeds: ClosedRange<UInt64> = 1...12, steps: Int = 260,
                      _ visit: (RunManager, [GameAction]) throws -> Void) throws {
        for policy in SessionPolicy.allCases {
            for seed in seeds {
                var manager = try reference(w, try factoryRun(w, seed: seed))
                for step in 0..<steps {
                    let legal = manager.legalActions()
                    try visit(manager, legal)
                    guard let action = policy.pick(legal, step: step) else { break }
                    _ = try manager.apply(action)
                }
            }
        }
    }

    // UT-SCR-01: the 24 tiles lie on the ring of a 7 × 7 grid, each in its own cell; the corners are 0, 6, 12, 18 in the
    // corners of the grid (de Poort bottom left); consecutive tiles (23 → 0 too) are neighbours.
    func test_UT_SCR_01_theBoardIsASquareRing() throws {
        let size = 24
        XCTAssertEqual(BoardLayout.side(boardSize: size), 7)
        var cells = Set<[Int]>()
        for index in 0..<size {
            let cell = try XCTUnwrap(BoardLayout.cell(of: index, boardSize: size))
            XCTAssertTrue(cell.row == 0 || cell.row == 6 || cell.column == 0 || cell.column == 6, "tile \(index) is on the ring")
            XCTAssertTrue((0...6).contains(cell.row) && (0...6).contains(cell.column))
            cells.insert([cell.row, cell.column])
            let next = try XCTUnwrap(BoardLayout.cell(of: (index + 1) % size, boardSize: size))
            XCTAssertEqual(abs(next.row - cell.row) + abs(next.column - cell.column), 1, "tile \(index) and the next are neighbours")
        }
        XCTAssertEqual(cells.count, size, "every tile has its own cell")
        let corners = [0, 6, 12, 18].map { BoardLayout.cell(of: $0, boardSize: size).map { [$0.row, $0.column] } }
        XCTAssertEqual(corners, [[6, 0], [0, 0], [0, 6], [6, 6]])
        XCTAssertEqual((0..<size).filter { BoardLayout.isCorner($0, boardSize: size) }, [0, 6, 12, 18])
        XCTAssertNil(BoardLayout.cell(of: 24, boardSize: size))
        XCTAssertNil(BoardLayout.cell(of: -1, boardSize: size))
        XCTAssertNil(BoardLayout.cell(of: 0, boardSize: 22), "no square board of 22 tiles")

        let w = try world()
        var manager = try reference(w, try factoryRun(w, seed: 3))
        _ = try manager.apply(.beginRun)
        let screen = RunScreen(run: manager.run, legal: manager.legalActions(), database: w.db, balance: w.balance)
        XCTAssertEqual(screen.tiles.map(\.index), Array(0..<size))
        XCTAssertEqual(screen.tiles.map(\.content), manager.run.board.tiles)
        XCTAssertEqual(screen.tiles.filter(\.isHero).map(\.index), [manager.run.board.position])
        XCTAssertEqual(screen.tiles.filter(\.isShop).map(\.index), [try XCTUnwrap(manager.run.board.shopIndex)])
        XCTAssertEqual(screen.tiles.filter(\.isCorner).map(\.content), BoardGenerator.cornerTiles)
        XCTAssertEqual(screen.side, 7)
    }

    // UT-SCR-02: the preview shows what `confirmMovement` walks: the same landing tile and floor, every tile entered,
    // the dice that count for movement; only the landing tile is marked as such, the tiles before it as path.
    func test_UT_SCR_02_thePreviewIsTheMoveTheEngineMakes() throws {
        let w = try world()
        var previews = 0, floorsCompleted = 0
        try walk(w) { manager, legal in
            guard manager.run.phase == .movementPreview else { return }
            let screen = RunScreen(run: manager.run, legal: legal, database: w.db, balance: w.balance)
            let preview = try XCTUnwrap(screen.panel.preview)
            XCTAssertEqual(screen.panel.kind, .preview)
            let roll = try XCTUnwrap(manager.run.pendingMove).roll
            XCTAssertEqual(preview.total, roll.movementTotal)
            XCTAssertEqual(preview.dice.reduce(0, +), roll.movementTotal)
            XCTAssertEqual(preview.path.last, preview.landing)
            XCTAssertEqual(screen.tiles.filter(\.isLanding).map(\.index), [preview.landing])
            XCTAssertEqual(Set(screen.tiles.filter(\.isOnPath).map(\.index)), Set(preview.path.dropLast()).subtracting([preview.landing]))
            guard legal.contains(.confirmMovement) else { return XCTFail("step 5.9: every preview can be confirmed") }
            if preview.reachesFinalGate {
                // Step 5.9 (F5-03, F5-12): the walk stops at the last Poort, the steps left lapse, the boss fight follows.
                var copy = manager
                let walked = try copy.apply(.confirmMovement).compactMap { event -> MovementEvent? in
                    if case .movement(let move) = event { return move }
                    return nil
                }
                let entered = walked.compactMap { event -> Int? in
                    switch event {
                    case .passed(let i): return i
                    case .stoppedAtFinalGate: return MovementResolver.gateIndex
                    default: return nil
                    }
                }
                XCTAssertEqual(entered, preview.path)
                XCTAssertEqual(preview.landing, MovementResolver.gateIndex)
                XCTAssertLessThanOrEqual(preview.path.count, roll.movementTotal)
                XCTAssertEqual(copy.run.combat?.encounter, .boss)
                return
            }
            XCTAssertEqual(preview.path.count, roll.movementTotal, "one tile per step")
            var copy = manager
            let events = try copy.apply(.confirmMovement)
            let walked = events.compactMap { event -> MovementEvent? in
                if case .movement(let move) = event { return move }
                return nil
            }
            let entered = walked.compactMap { event -> Int? in
                switch event {
                case .passed(let i), .landed(let i): return i
                default: return nil
                }
            }
            XCTAssertEqual(entered, preview.path)
            XCTAssertEqual(walked.contains { if case .completedFloor = $0 { return true } else { return false } },
                           preview.completesFloor)
            if case .landed(let index) = walked.last { XCTAssertEqual(index, preview.landing) } else { XCTFail("no landing") }
            previews += 1
            if preview.completesFloor { floorsCompleted += 1 }
        }
        XCTAssertGreaterThan(previews, 50)
        XCTAssertGreaterThan(floorsCompleted, 0, "a preview over de Poort was checked")
    }

    // UT-SCR-03: the HUD shows the run's own values; max HP is the hero's frozen stat of the engine.
    func test_UT_SCR_03_theHUDShowsTheRun() throws {
        let w = try world()
        var seen = 0
        try walk(w, seeds: 1...4) { manager, legal in
            let run = manager.run
            let hud = RunScreen(run: run, legal: legal, database: w.db, balance: w.balance).hud
            XCTAssertEqual(hud.hp, run.hero.hp)
            XCTAssertEqual(hud.maxHP, StatModifierStack(database: w.db, balance: w.balance).hero(run).combatStats.maxHP)
            XCTAssertGreaterThanOrEqual(hud.maxHP, 1)
            XCTAssertEqual(hud.gold, run.hero.gold)
            XCTAssertEqual(hud.potions, run.hero.potionCharges)
            XCTAssertEqual(hud.potionCapacity, run.hero.potionCapacity)
            XCTAssertEqual(hud.engravingTokens, run.hero.engravingTokens)
            XCTAssertEqual(hud.engravingTokensMax, w.balance.caps.engravingTokensMax)
            XCTAssertEqual(hud.floor, run.floor)
            XCTAssertEqual(hud.floors, w.balance.structure.floorsPerStage)
            XCTAssertEqual(hud.rowDice, run.hero.dice.filter { $0.location.area == .row }.count)
            XCTAssertEqual(hud.combatSlots, run.hero.combatSlots)
            seen += 1
        }
        XCTAssertGreaterThan(seen, 100)
    }

    // UT-SCR-04: every price the shop shows is the gold the purchase takes (F5-114); a sold or empty slot shows none.
    // Since step 5.9 runs are shorter (the last Poort leads to the boss): seeds 1...26, because 26 is the first seed
    // whose walks reach a shop with the potion for sale (F5-128).
    func test_UT_SCR_04_shopPricesAreWhatAPurchaseCosts() throws {
        let w = try world()
        var checked: Set<String> = []
        try walk(w, seeds: 1...26, steps: 320) { manager, legal in
            guard manager.run.phase == .shop, let shop = manager.run.pendingShop else { return }
            let panel = RunScreen(run: manager.run, legal: legal, database: w.db, balance: w.balance).panel
            XCTAssertEqual(panel.kind, .shop)
            for (i, slot) in shop.dice.enumerated() where slot.sold || slot.die == nil { XCTAssertNil(shop.dieSlotPrice(i)) }
            for (i, slot) in shop.gear.enumerated() where slot.sold { XCTAssertNil(shop.gearSlotPrice(i)) }
            if !shop.potion || shop.potionSold { XCTAssertNil(shop.potionChargePrice) }
            if shop.kind == .nightMarket { XCTAssertNil(shop.nextRerollPrice) }
            for action in legal {
                let shown: Int?
                let name: String
                switch action {
                case .buyDie(let i): shown = shop.dieSlotPrice(i); name = "die"
                case .buyGear(let i): shown = shop.gearSlotPrice(i); name = "gear"
                case .buyPotion: shown = shop.potionChargePrice; name = "potion"
                case .rerollShop: shown = shop.nextRerollPrice; name = "reroll"
                case .buyEngraving(let die, _):
                    let instance = try XCTUnwrap(manager.run.hero.dice.first { $0.iid == die })
                    shown = shop.engravingPrice(existingEngravings: instance.engravings.reduce(0, +))
                    XCTAssertEqual(panel.dice.first { $0.iid == die }?.engravingPrice, shown)
                    name = "engraving"
                default: continue
                }
                XCTAssertTrue(panel.offers.contains { $0.action == action } || panel.dice.contains { $0.actions.contains(action) },
                              "a purchase is shown with its item: \(action)")
                var copy = manager
                _ = try copy.apply(action)
                XCTAssertEqual(shown, manager.run.hero.gold - copy.run.hero.gold, "\(action)")
                if let offer = panel.offers.first(where: { $0.action == action }) { XCTAssertEqual(offer.price, shown) }
                checked.insert(name)
            }
        }
        XCTAssertEqual(checked, ["die", "gear", "potion", "reroll", "engraving"], "every kind of price was checked")
    }

    // UT-SCR-05: the panel offers exactly the legal actions, each once, and its kind follows the phase; every kind of
    // panel of a playable run is met.
    func test_UT_SCR_05_everyButtonIsALegalAction() throws {
        let w = try world()
        var kinds: Set<RunPanel.Kind> = []
        try walk(w, seeds: 1...20, steps: 320) { manager, legal in
            let panel = RunScreen(run: manager.run, legal: legal, database: w.db, balance: w.balance).panel
            XCTAssertEqual(panel.allActions.count, Set(panel.allActions).count, "no action twice")
            XCTAssertEqual(Set(panel.allActions), Set(legal), "\(manager.run.phase)")
            XCTAssertEqual(panel.allActions.count, legal.count)
            for offer in panel.offers where offer.sold { XCTAssertNil(offer.action, "a sold item cannot be bought") }
            let expected: [RunPhase: [RunPanel.Kind]] = [
                .awaitingRoll: [.begin, .roll], .movementPreview: [.preview], .choice: [.blessing, .crucible],
                .reward: [.reward], .shop: [.shop], .event: [.event], .minigame: [.twentyOne], .combat: [.combat],
                .victory: [.victory], .defeat: [.defeat],
            ]
            XCTAssertTrue(expected[manager.run.phase]?.contains(panel.kind) ?? false, "\(manager.run.phase) → \(panel.kind)")
            if panel.kind == .twentyOne {
                let info = try XCTUnwrap(panel.twentyOne)
                XCTAssertEqual(info.total, info.draws.reduce(0, +))
                XCTAssertEqual(info.target, 21)
            }
            kinds.insert(panel.kind)
        }
        let playable: Set<RunPanel.Kind> = [.begin, .roll, .preview, .blessing, .crucible, .reward, .shop, .event, .twentyOne,
                                            .combat]
        XCTAssertEqual(kinds.intersection(playable), playable, "missing: \(playable.subtracting(kinds))")

        // Each kind of panel has its own title.
        XCTAssertEqual(Set(RunPanel.Kind.allCases.map(\.title)).count, RunPanel.Kind.allCases.count)

        // Without legal actions (a save to retry, S-4) the panel offers nothing.
        var manager = try reference(w, try factoryRun(w, seed: 5))
        _ = try manager.apply(.beginRun)
        let blocked = RunScreen(run: manager.run, legal: [], database: w.db, balance: w.balance).panel
        XCTAssertEqual(blocked.kind, .waiting)
        XCTAssertTrue(blocked.allActions.isEmpty)
    }

    // UT-SCR-06: reading the screen changes nothing: the session's run, its legal actions and the save stay as they were;
    // the screen of a resumed session is the same screen.
    @MainActor
    func test_UT_SCR_06_readingTheScreenChangesNothing() async throws {
        let w = try world()
        let store = saves("brd06")
        let session = session(w, store)
        try session.startNewRun(seed: RunSeed(9), runID: Self.runID)
        for step in 0..<60 {
            guard let action = SessionPolicy.mixed.pick(session.legalActions, step: step) else { break }
            session.perform(action)
        }
        let run = try XCTUnwrap(session.run)
        let legal = session.legalActions
        let saved = try bytes(store)
        let screen = try XCTUnwrap(session.screen)
        _ = session.screen
        XCTAssertEqual(session.run, run)
        XCTAssertEqual(session.legalActions, legal)
        XCTAssertEqual(try bytes(store), saved)

        let resumed = self.session(w, try copy(store, as: "brd06b"))
        XCTAssertTrue(resumed.resume())
        XCTAssertEqual(resumed.screen, screen)
    }

    // UT-SCR-07: before `beginRun` the board is not drawn yet (no tiles), but the screen already has the shape of the
    // board, so the panel in its middle (with the button to begin) has room; after `beginRun` the shape is the same.
    func test_UT_SCR_07_theScreenHasTheBoardsShapeBeforeTheRunBegins() throws {
        let w = try world()
        var manager = try reference(w, try factoryRun(w, seed: 7))
        XCTAssertTrue(manager.run.board.tiles.isEmpty, "a new run has no board until beginRun")
        let before = RunScreen(run: manager.run, legal: manager.legalActions(), database: w.db, balance: w.balance)
        XCTAssertTrue(before.tiles.isEmpty)
        XCTAssertEqual(before.side, 7)
        XCTAssertEqual(before.panel.kind, .begin)
        XCTAssertEqual(before.panel.allActions, [.beginRun])

        _ = try manager.apply(.beginRun)
        let after = RunScreen(run: manager.run, legal: manager.legalActions(), database: w.db, balance: w.balance)
        XCTAssertEqual(after.side, before.side)
        XCTAssertEqual(after.tiles.count, 24)
    }

    // UT-SCR-08: while the EventPlayer plays a walk, the hero's token goes tile by tile along the preview's path: each
    // step starts on the tile before it, its progress follows the player's time, between steps it waits; when the walk
    // has played (or is skipped, or plays at Instant) there is no step and the token stands on the run's position.
    @MainActor
    func test_UT_SCR_08_theHeroWalksTileByTile() async throws {
        let w = try world()
        let size = 24
        var walks = 0, waits = 0
        func isStep(_ item: EventPlayer.Item) -> Bool {
            if case .run(.movement(.passed)) = item.event { return true }
            if case .run(.movement(.landed)) = item.event { return true }
            return false
        }
        try walk(w) { manager, legal in
            guard manager.run.phase == .movementPreview, legal.contains(.confirmMovement),
                  walks < 25 || (waits == 0 && walks < 200) else { return }
            let screen = RunScreen(run: manager.run, legal: legal, database: w.db, balance: w.balance)
            let preview = try XCTUnwrap(screen.panel.preview)
            let start = manager.run.board.position
            var copy = manager
            let events = try copy.apply(.confirmMovement)

            let player = EventPlayer(speed: .x1)
            XCTAssertNil(player.heroStep(boardSize: size), "no walk, no step")
            player.enqueue(events)
            var seen: [Int] = []
            var last = start
            var time = Duration.zero
            while !player.isIdle {
                if let step = player.heroStep(boardSize: size) {
                    XCTAssertEqual(step.from, last, "a step starts where the token is")
                    if step.from == step.to {
                        XCTAssertEqual(step.progress, 1)
                        XCTAssertTrue(player.queue.map(isStep).contains(true), "a wait comes before a step")
                        waits += 1
                    } else {
                        XCTAssertEqual(step.to, (step.from + 1) % size, "one tile forward")
                        XCTAssertEqual(step.progress, 0, accuracy: 1e-9, "a step starts at 0")
                        player.advance(to: time + .milliseconds(200))
                        let half = try XCTUnwrap(player.heroStep(boardSize: size))
                        XCTAssertEqual(half, HeroStep(from: step.from, to: step.to, progress: 0.5))
                        seen.append(step.to)
                        last = step.to
                    }
                } else {
                    XCTAssertFalse(player.queue.map(isStep).contains(true), "no step while the walk still has tiles to go")
                }
                time = player.currentEnd
                player.advance(to: time)
            }
            XCTAssertEqual(seen, preview.path)
            XCTAssertNil(player.heroStep(boardSize: size), "the walk has played")
            XCTAssertEqual(last, preview.landing, "the token ends where the engine put the hero")
            XCTAssertEqual(copy.run.board.position, preview.landing)

            // Skip and Instant show no walk.
            let skipped = EventPlayer(speed: .x1)
            skipped.enqueue(events)
            skipped.skip()
            XCTAssertNil(skipped.heroStep(boardSize: size))
            let instant = EventPlayer(speed: .instant)
            instant.enqueue(events)
            XCTAssertNil(instant.heroStep(boardSize: size))
            XCTAssertNil(EventPlayer(speed: .x1).heroStep(boardSize: 0))
            walks += 1
        }
        XCTAssertGreaterThanOrEqual(walks, 25)
        XCTAssertGreaterThan(waits, 0, "a walk over de Poort waited between two steps")
    }

    // UT-SCR-09: the card of an event shows every option of the record, in catalog order, each with the legal choice or
    // none when it cannot be taken now (shown greyed out); every ready event has one label per option in both languages
    // (from its description, "A: … · B: …"), and a description without one part per option gives no labels.
    @MainActor
    func test_UT_SCR_09_eventOptionsShowWhatCannotBeTaken() async throws {
        let w = try world()
        var events = 0, unavailable = 0
        try walk(w, seeds: 1...20, steps: 320) { manager, legal in
            guard manager.run.phase == .event, let pending = manager.run.pendingEvent, case .options = pending.node else { return }
            let panel = RunScreen(run: manager.run, legal: legal, database: w.db, balance: w.balance).panel
            let data = try XCTUnwrap(w.db[pending.event]?.eventData)
            XCTAssertEqual(panel.eventOptions.map(\.index), Array(data.options.indices))
            XCTAssertEqual(panel.eventOptions.map(\.key), data.options.map(\.key))
            for option in panel.eventOptions {
                let choice = GameAction.resolveEvent(.option(option.index))
                XCTAssertEqual(option.action, legal.contains(choice) ? choice : nil)
                if option.action == nil { unavailable += 1 }
            }
            XCTAssertFalse(panel.actions.contains { if case .resolveEvent(.option) = $0 { return true } else { return false } },
                           "an event option is not also a loose button")
            events += 1
        }
        XCTAssertGreaterThan(events, 10, "event cards were checked")
        XCTAssertGreaterThan(unavailable, 0, "an option that cannot be taken now was shown")

        // Labels: one per option for every ready event, in both languages.
        let records = w.db.all(.event).filter(\.isReady)
        XCTAssertGreaterThan(records.count, 5)
        for record in records {
            let count = try XCTUnwrap(record.eventData).options.count
            for language in Language.allCases {
                let text = try XCTUnwrap(w.db.text(try XCTUnwrap(record.description), language), "\(record.id) \(language)")
                let labels = try XCTUnwrap(GameSession.optionLabels(text, count: count), "\(record.id) \(language): \(text)")
                XCTAssertEqual(labels.count, count)
                XCTAssertFalse(labels.contains { $0.hasSuffix(".") })
            }
        }
        XCTAssertEqual(GameSession.optionLabels("A: lose a blessing · B: −20% HP.", count: 2), ["A: lose a blessing", "B: −20% HP"])
        XCTAssertEqual(GameSession.optionLabels("−10% HP.", count: 1), ["−10% HP"])
        XCTAssertEqual(GameSession.optionLabels("A: gear · B: dig (50%: a die · 50%: −15% HP).", count: 2),
                       ["A: gear", "B: dig (50%: a die · 50%: −15% HP)"])
        XCTAssertNil(GameSession.optionLabels("A: one · B: two", count: 3))
        XCTAssertNil(GameSession.optionLabels("A: one ·  · C", count: 3))
        let session = session(w, saves("scr09"))
        let withered = ContentID("event.withered_blessing")
        XCTAssertEqual(session.eventOptionLabels(withered)?.count, 2)
    }

    // UT-SCR-10: the move confirms itself exactly when confirming it is the only legal action of a preview; in every
    // other state the panel takes nothing by itself.
    func test_UT_SCR_10_theMoveConfirmsItselfWithoutAChoice() throws {
        let w = try world()
        var automatic = 0, previews = 0
        try walk(w, seeds: 1...12, steps: 260) { manager, legal in
            let panel = RunScreen(run: manager.run, legal: legal, database: w.db, balance: w.balance).panel
            let expected: GameAction? = manager.run.phase == .movementPreview && legal == [.confirmMovement] ? .confirmMovement : nil
            XCTAssertEqual(panel.automatic, expected, "\(manager.run.phase) \(legal)")
            if manager.run.phase == .movementPreview { previews += 1 }
            if panel.automatic != nil { automatic += 1 }
        }
        XCTAssertGreaterThan(previews, 50)
        XCTAssertGreaterThan(automatic, 50, "moves confirmed themselves")
        // Without legal actions (a save to retry) nothing happens by itself.
        var manager = try reference(w, try factoryRun(w, seed: 3))
        _ = try manager.apply(.beginRun)
        _ = try manager.apply(.rollMovement)
        XCTAssertEqual(manager.run.phase, .movementPreview)
        XCTAssertNil(RunScreen(run: manager.run, legal: [], database: w.db, balance: w.balance).panel.automatic)
        XCTAssertEqual(RunScreen(run: manager.run, legal: manager.legalActions(), database: w.db, balance: w.balance).panel.automatic,
                       manager.legalActions() == [.confirmMovement] ? .confirmMovement : nil)
    }

    // UT-SCR-11: during a fight and its reward the screen shows the hero's equipment (F5-118): each slot holds the piece
    // the hero wears there, the stats are the engine's own combat stats (main stats always, the others when not zero),
    // every gear line names a stat the screen knows; in every other phase there is no equipment bar.
    func test_UT_SCR_11_theEquipmentBarShowsWhatTheHeroWears() throws {
        let w = try world()
        var shown = 0, worn = 0, lines = 0
        var phases: Set<String> = []
        try walk(w, seeds: 1...12, steps: 320) { manager, legal in
            let run = manager.run
            let equipment = RunScreen(run: run, legal: legal, database: w.db, balance: w.balance).equipment
            guard run.phase == .combat || run.phase == .reward else {
                XCTAssertNil(equipment, "\(run.phase)")
                return
            }
            phases.insert("\(run.phase)")
            guard let equipment else { return XCTFail("no equipment in \(run.phase)") }
            shown += 1
            XCTAssertEqual(equipment.slots.map(\.slot), GearSlot.allCases)
            for slot in equipment.slots {
                XCTAssertEqual(slot.gear, run.hero.gear[slot.slot.rawValue])
                if let gear = slot.gear {
                    worn += 1
                    for line in gear.lines {
                        XCTAssertNotNil(HeroStat(rawValue: line.stat), "unknown gear stat \(line.stat)")
                        lines += 1
                    }
                }
            }
            let combat = StatModifierStack(database: w.db, balance: w.balance).hero(run).combatStats
            let expected = HeroStat.allCases.filter { $0.isMain || $0.milli(in: combat) != 0 }
            XCTAssertEqual(equipment.stats.map(\.stat), expected)
            // Each stat against the engine's own field, written out here rather than through `HeroStat.milli`.
            let fields: [HeroStat: Int] = [
                .maxHP: combat.maxHP * 1000, .atk: combat.atkMilli, .def: combat.defMilli, .speed: combat.speedMilli,
                .critRate: combat.critRateMilli, .critDmg: combat.critDmgMilli, .evasion: combat.evasionMilli,
                .accuracy: combat.accuracyMilli, .lifesteal: combat.lifestealMilli, .regen: combat.regenMilli,
                .counter: combat.counterMilli, .killRecovery: combat.killRecoveryMilli]
            XCTAssertEqual(fields.count, HeroStat.allCases.count)
            for stat in HeroStat.allCases { XCTAssertEqual(stat.milli(in: combat), fields[stat], "\(stat)") }
            for stat in equipment.stats { XCTAssertEqual(stat.milli, fields[stat.stat], "\(stat.stat)") }
            XCTAssertEqual(equipment.stats.first { $0.stat == .maxHP }?.milli, combat.maxHP * 1000)
        }
        XCTAssertEqual(phases, ["combat", "reward"])
        XCTAssertGreaterThan(shown, 50)
        XCTAssertGreaterThan(worn, 0, "some gear was worn")
        XCTAssertGreaterThan(lines, 0, "some gear lines were checked")
        // A main stat shows even at zero; another only when it is not zero.
        for stat in HeroStat.allCases {
            XCTAssertEqual(EquipmentView.shows(stat, milli: 0), stat.isMain, "\(stat)")
            XCTAssertTrue(EquipmentView.shows(stat, milli: 50), "\(stat)")
            XCTAssertTrue(EquipmentView.shows(stat, milli: -50), "\(stat)")
        }
        // The main stats and the formats.
        XCTAssertEqual(HeroStat.allCases.filter(\.isMain), [.maxHP, .atk, .def, .speed, .critRate, .critDmg, .evasion])
        XCTAssertEqual(HeroStat.atk.format(3000, signed: true), "+3")
        XCTAssertEqual(HeroStat.atk.format(2500, signed: false), "2.5")
        XCTAssertEqual(HeroStat.def.format(-1000, signed: true), "-1")
        XCTAssertEqual(HeroStat.maxHP.format(120_000, signed: false), "120")
        XCTAssertEqual(HeroStat.critRate.format(30, signed: true), "+3%")
        XCTAssertEqual(HeroStat.evasion.format(55, signed: false), "5.5%")
        XCTAssertEqual(HeroStat.lifesteal.format(100, signed: true), "+10%")
        XCTAssertEqual(HeroStat.critDmg.format(1500, signed: false), "×1.5")
        XCTAssertEqual(HeroStat.speed.format(1000, signed: false), "×1")
        XCTAssertEqual(HeroStat.speed.format(200, signed: true), "+0.2×")
        XCTAssertEqual(HeroStat.regen.format(1250, signed: true), "+1.25")
        XCTAssertEqual(HeroStat.allCases.map(\.unit), [.flat, .flat, .flat, .multiplier, .percent, .multiplier, .percent,
                                                      .percent, .percent, .flat, .percent, .percent])
        XCTAssertEqual(Set(HeroStat.allCases.map(\.label)).count, HeroStat.allCases.count, "every stat has its own label")
    }

    // UT-SCR-12: the Ember Circle (F5-119): the tiles lie evenly on the circle, De Poort at the bottom, the corners on the
    // compass points, clockwise on screen (the left side first); a step over De Poort runs on clockwise. A tile is passed
    // exactly when it lies between De Poort and the hero on this floor, never De Poort itself.
    func test_UT_SCR_12_theEmberCircleAndThePassedTiles() throws {
        let count = 24, step = 2 * Double.pi / 24
        let angles = (0..<count).map { BoardRing.angle(of: $0, count: count) }
        XCTAssertEqual(angles[0], .pi / 2, accuracy: 1e-9, "De Poort at the bottom")
        XCTAssertEqual(angles[6], .pi, accuracy: 1e-9, "the left compass point")
        XCTAssertEqual(angles[12], 3 * .pi / 2, accuracy: 1e-9, "the top")
        XCTAssertEqual(angles[18], 2 * .pi, accuracy: 1e-9, "the right")
        for index in 1..<count { XCTAssertEqual(angles[index] - angles[index - 1], step, accuracy: 1e-9) }
        // Clockwise on screen (y down): the first step from the bottom goes to the left.
        let first = BoardRing.point(angle: angles[1], radius: 1, centre: (0, 0))
        XCTAssertLessThan(first.x, 0)
        XCTAssertGreaterThan(first.y, 0)
        XCTAssertEqual(BoardRing.angle(of: count, count: count), angles[0], accuracy: 1e-9)
        XCTAssertEqual(BoardRing.angle(of: -1, count: count), angles[23], accuracy: 1e-9)
        // A step: from its start to its end, half-way in between; over De Poort it runs on clockwise.
        XCTAssertEqual(BoardRing.angle(from: 3, to: 4, progress: 0, count: count), angles[3], accuracy: 1e-9)
        XCTAssertEqual(BoardRing.angle(from: 3, to: 4, progress: 1, count: count), angles[4], accuracy: 1e-9)
        XCTAssertEqual(BoardRing.angle(from: 3, to: 4, progress: 0.5, count: count), angles[3] + step / 2, accuracy: 1e-9)
        XCTAssertEqual(BoardRing.angle(from: 23, to: 0, progress: 0.5, count: count), angles[23] + step / 2, accuracy: 1e-9)
        XCTAssertEqual(BoardRing.angle(from: 5, to: 5, progress: 0.7, count: count), angles[5], accuracy: 1e-9)
        // Passed tiles, also against every state of real runs.
        XCTAssertEqual((0..<count).filter { BoardTile.isPassed($0, hero: 5) }, [1, 2, 3, 4])
        XCTAssertEqual((0..<count).filter { BoardTile.isPassed($0, hero: 0) }, [])
        XCTAssertEqual((0..<count).filter { BoardTile.isPassed($0, hero: 1) }, [])
        let w = try world()
        var seen = 0, passed = 0
        try walk(w, seeds: 1...6) { manager, legal in
            let screen = RunScreen(run: manager.run, legal: legal, database: w.db, balance: w.balance)
            let hero = manager.run.board.position
            for tile in screen.tiles {
                XCTAssertEqual(tile.isPassed, tile.index > 0 && tile.index < hero, "tile \(tile.index), hero \(hero)")
                if tile.isPassed { passed += 1 }
                XCTAssertFalse(tile.isPassed && tile.isHero)
            }
            seen += 1
        }
        XCTAssertGreaterThan(seen, 100)
        XCTAssertGreaterThan(passed, 0)
    }

    // UT-SCR-13: the dice of the movement preview carry the kind of each die that counts for movement, in roll order, as
    // the engine rolled them (F5-119).
    func test_UT_SCR_13_thePreviewKnowsWhichDieIsWhich() throws {
        let w = try world()
        var previews = 0
        try walk(w) { manager, legal in
            guard let preview = RunScreen(run: manager.run, legal: legal, database: w.db, balance: w.balance).panel.preview,
                  let move = manager.run.pendingMove else { return }
            let moving = move.roll.dice.filter(\.countsForMovement)
            XCTAssertEqual(preview.diceIDs, moving.map(\.defID))
            XCTAssertEqual(preview.diceIDs.count, preview.dice.count)
            for id in preview.diceIDs { XCTAssertNotNil(w.db[id], "\(id) is a die of the content") }
            previews += 1
        }
        XCTAssertGreaterThan(previews, 50)
    }

    // UT-SCR-14: the effects of the screen are those of the run: blessings and curses as the run holds them, the hero's
    // statuses, and the Slagrij dice by slot (F5-119).
    func test_UT_SCR_14_theEffectsAreThoseOfTheRun() throws {
        let w = try world()
        var blessed = 0, rows = 0
        try walk(w) { manager, legal in
            let run = manager.run
            let effects = RunScreen(run: run, legal: legal, database: w.db, balance: w.balance).effects
            XCTAssertEqual(effects.blessings, run.hero.blessings)
            XCTAssertEqual(effects.curses.map(\.modifier), (run.curses ?? []).map(\.modifier))
            XCTAssertEqual(effects.curses.map(\.floorsLeft), (run.curses ?? []).map(\.floorsLeft))
            XCTAssertEqual(effects.statuses.map(\.status), run.hero.statuses.map(\.status))
            XCTAssertEqual(effects.statuses.map(\.stacks), run.hero.statuses.map(\.stacks))
            var slots: [Int: ContentID] = [:]
            for die in run.hero.dice where die.location.area == .row { slots[die.location.index] = die.defID }
            XCTAssertEqual(effects.rowDice, slots.keys.sorted().compactMap { slots[$0] })
            XCTAssertEqual(effects.rowDice.count, run.hero.dice.filter { $0.location.area == .row }.count)
            if !effects.blessings.isEmpty { blessed += 1 }
            if !effects.rowDice.isEmpty { rows += 1 }
        }
        XCTAssertGreaterThan(blessed, 0)
        XCTAssertGreaterThan(rows, 0)
    }

    // UT-SCR-15: the Slagrij slot by slot: one entry per active slot, each holding the kind of the die in that slot
    // or nil when it is empty (F5-119).
    func test_UT_SCR_15_theSlagrijSlotBySlot() throws {
        let w = try world()
        var checked = 0
        try walk(w) { manager, legal in
            let run = manager.run
            let slots = RunScreen(run: run, legal: legal, database: w.db, balance: w.balance).effects.rowSlots
            let row = run.hero.dice.filter { $0.location.area == .row }
            XCTAssertGreaterThanOrEqual(slots.count, run.hero.combatSlots)
            for index in slots.indices {
                XCTAssertEqual(slots[index], row.first { $0.location.index == index }?.defID, "slot \(index)")
            }
            XCTAssertEqual(slots.compactMap { $0 }.count, row.count)
            checked += 1
        }
        XCTAssertGreaterThan(checked, 100)
    }
}
