import Foundation
import XCTest
@testable import CinderCore
@testable import CinderSession

/// UT-SES-06 (P2-2, F5-107 S-1 B): every action and every event has a stable text key with an NL and an EN text.
/// The mapping itself is an exhaustive switch (a new action or event does not compile without a key); these tests check
/// the texts: complete in both languages, the same placeholders, and every line of real runs renders fully.
final class SessionTextTests: SessionTestCase, @unchecked Sendable {

    @MainActor
    func test_UT_SES_06_everyKeyHasADutchAndAnEnglishTextWithTheSamePlaceholders() async throws {
        let w = try world()
        let keys = Set(TextKey.allCases.map(\.rawValue))
        XCTAssertEqual(keys.count, TextKey.allCases.count, "no key twice")
        for language in Language.allCases {
            let table = try XCTUnwrap(w.texts.tables[language], "\(language)")
            XCTAssertEqual(Set(table.keys), keys, "\(language): exactly the keys of TextKey, no more and no fewer")
            for key in TextKey.allCases {
                let text = try XCTUnwrap(w.texts.template(key, language))
                XCTAssertFalse(text.trimmingCharacters(in: .whitespaces).isEmpty, "\(language) \(key.rawValue)")
            }
        }
        for key in TextKey.allCases {
            XCTAssertEqual(SessionTexts.placeholders(try XCTUnwrap(w.texts.template(key, .nl))),
                           SessionTexts.placeholders(try XCTUnwrap(w.texts.template(key, .en))), key.rawValue)
        }
        // A value key is used inside other lines and has no placeholders itself.
        for key in TextKey.allCases where key.rawValue.hasPrefix("value.") {
            XCTAssertEqual(SessionTexts.placeholders(try XCTUnwrap(w.texts.template(key, .nl))), [], key.rawValue)
        }
    }

    @MainActor
    func test_UT_SES_06_everyLineOfRealRunsAndEveryActionRendersFully() async throws {
        let w = try world()
        var lines: [SessionLine] = []
        var sessions: [GameSession] = []

        // Every action kind, built directly (the payload values do not matter for the text).
        let die = DieIID(1)
        let actions: [GameAction] = [
            .beginRun, .rollMovement, .confirmMovement, .choose(index: 0), .skipChoice, .engrave(die: die, face: 0),
            .rearrange(die: die, faceA: 0, faceB: 5), .melt(die: die), .combatStep, .combatDecide(option: "drink"),
            .combatDecide(option: "skip"), .finishCombat, .equipGear, .discardGear, .takeDie(index: 1), .skipDie,
            .buyDie(index: 0), .buyGear(index: 1), .buyPotion, .buyEngraving(die: die, face: 2), .rerollShop, .leaveShop,
            .resolveEvent(.option(0)), .resolveEvent(.upgradeGear(slot: "weapon")), .resolveEvent(.reshape(die: die, faceA: 1, faceB: 2)),
            .resolveEvent(.engrave(die: die, face: 3)), .resolveEvent(.skipEngraving(die: die)), .twentyOne(.bet(20)),
            .twentyOne(.leave), .twentyOne(.draw), .twentyOne(.stand), .twentyOne(.takeGold), .twentyOne(.takeGear)]
        lines += actions.map(SessionLines.line(for:))
        // Run events that the runs below may not reach.
        let events: [RunEvent] = [
            .movement(.passed(index: 1)), .movement(.completedFloor(1)), .movement(.landed(index: 2)),
            .movement(.stoppedAtFinalGate(droppedSteps: 3)), .combatFinished(.victory), .combatFinished(.defeat),
            .combatFinished(.fled), .gearDiscarded("gear.dagger"), .thiefRepaid(stolenGold: 10, winBonus: 20),
            .fortuneWheel(face: 1, outcome: .gold(15)), .fortuneWheel(face: 2, outcome: .potionCharges(1)),
            .fortuneWheel(face: 3, outcome: .gear(.uncommon)), .fortuneWheel(face: 5, outcome: .die),
            .fortuneWheel(face: 4, outcome: .blessings(2)), .twentyOneStarted(tile: 4), .twentyOneBet(20), .twentyOneLeft,
            .twentyOneDrawn(TwentyOneDraw(die: die, value: 6), total: 6),
            .twentyOneSettled(player: 21, ghost: [6, 6, 5], outcome: .wonExact, payout: 60),
            .twentyOneSettled(player: 23, ghost: [], outcome: .bust, payout: 0), .twentyOneConsolation(gold: 15),
            .combat(.suppressed(trigger: "onKill")), .combat(.decided(kind: .potion, option: "drink")),
            .combat(.decision(point: DecisionPoint(kind: .potion, options: ["drink", "skip"]))),
            .combat(.potion(healed: 12, chargesLeft: 1)), .combat(.combatEnded(outcome: .victory)),
            .combat(.shieldExpired(side: .enemy, amount: 3)), .combat(.bossPhase(from: 1, to: 2, addedDice: [], addedModifiers: [])),
            .beaconsBuilt(roll: [3, 4], placed: [5, 6, 7]), .beaconGold(tile: 5, gold: 2),
            .curseApplied(modifier: "modifier.curse_slow", floorsLeft: 2), .cursesCountedDown(remaining: []),
            .dieMelted(die: die, gold: 6), .potionPurchased(price: 25),
            // Since step 5.8 the seeded runs below no longer reach a Smeltkroes rearrangement.
            .dieRearranged(die: die, faceA: 0, faceB: 5),
            // Step 5.9: the boss transition and the end of a run (a seeded run may end before the last Poort).
            .finalGatePassed(potionCharges: 1, healed: 12),
            .runEnded(RunEnding(outcome: .abandoned, settlement: RunSettlement(floorsReached: 3, bossDefeated: false, embers: 15,
                                                                               shards: 0, pendingEmbers: 15, pendingShards: 0),
                                score: 230)),
            .combat(.statusTick(tick: StatusTick(side: .enemy, status: "scorch", stacks: 2, damage: 4, absorbed: 1, hpLeft: 30)))]
        lines += events.map(SessionLines.line(for:))

        // Every action and event of whole runs. F5-138 added 0x5E5_060B (a skipped choice and a skipped die) and 0x5E5_060C
        // (a bought gear piece): HP 48/54 and the larger blessing pool of F5-134/F5-136 changed the runs. No seed replaced.
        var runEvents = 0
        for seed in [UInt64(0x5E5_0601), 0x5E5_0602, 0x5E5_0603, 0x5E5_060B, 0x5E5_060C] {
            for policy in SessionPolicy.allCases {
                let s = session(w, saves("s-\(seed)-\(policy)"))
                try s.startNewRun(seed: RunSeed(seed), runID: Self.runID)
                for step in 0..<300 {
                    guard let action = policy.pick(s.legalActions, step: step) else { break }
                    lines += s.legalActions.map(s.line(for:))
                    let before = s.player.log.count
                    s.perform(action)
                    for item in s.player.log.dropFirst(before) {
                        switch item.event {
                        case .run(let e): lines += s.lines(for: e)
                        case .combat(let e): lines.append(SessionLines.line(for: e))
                        }
                        runEvents += 1
                    }
                }
                sessions.append(s)
            }
        }
        XCTAssertGreaterThan(runEvents, 1000)

        let s = try XCTUnwrap(sessions.first)
        for line in lines {
            for language in Language.allCases {
                let template = try XCTUnwrap(w.texts.template(line.key, language), line.key.rawValue)
                XCTAssertEqual(Set(line.args.keys), SessionTexts.placeholders(template), "\(language) \(line.key.rawValue)")
                let text = s.text(line, language)
                XCTAssertFalse(text.contains("{"), "\(language): \(text)")
                XCTAssertFalse(text.contains("value."), "\(language): \(text)")
                XCTAssertFalse(text.isEmpty)
            }
        }
        let used = Set(lines.map(\.key))
        let lineKeys = TextKey.allCases.filter { !$0.rawValue.hasPrefix("value.") }
        XCTAssertEqual(lineKeys.filter { !used.contains($0) }, [], "every line key was rendered at least once")
    }

