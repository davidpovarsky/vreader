import XCTest

/// Native Readr composition changes where an action lives, not its identity.
/// These helpers exercise the real List/Menu/Popover route without relaunching.
@MainActor
extension XCTestCase {
    func readrSidebarRow(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let cell = app.cells.matching(identifier: identifier).firstMatch
        // List(selection:) exposes tagged Labels as native cells on iOS.
        // A bare Label remains a static text when no cell wrapper is exposed.
        return cell.exists ? cell : app.staticTexts.matching(identifier: identifier).firstMatch
    }

    @discardableResult
    func readrSelectSidebarDestination(
        _ identifier: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let sidebar = app.descendants(matching: .any)
            .matching(identifier: "readrLibrarySidebar").firstMatch
        if !sidebar.exists || !sidebar.isHittable {
            // The native compact back title comes from the sidebar's
            // navigationTitle("VReader"), just as Readr uses "Readr".
            let back = app.navigationBars.buttons.matching(NSPredicate(format: "label == 'VReader'"))
            XCTAssertTrue(back.firstMatch.waitForHittable(timeout: 8), file: file, line: line)
            XCTAssertEqual(back.count, 1, file: file, line: line)
            back.firstMatch.tap()
        }
        XCTAssertTrue(sidebar.waitForHittable(timeout: 8), file: file, line: line)
        var row = readrSidebarRow(identifier, in: app)
        for _ in 0..<6 where !row.exists || !row.isHittable {
            sidebar.swipeDown()
            row = readrSidebarRow(identifier, in: app)
        }
        readrAssertNativeControl(row, app: app, file: file, line: line)
        row.tap()
        return row
    }

    func readrShowAllBooks(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        readrSelectSidebarDestination("readrSidebarLibrary", in: app, file: file, line: line)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "readrHomeView").firstMatch.waitForDisappearance(timeout: 5),
                      "All Books is a distinct destination from the Home shelves", file: file, line: line)
    }

    @discardableResult
    func readrTapLibraryAction(
        _ identifier: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        readrTap("libraryActionsMenu", in: app, file: file, line: line)
        let matches = app.buttons.matching(identifier: identifier)
        XCTAssertTrue(matches.firstMatch.waitForHittable(timeout: 8), file: file, line: line)
        XCTAssertEqual(matches.count, 1, "One preserved library action: " + identifier,
                       file: file, line: line)
        readrAssertNativeControl(matches.firstMatch, app: app, file: file, line: line)
        matches.firstMatch.tap()
        return matches.firstMatch
    }

    func readrMoreContainer(in app: XCUIApplication) -> XCUIElementQuery {
        // Native popover presentation determines the accessibility element type.
        // The authored container ID and every actionable row remain exact.
        app.descendants(matching: .any).matching(identifier: "readerMorePopover")
    }

    func readrLibrarySortControl(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let matches = app.buttons.matching(identifier: "sortPicker")
        if !matches.firstMatch.exists || !matches.firstMatch.isHittable {
            readrTap("libraryActionsMenu", in: app, file: file, line: line)
        }
        let sort = matches.firstMatch
        readrAssertNativeControl(sort, app: app, file: file, line: line)
        XCTAssertEqual(matches.count, 1, file: file, line: line)
        XCTAssertEqual(sort.label, "Sort books", file: file, line: line)
        return sort
    }

    func readrPresentationPanel(
        _ identifier: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        // Sheet, popover and inspector hosts choose their own native AX type.
        // Require the exact authored ID once, independent of that host type.
        let matches = app.descendants(matching: .any).matching(identifier: identifier)
        XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertEqual(matches.count, 1, file: file, line: line)
        return matches.firstMatch
    }

    /// The outer Book Details surface owns this ID; its native AX type is not
    /// guaranteed to be the inner ScrollView. Keep identity and real book data strict.
    func readrAssertBookDetailsDestination(
        in app: XCUIApplication, expectedTitle: String, captureName: String,
        file: StaticString = #filePath, line: UInt = #line
    ) async -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: "bookDetailsSheet")
        let details = matches.firstMatch
        let titles = details.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", expectedTitle)
        )
        let formats = details.descendants(matching: .any)
            .matching(identifier: "bookDetailsMetadataRow_Format")
        let ready = await readrWaitUntil(timeout: 8) {
            matches.count == 1 && details.exists && titles.firstMatch.exists
                && formats.count == 1 && formats.firstMatch.label.contains("EPUB")
        }
        readrCapture(app, captureName)
        XCTAssertTrue(ready,
                      "The visible More action must open the existing Book details sheet for this real EPUB",
                      file: file, line: line)
        XCTAssertEqual(matches.count, 1, "One exact Book Details destination", file: file, line: line)
        XCTAssertTrue(titles.firstMatch.exists, "The actual seeded book title must be present",
                      file: file, line: line)
        XCTAssertEqual(formats.count, 1, "Require the actual Format metadata row", file: file, line: line)
        XCTAssertTrue(formats.firstMatch.label.contains("EPUB"), file: file, line: line)
        return details
    }

    func readrAssertNativeControl(
        _ element: XCUIElement, app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        // Native bars, List cells, menus and sheets are composited by iPadOS.
        // Their screen frame is not an unscaled app-authored target dimension.
        // Keep the separate 44pt helper for custom controls and verify native
        // identity, reachability, bounds and real destination taps instead.
        XCTAssertTrue(element.waitForHittable(timeout: 8), file: file, line: line)
        XCTAssertFalse(element.identifier.isEmpty, file: file, line: line)
        XCTAssertEqual(app.descendants(matching: element.elementType)
            .matching(identifier: element.identifier).count, 1,
                       "One native action must expose this exact ID", file: file, line: line)
        XCTAssertTrue(element.isEnabled, file: file, line: line)
        XCTAssertFalse(element.frame.isEmpty, file: file, line: line)
        XCTAssertTrue(app.windows.firstMatch.frame.insetBy(dx: -1, dy: -1).contains(element.frame),
                      "Native control must fit the actual window: \(element.frame)",
                      file: file, line: line)
    }
}
