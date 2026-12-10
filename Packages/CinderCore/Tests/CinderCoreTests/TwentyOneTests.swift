import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.7, block 2 (steps 6–8): Eenentwintig in the Gokkerskrocht (F5-99 M-2, F5-102, F5-106).
/// UT-ENC-05 the bet (0/20/40, too high is not legal, leaving, empty Slagrij), UT-ENC-06 draws, bust and stand,
/// UT-ENC-07 the ghost and the settlement (×2, ×3 at 21, tie = bet back, bet 0 = gear or 15 gold), UT-ENC-08 saving and
/// resuming `pendingMinigame` (every stage, strict keys, invariants, a crash at every write step of every game step).
/// Expected values are computed here independently: which die is drawn and the ghost's Lotstenen (faces 1–6, CATALOG
/// §4) from a copy of the stream `minigame`, the numbers from CATALOG §2 (bets 0/20/40, 21, 17, ×2, ×3, 15 gold).
final class TwentyOneTests: XCTestCase {
    var dir: URL!
    var db: ContentDatabase { MinigameTests.expanded.db }
    var balance: BalanceConfig { MinigameTests.expanded.balance }

    static let crypt: ContentID = "tile.gamblers_crypt"
    /// The Gokkerskrocht corner (GAME_DESIGN §4.1).
    static let cryptIndex = 18
    /// CATALOG §2 (not read from the content: the content must match these).
    static let bets = [0, 20, 40], target = 21, ghostStand = 17, winMult = 2, exactMult = 3, consolationGold = 15
    /// The Lotsteen: faces 1–6 (CATALOG §4, `die.system.fate`).
    static let fateFaces = [1, 2, 3, 4, 5, 6]

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-twentyone-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func newRun(seed: UInt64) throws -> RunManager {
        let run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        return try RunManager(run: run, database: db, balance: balance)
    }

    /// A run in movement preview whose roll ends on the Gokkerskrocht without passing de Poort. `prepare` may change the
    /// run before the preview (gold, dice).
    func preview(seed: UInt64, prepare: (inout RunState) -> Void = { _ in }) throws -> RunManager {
        for s in seed..<(seed + 200) {
            var m = try newRun(seed: s)
            _ = try m.apply(.beginRun)
            _ = try m.apply(.rollMovement)
            var r = m.run
            let total = r.pendingMove!.roll.movementTotal
            guard total >= 1, total <= Self.cryptIndex else { continue }
            r.board.position = Self.cryptIndex - total
            prepare(&r)
            return try RunManager(run: r, database: db, balance: balance)
        }
        throw XCTSkip("no seed lands on the Gokkerskrocht")
    }

    /// A game in stage `betting` (landed on the Gokkerskrocht).
    func game(seed: UInt64, gold: Int = 100, prepare: (inout RunState) -> Void = { _ in }) throws -> RunManager {
        var m = try preview(seed: seed) { r in r.hero.gold = gold; prepare(&r) }
        _ = try m.apply(.confirmMovement)
        return m
    }

    /// A game in stage `drawing` with `bet` paid and the saved draws `draws` (values set directly; every draw names a
    /// Slagsteen, as the invariant asks).
    func drawing(seed: UInt64, bet: Int = 20, gold: Int = 100, values: [Int] = []) throws -> RunManager {
        var m = try game(seed: seed, gold: gold)
        _ = try m.apply(.twentyOne(.bet(bet)))
        guard !values.isEmpty else { return m }
        var r = m.run
        let die = row(r)[0].iid
        r.pendingMinigame!.draws = values.map { TwentyOneDraw(die: die, value: $0) }
        return try RunManager(run: r, database: db, balance: balance)
    }

    func row(_ run: RunState) -> [DieInstance] {
        run.hero.dice.filter { $0.location.area == .row }.sorted { $0.location.index < $1.location.index }
    }

    /// The final value of face `face` of `die` in context `minigame` (the combat faces, engravings included, no step 3).
    func value(_ die: DieInstance, face: Int) throws -> Int {
        try ResolvedDie(die, database: db).face(face, context: .combat, caps: balance.caps).value
    }

