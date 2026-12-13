import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.4-7: the rewards in whole runs (integration and regression, F5-49). Whole runs from `beginRun` to the
/// end of the run (since step 5.9 the boss fight's victory or defeat, or an earlier defeat), with several choice policies, audited after every step: who draws from which stream, where
/// gold comes from, the trigger budget per floor (EX-04 partly, F5-44), straight against saved and resumed play, and
/// RNG reproducibility and stream independence (F5-38, F5-49). Everything is written in temporary directories only.
final class RewardIntegrationTests: XCTestCase {
    var dir: URL!
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))
    var db: ContentDatabase { Self.world.db }
    var balance: BalanceConfig { Self.world.balance }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-reward-int-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func manager(_ sub: String = "saves") -> SaveManager {
        SaveManager(directory: dir.appendingPathComponent(sub), appVersion: "test", clock: { SaveFixtures.savedAt })
    }

    func json(_ run: RunState) throws -> String { try JSONValue.encode(run).canonicalString() }

    /// How a bot chooses among the legal actions.
    enum Policy: CaseIterable {
        /// Always the first legal action (equip, then the first die option that can be placed).
        case first
        /// Declines every reward choice (discard, skip), every tile choice (`skipChoice`, F5-19) and every shop (leaves at
        /// once, step 5.5-6); the first legal action otherwise.
        case decline
        /// A fixed spread over the legal actions, from the step number.
        case mixed

        func pick(_ legal: [GameAction], step: Int) -> GameAction? {
            guard !legal.isEmpty else { return nil }
            switch self {
            case .first: return legal[0]
            case .decline:
                if legal.contains(.discardGear) { return .discardGear }
                if legal.contains(.skipDie) { return .skipDie }
                if legal.contains(.skipChoice) { return .skipChoice }
                if legal.contains(.leaveShop) { return .leaveShop }
                return legal[0]
            case .mixed: return legal[(step &* 7 &+ step / 3) % legal.count]
            }
        }
    }

    func newRun(seed: UInt64, goldDie: Bool = false, shiftRewards: Int = 0) throws -> RunManager {
        var run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        if goldDie {
            let i = try XCTUnwrap(run.hero.dice.firstIndex { $0.location.area == .row })
            run.hero.dice[i].defID = "die.gold"   // the onKill gold die (EX-04, F5-44)
        }
        if shiftRewards > 0 { run.rng.with(.rewards) { rng in for _ in 0..<shiftRewards { _ = rng.next() } } }
        return try RunManager(run: run, database: db, balance: balance)
    }

    /// What a whole run did, for the audits.
    struct Played {
        var events: [RunEvent] = []
        var actions: [GameAction] = []
        var run: RunState
        var wonNormalFights = 0
        var gearOffers = 0
        var dieOffers = 0
        var choices: [String: Int] = [:]
        var triggerGold = 0
        var combatGold = 0
        var newFloors = 0
        var otherGold = 0
        var blessingDraws = 0
        /// Gold spent in phase `shop` (step 5.5-6), and the shop steps by kind.
        var spentGold = 0
        /// Step 5.6-6: the stolen gold that won Thief fights gave back (neither earned nor spent).
        var returnedGold = 0
        var shopSteps: [String: Int] = [:]
        /// Step 5.6-5: the events drawn and the event choices made.
        var eventsStarted = 0
        var eventChoices = 0
    }

    /// The gold a step spent: the prices of its shop events (step 5.5-6, F5-60..F5-62).
    static func spent(_ events: [RunEvent]) -> Int {
        events.compactMap { e -> Int? in
            switch e {
            case .diePurchased(_, _, let price), .potionPurchased(let price), .engravingPurchased(_, _, let price),
                 .shopRerolled(let price, _): return price
            case .gearPurchased(_, _, _, let price): return price
            default: return nil
            }
        }.reduce(0, +)
    }

    /// Plays a whole run with `policy` and audits every step (F5-32, F5-35, F5-38, F5-43, F5-44, F5-49):
    /// - `finishCombat` draws from `rewards` only for a won `normal` or `shadow` fight or a won duel (step 5.8) and changes
    ///   no other stream; the only other
    ///   step that draws from `rewards` is a Zegenschrijn offer (F5-18);
    /// - a reward choice draws from no stream and changes no gold;
    /// - gold: every gold gain is counted in `goldEarned` and is trigger gold, combat gold, or the gold of de Poort or the
    ///   Smeltkroes (5.3) or event gold (step 5.6-5); gold is spent only in phase `shop`, by the prices of the shop events,
    ///   and in phase `event`, by the option's cost or the Thief (`EventGold`, computed from the content); a won Thief
    ///   fight gives the stolen gold back at `finishCombat`, neither earned nor spent, and its bonus is event gold
    ///   (step 5.6-6); spent gold is never counted in `goldEarned` (step 5.5-6, F5-64); combat gold is outside the
    ///   trigger budget; trigger gold stays
    ///   ≤ the cap per floor and the budget is 0 after a new floor;
    /// - step 5.6-5: an event choice draws from `events` only; another step draws from `events` only when it starts an
    ///   event (F5-78 E3, F5-88);
    /// - a shop step draws nothing, except the Peddler's reroll, which draws from `shop` only (F5-62);
    /// - phase `reward` ⇔ `pendingReward`, and the run is valid after every step (the RunManager checks that too).
    func play(_ m: inout RunManager, _ policy: Policy, saving: SaveManager? = nil, maxSteps: Int = 4000) throws -> Played {
        let cap = balance.economy.goldFromTriggersPerFloor
        var p = Played(run: m.run)
        var step = 0
        while step < maxSteps, let action = policy.pick(m.legalActions(), step: step) {
            let before = m.run
            let encounter = before.combat?.encounter
            let outcome: CombatOutcome? = { if case .ended(let o) = before.combat?.cursor { return o }; return nil }()
            let events = try saving.map { try m.apply(action, savingTo: $0) } ?? m.apply(action)
            let after = m.run
            let rewardsChanged = after.rng.state(of: .rewards) != before.rng.state(of: .rewards)
            let othersChanged = RNGStream.allCases.filter { $0 != .rewards }
                .contains { after.rng.state(of: $0) != before.rng.state(of: $0) }
            let combatGold = events.compactMap { if case .combatGold(let g) = $0 { return g }; return nil }.reduce(0, +)
            let eventGold = EventGold(action, before: before, database: db)
            // Step 5.7 block 2 (F5-106 E-1): the bet is spent, the bet that comes back is returned, the profit is earned.
            let crypt = TwentyOneGold(action, before: before, events: events, database: db)
            let eventStarted = events.contains { if case .eventStarted = $0 { return true }; return false }
            let newFloor = events.contains { if case .newFloor = $0 { return true }; return false }

            switch action {
            case .finishCombat:
                // Step 5.8 (F5-121): a won shadow fight is rewarded like a normal one (shadow gold, S-4); a won duel
                // draws its streak reward from `rewards` without combat gold (S-6).
                let rewarded = outcome == .victory && (encounter == .normal || encounter == .shadow)
                let duelWon = outcome == .victory && encounter == .duel
                XCTAssertEqual(combatGold > 0, rewarded, "step \(step): only a won normal or shadow fight is rewarded")
                XCTAssertEqual(rewardsChanged, rewarded || duelWon, "step \(step): rewards draws only for the reward")
                XCTAssertFalse(othersChanged, "step \(step): finishCombat draws from no other stream")
                if rewarded {
                    if encounter == .normal { p.wonNormalFights += 1 }
                    // Fase 6 (F6-8, with the user's permission): a won group fight of 2 or 3 enemies gives the normal gold
                    // × `scaling.group.goldMult`.
                    let enemies = before.combat?.enemyCount ?? 1
                    let gold = encounter == .shadow
                        ? try RewardRules.shadowCombatGold(floor: before.floor, stage: 1, balance: balance)
                        : enemies > 1
                        ? try RewardRules.combatGold(floor: before.floor, stage: 1,
                                                     multiplier: GroupRules.goldMult(size: enemies, balance: balance), balance: balance)
                        : try RewardRules.normalCombatGold(floor: before.floor, stage: 1, balance: balance)
                    XCTAssertEqual(combatGold, gold)
                    // Combat gold is not trigger gold. Since issue #54 (F5-136) a won fight that goes on fires
                    // `onCombatWon` (Raaf) in this step: only that gold counts in the trigger budget.
                    let wonGold = events.compactMap { event -> Int? in
                        guard case .runEffect(let log) = event, log.trigger == "onCombatWon", log.effect == "gainGold",
                              let amount = log.detail.split(separator: " ").first.flatMap({ Int($0.dropFirst()) }) else { return nil }
                        return amount
                    }.reduce(0, +)
                    XCTAssertEqual(after.counters.resources.goldFromTriggersThisFloor,
                                   before.counters.resources.goldFromTriggersThisFloor + wonGold, "combat gold is not trigger gold")
                }
            case .equipGear, .discardGear, .takeDie, .skipDie:
                XCTAssertEqual(after.rng, before.rng, "step \(step): a reward choice draws nothing")
                XCTAssertEqual(after.hero.gold, before.hero.gold)
                p.choices["\(action)".components(separatedBy: "(").first!, default: 0] += 1
            case .resolveEvent:
                XCTAssertEqual(before.phase, .event, "step \(step)")
                for stream in RNGStream.allCases where stream != .events {
                    XCTAssertEqual(after.rng.state(of: stream), before.rng.state(of: stream), "step \(step): \(action) draws no \(stream)")
                }
                XCTAssertEqual(combatGold, 0)
                p.eventChoices += 1
            case .buyDie, .buyGear, .buyPotion, .buyEngraving, .rerollShop, .leaveShop:
                XCTAssertEqual(before.phase, .shop, "step \(step)")
                if action == .rerollShop {
                    XCTAssertNotEqual(after.rng.state(of: .shop), before.rng.state(of: .shop), "step \(step): a reroll draws from shop")
                } else {
                    XCTAssertEqual(after.rng, before.rng, "step \(step): \(action) draws nothing")
                }
                for stream in RNGStream.allCases where stream != .shop {
                    XCTAssertEqual(after.rng.state(of: stream), before.rng.state(of: stream), "step \(step): \(action) draws no \(stream)")
                }
                p.shopSteps["\(action)".components(separatedBy: "(").first!, default: 0] += 1
            default:
                // The only other user of `rewards` is the Zegenschrijn's blessing draw (F5-18), when it offers a choice.
                let blessingOffer = events.contains { if case .choiceOffered(let c) = $0 { return c.kind == .blessing }; return false }
                XCTAssertEqual(rewardsChanged, blessingOffer && rewardsChanged,
                               "step \(step): \(action) draws from rewards only for a Zegenschrijn offer")
                if blessingOffer { p.blessingDraws += 1 }
                XCTAssertEqual(combatGold, 0)
            }
            if action.isEventChoice == false {
                XCTAssertEqual(after.rng.state(of: .events) != before.rng.state(of: .events), eventStarted,
                               "step \(step): \(action) draws from events only when it starts an event")
            }
            if eventStarted { p.eventsStarted += 1 }
            // Since step 5.7 the Fortuinrad offers gear and dice too (F5-101); those are no combat drops, so they do not
            // count against the drop chances below. Neither do the drops of a won shadow fight (own chances,
            // `drops.shadowGearChance`) or a duel's streak reward: the chances below are those of a normal fight, so only
            // its offers count (F5-144: with the weaker Schaduwwacht of O-23 these runs win more shadow fights).
            let fortuneWheel = events.contains { if case .fortuneWheel = $0 { return true }; return false }
            let normalWin: Bool = { if case .finishCombat = action { return outcome == .victory && encounter == .normal }; return false }()
            for e in events where !fortuneWheel && normalWin {
                if case .rewardOffered(let r) = e {
                    if r.gear != nil { p.gearOffers += 1 }
                    if r.dieOptions != nil { p.dieOffers += 1 }
                }
            }

            // Gold: every gain is earned; gold is spent only in phase `shop` (step 5.5-6) and not counted as earned;
            // trigger gold is what the budget counted.
            let shopSpent = Self.spent(events)
            if before.phase != .shop { XCTAssertEqual(shopSpent, 0, "step \(step): shop gold is spent only in a shop") }
            if before.phase != .event && encounter != .thief {
                XCTAssertEqual(eventGold, EventGold(), "step \(step): event gold only in an event or a Thief fight")
            }
            if before.phase != .minigame { XCTAssertEqual(crypt, TwentyOneGold(), "step \(step): Eenentwintig gold only in a game") }
            let spent = shopSpent + eventGold.spent + crypt.spent
            let returned = eventGold.returned + crypt.returned
            XCTAssertGreaterThanOrEqual(spent, 0)
            p.spentGold += spent
            p.returnedGold += returned
            XCTAssertEqual(after.hero.gold - before.hero.gold + spent - returned,
                           after.stats.goldEarned - before.stats.goldEarned, "step \(step)")
            let budgetBefore = newFloor ? 0 : before.counters.resources.goldFromTriggersThisFloor
            let trigger = after.counters.resources.goldFromTriggersThisFloor - budgetBefore
            XCTAssertGreaterThanOrEqual(trigger, 0, "step \(step)")
            // The other gold of 5.3: landing on de Poort (`gateGold`) and melting at the Smeltkroes (`dieMelted`); since
            // step 5.7 passing a beacon (`beaconGold`, F5-100) and the gold of the Fortuinrad (F5-101), and since block 2
            // the profit and the consolation gold of Eenentwintig (F5-106 E-1). All outside the trigger budget and earned.
            let otherGold = events.compactMap { e -> Int? in
                switch e {
                case .gateGold(let g): return g
                case .dieMelted(_, let g): return g
                case .beaconGold(_, let g): return g
                case .fortuneWheel(_, .gold(let g)): return g
                default: return nil
                }
            }.reduce(0, +) + eventGold.earned + crypt.earned
            XCTAssertEqual(after.hero.gold - before.hero.gold, trigger + combatGold + otherGold - spent + returned,
                           "step \(step): gold = trigger + combat + Poort/Smeltkroes/beacon/Fortuinrad/event/Eenentwintig gold − shop, event and bet costs + returned")
            p.otherGold += otherGold
            XCTAssertLessThanOrEqual(after.counters.resources.goldFromTriggersThisFloor, cap, "step \(step): ≤ \(cap) per floor")
            if newFloor {
                p.newFloors += 1
                XCTAssertEqual(trigger, after.counters.resources.goldFromTriggersThisFloor)
            }
            p.triggerGold += trigger
            p.combatGold += combatGold

            XCTAssertEqual(after.phase == .reward, after.pendingReward != nil, "step \(step)")
            XCTAssertEqual(after.phase == .shop, after.pendingShop != nil, "step \(step)")
            XCTAssertEqual(after.phase == .event, after.pendingEvent != nil, "step \(step)")
            XCTAssertEqual(after.invariantViolations() + after.contentViolations(database: db, balance: balance), [])
            p.events += events
            p.actions.append(action)
            step += 1
        }
        XCTAssertLessThan(step, maxSteps, "the run ends")
        XCTAssertEqual(m.legalActions(), [], "a run ends with the boss fight or an earlier defeat (step 5.9)")
        XCTAssertTrue(m.run.isEnded, "step 5.9: no legal action only at the end of the run")
        p.run = m.run
        return p
    }

    // MARK: Whole runs (F5-49)

    /// Whole runs with every policy over twelve seeds: every step passes the audit; the runs end in the boss fight
    /// (victory or defeat, step 5.9) or with an earlier defeat; rewards were offered and every choice was made.
    func test_INT_RWD_01_wholeRunsPassTheAuditAfterEveryStep() throws {
        var total = Played(run: try newRun(seed: 1).run)
        var lastPoort = 0   // runs that reached the boss fight (step 5.9)
        for policy in Policy.allCases {
            for seed in UInt64(0x54_7001)...UInt64(0x54_700C) {
                var m = try newRun(seed: seed)
                let p = try play(&m, policy)
                // Step 5.9: a run that cleared every floor fought the boss; a victory only there.
                if p.run.stats.floorsCleared == balance.structure.floorsPerStage {
                    XCTAssertEqual(p.run.floor, balance.structure.floorsPerStage)
                    XCTAssertTrue(p.run.phase == .victory || p.run.phase == .defeat, "\(policy) seed \(seed)")
                    lastPoort += 1
                } else {
                    XCTAssertEqual(p.run.phase, .defeat, "\(policy) seed \(seed)")
                }
                XCTAssertNil(p.run.pendingReward)
                XCTAssertEqual(p.run.stats.goldEarned, p.triggerGold + p.combatGold + p.otherGold, "\(policy) seed \(seed)")
                total.wonNormalFights += p.wonNormalFights
                total.gearOffers += p.gearOffers
                total.dieOffers += p.dieOffers
                total.choices.merge(p.choices, uniquingKeysWith: +)
                total.shopSteps.merge(p.shopSteps, uniquingKeysWith: +)
                total.spentGold += p.spentGold
                XCTAssertEqual(p.run.stats.goldEarned - p.spentGold + p.returnedGold, p.run.hero.gold - (try newRun(seed: seed).run.hero.gold),
                               "\(policy) seed \(seed): gold = start + earned − spent")
                if policy == .decline {
                    XCTAssertEqual(p.choices["equipGear"] ?? 0, 0)
                    XCTAssertEqual(p.choices["takeDie"] ?? 0, 0)
                    XCTAssertEqual(p.run.hero.dice.map(\.defID), try newRun(seed: seed).run.hero.dice.map(\.defID),
                                   "declining keeps the starting dice")
                }
            }
        }
        print("INT-RWD-01: 36 runs, \(lastPoort) reached the boss; \(total.wonNormalFights) won normal fights, "
              + "\(total.gearOffers) gear and \(total.dieOffers) die offers; choices \(total.choices.sorted { $0.key < $1.key }); "
              + "shop steps \(total.shopSteps.sorted { $0.key < $1.key }), \(total.spentGold) gold spent")
        // Since step 5.5-6 the runs visit shops: the audit saw purchases and leaving (spending only in phase `shop`).
        XCTAssertGreaterThan(total.spentGold, 0)
        for step in ["buyGear", "leaveShop"] { XCTAssertGreaterThan(total.shopSteps[step] ?? 0, 0, "\(step) was audited") }
        XCTAssertGreaterThan(lastPoort, 0)
        XCTAssertGreaterThan(total.wonNormalFights, 100)
        for choice in ["equipGear", "discardGear", "takeDie", "skipDie"] {
            XCTAssertGreaterThan(total.choices[choice] ?? 0, 0, "\(choice) was made")
        }
        // Drops in the run follow the chances (F5-38; the exact χ² is UT-RWD-03): within 4 σ.
        for (count, chance) in [(total.gearOffers, balance.drops.normalGearChance), (total.dieOffers, balance.drops.normalDieChance)] {
            let n = Double(total.wonNormalFights)
            let sigma = (n * chance * (1 - chance)).squareRoot()
            XCTAssertLessThanOrEqual(abs(Double(count) - n * chance), 4 * sigma, "\(count) of \(total.wonNormalFights) at \(chance)")
        }
    }

    // MARK: EX-04 (partly, F5-44) in whole runs

    /// The Gouden Steen in the Slagrij over whole runs: trigger gold stays ≤ 60 on every floor and after every step,
    /// the budget is 0 after every new floor, combat gold is outside the budget but in `goldEarned`. Trigger gold and
    /// combat gold both occurred.
    func test_EX_04_theTriggerGoldBudgetHoldsOverWholeRuns() throws {
        var triggerGold = 0, combatGold = 0, newFloors = 0
        for seed in UInt64(0x54_7101)...UInt64(0x54_7108) {
            var m = try newRun(seed: seed, goldDie: true)
            let p = try play(&m, .first)
            XCTAssertEqual(p.run.stats.goldEarned, p.triggerGold + p.combatGold + p.otherGold)
            triggerGold += p.triggerGold
            combatGold += p.combatGold
            newFloors += p.newFloors
        }
        print("EX-04: trigger gold \(triggerGold), combat gold \(combatGold), \(newFloors) new floors")
        XCTAssertGreaterThan(triggerGold, 0, "the Gouden Steen earned gold")
        XCTAssertGreaterThan(combatGold, 0)
        XCTAssertGreaterThan(newFloors, 8, "the budget was reset on new floors")
    }

    /// A full budget does not hold back combat gold: with the budget at the cap, a won normal fight still grants the
    /// whole combat gold, and the next floor starts at 0 again.
    func test_EX_04_aFullBudgetDoesNotTouchCombatGold() throws {
        let cap = balance.economy.goldFromTriggersPerFloor
        var checked = 0
        for seed in UInt64(0x54_7201)...UInt64(0x54_7230) where checked < 3 {
            var m = try newRun(seed: seed, goldDie: true)
            var step = 0
            while let action = m.legalActions().first, step < 4000 {
                if action == .finishCombat, case .ended(.victory) = m.run.combat?.cursor, m.run.combat?.encounter == .normal {
                    var r = m.run
                    r.counters.resources.goldFromTriggersThisFloor = cap
                    m = try RunManager(run: r, database: db, balance: balance)
                    let gold = r.hero.gold, earned = r.stats.goldEarned
                    _ = try m.apply(.finishCombat)
                    let combat = try RewardRules.normalCombatGold(floor: r.floor, stage: 1, balance: balance)
                    XCTAssertEqual(m.run.hero.gold, gold + combat)
                    XCTAssertEqual(m.run.stats.goldEarned, earned + combat)
                    XCTAssertEqual(m.run.counters.resources.goldFromTriggersThisFloor, cap)
                    checked += 1
                    // The rest of the run keeps the budget at the cap or below and resets it on a new floor.
                    var rest = m
                    _ = try play(&rest, .first)
                    break
                }
                _ = try m.apply(action)
                step += 1
            }
        }
        XCTAssertEqual(checked, 3)
    }

    // MARK: Straight against saved and resumed (F5-43, F5-49)

    /// Every policy, saved and resumed (fresh SaveManager, freshly loaded content and balance) after every step, gives
    /// the same events and the byte-identical run as playing straight through; loading never draws or rewards again.
    func test_INT_RWD_02_straightEqualsSavedAndResumedAfterEveryStep() throws {
        var rewardSteps = 0
        // Freshly loaded content and balance (not the shared instances of this class), loaded once for the test.
        let freshDB = try PackLoader.load(profile: .expanded).database, freshBalance = try BalanceConfig.load(profile: .expanded)
        for policy in Policy.allCases {
            for seed in [UInt64(0x54_7301), 0x54_7302] {
                var straightManager = try newRun(seed: seed)
                let straight = try play(&straightManager, policy)

                var m = try newRun(seed: seed)
                var events: [RunEvent] = []
                var step = 0
                while let action = policy.pick(m.legalActions(), step: step) {
                    XCTAssertEqual(action, straight.actions[step], "\(policy) seed \(seed) step \(step)")
                    events += try m.apply(action, savingTo: manager())
                    let (resumed, notes) = try XCTUnwrap(try RunManager.resume(
                        from: SaveManager(directory: dir.appendingPathComponent("saves"), appVersion: "test"),
                        database: freshDB, balance: freshBalance))
                    XCTAssertEqual(notes, [])
                    XCTAssertEqual(try json(resumed.run), try json(m.run), "\(policy) seed \(seed) step \(step)")
                    XCTAssertEqual(resumed.legalActions(), m.legalActions())
                    if m.run.phase == .reward { rewardSteps += 1 }
                    m = resumed
                    step += 1
                }
                XCTAssertEqual(events, straight.events, "\(policy) seed \(seed)")
                XCTAssertEqual(try json(m.run), try json(straight.run), "\(policy) seed \(seed)")
            }
        }
        print("INT-RWD-02: \(rewardSteps) saves in phase reward")
        XCTAssertGreaterThan(rewardSteps, 0, "the runs were saved and resumed in phase reward")
    }

    /// A crash during the save of every reward step of a whole run (`finishCombat` with a reward and every choice),
    /// rotating over the write steps: the run resumes from disk, repeats only the unsaved step, and ends exactly as the
    /// straight run. No reward is drawn twice and no choice is applied twice.
    func test_INT_RWD_03_aCrashAtEveryRewardStepResumesToTheStraightRun() throws {
        let policy = Policy.mixed
        let writeSteps = SaveManager.WriteStep.allCases
        var crashes = 0, steps = 0, runs = 0
        var hit: [String: Int] = [:]
        for seed in UInt64(0x54_7401)..<UInt64(0x54_7401 + 20) where crashes < 3 * writeSteps.count {
            var straightManager = try newRun(seed: seed)
            let straight = try play(&straightManager, policy)
            let sub = "crash-\(seed)"
            var m = try newRun(seed: seed)
            try m.persist(to: manager(sub))
            var step = 0
            while let action = policy.pick(m.legalActions(), step: step) {
                let rewardStep = m.run.phase == .reward
                    || (action == .finishCombat && m.run.combat?.encounter == .normal && m.run.combat?.cursor == .ended(.victory))
                if rewardStep {
                    var failing = manager(sub)
                    let crashAt = writeSteps[crashes % writeSteps.count]
                    failing.faultInjection = { if $0 == crashAt { throw CocoaError(.fileWriteUnknown) } }
                    var lost = m
                    XCTAssertThrowsError(try lost.apply(action, savingTo: failing)) { XCTAssertNotNil($0 as? RunManager.SaveFailed) }
                    crashes += 1
                    hit["\(crashAt)", default: 0] += 1
                    // The process "dies": what is on disk is the step before or after, never in between.
                    var (resumed, _) = try XCTUnwrap(try RunManager.resume(from: manager(sub), database: db, balance: balance))
                    if resumed.run == m.run {
                        _ = try resumed.apply(action, savingTo: manager(sub))   // the unsaved step is repeated once
                    } else {
                        try resumed.persist(to: manager(sub))
                    }
                    XCTAssertEqual(resumed.run, lost.run, "seed \(seed) step \(step) \(action) \(crashAt)")
                    XCTAssertFalse(resumed.legalActions().contains(action), "seed \(seed) step \(step) \(action): not offered again")
                    m = resumed
                } else {
                    _ = try m.apply(action, savingTo: manager(sub))
                }
                step += 1
            }
            XCTAssertEqual(try json(m.run), try json(straight.run), "seed \(seed)")
            steps += step
            runs += 1
        }
        print("INT-RWD-03: \(crashes) crashes at reward steps in \(runs) runs (\(steps) steps); per write step \(hit.sorted { $0.key < $1.key })")
        XCTAssertGreaterThanOrEqual(crashes, 3 * writeSteps.count)
        XCTAssertEqual(hit.count, writeSteps.count, "every write step was hit")
    }

    // MARK: RNG reproducibility and stream independence (F5-38, F5-49)

    /// The same seed and policy give byte-identical runs and events; other seeds give other runs.
    func test_INT_RWD_04_sameSeedSameRunOtherSeedOtherRun() throws {
        for policy in Policy.allCases {
            var a = try newRun(seed: 0x54_7501), b = try newRun(seed: 0x54_7501), c = try newRun(seed: 0x54_7502)
            let pa = try play(&a, policy), pb = try play(&b, policy), pc = try play(&c, policy)
            XCTAssertEqual(pa.events, pb.events, "\(policy)")
            XCTAssertEqual(try json(pa.run), try json(pb.run), "\(policy)")
            XCTAssertNotEqual(try json(pa.run), try json(pc.run), "\(policy)")
        }
    }

    /// Stream independence: shifting only the stream `rewards` before the run changes the drops (and the blessings a
    /// Zegenschrijn offers, F5-18), but with every reward and tile choice declined the rest of the run is exactly the
    /// same: the same board, moves, fights and gold (the gold is computed, not drawn), and every other stream ends in
    /// the same state. A reward never feeds another stream.
    func test_INT_RWD_05_theRewardsStreamFeedsNoOtherStream() throws {
        func withoutRewardEvents(_ events: [RunEvent]) -> [RunEvent] {
            events.filter {
                switch $0 {
                case .rewardOffered, .gearDiscarded, .dieSkipped: return false
                case .choiceOffered(let c): return c.kind != .blessing   // the Zegenschrijn also draws from rewards (F5-18)
                default: return true
                }
            }
        }
        var differentDrops = 0
        for seed in [UInt64(0x54_7601), 0x54_7602, 0x54_7603] {
            var a = try newRun(seed: seed), b = try newRun(seed: seed, shiftRewards: 1000)
            let pa = try play(&a, .decline), pb = try play(&b, .decline)
            XCTAssertEqual(withoutRewardEvents(pa.events), withoutRewardEvents(pb.events), "seed \(seed)")
            if pa.events != pb.events { differentDrops += 1 }
            for stream in RNGStream.allCases where stream != .rewards {
                XCTAssertEqual(pa.run.rng.state(of: stream), pb.run.rng.state(of: stream), "\(stream), seed \(seed)")
            }
            var ra = pa.run, rb = pb.run
            ra.rng.with(.rewards) { $0 = pb.run.rng.state(of: .rewards) }
            XCTAssertEqual(try json(ra), try json(rb), "seed \(seed): only the rewards stream differs")
            XCTAssertEqual(pa.run.hero.gold, pb.run.hero.gold)
        }
        XCTAssertGreaterThan(differentDrops, 0, "the shift really changed the drops")
    }
}
