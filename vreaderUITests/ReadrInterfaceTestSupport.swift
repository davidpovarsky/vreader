import XCTest

/// Real app interactions and retained evidence for the Readr presentation layer.
/// CI uses bundled fixtures because the real-book folder is gitignored.
@MainActor
extension XCTestCase {
    func readrLaunch(
        seed: TestSeedState = .books,
        dark: Bool = false,
        hebrew: Bool = false,
        dynamicType: TestDynamicType = .default,
        mockAI: Bool = false
    ) -> XCUIApplication {
        launchApp(
            seed: seed,
            colorScheme: dark ? .dark : .light,
            dynamicType: dynamicType,
            enableAI: true,
            resetPreferences: true,
            extraLaunchArguments: [
                "-AppleLanguages", hebrew ? "(he)" : "(en)",
                "-AppleLocale", hebrew ? "he_IL" : "en_US"
            ] + (mockAI ? ["--mock-ai"] : [])
        )
    }

    func readrCapture(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = name + "-accessibility"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    @discardableResult
    func readrTap(
        _ identifier: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let element = app.buttons[identifier].firstMatch
        XCTAssertTrue(element.waitForHittable(timeout: 8),
                      "Action must remain reachable: \(identifier)", file: file, line: line)
        element.tap()
        return element
    }

    @discardableResult
    func readrScrollTo(
        _ identifier: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let element = app.descendants(matching: .any)[identifier].firstMatch
        for _ in 0..<8 {
            if element.exists && element.isHittable { return element }
            app.swipeUp()
        }
        XCTAssertTrue(element.exists && element.isHittable,
                      "Settings destination must remain reachable: \(identifier)",
                      file: file, line: line)
        return element
    }

    func readrOpenBook(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let book = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'")
        ).firstMatch
        XCTAssertTrue(book.waitForHittable(timeout: 15), file: file, line: line)
        book.tap()
        XCTAssertTrue(app.buttons["readerBackButton"].waitForHittable(timeout: 25),
                      "A real seeded book must open", file: file, line: line)
    }

    func readrRevealChrome(in app: XCUIApplication) {
        if !app.buttons["readerContentsButton"].waitForHittable(timeout: 2) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }

    func readrAssertInsideWindow(
        _ element: XCUIElement, app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(element.exists && element.isHittable, file: file, line: line)
        let frame = element.frame
        let window = app.windows.firstMatch.frame.insetBy(dx: -1, dy: -1)
        XCTAssertTrue(window.contains(frame),
                      "Control \(element.identifier) must fit on screen: \(frame)",
                      file: file, line: line)
        XCTAssertGreaterThanOrEqual(frame.height, 44,
                                    "Action must retain a 44pt touch target", file: file, line: line)
    }
}