    func assertOtherStreamsUnchanged(_ before: RunState, _ after: RunState, _ label: String = "") {
        for stream in RNGStream.allCases where stream != .minigame {
            XCTAssertEqual(after.rng.state(of: stream), before.rng.state(of: stream), "\(label) \(stream)")
        }
    }

    // MARK: The content

    /// The record holds the numbers of CATALOG §2 (F5-99 M-1).
    func test_theRecordHoldsTheCatalogNumbers() throws {
        let def = try XCTUnwrap(db[Self.crypt])
        XCTAssertTrue(def.isReady)
        XCTAssertEqual(def.balance["bets"]?.arrayValue?.compactMap(\.intValue), Self.bets)
        let numbers = ["target": Self.target, "ghostStand": Self.ghostStand, "winMult": Self.winMult,
                       "exactMult": Self.exactMult, "consolationGold": Self.consolationGold]
        for (name, value) in numbers { XCTAssertEqual(def.balance[name]?.intValue, value, name) }
    }

    // MARK: UT-ENC-05: the bet

    /// Landing opens the game in stage `betting` and draws nothing.
    func test_UT_ENC_05_landingOpensTheGameAndDrawsNothing() throws {
        for seed in [UInt64(0x57_2001), 0x57_2101] {
            let m0 = try preview(seed: seed)
            XCTAssertEqual(m0.run.board.tiles[Self.cryptIndex], Self.crypt)
            var m = m0
            let events = try m.apply(.confirmMovement)
            XCTAssertEqual(Array(events.suffix(2)), [.tileReached(index: Self.cryptIndex, tile: Self.crypt),
                                                       .twentyOneStarted(tile: Self.cryptIndex)])
            XCTAssertEqual(m.run.phase, .minigame)
            XCTAssertEqual(m.run.pendingMinigame, PendingMinigame(tile: Self.cryptIndex))
            XCTAssertEqual(m.run.rng, m0.run.rng, "landing draws nothing")
            XCTAssertEqual(m.run.hero.gold, m0.run.hero.gold)
        }
    }

    /// The legal bets are the bets the hero can pay, plus leaving; any other bet is illegal and changes nothing.
    func test_UT_ENC_05_onlyPayableBetsAreLegal() throws {
        for gold in [0, 19, 20, 39, 40, 41, 500] {
            var m = try game(seed: 0x57_2001, gold: gold)
            let payable = Self.bets.filter { $0 <= gold }
            XCTAssertEqual(m.legalActions(), payable.map { .twentyOne(.bet($0)) } + [.twentyOne(.leave)], "gold \(gold)")
            let before = m.run
            for bet in [-1, 1, 10, 30, 41, 60] + Self.bets.filter({ $0 > gold }) {
                XCTAssertThrowsError(try m.apply(.twentyOne(.bet(bet))), "gold \(gold) bet \(bet)") {
                    XCTAssertEqual($0 as? RunManager.Error, .illegalAction(.twentyOne(.bet(bet)), phase: .minigame))
                }
                XCTAssertEqual(m.run, before)
            }
            for action in [GameAction.twentyOne(.draw), .twentyOne(.stand), .twentyOne(.takeGold), .twentyOne(.takeGear), .rollMovement] {
                XCTAssertThrowsError(try m.apply(action), "\(action) before the bet")
                XCTAssertEqual(m.run, before)
            }
        }
    }

    /// The bet is paid at once and counts nowhere; drawing starts without a draw and without drawing from any stream.
    func test_UT_ENC_05_theBetIsPaidAtTheStart() throws {
        for bet in Self.bets {
            var m = try game(seed: 0x57_2001, gold: 45)
            let before = m.run
            XCTAssertEqual(try m.apply(.twentyOne(.bet(bet))), [.twentyOneBet(bet)])
            XCTAssertEqual(m.run.hero.gold, 45 - bet)
            XCTAssertEqual(m.run.stats.goldEarned, before.stats.goldEarned, "a bet is not earned")
            XCTAssertEqual(m.run.pendingMinigame, PendingMinigame(tile: Self.cryptIndex, stage: .drawing, bet: bet))
            XCTAssertEqual(m.run.rng, before.rng, "betting draws nothing")
            XCTAssertEqual(m.run.counters, before.counters, "outside the trigger budget")
            XCTAssertEqual(m.legalActions(), [.twentyOne(.draw), .twentyOne(.stand)])
        }
    }

