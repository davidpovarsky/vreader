import XCTest

/// Uses actual seeded TXT files, native controls, and a process relaunch. No
/// settings value is written through a debug URL or fabricated book record.
@MainActor
final class ReadrAppearancePersistenceTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        // On the XCTest thread: an async main-actor teardown stalls after a failed check.
        nonisolated(unsafe) let testCase = self
        MainActor.assumeIsolated {
            if let app = testCase.app, app.state == .runningForeground {
                testCase.readrCapture(app, "appearance-persistence-end")
                app.terminate()
            }
            testCase.app = nil
        }
    }

    func testAllFiveThemesFontFamiliesAndFontLimitsPreserveTheLoadedBook() async throws {
        app = readrLaunch(seed: .positionTest, realText: true)
        readrOpenBook(in: app)
        let loaded = await readrWaitUntil(timeout: 20) { self.readerText().count > 100 }
        XCTAssertTrue(loaded, "The real TXT surface must finish loading")
        let source = String(readerText().prefix(80))
        for theme in ["Paper", "Sepia", "Dark", "OLED", "Photo"] {
            openAppearance()
            let button = themeButton(theme)
            button.tap()
            let selected = await readrWaitUntil { button.isSelected }
            XCTAssertTrue(selected, "The actual theme binding must change")
            readrCapture(app, "appearance-selected-\(theme.lowercased())")
            closeAppearance()
            let retained = await readrWaitUntil { self.readerText().contains(source) }
            XCTAssertTrue(retained, "Changing a theme must retain the loaded source")
            readrCapture(app, "reader-theme-\(theme.lowercased())")
        }

        openAppearance()
        step("readrFontSmaller", times: 4)
        await assertFontSize(12)
        XCTAssertFalse(app.buttons["readrFontSmaller"].isEnabled)
        XCTAssertTrue(app.buttons["readrFontLarger"].isEnabled)
        readrCapture(app, "appearance-minimum-font")
        step("readrFontLarger", times: 52)
        await assertFontSize(64)
        XCTAssertFalse(app.buttons["readrFontLarger"].isEnabled)
        XCTAssertTrue(app.buttons["readrFontSmaller"].isEnabled)
        readrCapture(app, "appearance-maximum-font")
        step("readrFontSmaller", times: 48)
        await assertFontSize(16)
        for family in ["Serif", "Monospace", "System"] {
            await chooseFamily(family)
            readrCapture(app, "appearance-font-family-\(family.lowercased())")
        }
        closeAppearance()
        returnToLibrary()
        reopenExistingProcess()
        readrOpenBook(in: app)
        let reopened = await readrWaitUntil(timeout: 20) { self.readerText().contains(source) }
        XCTAssertTrue(reopened)
        openAppearance()
        XCTAssertTrue(themeButton("Photo").isSelected)
        await assertFontSize(16)
        XCTAssertEqual(app.buttons["readrFontFamilyMenu"].value as? String, "System")
        readrCapture(app, "appearance-global-settings-after-process-reopen")
        closeAppearance()
    }

    /// Drags the thumb past one end. XCTest's own adjustment needs a percentage, and this slider
    /// tells VoiceOver the size in points (12 to 64).

    func testPerBookThemeFontAndCJKPersistWithoutChangingAnotherBook() async throws {
        app = readrLaunch(seed: .twoBooks)
        readrShowAllBooks(in: app)
        let books = bookButtons()
        XCTAssertTrue(books.element(boundBy: 0).waitForHittable(timeout: 15))
        XCTAssertEqual(books.count, 2, "This gate requires the two real TXT backing files")
        let firstID = books.element(boundBy: 0).identifier
        let secondID = books.element(boundBy: 1).identifier
        XCTAssertNotEqual(firstID, secondID)
        openBook(firstID)
        openAppearance()
        await assertAppearance(theme: "Paper", size: 16, family: "System")
        expandAdvanced()
        let perBook = appearanceSwitch("Custom settings for this book")
        XCTAssertEqual(perBook.value as? String, "0")
        flip(perBook)
        await assertSwitch(perBook, enabled: true)
        let spacing = appearanceSwitch("CJK character spacing")
        XCTAssertEqual(spacing.value as? String, "0")
        flip(spacing)
        await assertSwitch(spacing, enabled: true)
        scrollToTop()
        themeButton("Sepia").tap()
        for _ in 0..<4 { app.buttons["readrFontLarger"].tap() }
        await chooseFamily("Serif")
        await assertAppearance(theme: "Sepia", size: 20, family: "Serif")
        readrCapture(app, "appearance-first-book-customized")
        closeAppearance()
        returnToLibrary()

        openBook(secondID)
        openAppearance()
        await assertAppearance(theme: "Paper", size: 16, family: "System")
        expandAdvanced()
        await assertSwitch(appearanceSwitch("Custom settings for this book"), enabled: false)
        await assertSwitch(appearanceSwitch("CJK character spacing"), enabled: false)
        readrCapture(app, "appearance-second-book-keeps-global-defaults")
        closeAppearance()
        returnToLibrary()

        reopenExistingProcess()
        openBook(firstID)
        openAppearance()
        await assertAppearance(theme: "Sepia", size: 20, family: "Serif")
        expandAdvanced()
        await assertSwitch(appearanceSwitch("CJK character spacing"), enabled: true)
        let restoredOverride = appearanceSwitch("Custom settings for this book")
        await assertSwitch(restoredOverride, enabled: true)
        readrCapture(app, "appearance-first-book-restored-after-relaunch")
        flip(restoredOverride)
        await assertSwitch(restoredOverride, enabled: false)
        await assertSwitch(appearanceSwitch("CJK character spacing"), enabled: false)
        scrollToTop()
        await assertAppearance(theme: "Paper", size: 16, family: "System")
        app.buttons["readrFontLarger"].tap()
        await assertFontSize(17)
        closeAppearance()
        returnToLibrary()
        openBook(secondID)
        openAppearance()
        await assertAppearance(theme: "Paper", size: 17, family: "System")
        readrCapture(app, "appearance-global-edits-resume-after-override-disabled")
        closeAppearance()
    }

    private func readerText() -> String {
        app.textViews.allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
            .compactMap { $0.value as? String }.filter { $0.count > 40 }.joined(separator: "\n")
    }

    private func bookButtons() -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format:
            "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"))
    }

    private func openBook(_ identifier: String) {
        readrShowAllBooks(in: app)
        let matches = app.buttons.matching(identifier: identifier)
        XCTAssertTrue(matches.element.waitForHittable(timeout: 15))
        XCTAssertEqual(matches.count, 1)
        matches.element.tap()
        readrRevealChrome(in: app)
        XCTAssertFalse(app.otherElements["txtReaderError"].exists)
    }

    private func openAppearance() {
        readrRevealChrome(in: app)
        readrTap("readerDisplayButton", in: app)
        XCTAssertTrue(panel().waitForExistence(timeout: 8))
    }

    private func closeAppearance() {
        leaveAdvanced()
        let presentedPanel = panel()
        readrTap("sheetCloseButton", in: app)
        XCTAssertTrue(presentedPanel.waitForDisappearance(timeout: 8))
    }

    private func panel() -> XCUIElement {
        readrPresentationPanel("readerSettingsPanel", in: app)
    }

    private func themeButton(_ theme: String) -> XCUIElement {
        let matches = app.buttons.matching(NSPredicate(format: "label == %@", "\(theme) theme"))
        XCTAssertTrue(matches.element.waitForHittable(timeout: 5))
        XCTAssertEqual(matches.count, 1)
        return matches.element
    }

    private func assertFontSize(_ size: Double) async {
        let ready = await readrWaitUntil {
            Double((self.app.buttons["readrFontLarger"].value as? String) ?? "") == size
                && Double((self.app.buttons["readrFontSmaller"].value as? String) ?? "") == size
        }
        XCTAssertTrue(ready, "Both step controls must expose \(size) points")
    }

    private func step(_ identifier: String, times: Int) {
        for _ in 0..<times { app.buttons[identifier].tap() }
    }

    private func assertAppearance(theme: String, size: Double, family: String) async {
        XCTAssertTrue(themeButton(theme).isSelected)
        await assertFontSize(size)
        XCTAssertEqual(app.buttons["readrFontFamilyMenu"].value as? String, family)
    }

    private func chooseFamily(_ family: String) async {
        readrTap("readrFontFamilyMenu", in: app)
        let matches = app.buttons.matching(NSPredicate(format: "label == %@", family))
        XCTAssertTrue(matches.element.waitForHittable(timeout: 5))
        XCTAssertEqual(matches.count, 1)
        matches.element.tap()
        let updated = await readrWaitUntil {
            self.app.buttons["readrFontFamilyMenu"].value as? String == family
        }
        XCTAssertTrue(updated, "The native menu must update the real family binding")
    }

    private func expandAdvanced() {
        let matches = app.buttons.matching(NSPredicate(format: "label == 'More appearance settings'"))
        for _ in 0..<8 {
            if matches.element.exists && matches.element.isHittable { break }
            panel().swipeUp()
        }
        XCTAssertTrue(matches.element.waitForHittable(timeout: 5))
        XCTAssertEqual(matches.count, 1)
        matches.element.tap()
    }

    private func appearanceSwitch(_ label: String) -> XCUIElement {
        let matches = app.switches.matching(NSPredicate(format: "label == %@", label))
        // Advanced settings may be above or below the previous control.
        for _ in 0..<6 {
            if matches.element.exists && matches.element.isHittable { break }
            panel().swipeUp()
        }
        if !matches.element.isHittable {
            for _ in 0..<6 {
                if matches.element.exists && matches.element.isHittable { break }
                panel().swipeDown()
            }
        }
        XCTAssertTrue(matches.element.waitForHittable(timeout: 5), label)
        XCTAssertEqual(matches.count, 1)
        return matches.element
    }

    /// The labelled row holds the control. A tap on the row lands on its label, which does nothing.
    private func flip(_ row: XCUIElement) {
        // A tap while the list still glides only stops it.
        var last = CGRect.null
        for _ in 0..<20 where row.frame != last {
            last = row.frame
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        let control = row.switches.firstMatch
        if control.exists { control.tap() } else {
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
    }

    private func assertSwitch(_ toggle: XCUIElement, enabled: Bool) async {
        let expected = enabled ? "1" : "0"
        let changed = await readrWaitUntil { toggle.value as? String == expected }
        XCTAssertTrue(changed)
    }

    private func scrollToTop() {
        leaveAdvanced()
        for _ in 0..<8 {
            if isAtTop() { break }
            // A short slow drag: a swipe goes on past the top and closes the panel.
            // In the margin, since the middle can fall on the line spacing slider and move that.
            let start = panel().coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.4))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 200)),
                        withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(isAtTop(), "The themes and the text size must both be in view")
    }

    /// The themes come first. Half under the panel's bar they count as hittable, yet a tap does not reach them.
    private func isAtTop() -> Bool {
        let theme = app.buttons.matching(NSPredicate(format: "label == 'Sepia theme'")).firstMatch
        return theme.exists && theme.isHittable && app.buttons["readrFontLarger"].isHittable
            && theme.frame.minY >= app.buttons["sheetCloseButton"].firstMatch.frame.maxY - 8
    }

    /// The further settings are a page of their own, with Back in place of Close.
    /// Dragging down there, at its top, closes an iPad popover.
    private func leaveAdvanced() {
        let back = app.buttons.matching(NSPredicate(format: "identifier == 'BackButton' OR label == 'Back'"))
            .matching(NSPredicate(format: "identifier != 'readerBackButton'")).firstMatch
        if back.waitForExistence(timeout: 2) { back.tap() }
    }

    private func returnToLibrary() {
        readrRevealChrome(in: app)
        readrTap("readerBackButton", in: app)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
    }

    private func reopenExistingProcess() {
        app.terminate()
        app = launchApp(seed: .keepExisting, extraLaunchArguments: [
            "--reader-real-text-value", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ])
    }
}
