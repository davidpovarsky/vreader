// Purpose: Tests for library empty state layout and element presence.
// Verifies the empty state container, import button, navigation title,
// and accessibility audit compliance when no books are seeded.
//
// @coordinates-with: LaunchHelper.swift, TestConstants.swift, LibraryView.swift

import XCTest

@MainActor
final class LibraryEmptyStateTests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = launchApp(seed: .empty)
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: - Element Presence

    /// Verifies all empty state elements are present: icon, title, description, and import button.
    func testEmptyStateShowsAllElements() {
        let emptyState = app.otherElements[AccessibilityID.emptyLibraryState]
        XCTAssertTrue(
            emptyState.waitForExistence(timeout: 5),
            "Empty state container should exist when library is empty"
        )

        // Title text
        let title = app.staticTexts["Nothing to explore yet"]
        XCTAssertTrue(title.exists, "The home's own empty message should be visible")

        // Its button
        XCTAssertTrue(app.buttons["home.edit"].exists, "Edit Home should be offered")

        // Import, in the home's menu
        app.buttons["libraryActionsMenu"].tap()
        let importButton = app.buttons[AccessibilityID.importBooksButton]
        XCTAssertTrue(importButton.waitForExistence(timeout: 5), "Import Books button should be visible")
    }

    /// Verifies the Import Books button is hittable (visible, enabled, tappable).
    func testImportButtonIsHittable() {
        XCTAssertTrue(app.buttons["libraryActionsMenu"].waitForHittable(timeout: 5))
        app.buttons["libraryActionsMenu"].tap()
        let importButton = app.buttons[AccessibilityID.importBooksButton]
        XCTAssertTrue(
            importButton.waitForHittable(timeout: 5),
            "Import Books button should be hittable"
        )
    }

    /// Verifies the navigation title is "Library".
    func testNavigationTitleIsLibrary() {
        let navTitle = app.navigationBars["Library"]
        XCTAssertTrue(
            navTitle.waitForExistence(timeout: 5),
            "Navigation title should be 'Library'"
        )
    }

    /// Runs iOS 17 accessibility audit on the empty state.
    func testEmptyStateAccessibilityAudit() {
        let emptyState = app.otherElements[AccessibilityID.emptyLibraryState]
        XCTAssertTrue(emptyState.waitForExistence(timeout: 5))

        auditCurrentScreen(app: app)
    }
}