    /// Leaving before the bet ends the game: back on the board, nothing paid, nothing drawn.
    func test_UT_ENC_05_leavingBeforeTheBet() throws {
        var m = try game(seed: 0x57_2001)
        var expected = m.run
        XCTAssertEqual(try m.apply(.twentyOne(.leave)), [.twentyOneLeft])
        expected.pendingMinigame = nil
        expected.phase = .awaitingRoll
        XCTAssertEqual(m.run, expected)
        XCTAssertEqual(m.legalActions(), [.rollMovement])
    }

    /// With an empty Slagrij only leaving is legal (F5-102), also with gold.
    func test_UT_ENC_05_anEmptyRowAllowsOnlyLeaving() throws {
        var m = try game(seed: 0x57_2001, gold: 200) { r in r.hero.dice.removeAll { $0.location.area == .row } }
        XCTAssertTrue(row(m.run).isEmpty)
        XCTAssertEqual(m.legalActions(), [.twentyOne(.leave)])
        XCTAssertThrowsError(try m.apply(.twentyOne(.bet(0))))
        _ = try m.apply(.twentyOne(.leave))
        XCTAssertEqual(m.run.phase, .awaitingRoll)
    }

    // MARK: UT-ENC-06: draws, bust and stand

    /// One draw: a Slagsteen chosen uniformly from the row, then its face, both from `minigame` (F5-106 E-2); the value is
    /// the die's final value in context `minigame`; nothing else is drawn or changed.
    func test_UT_ENC_06_aDrawIsARandomSlagsteenFromTheRow() throws {
        var seen: Set<DieIID> = [], repeated = false
        for seed in UInt64(0x57_2201)...UInt64(0x57_2210) {
            var m = try drawing(seed: seed)
            var copy = m.run.rng
            let dice = row(m.run)
            XCTAssertGreaterThan(dice.count, 1, "the row has a choice")
            var drawnInGame: [DieIID] = []
            while m.run.phase == .minigame, let total = m.run.pendingMinigame?.total {
                let index = copy.with(.minigame) { $0.nextInt(upperBound: dice.count) }
                let face = copy.with(.minigame) { $0.nextInt(upperBound: ResolvedDie.faceCount) }
                let expected = TwentyOneDraw(die: dice[index].iid, value: try value(dice[index], face: face))
                let before = m.run
                let events = try m.apply(.twentyOne(.draw))
                XCTAssertEqual(events.first, .twentyOneDrawn(expected, total: total + expected.value), "seed \(seed)")
                XCTAssertEqual(m.run.rng.state(of: .minigame), copy.state(of: .minigame), "exactly two draws")
                assertOtherStreamsUnchanged(before, m.run, "seed \(seed)")
                XCTAssertEqual(m.run.hero.gold, before.hero.gold)
                XCTAssertEqual(m.run.hero.dice, before.hero.dice, "drawing changes no die")
                seen.insert(expected.die)
                if drawnInGame.contains(expected.die) { repeated = true }
                drawnInGame.append(expected.die)
                if total + expected.value > Self.target { break }
                XCTAssertEqual(m.run.pendingMinigame?.draws.last, expected)
            }
        }
        XCTAssertGreaterThan(seen.count, 1, "different dice are drawn")
        XCTAssertTrue(repeated, "with replacement: a die is drawn twice in one game (F5-106 E-2)")
    }

