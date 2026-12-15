import UIKit
import XCTest

/// Structural acceptance for the corrective Readr composition. These checks
/// intentionally reject the earlier palette-only Library/reader arrangement.
@MainActor
final class ReadrInterfaceStructureTests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    override func tearDown() async throws {
        if (testRun?.failureCount ?? 0) == 0, let app, app.state == .runningForeground {
            readrCapture(app, "structure-end")
            app.terminate()
            XCUIDevice.shared.orientation = .portrait
        }
        app = nil
    }

    func testHomeUsesSeparateHorizontalReadingShelves() async throws {
        // Both books have real TXT backing files. No fabricated last-read state.
        app = readrLaunch(seed: .twoBooks)
        let home = exactElement("readrHomeView")
        XCTAssertTrue(home.waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["readrHomeTitle"].label, "Home")
        XCTAssertTrue(app.staticTexts["Recently Added"].waitForExistence(timeout: 5))
        let recent = exactElement("recentlyAddedRail")
        let recentCards = recent.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'recentCard_'"))
        XCTAssertTrue(recentCards.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(recentCards.count, 2)
        assertHorizontal(recentCards)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bookCard_'" )).count, 0,
                       "Home shelves must not be the All Books grid with a different title")
        let keys = recentCards.allElementsBoundByIndex.map { String($0.identifier.dropFirst("recentCard_".count)) }
        XCTAssertEqual(Set(keys).count, 2)
        readrCapture(app, "home-recently-added-real-books")

        for key in keys {
            let card = recent.buttons["recentCard_" + key]
            for _ in 0..<5 where !recent.isHittable { home.swipeUp() }
            for _ in 0..<4 where !card.isHittable { recent.swipeLeft() }
            XCTAssertTrue(card.waitForHittable(timeout: 5))
            card.tap()
            readrRevealChrome(in: app)
            XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 25),
                          "Open the real TXT document before claiming it was read")
            XCTAssertFalse(app.descendants(matching: .any)["txtReaderError"].exists)
            readrTap("readerBackButton", in: app)
            XCTAssertTrue(home.waitForExistence(timeout: 8))
        }
        let continuing = exactElement("continueReadingRail")
        let continueCards = continuing.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'continueCard_'"))
        let bothAppear = await readrWaitUntil { continueCards.count == 2 }
        XCTAssertTrue(bothAppear, "Real open/Back must populate Continue Reading from existing state")
        assertHorizontal(continueCards)
        XCTAssertEqual(Set(continueCards.allElementsBoundByIndex.map {
            String($0.identifier.dropFirst("continueCard_".count))
        }), Set(keys))
        XCTAssertEqual(continueCards.firstMatch.identifier, "continueCard_" + keys[1],
                       "Continue Reading must put the most recently opened book first")
        XCTAssertEqual(recentCards.count, 2,
                       "The supplied Home reference retains Recently Added even when a book was opened")
        for key in keys {
            XCTAssertEqual(app.buttons.matching(identifier: "continueCard_" + key).count, 1)
            XCTAssertEqual(app.buttons.matching(identifier: "recentCard_" + key).count, 1)
        }
        for _ in 0..<5 where !continueCards.firstMatch.isHittable { home.swipeDown() }
        XCTAssertTrue(continueCards.firstMatch.waitForHittable(timeout: 5))
        readrCapture(app, "home-continue-and-recently-added")
    }

    func testReaderUsesNativeGroupsSlimFooterAndRetainedSidebar() async throws {
        app = readrLaunch(seed: .epubFixture)
        let portrait = app.windows.firstMatch.frame.size
        let isPad = portrait.width >= 700
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
            XCTAssertTrue(app.windows.firstMatch.wait(
                for: \.frame.size,
                toEqual: CGSize(width: portrait.height, height: portrait.width), timeout: 8))
        }
        readrShowAllBooks(in: app)
        let sidebarBefore: CGRect?
        if isPad {
            readrSetYueduSidebar(open: true, in: app)
            let allBooks = readrYueduRevealSecondary("readrSidebarLibrary", in: app)
            XCTAssertTrue(allBooks.isHittable)
            sidebarBefore = readrYueduSidebarFrame(in: app)
        } else {
            sidebarBefore = nil
        }
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        let reader = app.webViews["epubReaderContainer"]
        XCTAssertTrue(reader.staticTexts["Chapter One"].waitForExistence(timeout: 25))
        XCTAssertFalse(app.descendants(matching: .any)["epubReaderError"].exists)

        let allActions = ["readerBackButton", "readerContentsButton", "readerBookmarkButton",
                          "readerSearchButton", "readerDisplayButton", "readerListenButton",
                          "readerAIButton", "readerNotesButton", "readerMoreButton"]
        for id in allActions { readrAssertNativeControl(app.buttons[id], app: app) }
        // Readr's original controls belong to a UIKit-backed navigation bar.
        // The previous custom HStack satisfied row geometry but not this gate.
        let nativeBack = app.navigationBars.buttons.matching(identifier: "readerBackButton")
        XCTAssertEqual(nativeBack.count, 1, "Back must be a real system toolbar item")
        for id in ["readerDisplayButton", "readerNotesButton"] {
            XCTAssertEqual(app.navigationBars.buttons.matching(identifier: id).count, 1,
                           "The actual native top bar must own " + id)
        }
        let back = app.buttons["readerBackButton"].frame
        let window = app.windows.firstMatch.frame
        XCTAssertLessThan(back.midY, window.midY)
        XCTAssertFalse(readrYueduSecondaryControl("yueduRootTab_bookshelf", in: app).isHittable,
                       "Focused reading must hide the primary tab bar")
        if isPad {
            XCTAssertFalse(readrYueduSidebarToggle(in: app).firstMatch.isHittable,
                           "The native sidebar toggle must be out of the focused reader")
            XCTAssertFalse(readrSidebarRow("readrSidebarLibrary", in: app).isHittable,
                           "The open sidebar must withdraw while the reader is focused")
            XCTAssertGreaterThanOrEqual(reader.frame.width, 700,
                                        "This lane must actually exercise the wide reader composition")
            for id in allActions { assertSameRow(app.buttons[id].frame, back, label: id) }
            XCTAssertLessThanOrEqual(app.buttons["readerBookmarkButton"].frame.maxX,
                                     app.buttons["readerSearchButton"].frame.minX,
                                     "Leading navigation and trailing reading tools must be separate groups")
        } else {
            for id in ["readerDisplayButton", "readerNotesButton"] {
                assertSameRow(app.buttons[id].frame, back, label: id)
            }
            let bottom = app.buttons["readerContentsButton"].frame
            XCTAssertGreaterThan(bottom.midY, window.midY)
            for id in ["readerBookmarkButton", "readerSearchButton", "readerListenButton",
                       "readerAIButton", "readerMoreButton"] {
                assertSameRow(app.buttons[id].frame, bottom, label: id)
            }
        }
        let footer = exactElement("readrReaderProgressFooter")
        XCTAssertFalse(footer.frame.isEmpty)
        XCTAssertLessThanOrEqual(footer.frame.height, 72,
                                "Normal text must use a slim progress footer rather than the old action dock")
        XCTAssertGreaterThan(footer.frame.midY, window.midY)
        XCTAssertTrue(window.insetBy(dx: -1, dy: -1).contains(footer.frame))
        for id in allActions {
            XCTAssertEqual(footer.buttons.matching(identifier: id).count, 0,
                           "Reading actions belong to native bars, not the progress footer")
        }
        let scrubber = app.descendants(matching: .any).matching(identifier: "readingProgressScrubber").firstMatch
        XCTAssertTrue(scrubber.waitForExistence(timeout: 5))
        XCTAssertTrue(footer.frame.insetBy(dx: -1, dy: -1).contains(scrubber.frame))
        XCTAssertTrue(app.descendants(matching: .any)["readerMetricsReadout"].exists)
        if !isPad {
            XCTAssertLessThanOrEqual(footer.frame.maxY, app.buttons["readerContentsButton"].frame.minY + 1,
                                     "The progress strip must remain separate from the compact native bottom bar")
        }
        readrCapture(app, isPad ? "reader-native-wide-groups" : "reader-native-compact-groups")
        readrTap("readerBackButton", in: app)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bookCard_'"))
            .firstMatch.waitForHittable(timeout: 8), "Back must return to the same real library")
        if let sidebarBefore {
            XCTAssertTrue(readrSidebarRow("readrSidebarLibrary", in: app).waitForHittable(timeout: 8),
                          "Back must restore the previously open system sidebar without another tap")
            let sidebarAfter = readrYueduSidebarFrame(in: app)
            XCTAssertEqual(sidebarAfter.minX, sidebarBefore.minX, accuracy: 1)
            XCTAssertEqual(sidebarAfter.width, sidebarBefore.width, accuracy: 1)
            readrCapture(app, "reader-back-restored-native-sidebar")
            readrSetYueduSidebar(open: false, in: app)
        }
        XCTAssertTrue(readrYueduSecondaryControl("yueduRootTab_bookshelf", in: app).waitForHittable(timeout: 8),
                      "The primary Library tab must return when the system sidebar is closed")
    }

    func testNewLibraryWindowKeepsIndependentDestinationsThroughSwitching() async throws {
        app = readrLaunch(seed: .empty)
        let libraryWindows = app.windows.containing(.any, identifier: "readrLibraryHeader")
        XCTAssertTrue(libraryWindows.firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(libraryWindows.count, 1, "Start with one library window on a clean test device")
        if UIDevice.current.userInterfaceIdiom != .pad {
            readrTap("libraryActionsMenu", in: app)
            XCTAssertFalse(app.buttons["libraryNewWindowButton"].exists)
            return
        }

        let first = libraryWindows.element
        let search = first.descendants(matching: .any).matching(identifier: "yueduRootTab_search").firstMatch
        XCTAssertTrue(search.waitForHittable(timeout: 10))
        search.tap()
        let initialField = first.textFields["librarySearchField"]
        XCTAssertTrue(initialField.waitForHittable(timeout: 10))
        initialField.tap()
        initialField.typeText("first window")
        XCTAssertEqual(initialField.value as? String, "first window")

        let firstActions = first.buttons["libraryActionsMenu"]
        XCTAssertTrue(firstActions.waitForHittable(timeout: 8))
        firstActions.tap()
        let newWindow = app.buttons.matching(identifier: "libraryNewWindowButton")
        XCTAssertTrue(newWindow.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(newWindow.count, 1)
        newWindow.element.tap()
        let openedSecond = await readrWaitUntil(timeout: 15) { libraryWindows.count == 2 }
        XCTAssertTrue(openedSecond, "New Window must create a second native UIWindow")

        let searchWindows = libraryWindows.containing(.textField, identifier: "librarySearchField")
        let exploreWindows = libraryWindows.containing(.any, identifier: "readrHomeView")
        XCTAssertTrue(exploreWindows.firstMatch.waitForHittable(timeout: 10))
        XCTAssertEqual(exploreWindows.count, 1, "The new scene must start independently at Explore")
        XCTAssertEqual(searchWindows.count, 1)
        let firstField = searchWindows.element.textFields["librarySearchField"]
        XCTAssertEqual(firstField.value as? String, "first window")

        let library = exploreWindows.element.descendants(matching: .any)
            .matching(identifier: "yueduRootTab_bookshelf").firstMatch
        XCTAssertTrue(library.waitForHittable(timeout: 8))
        library.tap()
        let allBooksWindows = libraryWindows.containing(NSPredicate(
            format: "identifier == %@ AND label == %@", "readrLibraryTitle", "All Books"))
        XCTAssertTrue(allBooksWindows.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(allBooksWindows.count, 1)
        XCTAssertEqual(searchWindows.count, 1)
        XCTAssertEqual(libraryWindows.count, 2)
        readrCapture(app, "two-native-library-windows")

        // Selecting the existing Search field in window one changes that
        // window's state. Window two must still have its own library selection.
        await readrRevealWindowControl(firstField, moving: allBooksWindows.element)
        firstField.tap()
        firstField.typeText(" kept")
        XCTAssertEqual(firstField.value as? String, "first window kept")
        XCTAssertEqual(allBooksWindows.count, 1)

        // Interact with the second window without changing its destination.
        let secondSettings = allBooksWindows.element.buttons["settingsToolbarButton"]
        await readrRevealWindowControl(secondSettings, moving: searchWindows.element)
        secondSettings.tap()
        let done = app.buttons.matching(identifier: "settingsDoneButton")
        XCTAssertTrue(done.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(done.count, 1)
        done.element.tap()
        XCTAssertTrue(done.firstMatch.waitForDisappearance(timeout: 8))
        XCTAssertTrue(secondSettings.waitForHittable(timeout: 8))
        XCTAssertEqual(allBooksWindows.count, 1)
        XCTAssertEqual(firstField.value as? String, "first window kept")
        XCTAssertEqual(libraryWindows.count, 2)
        readrCapture(app, "two-windows-retain-destinations-after-switching")
    }

    private func readrRevealWindowControl(_ control: XCUIElement, moving foreground: XCUIElement) async {
        if control.isHittable { return }

        // iPad Windowed Apps can overlap newly created windows. Move the
        // foreground window by its system top edge to reveal the other one.
        let frame = foreground.frame
        let targetX = control.frame.midX
        let direction: CGFloat = targetX < frame.midX ? 1 : -1
        let start = foreground.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 0, dy: 3))
        let end = start.withOffset(CGVector(dx: direction * frame.width * 0.42, dy: 28))
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(control.waitForHittable(timeout: 8),
                      "The other window's real control must be reachable in iPad Windowed Apps")
    }

    private func exactElement(_ identifier: String, requireExistence: Bool = true) -> XCUIElement {
        let query = app.descendants(matching: .any).matching(identifier: identifier)
        if requireExistence {
            XCTAssertTrue(query.firstMatch.waitForExistence(timeout: 10), identifier)
            XCTAssertEqual(query.count, 1, "One structural component: " + identifier)
        }
        return query.firstMatch
    }

    private func assertHorizontal(_ cards: XCUIElementQuery) {
        XCTAssertGreaterThanOrEqual(cards.count, 2)
        let first = cards.element(boundBy: 0).frame
        let second = cards.element(boundBy: 1).frame
        XCTAssertFalse(first.isEmpty)
        XCTAssertFalse(second.isEmpty)
        XCTAssertEqual(first.minY, second.minY, accuracy: 1,
                       "Shelf cards must share a horizontal rail, not become vertical rows")
        XCTAssertGreaterThanOrEqual(second.minX, first.maxX)
    }

    private func assertSameRow(_ actual: CGRect, _ row: CGRect, label: String) {
        XCTAssertEqual(actual.midY, row.midY, accuracy: 4, label)
        XCTAssertFalse(actual.isEmpty, label)
    }
}


/// Exercises the real Nook workspace with runner-owned RSS and HTML fixtures.
@MainActor
final class ReadrNookArticleInteractionTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testFeedRecoveryAndMoreRemainActionableAcrossArticleSelection() throws {
        let fixture = try fixtureBaseURL()
        let app = openArticles()
        defer { readrCapture(app, "nook-feed-more-final") }
        tapWorkspaceAction("nookFollowSiteAction", titled: "Follow a Site", in: app)
        let field = app.textFields["nookFollowSiteURL"]
        let invalid = "ftp://example.invalid/feed"
        replaceText(in: field, with: invalid)
        readrFixtureButton("nookFollowSiteSubmit", in: app).tap()
        XCTAssertTrue(app.descendants(matching: .any)["nookFollowSiteError"].waitForExistence(timeout: 10))
        XCTAssertEqual(field.value as? String, invalid, "Keep the failing address editable")
        replaceText(in: field, with: fixture.appendingPathComponent("feed.xml").absoluteString, replacing: invalid)
        readrFixtureButton("nookFollowSiteSubmit", in: app).tap()
        XCTAssertTrue(field.waitForDisappearance(timeout: 25))
        // The feed routes to the exact real parser records. Select a different
        // record even when the regular workspace has already opened its first.
        openArticle(guid: "nook-a", title: "Nook QA Article A", in: app)
        assertMoreOpensInfo(in: app)
        openArticle(guid: "nook-b", title: "Nook QA Article B", in: app)
        assertMoreOpensInfo(in: app)
        XCTAssertEqual(app.staticTexts["nookArticleTitle"].label, "Nook QA Article B")
    }

    func testSavedWebURLRetriesInlineAndOpensAfterSheetDismissal() throws {
        let fixture = try fixtureBaseURL()
        let app = openArticles()
        defer { readrCapture(app, "nook-saved-url-more-final") }
        tapWorkspaceAction("nookSaveArticleAction", titled: "Save Web Article", in: app)
        let field = app.textFields["nookSaveArticleURL"]
        let invalid = "ftp://example.invalid/article"
        replaceText(in: field, with: invalid)
        readrFixtureButton("nookSaveArticleSubmit", in: app).tap()
        XCTAssertTrue(app.staticTexts["nookSaveArticleError"].waitForExistence(timeout: 10))
        XCTAssertEqual(field.value as? String, invalid, "Retry must use the same sheet and field")
        replaceText(in: field, with: fixture.appendingPathComponent("saved.html").absoluteString, replacing: invalid)
        readrFixtureButton("nookSaveArticleSubmit", in: app).tap()
        XCTAssertTrue(field.waitForDisappearance(timeout: 25))
        let title = app.staticTexts["nookArticleTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        XCTAssertEqual(title.label, "Nook QA Saved URL")
        assertMoreOpensInfo(in: app)
        XCTAssertEqual(title.label, "Nook QA Saved URL")
    }

    private func fixtureBaseURL() throws -> URL {
        let environment = ProcessInfo.processInfo.environment
        guard environment["READR_NOOK_FIXTURE_ISOLATED"] == "1",
              let raw = environment["READR_NOOK_FIXTURE_URL"],
              let url = URL(string: raw),
              ["http", "https"].contains(url.scheme ?? ""),
              url.host != nil, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil else {
            throw ReadrUIFixtureServer.FixtureError.configuration(
                "Set READR_NOOK_FIXTURE_URL to the owned fixture server in an isolated app container")
        }
        return url
    }

    private func openArticles() -> XCUIApplication {
        let app = readrLaunchIsolatedFixtureApp()
        readrSelectSidebarDestination("readrSidebarArticles", in: app)
        readrCapture(app, "nook-workspace-on-entry")
        _ = readrFixtureButton("nookWorkspaceActions", in: app, timeout: 25)
        return app
    }

    private func tapWorkspaceAction(_ id: String, titled title: String, in app: XCUIApplication) {
        readrFixtureButton("nookWorkspaceActions", in: app).tap()
        menuButton(id, titled: title, in: app).tap()
    }

    private func menuButton(_ id: String, titled title: String, in app: XCUIApplication) -> XCUIElement {
        let matches = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", id, title))
        XCTAssertTrue(matches.firstMatch.waitForHittable(timeout: 8), title)
        XCTAssertEqual(matches.count, 1)
        return matches.element
    }

    private func replaceText(in field: XCUIElement, with value: String, replacing previous: String = "") {
        XCTAssertTrue(field.waitForHittable(timeout: 8))
        field.tap()
        if !previous.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count))
        }
        field.typeText(value)
    }

    private func openArticle(guid: String, title: String, in app: XCUIApplication) {
        let heading = app.staticTexts["nookArticleTitle"]
        if heading.exists, heading.label != title, !app.buttons["nookToggleArticleList"].exists {
            // Compact width uses the existing navigation-stack Back control.
            let back = app.navigationBars.buttons.firstMatch
            XCTAssertTrue(back.waitForHittable(timeout: 8))
            back.tap()
        }
        let row = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@", "nookArticleRow_", "#" + guid))
        XCTAssertTrue(row.firstMatch.waitForHittable(timeout: 15))
        XCTAssertEqual(row.count, 1)
        if !heading.exists || heading.label != title { row.element.tap() }
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        XCTAssertEqual(heading.label, title)
    }

    private func assertMoreOpensInfo(in app: XCUIApplication) {
        let skip = app.buttons["Skip"].firstMatch
        if skip.exists && skip.isHittable {
            skip.tap()
            XCTAssertTrue(skip.waitForDisappearance(timeout: 8))
        }
        readrCapture(app, "nook-article-before-more")
        let more = readrFixtureButton("nookArticleMore", in: app, timeout: 15)
        more.tap()
        let info = menuButton("nookArticleInfoAction", titled: "Article Info", in: app)
        _ = menuButton("nookArticleCategories", titled: "Categories", in: app)
        _ = menuButton("nookArticleDelete", titled: "Delete Article", in: app)
        info.tap()
        let done = readrFixtureButton("nookArticleInfoDone", in: app)
        XCTAssertTrue(app.navigationBars["Article Info"].exists)
        XCTAssertTrue(app.switches["Starred"].exists)
        done.tap()
        XCTAssertTrue(done.waitForDisappearance(timeout: 8))
        XCTAssertTrue(more.waitForHittable(timeout: 8))
    }
}
