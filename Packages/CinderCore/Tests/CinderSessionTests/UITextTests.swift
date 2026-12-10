import Foundation
import XCTest
@testable import CinderCore
@testable import CinderSession

/// UT-SES-08 (P2-3, F5-109): every screen text has an NL and an EN text with the same placeholders, and every problem of
/// the session has a message that renders fully in both languages.
final class UITextTests: SessionTestCase, @unchecked Sendable {

    func texts() throws -> UITexts { try UITexts.bundled() }

    func test_UT_SES_08_everyScreenTextExistsInDutchAndEnglishWithTheSamePlaceholders() throws {
        let ui = try texts()
        let keys = Set(UIKey.allCases.map(\.rawValue))
        XCTAssertEqual(keys.count, UIKey.allCases.count)
        for language in Language.allCases {
            let table = try XCTUnwrap(ui.tables[language], "\(language)")
            XCTAssertEqual(Set(table.keys), keys, "\(language): exactly the keys of UIKey")
            for key in UIKey.allCases {
                XCTAssertFalse(try XCTUnwrap(ui.template(key, language)).trimmingCharacters(in: .whitespaces).isEmpty, key.rawValue)
            }
        }
        for key in UIKey.allCases {
            XCTAssertEqual(SessionTexts.placeholders(try XCTUnwrap(ui.template(key, .nl))),
                           SessionTexts.placeholders(try XCTUnwrap(ui.template(key, .en))), key.rawValue)
        }
        // The screen texts are kept apart from the action and event texts.
        let lineKeys = Set(TextKey.allCases.map(\.rawValue))
        XCTAssertTrue(keys.isDisjoint(with: lineKeys))
        XCTAssertTrue(keys.allSatisfy { $0.hasPrefix("ui.") })
        XCTAssertEqual(ui.text(.startContinue, .nl), "Doorgaan")
        XCTAssertEqual(ui.text(.startContinue, .en), "Continue")
    }

    func test_UT_SES_08_everyProblemHasAMessageThatRendersFully() throws {
        let ui = try texts()
        let problems: [(SessionProblem, UIKey)] = [
            (.noRun, .problemNoRun),
            (.illegalAction(.beginRun), .problemIllegalAction),
            (.contractViolated("no gold"), .problemContractViolated),
            (.saveRequired, .problemSaveRequired),
            (.saveFailed("disk full"), .problemSaveFailed),
            (.loadFailed(.unreadable(file: "active_run.json", reasons: ["x"], quarantined: ["corrupt/a"])), .problemLoadDamaged),
            (.loadFailed(.incompatible(file: "active_run.json", reasons: ["x"], copies: ["corrupt/b"])), .problemLoadIncompatible),
            (.loadFailed(.newerSchema(file: "active_run.json", found: 9, supported: 3)), .problemNewerSave),
            (.loadFailed(.wrongKind(file: "active_run.json", expected: .run, found: .profile)), .problemLoadFailed),
            (.loadFailed(.preservationFailed(file: "active_run.json", reason: "x")), .problemLoadFailed),
            (.invalidRun("bad"), .problemInvalidRun),
            (.runExists, .problemRunExists),
            (.newerSave, .problemNewerSave),
            (.newRunFailed("no stage"), .problemNewRunFailed),
        ]
        for (problem, key) in problems {
            let line = UIMessages.line(for: problem)
            XCTAssertEqual(line.key, key, "\(problem)")
            for language in Language.allCases {
                let template = try XCTUnwrap(ui.template(line.key, language))
                XCTAssertEqual(Set(line.args.keys), SessionTexts.placeholders(template), "\(language) \(problem)")
                let text = ui.text(line, language)
                XCTAssertFalse(text.contains("{"), text)
                XCTAssertFalse(text.contains("ui."), text)
            }
        }
        XCTAssertTrue(ui.text(UIMessages.line(for: .saveFailed("disk full")), .en).contains("disk full"), "the reason is shown")
        let used = Set(problems.map(\.1))
        XCTAssertEqual(UIKey.allCases.filter { $0.rawValue.hasPrefix("ui.problem.") && !used.contains($0) }, [])
    }

    @MainActor
    func test_UT_SES_08_theRunInfoShowsFloorHitPointsAndGold() async throws {
        let ui = try texts()
        let w = try world()
        let run = try factoryRun(w, seed: 0x5E5_0801)
        let args = UIMessages.runInfo(run)
        XCTAssertEqual(args, ["floor": "\(run.floor)", "hp": "\(run.hero.hp)", "gold": "\(run.hero.gold)"])
        for key in [UIKey.startRunInfo, .runStatus] {
            for language in Language.allCases {
                XCTAssertEqual(Set(args.keys), SessionTexts.placeholders(try XCTUnwrap(ui.template(key, language))))
            }
        }
        XCTAssertEqual(ui.text(UILine(.startRunInfo, args), .nl), "Verdieping \(run.floor) · \(run.hero.hp) HP · \(run.hero.gold) goud")
    }
}