    /// The value of a draw is the final value with the engravings (context `minigame`).
    func test_UT_ENC_06_engravingsCount() throws {
        var m = try drawing(seed: 0x57_2201)
        var r = m.run
        for i in r.hero.dice.indices where r.hero.dice[i].location.area == .row { r.hero.dice[i].engravings = Array(repeating: 1, count: 6) }
        m = try RunManager(run: r, database: db, balance: balance)
        var copy = m.run.rng
        let dice = row(m.run)
        let index = copy.with(.minigame) { $0.nextInt(upperBound: dice.count) }
        let face = copy.with(.minigame) { $0.nextInt(upperBound: ResolvedDie.faceCount) }
        let plain = try ResolvedDie(DieInstance(iid: dice[index].iid, defID: dice[index].defID, origin: .run, location: .reserve(0)),
                                    database: db).face(face, context: .combat, caps: balance.caps).value
        let events = try m.apply(.twentyOne(.draw))
        guard case .twentyOneDrawn(let draw, _) = events.first else { return XCTFail("\(events)") }
        XCTAssertEqual(draw.value, Swift.min(balance.caps.faceValueMax, plain + 1))
    }

    /// Over the target is bust: the game ends in the drawing step, the bet is lost, the ghost does not draw.
    func test_UT_ENC_06_overTheTargetIsBust() throws {
        var busts = 0
        for seed in UInt64(0x57_2301)...UInt64(0x57_2340) where busts < 5 {
            let m0 = try drawing(seed: seed, bet: 20, values: [20])
            var copy = m0.run.rng
            let dice = row(m0.run)
            let index = copy.with(.minigame) { $0.nextInt(upperBound: dice.count) }
            let face = copy.with(.minigame) { $0.nextInt(upperBound: ResolvedDie.faceCount) }
            let v = try value(dice[index], face: face)
            guard 20 + v > Self.target else { continue }
            var m = m0
            let events = try m.apply(.twentyOne(.draw))
            XCTAssertEqual(events.last, .twentyOneSettled(player: 20 + v, ghost: [], outcome: .bust, payout: 0))
            XCTAssertEqual(m.run.phase, .awaitingRoll)
            XCTAssertNil(m.run.pendingMinigame)
            XCTAssertEqual(m.run.hero.gold, m0.run.hero.gold, "the bet stays lost")
            XCTAssertEqual(m.run.stats.goldEarned, m0.run.stats.goldEarned)
            XCTAssertEqual(m.run.rng.state(of: .minigame), copy.state(of: .minigame), "the ghost does not draw")
            busts += 1
        }
        XCTAssertEqual(busts, 5)
    }

    /// Values ≤ 0 count (F5-102): a total brought down by a negative value is not bust and plays on.
    func test_UT_ENC_06_valuesBelowOneCount() throws {
        let m0 = try drawing(seed: 0x57_2301, values: [20, -5])
        XCTAssertEqual(m0.run.pendingMinigame?.total, 15)
        var m = m0
        let events = try m.apply(.twentyOne(.draw))
        guard case .twentyOneDrawn(let draw, let total) = events.first else { return XCTFail("\(events)") }
        XCTAssertEqual(total, 15 + draw.value)
        XCTAssertEqual(m.run.phase == .minigame, total <= Self.target)
    }

    /// Standing is legal at any time after the bet: before the first draw and at exactly 21; drawing at 21 is legal too
    /// (F5-106 E-4).
    func test_UT_ENC_06_standAndDrawAreAlwaysLegalWhileNotBust() throws {
        for values in [[], [21], [10, 11], [7]] {
            let m = try drawing(seed: 0x57_2301, values: values)
            XCTAssertEqual(m.legalActions(), [.twentyOne(.draw), .twentyOne(.stand)], "\(values)")
        }
    }

    // MARK: UT-ENC-07: the ghost and the settlement

    /// The ghost's Lotstenen from a copy of `minigame`: faces 1–6 until at least 17.
    func ghost(_ rng: inout RNGStreams) -> [Int] {
        var values: [Int] = []
        while values.reduce(0, +) < Self.ghostStand {
            values.append(Self.fateFaces[rng.with(.minigame) { $0.nextInt(upperBound: Self.fateFaces.count) }])
        }
        return values
    }

    /// The outcome and total payout from CATALOG §2 (independent of `MinigameRules.settleTwentyOne`).
    func expected(player: Int, ghost: Int, bet: Int) -> (TwentyOneOutcome, Int) {
        if ghost > Self.target || player > ghost {
            return player == Self.target ? (.wonExact, bet * Self.exactMult) : (.won, bet * Self.winMult)
        }
        return player == ghost ? (.tie, bet) : (.lost, 0)
    }

