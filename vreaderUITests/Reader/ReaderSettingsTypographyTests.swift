// WI-UI-7: Reader Settings Panel — Typography Controls
//
// Tests verify the typography controls in the settings panel:
// text size buttons, line spacing slider, font family menu,
// CJK spacing toggle, and their accessibility properties.

import XCTest

@MainActor
final class ReaderSettingsTypographyTests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = launchApp(seed: .books)
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: - Helpers

    private func navigateToFirstBookAndOpenSettings() {
        tapFirstBook(in: app)

        // Wait for reader chrome to fully load before interacting
        let backButton = app.buttons[AccessibilityID.readerBackButton]
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), "Reader should load before opening settings")

        let settingsButton = app.buttons[AccessibilityID.readerSettingsButton]
        XCTAssertTrue(settingsButton.waitForHittable(timeout: 5), "Settings button should be hittable")
        settingsButton.tap()

        let settingsPanel = app.otherElements[AccessibilityID.readerSettingsPanel]
        XCTAssertTrue(settingsPanel.waitForExistence(timeout: 5), "Settings panel should appear")
    }

    /// Finds an element by label in any element type (handles iOS 26 slider→adjustable change).
    private func findByLabel(_ label: String) -> XCUIElement {
        let predicate = NSPredicate(format: "label == %@", label)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    /// Scrolls the panel until the element can be tapped. A form only creates the rows near the screen.
    @discardableResult
    private func reveal(_ element: XCUIElement) -> XCUIElement {
        let panel = app.otherElements[AccessibilityID.readerSettingsPanel]
        for _ in 0..<6 where !(element.exists && element.isHittable) { panel.swipeUp() }
        return element
    }

    private func openMoreSettings() {
        let more = reveal(findByLabel("More appearance settings"))
        XCTAssertTrue(more.waitForHittable(timeout: 3), "The panel should link to its further settings")
        more.tap()
    }

    // MARK: - Text Size

    func testTextSizeButtonsChangeTheSize() {
        navigateToFirstBookAndOpenSettings()

        let larger = app.buttons["readrFontLarger"], smaller = app.buttons["readrFontSmaller"]
        XCTAssertTrue(larger.waitForHittable(timeout: 5), "The larger text button should be reachable")
        XCTAssertTrue(smaller.isHittable, "The smaller text button should be reachable")
        let before = larger.value as? String
        larger.tap()
        let changed = expectation(for: NSPredicate(format: "value != %@", before ?? ""), evaluatedWith: larger)
        wait(for: [changed], timeout: 5)
    }

    func testTextSizeButtonsHaveLabels() {
        navigateToFirstBookAndOpenSettings()

        XCTAssertTrue(app.buttons["readrFontLarger"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["readrFontLarger"].label, "Larger text")
        XCTAssertEqual(app.buttons["readrFontSmaller"].label, "Smaller text")
        XCTAssertTrue(app.staticTexts["Text & theme"].exists, "The section should have a heading")
    }

    // MARK: - Line Spacing Slider

    func testLineSpacingSliderExists() {
        navigateToFirstBookAndOpenSettings()

        XCTAssertTrue(
            reveal(findByLabel("Line spacing")).waitForExistence(timeout: 3),
            "Line spacing slider should exist in settings panel"
        )
    }

    // MARK: - Font Family Picker

    func testFontFamilyPickerExists() {
        navigateToFirstBookAndOpenSettings()

        XCTAssertTrue(
            reveal(app.buttons["readrFontFamilyMenu"]).waitForHittable(timeout: 3),
            "Font family menu should exist in settings panel"
        )
    }

    func testFontFamilyChoices() {
        navigateToFirstBookAndOpenSettings()

        reveal(app.buttons["readrFontFamilyMenu"]).tap()
        for name in ["System", "Serif", "Monospace"] {
            XCTAssertTrue(app.buttons[name].waitForExistence(timeout: 5), "\(name) should be a choice")
        }
    }

    // MARK: - CJK Toggle

    func testCJKToggleExists() {
        navigateToFirstBookAndOpenSettings()
        openMoreSettings()

        XCTAssertTrue(
            reveal(app.switches["CJK character spacing"]).waitForHittable(timeout: 3),
            "CJK spacing toggle should exist in the further settings"
        )
    }

    // MARK: - Accessibility Audit

    func testSettingsPanelAccessibilityAudit() {
        navigateToFirstBookAndOpenSettings()
        // At full height: the audit also reads the page showing above a half-open panel.
        // Drawn up by its top, since a swipe on the list may only scroll it.
        let panel = app.otherElements[AccessibilityID.readerSettingsPanel]
        let halfHeight = panel.frame.height
        panel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.04))
            .press(forDuration: 0.1, thenDragTo: app.windows.firstMatch.coordinate(
                withNormalizedOffset: CGVector(dx: 0.5, dy: 0.04)))
        let grown = expectation(for: NSPredicate { _, _ in
            MainActor.assumeIsolated { panel.frame.height > halfHeight + 100 }
        }, evaluatedWith: nil)
        wait(for: [grown], timeout: 5)
        auditCurrentScreen(app: app)
    }
}
