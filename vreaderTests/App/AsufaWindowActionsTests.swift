import XCTest
@testable import vreader

@MainActor
final class AsufaWindowActionsTests: XCTestCase {
    func testGeneratedWindowActionsHaveOptionalWindowSelection() {
        XCTAssertNil(GetAppWindowLocation().windowID)
        XCTAssertNil(GetAppWindowDetails().windowID)
    }

    func testUnavailableResultsHaveNoPlacementOrGeometry() {
        let location = AppWindowLocationResult()
        XCTAssertEqual(location.freshness, .unavailable)
        XCTAssertNil(location.position)
        XCTAssertNil(location.openAppWindowingFormat)
        XCTAssertNil(location.windowID)

        let details = AppWindowDetailsResult()
        XCTAssertEqual(details.freshness, .unavailable)
        XCTAssertNil(details.x)
        XCTAssertNil(details.y)
        XCTAssertNil(details.width)
        XCTAssertNil(details.height)
        XCTAssertNil(details.measuredAt)
    }
}