    /// The settlement table (F5-102): ×2 total payout, ×3 only for a win at exactly 21, tie = the bet back, a ghost bust
    /// is a win.
    func test_UT_ENC_07_theSettlementTable() throws {
        let cases: [(Int, Int, Int, TwentyOneOutcome, Int)] = [
            (20, 19, 20, .won, 40), (21, 19, 20, .wonExact, 60), (21, 21, 20, .tie, 20), (18, 22, 20, .won, 40),
            (21, 22, 40, .wonExact, 120), (17, 18, 20, .lost, 0), (0, 23, 40, .won, 80), (19, 19, 0, .tie, 0),
            (-2, 17, 20, .lost, 0), (20, 20, 40, .tie, 40), (21, 17, 0, .wonExact, 0),
        ]
        for (player, ghost, bet, outcome, payout) in cases {
            let settled = try MinigameRules.settleTwentyOne(player: player, ghost: ghost, bet: bet, database: db)
            XCTAssertEqual(settled.outcome, outcome, "\(player) vs \(ghost)")
            XCTAssertEqual(settled.payout, payout, "\(player) vs \(ghost) bet \(bet)")
            XCTAssertEqual(expected(player: player, ghost: ghost, bet: bet).1, payout)
        }
    }

    /// The stand through the RunManager: the ghost draws from `minigame` only after the stand, the payout is paid,
    /// only the profit is earned (F5-106 E-1), outside the trigger budget; every outcome is reached.
    func test_UT_ENC_07_theStandSettlesTheGame() throws {
        var outcomes: [TwentyOneOutcome: Int] = [:]
        for seed in UInt64(0x57_2401)...UInt64(0x57_2430) {
            for (player, bet) in [(21, 20), (20, 40), (19, 20), (18, 20), (17, 40), (12, 20), (0, 20)] {
                let m0 = try drawing(seed: seed, bet: bet, gold: 100, values: player == 0 ? [] : [player])
                var copy = m0.run.rng
                let ghost = ghost(&copy)
                let (outcome, payout) = expected(player: player, ghost: ghost.reduce(0, +), bet: bet)
                var m = m0
                let events = try m.apply(.twentyOne(.stand))
                let label = "seed \(seed) player \(player) ghost \(ghost)"
                XCTAssertEqual(events, [.twentyOneSettled(player: player, ghost: ghost, outcome: outcome, payout: payout)], label)
                XCTAssertEqual(m.run.rng.state(of: .minigame), copy.state(of: .minigame), "\(label): exactly the ghost's draws")
                assertOtherStreamsUnchanged(m0.run, m.run, label)
                XCTAssertEqual(m.run.hero.gold, m0.run.hero.gold + payout, label)
                XCTAssertEqual(m.run.stats.goldEarned, m0.run.stats.goldEarned + Swift.max(0, payout - bet), "\(label): only the profit")
                XCTAssertEqual(m.run.counters, m0.run.counters, "\(label): outside the trigger budget")
                XCTAssertEqual(m.run.phase, .awaitingRoll, label)
                XCTAssertNil(m.run.pendingMinigame, label)
                outcomes[outcome, default: 0] += 1
            }
        }
        XCTAssertEqual(Set(outcomes.keys), [.won, .wonExact, .tie, .lost], "\(outcomes)")
    }

