// Purpose: UI tests for the collections sheet (feature #34), Yuedu's group sheet in place of
// the former Filter sheet. It is reached through Browse, makes a collection in an alert, opens
// and dissolves one, and closes with Done.
//
// @coordinates-with: vreader/Views/Library/YueduShelf/ShelfGroupSheet.swift

import XCTest

@MainActor
final class CollectionSidebarTests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = launchApp(seed: .books)
        _ = readrTapYueduNavigationRoot("bookshelf", in: app)
        readrTapLibraryAction("collectionsToolbarButton", in: app)
        XCTAssertTrue(app.buttons["newCollectionButton"].waitForHittable(timeout: 8))
    }

    override func tearDown() async throws {
        app = nil
    }

    func testSheetOpensAndDoneCloses() {
        XCTAssertTrue(app.staticTexts["collectionsSheetTitle"].waitForExistence(timeout: 5))
        readrTap("filterDoneButton", in: app)
        XCTAssertTrue(app.buttons["newCollectionButton"].waitForDisappearance(timeout: 5))
        XCTAssertTrue(app.otherElements[AccessibilityID.libraryView].waitForExistence(timeout: 5))
    }

    func testUnnamedCollectionIsNotMade() {
        readrTap("newCollectionButton", in: app)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.buttons["Create"].waitForExistence(timeout: 5))
        alert.buttons["Create"].tap()
        XCTAssertTrue(app.buttons["newCollectionButton"].waitForHittable(timeout: 5), "The sheet stays open")
        XCTAssertEqual(app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'collectionFilterRow_'")).count, 0)
    }

    func testCollectionOpensItsPageAndDissolvesFromItsFolder() {
        readrCreateCollection("Halacha", in: app)
        app.buttons["collectionFilterRow_Halacha"].tap()
        readrAssertShelfPage("Halacha", in: app)
        app.buttons.matching(NSPredicate(
            format: "identifier == 'home_group_chip' AND label == 'All'")).firstMatch.tap()
        readrAssertShelfPage("All Books", in: app)

        readrTapLibraryAction("collectionsToolbarButton", in: app)
        app.buttons["collectionFilterRow_Halacha"].press(forDuration: 1.2)
        readrTapFirst("Dissolve Collection")
        readrTapFirst("Dissolve Collection")
        XCTAssertTrue(app.buttons["collectionFilterRow_Halacha"].waitForDisappearance(timeout: 8))
    }

    /// Tabs answer from a pushed page, keep it for the return, and go to their root when chosen again.
    func testFolderPageStaysWithItsTab() {
        readrCreateCollection("Halacha", in: app)
        readrTap("filterDoneButton", in: app)
        let folder = app.descendants(matching: .any).matching(identifier: "home_group_folder").firstMatch
        XCTAssertTrue(folder.waitForHittable(timeout: 8))
        folder.tap()
        let page = app.navigationBars["Halacha"]
        XCTAssertTrue(page.waitForExistence(timeout: 8))
        _ = readrTapYueduNavigationRoot("settings", in: app)
        XCTAssertTrue(page.waitForDisappearance(timeout: 8))
        _ = readrTapYueduNavigationRoot("bookshelf", in: app)
        XCTAssertTrue(page.waitForExistence(timeout: 8))
        _ = readrTapYueduNavigationRoot("bookshelf", in: app)
        XCTAssertTrue(page.waitForDisappearance(timeout: 8))
        readrAssertShelfPage("All Books", in: app)
    }

    func testCollectionsSheetAccessibilityAudit() {
        XCTAssertTrue(app.staticTexts["collectionsSheetTitle"].exists)
        XCTAssertTrue(app.buttons["newCollectionButton"].exists && app.buttons["filterDoneButton"].exists)
        // The sheet leaves the shelf in view, and VoiceOver rightly does not reach it. The audit
        // takes the text on its covers for missing (iOS 27.2, no element named), so that one
        // kind is left out and the sheet's own controls are asserted above.
        auditCurrentScreen(app: app, excluding: .elementDetection)
    }

    private func readrTapFirst(_ label: String) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForHittable(timeout: 8), label)
        button.tap()
    }
}
