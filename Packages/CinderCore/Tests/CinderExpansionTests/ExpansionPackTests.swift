import XCTest
import CinderCore
@testable import CinderExpansion

final class ExpansionPackTests: XCTestCase {
    func test_expansionModuleLinks() {
        XCTAssertFalse(CinderExpansion.version.isEmpty)
    }
}
