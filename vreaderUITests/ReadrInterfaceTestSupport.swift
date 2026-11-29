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
        enableSync: Bool = false,
        mockAI: Bool = false
    ) -> XCUIApplication {
        let localeArguments = [
            "-AppleLanguages", hebrew ? "(he)" : "(en)",
            "-AppleLocale", hebrew ? "he_IL" : "en_US"
        ]
        // Existing app startup applies --enable-ai before --reset-preferences.
        // Reset in a separate launch, then let the existing AI setup grant
        // consent normally; do not bypass or alter the real consent gate.
        let cleanApp = launchApp(
            seed: seed,
            colorScheme: dark ? .dark : .light,
            dynamicType: dynamicType,
            resetPreferences: true,
            extraLaunchArguments: localeArguments
        )
        cleanApp.terminate()
        return launchApp(
            seed: seed,
            colorScheme: dark ? .dark : .light,
            dynamicType: dynamicType,
            enableAI: true,
            enableSync: enableSync,
            extraLaunchArguments: localeArguments + (mockAI ? ["--mock-ai"] : [])
        )
    }

    func readrCapture(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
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

    func readrRevealChrome(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let back = app.buttons["readerBackButton"]
        let contents = app.buttons["readerContentsButton"]
        // The shared top chrome directly reflects visibility. The engine's
        // Contents footer may arrive later while a real document is loading.
        if !back.waitForExistence(timeout: 3) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(back.waitForHittable(timeout: 8),
                      "Shared reader chrome must be reachable", file: file, line: line)
        XCTAssertTrue(contents.waitForHittable(timeout: 25),
                      "The loaded reader must expose its Contents action", file: file, line: line)
    }

    func readrDismissSheetUsingGrabber(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let matches = app.buttons.matching(NSPredicate(format: "label == 'Sheet Grabber'"))
        let grabber = matches.firstMatch
        XCTAssertTrue(grabber.waitForHittable(timeout: 5), file: file, line: line)
        XCTAssertEqual(matches.count, 1, "One native sheet grabber must be active", file: file, line: line)
        let distance = app.windows.firstMatch.frame.maxY - 24 - grabber.frame.midY
        XCTAssertGreaterThan(distance, 44, "The sheet must have room to dismiss downward", file: file, line: line)
        let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)))
    }


    func readrDismissMoreUsingBackdrop(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let matches = app.otherElements.matching(identifier: "readerMorePopoverBackdrop")
        let backdrop = matches.firstMatch
        XCTAssertTrue(backdrop.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertEqual(matches.count, 1, file: file, line: line)
        let row = app.buttons["readerMoreReadAloud"]
        XCTAssertTrue(row.waitForHittable(timeout: 5), file: file, line: line)
        let bounds = backdrop.frame
        let rowFrame = row.frame
        XCTAssertTrue(bounds.contains(rowFrame), file: file, line: line)
        let leftGap = rowFrame.minX - bounds.minX
        let rightGap = bounds.maxX - rowFrame.maxX
        XCTAssertGreaterThan(max(leftGap, rightGap), 0,
                             "A visible outside-card strip must remain", file: file, line: line)
        let x = leftGap >= rightGap
            ? bounds.minX + leftGap / 2
            : rowFrame.maxX + rightGap / 2
        let point = CGPoint(x: x, y: rowFrame.midY)
        XCTAssertTrue(bounds.contains(point), file: file, line: line)
        XCTAssertFalse(rowFrame.contains(point), file: file, line: line)
        // Exercise the existing backdrop dismissal using its visible frame;
        // this coordinate is outside the card and never activates a row.
        backdrop.coordinate(withNormalizedOffset: CGVector(
            dx: (point.x - bounds.minX) / bounds.width,
            dy: (point.y - bounds.minY) / bounds.height
        )).tap()
    }

    func readrSettingsDoneButton(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        // The sheet container must preserve its child's exact identifier.
        // Reject a regression that propagates settingsView onto the Done action.
        let matches = app.buttons.matching(NSPredicate(
            format: "label == 'Done' AND identifier == 'settingsDoneButton'"
        ))
        let done = matches.firstMatch
        XCTAssertTrue(done.waitForHittable(timeout: 8), file: file, line: line)
        XCTAssertEqual(matches.count, 1, "Settings must expose one Done action", file: file, line: line)
        return done
    }

    func readrAssertToolbarControls(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        for identifier in ["settingsToolbarButton", "librarySearchToggleButton", "viewModeToggle",
                           "collectionsToolbarButton", "opdsCatalogsToolbarButton",
                           "aiChatToolbarButton", "importBooksToolbarButton"] {
            let matches = app.buttons.matching(identifier: identifier)
            let control = matches.firstMatch
            XCTAssertTrue(control.waitForHittable(timeout: 8), identifier, file: file, line: line)
            XCTAssertEqual(matches.count, 1,
                           "Adaptive toolbar must expose exactly one action: \(identifier)",
                           file: file, line: line)
            readrAssertInsideWindow(control, app: app, file: file, line: line)
        }
    }

    func readrAssertInsideWindow(
        _ element: XCUIElement, app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(element.waitForHittable(timeout: 8), file: file, line: line)
        let frame = element.frame
        let window = app.windows.firstMatch.frame.insetBy(dx: -1, dy: -1)
        XCTAssertTrue(window.contains(frame),
                      "Control \(element.identifier) must fit on screen: \(frame)",
                      file: file, line: line)
        XCTAssertGreaterThanOrEqual(frame.height, 44,
                                    "Action must retain a 44pt touch target", file: file, line: line)
    }
}
