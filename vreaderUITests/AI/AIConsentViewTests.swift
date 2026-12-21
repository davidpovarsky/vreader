import XCTest

/// The first-use route: Library > AI Chat asks for consent, and nothing opens without it.
/// Launches never pass `--enable-ai`, which would grant consent on the test's behalf.
@MainActor
final class AIConsentViewTests: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = launchApp(seed: .books, resetPreferences: true,
                        extraLaunchArguments: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
    }

    override func tearDownWithError() throws {
        app = nil
    }

    private var consentView: XCUIElement {
        app.descendants(matching: .any).matching(identifier: AccessibilityID.aiConsentView).firstMatch
    }

    private func openLibraryChat() {
        readrTapLibraryAction("aiChatToolbarButton", in: app)
        XCTAssertTrue(consentView.waitForExistence(timeout: 8), "A new user must be asked first")
    }

    // MARK: - Element Presence

    func testConsentViewElements() throws {
        openLibraryChat()
        XCTAssertTrue(app.staticTexts["AI Assistant"].exists)
        XCTAssertTrue(app.staticTexts["You can revoke consent at any time in Settings."].exists)
        XCTAssertTrue(app.buttons[AccessibilityID.aiConsentButton].isHittable)
        XCTAssertFalse(app.buttons["navonRetryButton"].exists, "Missing consent is not a failure")
    }

    // MARK: - Touch Target

    /// The consent button must meet Apple HIG minimum 44x44pt touch target.
    func testConsentButtonTouchTarget() throws {
        openLibraryChat()
        let frame = app.buttons[AccessibilityID.aiConsentButton].frame
        XCTAssertGreaterThanOrEqual(frame.width, 44)
        XCTAssertGreaterThanOrEqual(frame.height, 44)
    }

    // MARK: - Accessibility Audit

    func testConsentViewAccessibilityAudit() throws {
        openLibraryChat()
        auditCurrentScreen(app: app)
    }

    // MARK: - Agree, review and revoke

    func testLeavingWithoutAgreeingGrantsNothing() throws {
        openLibraryChat()
        app.buttons["aiChatDoneButton"].tap()
        XCTAssertTrue(consentView.waitForDisappearance(timeout: 8))
        openLibraryChat()
    }

    func testAgreeingLeavesConsentAndSettingsCanRevokeIt() throws {
        openLibraryChat()
        app.buttons[AccessibilityID.aiConsentButton].tap()
        XCTAssertTrue(consentView.waitForDisappearance(timeout: 8))
        // A clean container has no chat model, so Hanlin's settings are offered.
        // With a model the original conversation opens. Neither is an error page.
        XCTAssertFalse(app.buttons["navonRetryButton"].waitForExistence(timeout: 5))
        readrCapture(app, "ai-after-consent")
        app.buttons["aiChatDoneButton"].tap()

        readrTapLibraryAction("settingsToolbarButton", in: app)
        readrScrollTo("settingsAIConsent", in: app).tap()
        let revoke = app.buttons["aiConsentRevokeButton"]
        XCTAssertTrue(revoke.waitForHittable(timeout: 8))
        revoke.tap()
        XCTAssertTrue(consentView.waitForExistence(timeout: 8))
        app.navigationBars["AI Data Sharing"].buttons.firstMatch.tap()
        readrSettingsDoneButton(in: app).tap()

        openLibraryChat()
    }
}
