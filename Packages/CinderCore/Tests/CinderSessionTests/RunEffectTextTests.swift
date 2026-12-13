import Foundation
import XCTest
@testable import CinderCore
@testable import CinderSession

/// Issue #54 (F5-136): a board effect (`RunEvent.runEffect`) has its own line, named after the record, in both languages,
/// and plays as an effect (250 ms).
final class RunEffectTextTests: SessionTestCase, @unchecked Sendable {

    @MainActor
    func test_UT_SES_06_aBoardEffectRendersWithTheRecordName() async throws {
        let w = try world()
        let s = session(w, saves("run-effect"))
        let fired = FiredEffect(source: EffectSource("bless.raven"), path: "effects[0]", owner: .hero, effect: "gainGold",
                                detail: "+8 gold (asked 8)")
        let event = RunEvent.runEffect(EffectLog(fired, trigger: "onCombatWon"))
        let line = SessionLines.line(for: event)
        XCTAssertEqual(line.key, .eventRunEffect)
        XCTAssertEqual(s.text(line, .nl), "Zegen van de Raaf werkt: gainGold.")
        XCTAssertEqual(s.text(line, .en), "Blessing of the Raven takes effect: gainGold.")
        XCTAssertEqual(EventTiming.duration(of: .run(event)), EventTiming.short)
    }
}