    /// A win with bet 0 offers the consolation (F5-102): 15 gold (earned) or a gear of exactly common, made only after
    /// the choice from `minigame` (F5-106 E-3) and offered in phase `reward`. A tie or loss with bet 0 ends the game.
    func test_UT_ENC_07_aWinWithBetZeroOffersGoldOrACommonGear() throws {
        var consolations = 0, endsAtZero = 0
        for seed in UInt64(0x57_2501)...UInt64(0x57_2520) {
            let m0 = try drawing(seed: seed, bet: 0, values: [20])
            var copy = m0.run.rng
            let ghost = ghost(&copy).reduce(0, +)
            var m = m0
            let events = try m.apply(.twentyOne(.stand))
            XCTAssertEqual(m.run.rng, copy, "the stand draws only the ghost; a gear waits for the choice (E-3)")
            let (outcome, _) = expected(player: 20, ghost: ghost, bet: 0)
            guard case .twentyOneSettled(_, _, let settled, 0) = events.first else { return XCTFail("\(events)") }
            XCTAssertEqual(settled, outcome)
            guard outcome == .won else {
                XCTAssertEqual(m.run.phase, .awaitingRoll)
                endsAtZero += 1
                continue
            }
            consolations += 1
            XCTAssertEqual(m.run.pendingMinigame?.stage, .consolation)
            XCTAssertEqual(m.run.hero.gold, m0.run.hero.gold)
            XCTAssertEqual(m.legalActions(), [.twentyOne(.takeGold), .twentyOne(.takeGear)])

            var gold = m
            XCTAssertEqual(try gold.apply(.twentyOne(.takeGold)), [.twentyOneConsolation(gold: Self.consolationGold)])
            XCTAssertEqual(gold.run.hero.gold, m.run.hero.gold + Self.consolationGold)
            XCTAssertEqual(gold.run.stats.goldEarned, m.run.stats.goldEarned + Self.consolationGold)
            XCTAssertEqual(gold.run.rng, m.run.rng, "the gold draws nothing")
            XCTAssertEqual(gold.run.phase, .awaitingRoll)
            XCTAssertNil(gold.run.pendingMinigame)

            var gear = m
            var reference = m.run
            let expectedGear = try GearFactory(database: db, balance: balance)
                .make(floor: reference.floor, stage: 1, &reference, rarity: .common, stream: .minigame)
            let gearEvents = try gear.apply(.twentyOne(.takeGear))
            XCTAssertEqual(gearEvents, [.rewardOffered(PendingReward(gear: expectedGear))])
            XCTAssertEqual(expectedGear.rarity, .common)
            XCTAssertEqual(gear.run.phase, .reward)
            XCTAssertNil(gear.run.pendingMinigame)
            XCTAssertEqual(gear.run.rng, reference.rng, "the gear is made after the choice, from minigame only")
            XCTAssertEqual(gear.run.hero.gold, m.run.hero.gold)
            XCTAssertEqual(gear.run.stats.goldEarned, m.run.stats.goldEarned)
            XCTAssertEqual(gear.legalActions(), [.equipGear, .discardGear])
        }
        XCTAssertGreaterThan(consolations, 0)
        XCTAssertGreaterThan(endsAtZero, 0)
    }

    // MARK: UT-ENC-08: saving and resuming

    /// Every stage of a game is saved after its step and resumes exactly, with the same legal actions and the same
    /// continuation as the run that was not saved.
    func test_UT_ENC_08_everyStageSavesAndResumes() throws {
        var stages: Set<PendingMinigame.Stage> = []
        for seed in UInt64(0x57_2601)...UInt64(0x57_2608) {
            let saver = manager("resume-\(seed)")
            var m = try preview(seed: seed) { $0.hero.gold = 100 }
            var step = 0
            var actions: [GameAction] = [.confirmMovement]
            while step < 40, let action = actions.first ?? m.legalActions().first(where: {
                if case .twentyOne(.bet) = $0 { return $0 == .twentyOne(.bet(seed % 2 == 0 ? 0 : 20)) }
                if case .twentyOne(.draw) = $0 { return (m.run.pendingMinigame?.total ?? 0) < 15 }
                return $0 != .twentyOne(.leave)
            }) {
                actions.removeAll()
                var straight = m
                let straightEvents = try straight.apply(action)
                let events = try m.apply(action, savingTo: saver)
                XCTAssertEqual(events, straightEvents)
                let (resumed, _) = try XCTUnwrap(try RunManager.resume(from: saver, database: db, balance: balance))
                XCTAssertEqual(resumed.run, m.run, "seed \(seed) step \(step)")
                XCTAssertEqual(resumed.legalActions(), m.legalActions())
                if let stage = m.run.pendingMinigame?.stage { stages.insert(stage) }
                if let next = m.legalActions().first {
                    var a = m, b = resumed
                    XCTAssertEqual(try a.apply(next), try b.apply(next), "the same continuation")
                    XCTAssertEqual(a.run, b.run)
                }
                if m.run.phase != .minigame && m.run.pendingMinigame == nil && step > 0 { break }
                step += 1
            }
        }
        XCTAssertEqual(stages, [.betting, .drawing, .consolation])
    }