    @MainActor
    func test_UT_SES_06_valuesAreShownAsThePlayerCountsThem() async throws {
        let w = try world()
        let s = session(w, saves("s"))
        try s.startNewRun(seed: RunSeed(0x5E5_0621), runID: Self.runID)
        let die = try XCTUnwrap(s.run?.hero.dice.first)
        let name = try XCTUnwrap(w.db.text(try XCTUnwrap(w.db[die.defID]?.name), .en))
        // Faces and option numbers count from 1 on screen; the engine counts from 0.
        XCTAssertEqual(s.text(s.line(for: .engrave(die: die.iid, face: 0)), .en), "Engrave face 1 of \(name)")
        XCTAssertEqual(s.text(s.line(for: .choose(index: 2)), .en), "Choose option 3")
        XCTAssertEqual(SessionLines.line(for: .rearrange(die: die.iid, faceA: 0, faceB: 5)).args,
                       ["die": .die(die.iid), "faceA": .int(1), "faceB": .int(6)])
        // Known decision options are texts of their own; an unknown option is shown as it is.
        XCTAssertEqual(SessionLines.line(for: .combatDecide(option: "drink")).args, ["option": .key(.optionDrink)])
        XCTAssertEqual(SessionLines.line(for: .combatDecide(option: "skip")).args, ["option": .key(.optionSkip)])
        XCTAssertEqual(SessionLines.line(for: .combatDecide(option: "other")).args, ["option": .text("other")])
        for language in Language.allCases {
            let drink = try XCTUnwrap(w.texts.template(.optionDrink, language))
            XCTAssertTrue(s.text(s.line(for: .combatDecide(option: "drink")), language).contains(drink), "\(language)")
        }
    }

    @MainActor
    func test_UT_SES_06_contentNamesComeFromTheContentTexts() async throws {
        let w = try world()
        let s = session(w, saves("s"))
        try s.startNewRun(seed: RunSeed(0x5E5_0611), runID: Self.runID)
        let blessing: ContentID = "bless.ember"
        let key = try XCTUnwrap(w.db[blessing]?.name)
        for language in Language.allCases {
            let name = try XCTUnwrap(w.db.text(key, language))
            XCTAssertEqual(s.text(SessionLines.line(for: .blessingChosen(blessing)), language),
                           try XCTUnwrap(w.texts.template(.eventBlessingChosen, language)).replacingOccurrences(of: "{name}", with: name))
        }
        // A die of the hero is named after its definition; the language follows the session.
        let die = try XCTUnwrap(s.run?.hero.dice.first)
        let dieName = try XCTUnwrap(w.db[die.defID]?.name)
        s.language = .en
        XCTAssertTrue(s.text(s.line(for: .melt(die: die.iid))).contains(try XCTUnwrap(w.db.text(dieName, .en))))
        s.language = .nl
        XCTAssertTrue(s.text(s.line(for: .melt(die: die.iid))).contains(try XCTUnwrap(w.db.text(dieName, .nl))))
    }
}