    /// The saved game decodes strictly: an unknown key in `pendingMinigame` or in a draw makes the save unreadable.
    func test_UT_ENC_08_unknownKeysAreRejected() throws {
        let run = try drawing(seed: 0x57_2301, values: [5]).run
        let encoded = try JSONValue.encode(run)
        XCTAssertEqual(try encoded.decode(RunState.self), run)
        var extra = encoded
        extra["pendingMinigame"]?["ghost"] = [1, 2]
        XCTAssertThrowsError(try extra.decode(RunState.self))
        var extraDraw = encoded
        if case .array(var draws)? = extraDraw["pendingMinigame"]?["draws"] {
            draws[0]["face"] = 3
            extraDraw["pendingMinigame"]?["draws"] = .array(draws)
        }
        XCTAssertThrowsError(try extraDraw.decode(RunState.self))
    }

    /// The invariants: phase ⇔ field, the tile, the stage's shape, the drawn dice (F5-106).
    func test_UT_ENC_08_theInvariantsOfAPendingGame() throws {
        let base = try drawing(seed: 0x57_2301, values: [5]).run
        XCTAssertEqual(base.invariantViolations(), [])
        func violations(_ change: (inout RunState) -> Void) -> [String] {
            var r = base
            change(&r)
            return r.invariantViolations()
        }
        XCTAssertFalse(violations { $0.phase = .awaitingRoll }.isEmpty, "a game outside phase minigame")
        XCTAssertFalse(violations { $0.pendingMinigame = nil }.isEmpty, "phase minigame without a game")
        XCTAssertFalse(violations { $0.pendingMinigame!.tile = 6 }.isEmpty, "not on the Gokkerskrocht")
        XCTAssertFalse(violations { $0.pendingMinigame!.tile = 99 }.isEmpty, "outside the board")
        XCTAssertFalse(violations { $0.pendingMinigame!.stage = .betting }.isEmpty, "a bet and draws before betting")
        XCTAssertFalse(violations { $0.pendingMinigame!.bet = nil }.isEmpty, "drawing without a bet")
        XCTAssertFalse(violations { $0.pendingMinigame!.bet = -20 }.isEmpty, "a negative bet")
        XCTAssertFalse(violations { $0.pendingMinigame!.stage = .consolation }.isEmpty, "consolation after bet 20")
        XCTAssertFalse(violations { $0.pendingMinigame!.draws[0].die = DieIID(9999) }.isEmpty, "a die that is not in the row")
        XCTAssertEqual(violations { $0.pendingMinigame!.stage = .consolation; $0.pendingMinigame!.bet = 0 }, [])
        // A running game cannot be migrated from v2 (the field is new in v3): the frozen v2 run migrates, the same run
        // with a pending game does not, and only because of that field.
        let v2 = try SaveEnvelope.parse(try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/saves/run_v2.json",
                                                                                              withExtension: nil)))).payload
        XCTAssertNoThrow(try RunMigrations.v2ToV3.migrate(v2))
        var withGame = v2
        withGame["pendingMinigame"] = ["tile": 7, "stage": "betting", "draws": []]
        XCTAssertThrowsError(try RunMigrations.v2ToV3.migrate(withGame)) {
            XCTAssertTrue("\($0)".contains("pendingMinigame"), "\($0)")
        }
    }

    /// A crash at every write step of every game step (open, bet, leave, draw, bust, stand, consolation): on disk is
    /// exactly the step before (applied once after resuming) or after (never applied again); the gold, `goldEarned` and
    /// `minigame` change exactly once, and the run ends as the run without crashes.
    func test_UT_ENC_08_aCrashAtEveryGameStepNeverPaysOrDrawsTwice() throws {
        let writeSteps = SaveManager.WriteStep.allCases
        var crashes = 0, durable = 0, notDurable = 0
        var hit: [String: Int] = [:], kinds: [String: Int] = [:]
        for seed in UInt64(0x57_2701)...UInt64(0x57_2720) {
            let pick: (RunManager) -> GameAction? = { m in
                let legal = m.legalActions()
                if legal.contains(.twentyOne(.leave)) {
                    return seed % 5 == 0 ? .twentyOne(.leave) : .twentyOne(.bet(seed % 2 == 0 ? 0 : 20))
                }
                if legal.contains(.twentyOne(.draw)) {
                    return (m.run.pendingMinigame?.total ?? 0) < (seed % 3 == 0 ? 19 : 14) ? .twentyOne(.draw) : .twentyOne(.stand)
                }
                if legal.contains(.twentyOne(.takeGold)) {
                    return (m.run.pendingMinigame?.draws.count ?? 0) % 2 == 0 ? .twentyOne(.takeGold) : .twentyOne(.takeGear)
                }
                return nil
            }
            let start = try preview(seed: seed) { $0.hero.gold = 100 }
            var straight = start
            _ = try straight.apply(.confirmMovement)
            while let action = pick(straight) { _ = try straight.apply(action) }
            let sub = "crash-\(seed)"
            var m = start
            var action: GameAction? = .confirmMovement
            while let next = action {
                let label = "seed \(seed) \(next)"
                try m.persist(to: manager(sub))
                let onDisk = m.run
                var reference = m
                let referenceEvents = try reference.apply(next)
                let crashAt = writeSteps[crashes % writeSteps.count]
                var failing = manager(sub)
                failing.faultInjection = { if $0 == crashAt { throw CocoaError(.fileWriteUnknown) } }
                var lost = m
                XCTAssertThrowsError(try lost.apply(next, savingTo: failing), label) { XCTAssertNotNil($0 as? RunManager.SaveFailed, label) }
                XCTAssertEqual(lost.run, reference.run, "\(label): committed in memory once")
                crashes += 1
                hit["\(crashAt)", default: 0] += 1
                let kind: String = {
                    if referenceEvents.contains(where: { if case .twentyOneSettled(_, _, .bust, _) = $0 { return true }; return false }) { return "bust" }
                    if case .twentyOne(let move) = next { return "\(move)".components(separatedBy: "(").first! }
                    return "open"
                }()
                kinds[kind, default: 0] += 1
                var (resumed, _) = try XCTUnwrap(try RunManager.resume(from: manager(sub), database: db, balance: balance))
                let isBefore = resumed.run == onDisk, isAfter = resumed.run == reference.run
                XCTAssertTrue(isBefore != isAfter, "\(label) \(crashAt): exactly the step before or after is on disk")
                if isBefore {
                    notDurable += 1
                    XCTAssertEqual(try resumed.apply(next, savingTo: manager(sub)), referenceEvents, "\(label) \(crashAt): applied once now")
                } else {
                    durable += 1
                    try resumed.persist(to: manager(sub))
                }
                XCTAssertEqual(resumed.run.hero.gold, reference.run.hero.gold, "\(label) \(crashAt): gold once")
                XCTAssertEqual(resumed.run.stats.goldEarned, reference.run.stats.goldEarned, "\(label) \(crashAt)")
                XCTAssertEqual(resumed.run.rng.state(of: .minigame), reference.run.rng.state(of: .minigame), "\(label): drawn once")
                XCTAssertEqual(resumed.run, reference.run, label)
                m = resumed
                action = pick(m)
            }
            XCTAssertEqual(m.run, straight.run, "seed \(seed): the run ends as the run without crashes")
        }
        print("TWENTYONE-CRASH: \(crashes) crashes, durable \(durable), not durable \(notDurable); write steps \(hit.sorted { $0.key < $1.key }); steps \(kinds.sorted { $0.key < $1.key })")
        XCTAssertEqual(Set(hit.keys).count, writeSteps.count, "every write step")
        XCTAssertGreaterThan(durable, 0)
        XCTAssertGreaterThan(notDurable, 0)
        XCTAssertEqual(Set(kinds.keys), ["open", "bet", "leave", "draw", "bust", "stand", "takeGold", "takeGear"], "\(kinds)")
    }
}
