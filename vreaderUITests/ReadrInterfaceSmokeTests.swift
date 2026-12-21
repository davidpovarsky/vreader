import XCTest

/// Focused preservation checks for the presentation-only redesign.
/// Screenshots are evidence for visual inspection, not automatic visual approval.
@MainActor
final class ReadrInterfaceSmokeTests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    // A failed synchronous assertion can occupy the main actor while XCTest
    // waits for async teardown. Capture on the same thread before terminating.
    override func tearDownWithError() throws {
        nonisolated(unsafe) let testCase = self
        MainActor.assumeIsolated {
            if let app = testCase.app, app.state == .runningForeground {
                testCase.readrCapture(app, "end-" + testCase.name)
                app.terminate()
            }
            XCUIDevice.shared.orientation = .portrait
            testCase.app = nil
        }
    }

    /// Host fixture: an isolated simulator catalog containing the two
    /// real HebrewBooks metadata rows (1 and 65379), with a cold cover cache.
    /// The host independently verifies the freshly downloaded PNGs.
    func testHebrewBooksLiveThumbnailsInGridAndList() async throws {
        app = launchApp(seed: .keepExisting, colorScheme: .light,
                        extraLaunchArguments: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrSelectSidebarDestination("readrSidebarHebrewBooks", in: app)
        let shabbati = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "קובץ זכרון השבת בהלכה")).firstMatch
        let edat = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "עדת יעקב")).firstMatch
        XCTAssertTrue(shabbati.waitForHittable(timeout: 20))
        XCTAssertTrue(edat.waitForHittable(timeout: 10))
        // Network completion is verified by the host's cold-cache witness,
        // not inferred from the existence of decorative cover views.
        let initialShabbatiFrame = shabbati.frame
        let initialEdatFrame = edat.frame
        try await Task.sleep(for: .seconds(18))
        XCTAssertEqual(shabbati.frame, initialShabbatiFrame,
                       "Loading a cover must preserve the book card's layout")
        XCTAssertEqual(edat.frame, initialEdatFrame,
                       "Loading a cover must preserve the book card's layout")
        readrCapture(app, "hebrewbooks-live-covers-first-layout")
        readrTapLibraryAction("viewModeToggle", in: app)
        XCTAssertTrue(shabbati.waitForHittable(timeout: 10))
        XCTAssertTrue(edat.waitForHittable(timeout: 10))
        readrCapture(app, "hebrewbooks-live-covers-second-layout")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrSelectSidebarDestination("readrSidebarHebrewBooks", in: app)
        XCTAssertTrue(shabbati.waitForHittable(timeout: 15))
        XCTAssertTrue(edat.waitForHittable(timeout: 10))
        readrCapture(app, "hebrewbooks-cached-covers-after-relaunch")
    }

    /// Host prepares an absent catalog in this lane's dedicated simulator.
    /// This exercises the real catalog download, decompression and installation.
    func testHebrewBooksFreshCatalogInstallScrollAndReopen() {
        app = launchApp(seed: .keepExisting, colorScheme: .light,
                        extraLaunchArguments: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrSelectSidebarDestination("readrSidebarHebrewBooks", in: app)
        let books = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Open "))
        XCTAssertTrue(books.firstMatch.waitForHittable(timeout: 150),
                      "The real catalog must install and expose book actions")
        XCTAssertFalse(app.staticTexts["HebrewBooks Unavailable"].exists)
        readrCapture(app, "hebrewbooks-fresh-install")
        let scroll = app.scrollViews.firstMatch
        XCTAssertTrue(scroll.waitForHittable(timeout: 5))
        for _ in 0..<8 { scroll.swipeUp(velocity: .fast) }
        readrCapture(app, "hebrewbooks-large-catalog-after-fast-scroll")
        for _ in 0..<8 { scroll.swipeDown(velocity: .fast) }
        XCTAssertTrue(books.firstMatch.waitForHittable(timeout: 15))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrSelectSidebarDestination("readrSidebarHebrewBooks", in: app)
        XCTAssertTrue(books.firstMatch.waitForHittable(timeout: 15),
                      "The installed catalog must reopen after process termination")
        XCTAssertFalse(app.staticTexts["HebrewBooks Unavailable"].exists)
        readrCapture(app, "hebrewbooks-full-catalog-after-relaunch")
    }

    func testLibraryLightKeepsSearchSortingSourcesAndActions() {
        app = readrLaunch()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        readrShowAllBooks(in: app)
        readrAssertToolbarControls(in: app)
        readrCapture(app, "library-light-grid")

        readrTapLibraryAction("librarySearchToggleButton", in: app)
        let search = app.textFields["librarySearchField"]
        XCTAssertTrue(search.waitForHittable(timeout: 5))
        search.tap()
        search.typeText("Test EPUB")
        XCTAssertTrue(app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'bookCard_'")
        ).firstMatch.waitForExistence(timeout: 5))
        readrCapture(app, "library-search")
        readrTap("librarySearchClearButton", in: app)
        readrTapLibraryAction("librarySearchToggleButton", in: app)

        readrLibrarySortControl(in: app).tap()
        for label in ["Title", "Date Added", "Last Read", "Reading Time"] {
            XCTAssertTrue(app.buttons[label].waitForExistence(timeout: 3), label)
        }
        app.buttons["Title"].tap()
        readrTapLibraryAction("homeSourceMenu", in: app)
        XCTAssertTrue(app.buttons["HebrewBooks"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Manage Catalogs…"].exists)
        readrCapture(app, "library-reading-sources")
        app.readingSourceLibraryButton.tap()

        readrTapLibraryAction("collectionsToolbarButton", in: app)
        XCTAssertTrue(app.buttons["newCollectionButton"].waitForExistence(timeout: 5))
        readrCapture(app, "library-collections")
        readrTap("filterDoneButton", in: app)
        readrTapLibraryAction("opdsCatalogsToolbarButton", in: app)
        XCTAssertTrue(app.buttons["opdsAddCatalog"].waitForExistence(timeout: 5))
        readrCapture(app, "library-opds")
    }

    func testRootTabsAndRepeatedImportAfterForeground() {
        app = readrLaunch(seed: .empty)
        XCTAssertTrue(app.otherElements["emptyLibraryState"].waitForExistence(timeout: 15))

        func openAndCancelFiles(_ route: String) {
            let importButton = assertSingleLibraryImport()
            let cancel = app.buttons["Cancel"].firstMatch
            XCTAssertFalse(cancel.exists)
            readrCapture(app, "before-files-" + route)
            importButton.tap()
            readrRequireFilesPicker(app, evidence: "files-" + route)
            cancel.tap()
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 10))
            XCTAssertTrue(importButton.waitForHittable(timeout: 10))
        }

        readrYueduTapPrimary(.sources, in: app)
        XCTAssertTrue(app.buttons["yueduSourceArticles"].waitForHittable(timeout: 10))
        readrYueduTapPrimary(.settings, in: app)
        // The tab root is left through the tab bar; only the sheet has a Done button.
        XCTAssertTrue(app.buttons["settingsProfileStatsButton"].waitForHittable(timeout: 10))
        XCTAssertFalse(app.buttons["settingsDoneButton"].exists)
        readrYueduTapPrimary(.search, in: app)
        XCTAssertTrue(app.textFields["librarySearchField"].waitForHittable(timeout: 10))
        readrYueduTapPrimary(.library, in: app)
        openAndCancelFiles("library")
        XCUIDevice.shared.press(.home)
        app.activate()
        readrYueduTapPrimary(.explore, in: app)
        // The home has Yuedu's own bar; its menu imports.
        readrTapLibraryAction("importBooksToolbarButton", in: app)
        readrRequireFilesPicker(app, evidence: "files-home-after-foreground")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForNonExistence(timeout: 10))
        readrSelectSidebarDestination("readrSidebarLibrary", in: app)
        openAndCancelFiles("all-books")
    }

    func testYueduRegularPrimaryTabsReachRealDestinations() {
        app = readrLaunch(seed: .epubFixture)
        requireRegularLandscape()
        readrSetYueduSidebar(open: false, in: app)
        readrYueduAssertPrimaryTabs(in: app, regular: true)
        assertYueduPrimaryDestinations()
        readrCapture(app, "yuedu-regular-primary")
    }

    func testYueduRegularSidebarRoutesSecondaryDestinationsAndCloses() {
        app = launchWithNook(seed: .epubFixture)
        requireRegularLandscape()
        readrSetYueduSidebar(open: false, in: app)
        let allBooks = readrYueduSecondaryControl("readrSidebarLibrary", in: app)
        XCTAssertFalse(allBooks.exists && allBooks.isHittable)
        readrSetYueduSidebar(open: true, in: app)
        XCTAssertTrue(readrYueduSecondaryControl("readrSidebarLibrary", in: app)
            .waitForHittable(timeout: 8))
        XCTAssertFalse(app.descendants(matching: .any)["readrSidebarHome"].firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any)["readrLibrarySidebar"].firstMatch.exists)
        XCTAssertFalse(app.buttons["yueduCompactDestinations"].firstMatch.isHittable)
        readrCapture(app, "yuedu-regular-sidebar-open")

        let books = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bookCard_'"))
        assertLibraryRoute("readrSidebarLibrary", title: "All Books", expectedBooks: 1, books: books)
        assertLibraryRoute("readrSidebarBooks", title: "Books", expectedBooks: 1, books: books)
        assertLibraryRoute("readrSidebarPDFs", title: "PDFs", expectedBooks: 0, books: books)
        assertLibraryRoute("readrSidebarFinished", title: "Finished", expectedBooks: 0, books: books)

        readrSelectSidebarDestination("readrSidebarNotes", in: app)
        XCTAssertTrue(exactElement("readrLibraryNotesView").waitForExistence(timeout: 8))
        readrSelectSidebarDestination("readrSidebarHebrewBooks", in: app)
        assertLibraryTitle("HebrewBooks")
        readrSelectSidebarDestination("readrSidebarArticles", in: app)
        assertNookWorkspaceAndReturn()
        readrSelectSidebarDestination("readrSidebarBookSources", in: app)
        XCTAssertTrue(app.buttons["bookSourceLegadoImport"].waitForHittable(timeout: 8))
        XCTAssertTrue(app.buttons["bookSourceAdd"].waitForHittable(timeout: 8))
        readrCapture(app, "yuedu-legado-book-sources")
        readrSelectSidebarDestination("readrSidebarCatalogs", in: app)
        XCTAssertTrue(app.buttons["opdsAddCatalog"].waitForHittable(timeout: 8))
        let catalogDone = app.buttons["opdsCatalogsDoneButton"]
        XCTAssertTrue(catalogDone.waitForHittable(timeout: 8))
        catalogDone.tap()
        XCTAssertTrue(app.buttons["opdsAddCatalog"].waitForDisappearance(timeout: 8))

        let collection = "Yuedu Sidebar Fixture"
        readrSelectSidebarDestination("readrSidebarManageCollections", in: app)
        readrTap("newCollectionButton", in: app)
        let field = app.textFields["newCollectionTextField"]
        XCTAssertTrue(field.waitForHittable(timeout: 8))
        field.tap()
        field.typeText(collection)
        readrTap("addCollectionButton", in: app)
        XCTAssertTrue(app.buttons["collectionFilterRow_" + collection].waitForExistence(timeout: 8))
        readrTap("filterDoneButton", in: app)
        XCTAssertTrue(app.buttons["newCollectionButton"].waitForDisappearance(timeout: 8))
        assertLibraryRoute("readrSidebarCollection_" + collection, title: collection,
                           expectedBooks: 0, books: books)

        readrSelectSidebarDestination("readrSidebarSettings", in: app)
        XCTAssertTrue(exactElement("settingsView").waitForExistence(timeout: 8))
        let done = readrSettingsDoneButton(in: app)
        XCTAssertTrue(done.waitForHittable(timeout: 8))
        done.tap()
        XCTAssertTrue(exactElement("settingsView").waitForDisappearance(timeout: 8))

        readrSetYueduSidebar(open: true, in: app)
        XCTAssertTrue(readrYueduSecondaryControl("readrSidebarLibrary", in: app)
            .waitForHittable(timeout: 8))
        readrSetYueduSidebar(open: false, in: app)
        assertLibraryTitle(collection)
        XCTAssertFalse(app.buttons["readrSidebarCollection_" + collection].firstMatch.isHittable,
                       "The active collection must not replace any of the five primary tabs")
        let closedRow = readrYueduSecondaryControl("readrSidebarLibrary", in: app)
        XCTAssertFalse(closedRow.exists && closedRow.isHittable)
        readrYueduAssertPrimaryTabs(in: app, regular: true)
        readrYueduTapPrimary(.sources, in: app)
        XCTAssertTrue(app.buttons["yueduSourceArticles"].waitForHittable(timeout: 8))
        readrCapture(app, "yuedu-regular-sidebar-closed")
        readrYueduTapPrimary(.library, in: app)
        assertLibraryTitle(collection)
        XCTAssertEqual(books.count, 0)
        readrCapture(app, "yuedu-regular-collection-restored")
    }

    func testYueduCompactKeepsFiveTabsAndSecondaryRoutesReachable() async {
        app = launchWithNook(seed: .epubFixture)
        if app.windows.firstMatch.frame.width >= 700 {
            requireRegularLandscape()
            await resizeYueduToCompact()
        }
        readrYueduAssertPrimaryTabs(in: app, regular: false)
        assertYueduPrimaryDestinations()

        readrYueduTapPrimary(.library, in: app)
        assertCompactBrowse()
        let books = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bookCard_'"))
        assertLibraryRoute("readrSidebarPDFs", title: "PDFs", expectedBooks: 0, books: books)
        readrYueduTapPrimary(.sources, in: app)
        XCTAssertTrue(app.buttons["yueduSourceArticles"].waitForHittable(timeout: 8))
        readrYueduTapPrimary(.library, in: app)
        assertLibraryTitle("PDFs")
        XCTAssertEqual(books.count, 0)
        assertLibraryRoute("readrSidebarLibrary", title: "All Books", expectedBooks: 1, books: books)
        readrSelectSidebarDestination("readrSidebarNotes", in: app)
        XCTAssertTrue(exactElement("readrLibraryNotesView").waitForExistence(timeout: 8))

        readrYueduTapPrimary(.sources, in: app)
        assertCompactBrowse()
        readrSelectSidebarDestination("readrSidebarArticles", in: app)
        assertNookWorkspaceAndReturn()
        readrYueduTapPrimary(.search, in: app)
        XCTAssertTrue(app.textFields["librarySearchField"].waitForHittable(timeout: 8))
        readrCapture(app, "yuedu-compact-secondary-routes")
    }

    func testNookCompactFeedsReachAddFolderAndImport() async {
        app = launchWithNook(seed: .epubFixture)
        if app.windows.firstMatch.frame.width >= 700 {
            requireRegularLandscape()
            await resizeYueduToCompact()
        }
        readrYueduTapPrimary(.sources, in: app)
        readrTap("yueduSourceArticles", in: app)
        readrTap("nookWorkspaceActions", in: app)
        readrTap("Feeds", in: app)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        readrTap("nookManageFeedActions", in: app)
        XCTAssertTrue(app.buttons["Import OPML"].waitForHittable(timeout: 8))
        XCTAssertTrue(app.buttons["New Folder"].isHittable)
        readrTap("Follow a Site", in: app)
        XCTAssertTrue(app.textFields["nookFollowSiteURL"].waitForHittable(timeout: 8))
        readrCapture(app, "nook-compact-follow-site")
    }

    func testYueduRetainsLibraryReaderAndSearchStateAcrossAdaptiveNavigation() async {
        // One launch and one real book throughout. A chapter locator exercises
        // restored reader position beyond merely reopening its first page.
        app = launchWithNook(seed: .multiChapterEPUB)
        requireRegularLandscape()
        readrSetYueduSidebar(open: false, in: app)
        readrYueduTapPrimary(.library, in: app)
        readrTapLibraryAction("viewModeToggle", in: app)
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bookRow_'"))
        XCTAssertTrue(rows.firstMatch.waitForHittable(timeout: 12))
        XCTAssertEqual(rows.count, 1)
        let bookID = rows.firstMatch.identifier
        XCTAssertTrue(rows.firstMatch.label.contains("Multi-Chapter EPUB Fixture"))
        readrLibrarySortControl(in: app).tap()
        readrTap("Date Added", in: app)

        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        let reader = app.webViews["epubReaderContainer"]
        // WebKit publishes the chapter tree separately from the native
        // chapter metric. Require the rendering and the matching locator.
        let initialMetric = app.buttons["readerMetricsReadout"]
        XCTAssertTrue(initialMetric.waitForExistence(timeout: 25))
        XCTAssertTrue(reader.staticTexts["Chapter One — ALPHA"].waitForExistence(timeout: 60))
        XCTAssertTrue(initialMetric.label.contains("Chapter 1 of 4"))
        readrCapture(app, "yuedu-chapter-one-before-navigation")
        readrTap("readerContentsButton", in: app)
        let chapterTwo = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'tocRow-' AND label CONTAINS %@", "Chapter Two"))
        XCTAssertTrue(chapterTwo.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(chapterTwo.count, 1)
        chapterTwo.firstMatch.tap()
        let before = await assertChapterTwo(reader, evidence: "yuedu-chapter-two-before-switching")
        readrTap("readerBackButton", in: app)
        XCTAssertTrue(app.buttons[bookID].waitForHittable(timeout: 8))

        readrYueduTapPrimary(.search, in: app)
        let search = app.textFields["librarySearchField"]
        XCTAssertTrue(search.waitForHittable(timeout: 8))
        search.tap()
        search.typeText("Multi-Chapter")
        XCTAssertEqual(search.value as? String, "Multi-Chapter")
        XCTAssertTrue(app.buttons[bookID].waitForExistence(timeout: 8))
        readrYueduTapPrimary(.sources, in: app)
        XCTAssertTrue(app.buttons["yueduSourceArticles"].waitForHittable(timeout: 8))
        readrSetYueduSidebar(open: true, in: app)
        readrSelectSidebarDestination("readrSidebarArticles", in: app)
        assertNookWorkspaceAndReturn()
        readrSetYueduSidebar(open: false, in: app)
        readrYueduTapPrimary(.search, in: app)
        XCTAssertTrue(search.waitForHittable(timeout: 8))
        XCTAssertEqual(search.value as? String, "Multi-Chapter")
        XCTAssertTrue(app.buttons[bookID].waitForExistence(timeout: 8))

        readrYueduTapPrimary(.library, in: app)
        XCTAssertTrue(app.buttons[bookID].waitForHittable(timeout: 8))
        XCTAssertEqual(rows.count, 1, "Keep list mode and the same underlying book identity")
        readrLibrarySortControl(in: app).tap()
        let sort = app.buttons["Date Added"]
        XCTAssertTrue(sort.waitForHittable(timeout: 8))
        XCTAssertTrue(sort.isSelected, "The selected sort must survive the shell changes")
        sort.tap()
        readrOpenBook(in: app)
        let restored = await assertChapterTwo(reader, evidence: "yuedu-chapter-two-after-switching")
        // Same window and typography. Allow pixel rounding, not a line of drift.
        XCTAssertEqual(restored, before, accuracy: 1,
                       "Reopening must restore the same chapter offset within the web viewport")
    }

    private func assertChapterTwo(_ reader: XCUIElement, evidence: String) async -> CGFloat {
        readrRevealChrome(in: app)
        let metric = app.buttons["readerMetricsReadout"]
        // The native progress label and WebKit accessibility tree load
        // independently on reopen, just as for the first chapter.
        XCTAssertTrue(metric.waitForExistence(timeout: 25))
        XCTAssertTrue(reader.staticTexts["Chapter Two — BRAVO"].waitForExistence(timeout: 60))
        let ready = await readrWaitUntil(timeout: 25) {
            metric.exists && metric.label.contains("Chapter 2 of 4")
                && reader.staticTexts["Chapter Two — BRAVO"].exists
        }
        readrCapture(app, evidence)
        XCTAssertTrue(ready, "The actual reading position must be in the second chapter")
        XCTAssertEqual(app.keyboards.count, 0)
        XCTAssertGreaterThan(metric.frame.midY, reader.frame.maxY - 110,
                             "Search must not leave a keyboard inset over the restored chapter")
        await readrAssertEPUBHeadingNearTop(
            "Chapter Two — BRAVO", reader: reader, app: app, label: evidence + "-placement")
        return reader.staticTexts["Chapter Two — BRAVO"].frame.minY - reader.frame.minY
    }

    private func assertYueduPrimaryDestinations() {
        readrYueduTapPrimary(.explore, in: app)
        XCTAssertTrue(exactElement("readrHomeView").waitForExistence(timeout: 8))
        XCTAssertTrue(exactElement("recentlyAddedRail").waitForExistence(timeout: 8))
        readrYueduTapPrimary(.library, in: app)
        assertLibraryTitle("All Books")
        let book = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bookCard_'")).firstMatch
        XCTAssertTrue(book.waitForHittable(timeout: 8))
        XCTAssertTrue(book.label.contains("Mini EPUB Fixture"))
        readrYueduTapPrimary(.sources, in: app)
        XCTAssertTrue(app.buttons["yueduSourceArticles"].waitForHittable(timeout: 8))
        XCTAssertTrue(app.buttons["yueduSourceCatalogs"].waitForHittable(timeout: 8))
        readrYueduTapPrimary(.settings, in: app)
        XCTAssertTrue(exactElement("settingsView").waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["settingsProfileStatsButton"].waitForHittable(timeout: 8))
        readrYueduTapPrimary(.search, in: app)
        XCTAssertTrue(app.textFields["librarySearchField"].waitForHittable(timeout: 8))
    }

    private func assertLibraryRoute(
        _ identifier: String, title: String, expectedBooks: Int, books: XCUIElementQuery
    ) {
        readrSelectSidebarDestination(identifier, in: app)
        assertLibraryTitle(title)
        if expectedBooks > 0 { XCTAssertTrue(books.firstMatch.waitForHittable(timeout: 8), title) }
        XCTAssertEqual(books.count, expectedBooks, title)
    }

    private func assertLibraryTitle(_ expected: String) {
        let title = app.staticTexts["readrLibraryTitle"]
        XCTAssertTrue(title.wait(for: \.label, toEqual: expected, timeout: 8), expected)
    }

    private func launchWithNook(seed: TestSeedState) -> XCUIApplication {
        let locale = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        let clean = launchApp(seed: seed, colorScheme: .light, resetPreferences: true,
                              extraLaunchArguments: locale)
        clean.terminate()
        return launchApp(seed: seed, colorScheme: .light, enableAI: true,
                         extraLaunchArguments: locale + ["-asufa.article.interface", "nook"])
    }

    /// Requires a fresh test container. No interface or extraction launch arguments.
    func testArticleReaderDefaultAndSettingsPersistAcrossLaunch() {
        let locale = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app = launchApp(seed: .keepExisting, colorScheme: .light, extraLaunchArguments: locale)
        readrYueduTapPrimary(.sources, in: app)
        readrTap("yueduSourceArticles", in: app)
        XCTAssertTrue(exactElement("yueduRSSAdd").waitForHittable(timeout: 12))
        XCTAssertTrue(exactElement("yueduRSSOptions").isHittable)
        readrCapture(app, "yuedu-original-rss-default")
        readrTap("Today", in: app)
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        XCTAssertFalse(exactElement("yueduRootTab_explore").isHittable)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(exactElement("yueduRSSAdd").waitForHittable(timeout: 8))

        for choice in ["Nook", "NetNewsWire", "Yuedu"] {
            readrYueduTapPrimary(.settings, in: app)
            let settings = exactElement("settingsArticleReading")
            for _ in 0..<6 where !settings.isHittable { app.swipeUp() }
            XCTAssertTrue(settings.waitForHittable(timeout: 8))
            settings.tap()
            readrTap("articleReader.interface", in: app)
            readrTap(choice, in: app)
            if choice == "Nook" {
                readrTap("articleReader.extraction", in: app)
                readrTap("Mozilla Readability", in: app)
            }
            app.terminate()
            app = launchApp(seed: .keepExisting, colorScheme: .light, extraLaunchArguments: locale)
            readrYueduTapPrimary(.sources, in: app)
            readrTap("yueduSourceArticles", in: app)
            switch choice {
            case "Nook": assertNookWorkspaceAndReturn()
            case "NetNewsWire":
                XCTAssertTrue(exactElement("nnwTimeline").waitForExistence(timeout: 15))
                XCTAssertFalse(app.tabBars.firstMatch.exists)
                readrTap("Article Actions", in: app)
                readrTap("Library", in: app)
                XCTAssertTrue(app.buttons["yueduSourceArticles"].waitForHittable(timeout: 8))
            default:
                XCTAssertTrue(exactElement("yueduRSSOptions").waitForHittable(timeout: 12))
                readrTap("yueduRSSOptions", in: app)
                readrTap("Article reading", in: app)
                let picker = exactElement("articleReader.extraction")
                XCTAssertTrue(picker.waitForExistence(timeout: 8))
                XCTAssertEqual(picker.value as? String, "Mozilla Readability")
            }
        }
    }

    private func assertNookWorkspaceAndReturn() {
        // The controls only this workspace has. An identifier on its container is not
        // reported: the enclosing libraryView is the one container in the tree.
        XCTAssertTrue(app.buttons["nookWorkspaceActions"].waitForHittable(timeout: 12))
        XCTAssertTrue(app.buttons["nookWorkspaceSourceMenu"].waitForHittable(timeout: 8))
        XCTAssertFalse(exactElement("yueduRootTab_explore").exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        readrTap("nookWorkspaceActions", in: app)
        let exit = app.buttons.matching(NSPredicate(
            format: "label == %@ AND identifier != %@", "Library", "nookWorkspaceSourceMenu")).firstMatch
        XCTAssertTrue(exit.waitForHittable(timeout: 8))
        exit.tap()
        XCTAssertTrue(app.buttons["nookWorkspaceActions"].waitForDisappearance(timeout: 8))
    }

    private func exactElement(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func assertCompactBrowse() {
        let browse = app.buttons["yueduCompactDestinations"]
        XCTAssertTrue(browse.waitForHittable(timeout: 8))
        XCTAssertEqual(browse.label, "Browse")
        XCTAssertEqual(app.buttons.matching(identifier: "yueduCompactDestinations").count, 1)
        let toggle = readrYueduSidebarToggle(in: app).firstMatch
        XCTAssertFalse(toggle.exists && toggle.isHittable)
    }

    private func requireRegularLandscape() {
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 8))
        XCTAssertGreaterThanOrEqual(window.frame.width, 700, "Use a regular iPad test destination")
        XCUIDevice.shared.orientation = .landscapeLeft
        let deadline = Date().addingTimeInterval(8)
        while window.frame.width < 900 && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertGreaterThanOrEqual(window.frame.width, 900)
    }

    private func resizeYueduToCompact() async {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let handles = springboard.otherElements.matching(identifier: "resize-grabber")
        XCTAssertTrue(handles.firstMatch.waitForHittable(timeout: 8),
                      "Enable the native window resize handle for the compact iPad test")
        XCTAssertEqual(handles.count, 1)
        let window = app.windows.firstMatch
        let wide = window.frame
        let origin = window.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: wide.width - 10, dy: wide.height - 10))
        let end = origin.withOffset(CGVector(dx: wide.width / 2 + 210, dy: wide.height - 30))
        start.press(forDuration: 0.2, thenDragTo: end)
        let compact = await readrWaitUntil(timeout: 8) {
            (380...599).contains(self.app.windows.firstMatch.frame.width)
        }
        XCTAssertTrue(compact, "A real iPad window resize must reach compact width")
        XCTAssertEqual(XCUIDevice.shared.orientation, .landscapeLeft)
    }

    func testEmptyLibraryRetainsImport() {
        app = readrLaunch(seed: .empty)
        XCTAssertTrue(app.otherElements["emptyLibraryState"].waitForExistence(timeout: 10))
        let importButton = assertSingleLibraryImport()
        XCTAssertEqual(importButton.label, "Import books")
        readrCapture(app, "library-empty")
        let picker = readrFilesPickerBar(in: app)
        XCTAssertFalse(picker.exists, "The known picker host must be absent before the tap")
        importButton.tap()

        readrRequireFilesPicker(app, evidence: "library-import-picker")
    }

    func testEmptyLibraryShowsOneLocalizedImportInHebrew() {
        app = readrLaunch(seed: .empty, hebrew: true)
        XCTAssertTrue(app.otherElements["emptyLibraryState"].waitForExistence(timeout: 10))
        let importButton = assertSingleLibraryImport()
        XCTAssertEqual(importButton.label, "ייבוא ספרים")
        readrCapture(app, "library-empty-hebrew")
    }

    func testLibraryImportButtonHasAFullTouchTarget() {
        app = readrLaunch(seed: .empty)
        XCTAssertTrue(app.otherElements["emptyLibraryState"].waitForExistence(timeout: 10))
        let importButton = assertSingleLibraryImport()
        readrAssertBarButtonTouchTarget(importButton, app: app) { side in
            readrRequireFilesPicker(app, evidence: "import-target-" + side)
            let cancel = app.buttons["Cancel"].firstMatch
            cancel.tap()
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 10), side)
        }
    }

    private func assertSingleLibraryImport(
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let toolbarID = AccessibilityID.importBooksButton
        let importButton = app.buttons.matching(identifier: toolbarID).firstMatch
        XCTAssertTrue(importButton.waitForHittable(timeout: 10), file: file, line: line)
        let importActions = app.buttons.matching(NSPredicate(
            format: "identifier == %@ OR identifier == %@", toolbarID, "importBooksButton"
        ))
        XCTAssertEqual(importActions.count, 1, "Expected one Library import action", file: file, line: line)
        readrAssertNativeControl(importButton, app: app, file: file, line: line)
        return importButton
    }

    func testDarkLibraryListPreservesBookContextMenu() {
        app = readrLaunch(seed: .positionTest, dark: true)
        readrShowAllBooks(in: app)
        readrTapLibraryAction("viewModeToggle", in: app)
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bookRow_'"))
            .firstMatch
        XCTAssertTrue(row.waitForHittable(timeout: 8))
        readrCapture(app, "library-dark-list")
        row.press(forDuration: 1.2)
        for title in ["Info", "Share", "Set Cover", "Add to Collection", "Delete"] {
            XCTAssertTrue(app.buttons[title].waitForExistence(timeout: 4),
                          "Existing book action must survive: \(title)")
        }
        readrCapture(app, "library-book-context-menu")
    }

    func testDiagnosticsPilotEnglish() { verifyDiagnosticsPilot(hebrew: false) }
    func testDiagnosticsPilotHebrew() { verifyDiagnosticsPilot(hebrew: true) }

    private func verifyDiagnosticsPilot(hebrew: Bool) {
        app = readrLaunch(hebrew: hebrew)
        readrTapLibraryAction("settingsToolbarButton", in: app)
        readrScrollTo("settingsDiagnostics", in: app)
        readrScrollTo("settingsHelpFeedback", in: app).tap()
        // Users get a report they can read and share themselves, not the package's pilot form.
        let preview = app.buttons["host_diagnostics_preview"]
        XCTAssertTrue(preview.waitForHittable(timeout: 10))
        XCTAssertFalse(app.switches["feedback_pilot_consent"].exists)
        XCTAssertFalse(app.buttons["feedback_compose_submit"].exists, "Nothing can be sent from here")
        let developerWording = NSPredicate(format:
            "label CONTAINS[c] 'synthetic' OR label CONTAINS[c] 'host adapter' OR label CONTAINS 'סינתטי' OR label CONTAINS 'מתאם'")
        XCTAssertEqual(app.staticTexts.matching(developerWording).count, 0)
        XCTAssertFalse(app.descendants(matching: .any)["host_diagnostics_json"].exists,
                       "The report is built only when the user asks for it")
        preview.tap()
        let report = app.staticTexts["host_diagnostics_json"]
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        XCTAssertTrue(report.label.contains("\"build\""))
        XCTAssertTrue(app.buttons["host_diagnostics_share"].exists)
        readrCapture(app, hebrew ? "feedback-local-he" : "feedback-local-en")
        app.buttons["host_diagnostics_cancel"].tap()
        XCTAssertTrue(report.waitForDisappearance(timeout: 5))
    }

    func testSettingsRetainsStorageReadingAndAIEntries() {
        app = readrLaunch()
        readrTapLibraryAction("settingsToolbarButton", in: app)
        XCTAssertTrue(app.otherElements["settingsView"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.navigationBars.matching(identifier: "Settings").count, 1)
        XCTAssertTrue(readrSettingsDoneButton(in: app).isHittable)
        readrCapture(app, "settings-overview")
        for id in ["settingsProfileStatsButton", "settingsWebDAV", "settingsBookSources",
                   "settingsReplacementRules", "settingsHTTPTTS", "navonSettings", "settingsAIConsent",
                   "settingsArticleReading", "settingsDiagnostics", "asufaActionsEnabled",
                   "settingsHelpFeedback", "settingsVersion"] {
            readrScrollTo(id, in: app)
        }
        readrCapture(app, "settings-support")
        readrSettingsDoneButton(in: app).tap()
        readrTapLibraryAction("settingsToolbarButton", in: app)
        // The launch helper granted consent, so its page offers to take it back.
        readrScrollTo("settingsAIConsent", in: app).tap()
        XCTAssertTrue(app.buttons["aiConsentRevokeButton"].waitForHittable(timeout: 5))
        readrCapture(app, "settings-ai-consent")
        app.navigationBars["AI Data Sharing"].buttons.firstMatch.tap()
        // Models, providers and tools are Hanlin's own settings.
        readrScrollTo("navonSettings", in: app).tap()
        XCTAssertTrue(app.descendants(matching: .any)["settingsAIConsent"].firstMatch
            .waitForDisappearance(timeout: 8))
        XCTAssertFalse(app.buttons["navonRetryButton"].exists)
        XCTAssertFalse(app.descendants(matching: .any)[AccessibilityID.aiConsentView].firstMatch.exists)
        readrCapture(app, "settings-hanlin")
    }

    func testEPUBReaderRetainsAllChromeAndSheetRoutes() async throws {
        app = readrLaunch(seed: .epubFixture)
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        XCTAssertTrue(app.webViews["epubReaderContainer"].staticTexts["Chapter One"]
            .waitForExistence(timeout: 25), "The original document must actually render")
        for id in ["readerBackButton", "readerSearchButton", "readerBookmarkButton",
                   "readerMoreButton", "readerContentsButton", "readerNotesButton", "readerDisplayButton"] {
            XCTAssertTrue(app.buttons[id].waitForHittable(timeout: 6), id)
        }
        readrCapture(app, "reader-epub")

        for (button, sheet, capture) in [
            ("readerContentsButton", "tocSheet", "reader-contents"),
            ("readerNotesButton", "highlightsSheet", "reader-annotations"),
            ("readerDisplayButton", "readerSettingsPanel", "reader-display")
        ] {
            readrRevealChrome(in: app)
            readrTap(button, in: app)
            let panel = readrPresentationPanel(sheet, in: app)
            XCTAssertTrue(panel.waitForExistence(timeout: 5), sheet)
            if sheet == "readerSettingsPanel" {
                try await readrVerifyAppearanceControls(in: app)
            }
            readrCapture(app, capture)
            if sheet == "highlightsSheet" {
                // The shared inspector retains Export and adds its explicit
                // Close action; this route also works on native iPad columns.
                XCTAssertTrue(app.buttons["annotationsExportButton"].waitForHittable(timeout: 5))
            }
            readrTap("sheetCloseButton", in: app)
            XCTAssertTrue(panel.waitForDisappearance(timeout: 5), "Dismissed \(sheet)")
            readrRevealChrome(in: app)
            XCTAssertTrue(app.buttons["readerContentsButton"].waitForHittable(timeout: 5))
        }
        readrRevealChrome(in: app)
        readrTap("readerSearchButton", in: app)
        XCTAssertTrue(app.textFields["searchTextField"].waitForHittable(timeout: 5))
        readrCapture(app, "reader-search")
        readrTap("searchCancelButton", in: app)

        readrRevealChrome(in: app)
        let readerContent = app.webViews["epubReaderContainer"]
        XCTAssertTrue(readerContent.waitForHittable(timeout: 8),
                      "The loaded EPUB must be reachable before opening More")
        readrTap("readerMoreButton", in: app)
        // Native popovers preserve the exact authored container and row IDs.
        let morePopover = readrMoreContainer(in: app)
        XCTAssertTrue(morePopover.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(morePopover.count, 1, "More must expose one modal container")
        XCTAssertTrue(readerContent.wait(for: \.isHittable, toEqual: false, timeout: 5),
                      "Reader content must not compete with modal More hit targets")
        var moreRows = ["readerMoreReadAloud", "readerMoreAutoTurn", "readerMoreBilingual",
                        "readerMoreBookDetails", "readerMoreShareBook", "readerMoreExportAnnotations"]
        if app.otherElements["readerMoreBilingualCluster"].exists {
            moreRows += ["readerMoreTranslationSettings", "readerMoreReTranslateChapter"]
        }
        for id in moreRows {
            let matches = app.buttons.matching(identifier: id)
            XCTAssertTrue(matches.firstMatch.waitForHittable(timeout: 5), id)
            XCTAssertEqual(matches.count, 1, "More must expose one action for \(id)")
        }
        readrCapture(app, "reader-more-menu")
        readrTap("readerMoreBookDetails", in: app)
        let bookDetails = await readrAssertBookDetailsDestination(
            in: app, expectedTitle: "Mini EPUB Fixture", captureName: "reader-book-details-before-assertion"
        )
        readrCapture(app, "reader-book-details")
        readrDismissSheetUsingGrabber(in: app)
        XCTAssertTrue(bookDetails.waitForDisappearance(timeout: 5))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "bookDetailsSheet").count, 0)
        readrRevealChrome(in: app)
        XCTAssertTrue(readerContent.waitForHittable(timeout: 8),
                      "Reader hit targets must return after Book details closes")
        readrCapture(app, "reader-after-book-details")

        readrTap("readerMoreButton", in: app)
        XCTAssertTrue(morePopover.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(morePopover.count, 1, "More must reopen as one modal container")
        XCTAssertTrue(readerContent.wait(for: \.isHittable, toEqual: false, timeout: 5))
        readrDismissMoreUsingBackdrop(in: app)
        XCTAssertTrue(morePopover.firstMatch.waitForDisappearance(timeout: 5))
        XCTAssertTrue(readerContent.waitForHittable(timeout: 8),
                      "Reader hit targets must return after backdrop dismissal")
        readrRevealChrome(in: app)
        readrCapture(app, "reader-after-more-backdrop")

        readrTap("readerMoreButton", in: app)
        XCTAssertTrue(morePopover.firstMatch.waitForExistence(timeout: 5))
        readrTap("readerMoreExportAnnotations", in: app)
        XCTAssertTrue(morePopover.firstMatch.waitForDisappearance(timeout: 5))
        let exportedAnnotations = readrPresentationPanel("highlightsSheet", in: app)
        XCTAssertTrue(app.buttons["annotationsExportButton"].waitForHittable(timeout: 8),
                      "More must hand off to the retained annotations export route")
        readrCapture(app, "reader-more-export-route")
        readrTap("sheetCloseButton", in: app)
        XCTAssertTrue(exportedAnnotations.waitForDisappearance(timeout: 5))
        readrRevealChrome(in: app)

        // First enable presents the existing local setup before any translation
        // request. Verify the native-popover handoff and cancel it unchanged.
        readrTap("readerMoreButton", in: app)
        XCTAssertTrue(morePopover.firstMatch.waitForExistence(timeout: 5))
        readrTap("readerMoreBilingual", in: app)
        XCTAssertTrue(morePopover.firstMatch.waitForDisappearance(timeout: 5))
        let bilingualSetup = readrPresentationPanel("bilingualSetupSheet", in: app)
        XCTAssertTrue(app.buttons["bilingualSetupConfirm"].waitForExistence(timeout: 8),
                      "More must reach the existing first-enable bilingual setup")
        XCTAssertTrue(app.buttons["bilingualEngineButton"].exists)
        readrCapture(app, "reader-more-bilingual-setup")
        readrTap("sheetCloseButton", in: app)
        XCTAssertTrue(bilingualSetup.waitForDisappearance(timeout: 5))
        readrRevealChrome(in: app)
        XCTAssertTrue(readerContent.waitForHittable(timeout: 8))
    }

    func testHebrewLargeTypeAndLandscapeKeepsControlsReachable() {
        app = readrLaunch(hebrew: true, dynamicType: .xxxLarge)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        readrCapture(app, "home-hebrew-large-type")
        readrShowAllBooks(in: app)
        readrAssertToolbarControls(in: app)
        for id in ["importBooksToolbarButton", "libraryActionsMenu"] {
            readrAssertNativeControl(app.buttons[id], app: app)
        }
        readrCapture(app, "library-hebrew-large-type")
        let portraitSize = app.windows.firstMatch.frame.size
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.windows.firstMatch.wait(
            for: \.frame.size,
            toEqual: CGSize(width: portraitSize.height, height: portraitSize.width),
            timeout: 8
        ), "The app window must finish rotating before landscape evidence is captured")
        XCTAssertTrue(app.buttons["libraryActionsMenu"].waitForHittable(timeout: 6))
        XCTAssertTrue(app.buttons["importBooksToolbarButton"].waitForHittable(timeout: 6))
        XCTAssertFalse(app.buttons["TopOverflowBarButtonItem"].exists)
        readrCapture(app, "library-hebrew-landscape")
        readrTapLibraryAction("settingsToolbarButton", in: app)
        XCTAssertTrue(app.otherElements["settingsView"].waitForExistence(timeout: 5))
        readrCapture(app, "settings-hebrew-landscape")
    }

    func testAccessibilityTypeKeepsEveryLibraryToolbarActionReachable() {
        app = readrLaunch(dynamicType: .ax5, enableSync: true)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        readrCapture(app, "home-accessibility-type-ax5")
        readrShowAllBooks(in: app)
        readrAssertToolbarControls(in: app)
        readrCapture(app, "library-accessibility-type-ax5-with-sync")
        readrTapLibraryAction("settingsToolbarButton", in: app)
        XCTAssertTrue(app.otherElements["settingsView"].waitForExistence(timeout: 5))
        readrAssertNativeControl(readrSettingsDoneButton(in: app), app: app)
        readrCapture(app, "settings-accessibility-type-ax5-profile")
        readrScrollTo("settingsWebDAV", in: app)
        readrCapture(app, "settings-accessibility-type-ax5")
    }

    func testChatPresentationWithExistingDebugProvider() throws {
        // Exercises the real composer/coordinator/render path with the existing
        // deterministic DEBUG provider. This does not validate a live AI service.
        app = readrLaunch(seed: .epubFixture, dark: true, mockAI: true)
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        XCTAssertTrue(app.webViews["epubReaderContainer"].staticTexts["Chapter One"]
            .waitForExistence(timeout: 25), "Chat must receive the real loaded document")
        readrTap("readerDisplayButton", in: app)
        let displayPanel = readrPresentationPanel("readerSettingsPanel", in: app)
        XCTAssertTrue(displayPanel.waitForExistence(timeout: 5))
        let darkTheme = app.buttons["Dark theme"]
        XCTAssertTrue(darkTheme.waitForHittable(timeout: 5))
        darkTheme.tap()
        XCTAssertTrue(darkTheme.isSelected, "The existing reader Dark theme must be selected")
        readrCapture(app, "reader-dark-theme-selected")
        readrTap("sheetCloseButton", in: app)
        XCTAssertTrue(displayPanel.waitForDisappearance(timeout: 5))
        readrRevealChrome(in: app)
        readrTap("readerAIButton", in: app)
        let aiPanel = readrPresentationPanel("aiReaderPanel", in: app)
        let tabs = app.segmentedControls.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 8))
        for title in ["Summarize", "Translate", "Chat"] {
            XCTAssertEqual(tabs.buttons.matching(NSPredicate(format: "label == %@", title)).count, 1)
            XCTAssertTrue(tabs.buttons[title].waitForHittable(timeout: 5))
        }
        tabs.buttons["Summarize"].tap()
        XCTAssertTrue(tabs.buttons["Summarize"].isSelected)
        readrCapture(app, "reader-ai-summary-native-panel")
        tabs.buttons["Translate"].tap()
        XCTAssertTrue(tabs.buttons["Translate"].isSelected)
        readrCapture(app, "reader-ai-translation-native-panel")
        XCTAssertTrue(tabs.buttons["Chat"].exists)
        tabs.buttons["Chat"].tap()
        XCTAssertTrue(tabs.buttons["Chat"].isSelected)
        let emptyGuidance = app.staticTexts["Ask questions about this book"]
        XCTAssertTrue(emptyGuidance.waitForExistence(timeout: 5))
        XCTAssertTrue(emptyGuidance.waitForHittable(timeout: 5),
                      "Empty chat guidance must be visible in the medium sheet")
        readrCapture(app, "reader-ai-chat-empty-compact-dark")

        // The panel's accessibility identifier can shadow descendant IDs;
        // the native input type and Send label are its established UI contract.
        var input = app.textViews.firstMatch
        if !input.waitForExistence(timeout: 5) { input = app.textFields.firstMatch }
        XCTAssertTrue(input.waitForHittable(timeout: 8))
        input.tap()
        input.typeText("What is this book about?")
        let send = app.buttons.matching(NSPredicate(format: "label == 'Send'")).firstMatch
        XCTAssertTrue(send.waitForHittable(timeout: 5))
        send.tap()
        let answer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '[MOCK]'"))
            .firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 30), "Existing mock response must render")
        readrCapture(app, "reader-ai-chat-answer-mock")
        readrAssertNativeControl(app.buttons["aiPanelDoneButton"], app: app)
        readrTap("aiPanelDoneButton", in: app)
        XCTAssertTrue(aiPanel.waitForDisappearance(timeout: 5))
        readrRevealChrome(in: app)
        XCTAssertTrue(app.webViews["epubReaderContainer"].waitForHittable(timeout: 8))
        readrTap("readerAIButton", in: app)
        _ = readrPresentationPanel("aiReaderPanel", in: app)
        XCTAssertTrue(tabs.buttons["Summarize"].wait(for: \.isSelected, toEqual: true, timeout: 5),
                      "A normal reopen resets presentation to Summarize")
        XCTAssertTrue(tabs.buttons["Chat"].waitForHittable(timeout: 5))
        tabs.buttons["Chat"].tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 8),
                      "Closing and reopening the native panel must retain the existing conversation")
        readrCapture(app, "reader-ai-chat-reopened")

        readrTap("readrInspectorTabNotes", in: app)
        XCTAssertTrue(aiPanel.waitForDisappearance(timeout: 5))
        let notes = readrPresentationPanel("highlightsSheet", in: app)
        XCTAssertTrue(app.buttons["annotationsExportButton"].waitForHittable(timeout: 5))
        XCTAssertTrue(app.buttons["readrInspectorTabNotes"].isSelected)
        readrCapture(app, "reader-ai-to-notes-inspector")
        readrTap("readrInspectorTabAI", in: app)
        XCTAssertTrue(notes.waitForDisappearance(timeout: 5))
        _ = readrPresentationPanel("aiReaderPanel", in: app)
        XCTAssertTrue(tabs.buttons["Summarize"].wait(for: \.isSelected, toEqual: true, timeout: 5))
        tabs.buttons["Chat"].tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 8))
        readrTap("aiPanelDoneButton", in: app)
        XCTAssertTrue(aiPanel.waitForDisappearance(timeout: 5))

        // Exercise the existing DEBUG presentation route, without a translation
        // request or a provider call; this proves initial-tab lifecycle only.
        try readrOpenDebugURLInCurrentProcess(
            URL(string: "vreader-debug://present?sheet=ai&tab=translate")!,
            app: app, label: "reader-ai-initial-translate-url"
        )
        _ = readrPresentationPanel("aiReaderPanel", in: app)
        XCTAssertTrue(tabs.buttons["Translate"].wait(for: \.isSelected, toEqual: true, timeout: 5))
        readrCapture(app, "reader-ai-initial-translate")
        readrTap("aiPanelDoneButton", in: app)
        XCTAssertTrue(aiPanel.waitForDisappearance(timeout: 5))
        readrTap("readerAIButton", in: app)
        _ = readrPresentationPanel("aiReaderPanel", in: app)
        XCTAssertTrue(tabs.buttons["Summarize"].wait(for: \.isSelected, toEqual: true, timeout: 5),
                      "The initial Translate route must not leak into a normal reopen")
    }
}

/// Host-driven companion: one real fixture is imported before each invocation.
/// No simulator commands run inside the sandboxed XCTest runner.
@MainActor
final class ReadrInterfaceFormatTests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    override func tearDown() async throws {
        if let app, app.state == .runningForeground {
            readrCapture(app, "format-end")
            app.terminate()
        }
        app = nil
    }

    func testPreimportedFormatRendersChromeAndReturnsToLibrary() {
        app = launchApp(seed: .keepExisting, colorScheme: .light,
                        extraLaunchArguments: ["--disable-kindle-convert"])
        readrShowAllBooks(in: app)
        let books = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'")
        )
        let book = books.firstMatch
        XCTAssertTrue(book.waitForHittable(timeout: 20))
        XCTAssertEqual(books.count, 1, "The host must import exactly one real backing file")
        let key = String(book.identifier.dropFirst(book.identifier.hasPrefix("bookCard_") ? 9 : 8))
        let format = String(key.prefix { $0 != ":" })
        XCTAssertTrue(["txt", "md", "pdf", "azw3"].contains(format), key)
        book.tap()

        let identifiers: [String]
        switch format {
        case "txt": identifiers = ["txtReaderContainer", "txtReaderContent", "txtReaderChapterContent", "txtReaderPagedChapterContent",
                                    "txtReaderChunkedContent", "txtReaderContinuousContent"]
        case "md": identifiers = ["mdReaderContainer", "mdReaderContent", "mdReaderPagedContent"]
        case "pdf": identifiers = ["pdfReaderContainer", "pdfReaderContent"]
        default: identifiers = []
        }
        let content = format == "azw3" ? app.webViews.firstMatch : app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier IN %@", identifiers)).firstMatch
        XCTAssertTrue(content.waitForExistence(timeout: 30), "Real \(format) content must appear")
        for id in ["txtReaderLoading", "mdReaderLoading", "pdfReaderLoading", "foliateReaderLoading"] {
            let loading = app.descendants(matching: .any)[id].firstMatch
            if loading.exists { XCTAssertTrue(loading.waitForDisappearance(timeout: 30), id) }
        }
        for id in ["txtReaderError", "mdReaderError", "pdfReaderError", "foliateReaderError",
                   "fingerprintErrorView", "unsupportedFormatView"] {
            XCTAssertFalse(app.descendants(matching: .any)[id].exists, id)
        }
        if format == "txt" || format == "md" {
            let text = app.textViews.firstMatch
            XCTAssertTrue(text.waitForExistence(timeout: 15), "Native reader text must render")
            let body = (text.value as? String) ?? text.label
            XCTAssertGreaterThan(body.count, 40, "The native reader must expose real book text")
        }
        if format == "azw3" {
            XCTAssertTrue(app.webViews.staticTexts.firstMatch.waitForExistence(timeout: 20),
                          "The Kindle WebView must expose rendered book text")
        }
        readrRevealChrome(in: app)
        for id in ["readerBackButton", "readerContentsButton", "readerNotesButton", "readerDisplayButton"] {
            XCTAssertTrue(app.buttons[id].waitForHittable(timeout: 8), id)
        }
        readrCapture(app, "format-\(format)-rendered")
        readrTap("readerBackButton", in: app)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        XCTAssertTrue(books.firstMatch.waitForHittable(timeout: 10))
        readrCapture(app, "format-\(format)-back-in-library")
    }
}

/// Genuine iPad window resizing keeps the same app, book, and library session.
/// This supplements the full-screen matrix without modifying its test cases.
@MainActor
final class ReadrInterfaceWindowTests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        // Keep teardown on the XCTest thread. An async main-actor teardown
        // stalls after a failed native menu or reader frame assertion.
        nonisolated(unsafe) let testCase = self
        MainActor.assumeIsolated {
            if let app = testCase.app, app.state == .runningForeground {
                testCase.readrCapture(app, "window-end")
                app.terminate()
            }
            XCUIDevice.shared.orientation = .portrait
            testCase.app = nil
        }
    }

    func testNativeNarrowWindowRetainsLibraryReaderSettingsAndState() async throws {
        // This is the only launch/reseed. Every subsequent action uses this session.
        app = readrLaunch(seed: .epubFixture, mockAI: true)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        let portraitSize = app.windows.firstMatch.frame.size
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.windows.firstMatch.wait(
            for: \.frame.size,
            toEqual: CGSize(width: portraitSize.height, height: portraitSize.width),
            timeout: 8
        ))
        let wideFrame = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(wideFrame.width, 900)
        readrShowAllBooks(in: app)
        readrSetYueduSidebar(open: false, in: app)
        readrYueduAssertPrimaryTabs(in: app, regular: true)
        readrAssertToolbarControls(in: app)

        readrTapLibraryAction("aiChatToolbarButton", in: app)
        let aiDone = app.buttons.matching(identifier: "aiChatDoneButton")
        XCTAssertTrue(aiDone.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(aiDone.count, 1)
        var input = app.textViews.firstMatch
        if !input.waitForExistence(timeout: 5) { input = app.textFields.firstMatch }
        XCTAssertTrue(input.waitForHittable(timeout: 8))
        readrCapture(app, "window-wide-library-ai")
        aiDone.firstMatch.tap()
        XCTAssertTrue(aiDone.firstMatch.waitForDisappearance(timeout: 5))
        readrSetYueduSidebar(open: true, in: app)
        XCTAssertTrue(readrYueduSecondaryControl("readrSidebarLibrary", in: app)
            .waitForHittable(timeout: 8))
        readrSelectSidebarDestination("readrSidebarAI", in: app)
        XCTAssertTrue(aiDone.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(aiDone.count, 1)
        readrAssertNativeControl(aiDone.firstMatch, app: app)
        XCTAssertTrue(input.waitForHittable(timeout: 8))
        readrCapture(app, "window-wide-sidebar-ai")
        aiDone.firstMatch.tap()
        XCTAssertTrue(aiDone.firstMatch.waitForDisappearance(timeout: 5))
        readrSelectSidebarDestination("readrSidebarSettings", in: app)
        XCTAssertTrue(app.otherElements["settingsView"].waitForExistence(timeout: 5))
        assertNativeSheetControl(app.buttons["settingsProfileStatsButton"])
        let wideSettingsDone = readrSettingsDoneButton(in: app)
        assertNativeSheetControl(wideSettingsDone)
        readrCapture(app, "window-wide-sidebar-settings")
        wideSettingsDone.tap()
        XCTAssertTrue(app.otherElements["settingsView"].waitForDisappearance(timeout: 5))
        readrSetYueduSidebar(open: false, in: app)

        // Retain a nondefault sort and list mode across both window transitions.
        readrTapLibraryAction("viewModeToggle", in: app)
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bookRow_'"))
        XCTAssertTrue(rows.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(rows.count, 1)
        let bookIdentifier = rows.firstMatch.identifier
        readrLibrarySortControl(in: app).tap()
        XCTAssertTrue(app.buttons["Date Added"].waitForHittable(timeout: 5))
        app.buttons["Date Added"].tap()
        assertLibraryState(bookIdentifier)

        // Observe the reported wide-reader restoration without changing its position.
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        let wideReader = app.webViews["epubReaderContainer"]
        let chapterMatches = wideReader.staticTexts.matching(
            NSPredicate(format: "label == 'Chapter One'")
        )
        let chapter = chapterMatches.firstMatch
        XCTAssertTrue(chapter.waitForExistence(timeout: 25),
                      "Capture the actual rendered chapter, not an empty loading surface")
        XCTAssertEqual(chapterMatches.count, 1)
        XCTAssertFalse(chapter.frame.isEmpty)
        XCTAssertTrue(app.windows.firstMatch.frame.intersects(chapter.frame))
        let headingBeforeHide = chapter.frame
        let topRowIDs = ["readerBackButton", "readerSearchButton",
                         "readerBookmarkButton", "readerMoreButton"]
        var topBeforeHide: [String: CGRect] = [:]
        for id in topRowIDs {
            readrAssertNativeControl(app.buttons[id], app: app)
            topBeforeHide[id] = app.buttons[id].frame
        }
        let baselineRecorded = Date()
        recordRestoredChrome("before-hide", since: baselineRecorded)
        readrCapture(app, "window-wide-reader-visible")
        wideReader.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["readerBackButton"].waitForDisappearance(timeout: 5))
        readrCapture(app, "window-wide-reader-hidden")
        XCTAssertTrue(chapter.waitForExistence(timeout: 5))
        assertFrame(chapter.frame, matches: headingBeforeHide,
                    label: "Hiding chrome must leave the chapter at the same position")
        let restoreStarted = Date()
        wideReader.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["readerBackButton"].waitForExistence(timeout: 5))
        for (index, targetDelay) in [0.0, 1.0, 3.0].enumerated() {
            let remaining = targetDelay - Date().timeIntervalSince(restoreStarted)
            if remaining > 0 { try await Task.sleep(for: .seconds(remaining)) }
            recordRestoredChrome("sample-\(index)", since: restoreStarted)
            readrCapture(app, "window-wide-reader-restored-sample-\(index)")
        }
        let chromeRestored = await waitUntil(timeout: 5) {
            topBeforeHide.allSatisfy { item in
                let button = self.app.buttons[item.key]
                return button.exists && button.isHittable
                    && self.framesMatch(button.frame, item.value)
            } && chapter.exists && self.framesMatch(chapter.frame, headingBeforeHide)
        }
        recordRestoredChrome("settled", since: restoreStarted)
        readrCapture(app, "window-wide-reader-restored-settled")
        XCTAssertTrue(chromeRestored,
                      "Restored chrome and chapter must return to their pre-hide frames")
        assertFrame(chapter.frame, matches: headingBeforeHide,
                    label: "Restoring chrome must not move the document")
        for id in topRowIDs {
            let expected = try XCTUnwrap(topBeforeHide[id])
            readrAssertNativeControl(app.buttons[id], app: app)
            assertFrame(app.buttons[id].frame, matches: expected,
                        label: "Restored top-row position: " + id)
        }
        readrRevealChrome(in: app)
        readrTap("readerBackButton", in: app)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 8))
        assertLibraryState(bookIdentifier)

        recordWindow("wide-before-resize")
        readrCapture(app, "window-wide-before-resize")

        let resize = nativeResizeGrabber()
        XCTAssertEqual(resize.label, "Resize vreader")
        let window = app.windows.firstMatch
        let origin = window.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: wideFrame.width - 10, dy: wideFrame.height - 10))
        let targetNarrowWidth: CGFloat = 560
        let end = origin.withOffset(CGVector(
            dx: wideFrame.width / 2 + targetNarrowWidth / 2 - 10,
            dy: wideFrame.height - 30
        ))
        // Both endpoints use the observed landscape app-window coordinate basis.
        // The SpringBoard grabber's rotated raw frame is not used as a screen point.
        start.press(forDuration: 0.2, thenDragTo: end)
        let narrowed = await waitUntil {
            self.app.windows.firstMatch.frame.width < 900
                && self.app.windows.firstMatch.frame.width < wideFrame.width - 100
        }
        recordWindow("after-native-narrow-drag")
        readrCapture(app, "window-after-native-narrow-drag")
        XCTAssertTrue(narrowed, "A real app-window width change must occur; host zoom is insufficient")
        XCTAssertGreaterThanOrEqual(app.windows.firstMatch.frame.width, 500)
        XCTAssertLessThanOrEqual(app.windows.firstMatch.frame.width, 700)
        XCTAssertEqual(XCUIDevice.shared.orientation, .landscapeLeft)
        XCTAssertTrue(app.buttons["yueduCompactDestinations"].waitForHittable(timeout: 8))
        XCTAssertFalse(readrYueduSidebarToggle(in: app).firstMatch.isHittable)
        readrAssertToolbarControls(in: app)
        // The state check reaches Sort through its actual inline/menu route.
        assertLibraryState(bookIdentifier)
        readrTapLibraryAction("homeSourceMenu", in: app)
        XCTAssertTrue(app.buttons["HebrewBooks"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.readingSourceLibraryButton.waitForHittable(timeout: 5))
        app.readingSourceLibraryButton.tap()
        assertLibraryState(bookIdentifier)
        readrCapture(app, "window-narrow-library")

        // readrOpenBook only taps this existing book; it never launches or reseeds.
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        for id in ["readerBackButton", "readerSearchButton", "readerBookmarkButton",
                   "readerMoreButton", "readerContentsButton", "readerNotesButton",
                   "readerDisplayButton", "readerAIButton"] {
            readrAssertNativeControl(app.buttons[id], app: app)
        }
        let reader = app.webViews["epubReaderContainer"]
        XCTAssertTrue(reader.waitForHittable(timeout: 8))
        readrCapture(app, "window-narrow-reader")
        readrTap("readerMoreButton", in: app)
        let more = readrMoreContainer(in: app)
        XCTAssertTrue(more.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(more.count, 1)
        XCTAssertTrue(reader.wait(for: \.isHittable, toEqual: false, timeout: 5))
        for id in ["readerMoreReadAloud", "readerMoreAutoTurn", "readerMoreBilingual",
                   "readerMoreBookDetails", "readerMoreShareBook", "readerMoreExportAnnotations"] {
            let matches = app.buttons.matching(identifier: id)
            XCTAssertTrue(matches.firstMatch.waitForHittable(timeout: 5), id)
            XCTAssertEqual(matches.count, 1, id)
            readrAssertInsideWindow(matches.firstMatch, app: app)
        }
        readrCapture(app, "window-narrow-more")
        readrTap("readerMoreBookDetails", in: app)
        let bookDetails = await readrAssertBookDetailsDestination(
            in: app, expectedTitle: "Mini EPUB Fixture", captureName: "window-narrow-book-details-before-assertion"
        )
        readrCapture(app, "window-narrow-book-details")
        readrDismissSheetUsingGrabber(in: app)
        XCTAssertTrue(bookDetails.waitForDisappearance(timeout: 5))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "bookDetailsSheet").count, 0)
        readrRevealChrome(in: app)
        XCTAssertTrue(reader.waitForHittable(timeout: 8))
        readrTap("readerDisplayButton", in: app)
        let display = readrPresentationPanel("readerSettingsPanel", in: app)
        XCTAssertTrue(display.waitForExistence(timeout: 5))
        let displayClose = app.buttons["sheetCloseButton"]
        let closeBefore = displayClose.exists ? String(describing: displayClose.frame) : "absent"
        let sizeWaitStarted = Date()
        let closeReady = await waitUntil(timeout: 5) {
            guard displayClose.exists && displayClose.isEnabled && displayClose.isHittable
            else { return false }
            let frame = displayClose.frame
            return !frame.isEmpty && self.app.windows.firstMatch.frame.contains(frame)
        }
        let closeAfter = displayClose.exists ? String(describing: displayClose.frame) : "absent"
        let sizeObservation = XCTAttachment(string:
            "elapsedSeconds=\(Date().timeIntervalSince(sizeWaitStarted))\n"
                + "before=\(closeBefore)\nafter=\(closeAfter)\n"
                + "sheet=\(display.frame)\nwindow=\(app.windows.firstMatch.frame)\n"
        )
        sizeObservation.name = "native-display-close-size-readiness"
        sizeObservation.lifetime = .keepAlways
        add(sizeObservation)
        readrCapture(app, "window-narrow-display-size-observation")
        XCTAssertTrue(closeReady,
                      "Native Display Close must be enabled, hittable, and wholly inside the actual window")
        assertNativeSheetControl(displayClose)
        readrCapture(app, "window-narrow-display")
        readrTap("sheetCloseButton", in: app)
        XCTAssertTrue(display.waitForDisappearance(timeout: 5))
        readrRevealChrome(in: app)
        readrTap("readerBackButton", in: app)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 8))
        assertLibraryState(bookIdentifier)

        readrTapLibraryAction("settingsToolbarButton", in: app)
        XCTAssertTrue(app.otherElements["settingsView"].waitForExistence(timeout: 5))
        assertNativeSheetControl(app.buttons["settingsProfileStatsButton"])
        assertNativeSheetControl(readrSettingsDoneButton(in: app))
        readrCapture(app, "window-narrow-settings")
        readrScrollTo("settingsReplacementRules", in: app).tap()
        let navigation = app.navigationBars["Replacement Rules"]
        XCTAssertTrue(navigation.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["replacementRulesAddButton"].waitForHittable(timeout: 5))
        readrCapture(app, "window-narrow-replacement-rules")
        let back = navigation.buttons.matching(
            NSPredicate(format: "label == 'Back' OR label == 'Settings'")
        )
        XCTAssertTrue(back.firstMatch.waitForHittable(timeout: 5))
        XCTAssertEqual(back.count, 1)
        back.firstMatch.tap()
        let narrowSettingsDone = readrSettingsDoneButton(in: app)
        assertNativeSheetControl(narrowSettingsDone)
        narrowSettingsDone.tap()
        XCTAssertTrue(app.otherElements["settingsView"].waitForDisappearance(timeout: 5))
        assertLibraryState(bookIdentifier)

        _ = nativeResizeGrabber()
        let narrowWindow = app.windows.firstMatch
        let narrowFrame = narrowWindow.frame
        let narrowOrigin = narrowWindow.coordinate(withNormalizedOffset: .zero)
        let widenStart = narrowOrigin.withOffset(CGVector(
            dx: narrowFrame.width - 10, dy: narrowFrame.height - 10
        ))
        let widenEnd = narrowOrigin.withOffset(CGVector(
            dx: wideFrame.maxX - 10 - narrowFrame.minX,
            dy: wideFrame.maxY - 10 - narrowFrame.minY
        ))
        widenStart.press(forDuration: 0.2, thenDragTo: widenEnd)
        let widened = await waitUntil { self.app.windows.firstMatch.frame.width >= 900 }
        recordWindow("after-native-widen-drag")
        readrCapture(app, "window-after-native-widen-drag")
        XCTAssertTrue(widened)
        XCTAssertEqual(XCUIDevice.shared.orientation, .landscapeLeft)
        readrSetYueduSidebar(open: true, in: app)
        XCTAssertTrue(readrYueduSecondaryControl("readrSidebarLibrary", in: app)
            .waitForHittable(timeout: 8))
        readrSetYueduSidebar(open: false, in: app)
        readrYueduAssertPrimaryTabs(in: app, regular: true)
        readrAssertToolbarControls(in: app)
        assertLibraryState(bookIdentifier)
        readrTap("libraryActionsMenu", in: app)
        readrAssertNativeControl(app.buttons["aiChatToolbarButton"], app: app)
        app.buttons["aiChatToolbarButton"].tap()
        XCTAssertTrue(aiDone.firstMatch.waitForHittable(timeout: 8))
        aiDone.firstMatch.tap()
        XCTAssertTrue(aiDone.firstMatch.waitForDisappearance(timeout: 5))
        readrCapture(app, "window-wide-restored-state")

        // Ask the native resize handle for less than the system's minimum width.
        // The observed app frame, not a geometry override, must settle below 500pt.
        _ = nativeResizeGrabber()
        let minimumStartWindow = app.windows.firstMatch
        let minimumStartFrame = minimumStartWindow.frame
        let minimumOrigin = minimumStartWindow.coordinate(withNormalizedOffset: .zero)
        let minimumStart = minimumOrigin.withOffset(CGVector(
            dx: minimumStartFrame.width - 10, dy: minimumStartFrame.height - 10
        ))
        let requestedMinimumWidth: CGFloat = 320
        let minimumEnd = minimumOrigin.withOffset(CGVector(
            dx: minimumStartFrame.width / 2 + requestedMinimumWidth / 2 - 10,
            dy: minimumStartFrame.height - 30
        ))
        minimumStart.press(forDuration: 0.2, thenDragTo: minimumEnd)
        let minimumReached = await waitUntil {
            self.app.windows.firstMatch.frame.width > 0
                && self.app.windows.firstMatch.frame.width < 500
        }
        recordWindow("after-native-minimum-drag")
        readrCapture(app, "window-minimum-library")
        XCTAssertTrue(minimumReached, "The native minimum-width window must actually be reached")
        XCTAssertLessThan(app.windows.firstMatch.frame.width, 500)
        XCTAssertEqual(XCUIDevice.shared.orientation, .landscapeLeft)
        XCTAssertTrue(app.buttons["yueduCompactDestinations"].waitForHittable(timeout: 8))
        XCTAssertFalse(readrYueduSidebarToggle(in: app).firstMatch.isHittable)
        readrAssertToolbarControls(in: app)
        // The state check reaches Sort through its actual inline/menu route.
        assertLibraryState(bookIdentifier)

        readrCapture(app, "window-minimum-library-ready")
        // A real native tap must reach Settings, rather than a system window control.
        readrTapLibraryAction("settingsToolbarButton", in: app)
        XCTAssertTrue(app.otherElements["settingsView"].waitForExistence(timeout: 5))
        assertNativeSheetControl(app.buttons["settingsProfileStatsButton"])
        let minimumSettingsDone = readrSettingsDoneButton(in: app)
        assertNativeSheetControl(minimumSettingsDone)
        readrCapture(app, "window-minimum-settings")
        minimumSettingsDone.tap()
        XCTAssertTrue(app.otherElements["settingsView"].waitForDisappearance(timeout: 5))
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 8))
        assertLibraryState(bookIdentifier)

        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        XCTAssertTrue(app.webViews["epubReaderContainer"].staticTexts.matching(
            NSPredicate(format: "label == 'Chapter One'")
        ).firstMatch.waitForExistence(timeout: 25))
        for id in ["readerBackButton", "readerSearchButton", "readerBookmarkButton",
                   "readerMoreButton", "readerContentsButton", "readerNotesButton",
                   "readerDisplayButton", "readerAIButton"] {
            readrAssertNativeControl(app.buttons[id], app: app)
        }
        readrCapture(app, "window-minimum-reader")
        readrTap("readerBackButton", in: app)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 8))
        assertLibraryState(bookIdentifier)

        _ = nativeResizeGrabber()
        let minimumWindow = app.windows.firstMatch
        let minimumFrame = minimumWindow.frame
        let restoreOrigin = minimumWindow.coordinate(withNormalizedOffset: .zero)
        let restoreStart = restoreOrigin.withOffset(CGVector(
            dx: minimumFrame.width - 10, dy: minimumFrame.height - 10
        ))
        let restoreEnd = restoreOrigin.withOffset(CGVector(
            dx: wideFrame.maxX - 10 - minimumFrame.minX,
            dy: wideFrame.maxY - 10 - minimumFrame.minY
        ))
        restoreStart.press(forDuration: 0.2, thenDragTo: restoreEnd)
        let restoredFromMinimum = await waitUntil {
            self.app.windows.firstMatch.frame.width >= 900
        }
        recordWindow("wide-after-minimum-drag")
        readrCapture(app, "window-wide-after-minimum-drag")
        XCTAssertTrue(restoredFromMinimum)
        XCTAssertEqual(XCUIDevice.shared.orientation, .landscapeLeft)
        readrSetYueduSidebar(open: true, in: app)
        XCTAssertTrue(readrYueduSecondaryControl("readrSidebarLibrary", in: app)
            .waitForHittable(timeout: 8))
        readrSetYueduSidebar(open: false, in: app)
        readrYueduAssertPrimaryTabs(in: app, regular: true)
        readrAssertToolbarControls(in: app)
        assertLibraryState(bookIdentifier)
        readrTap("libraryActionsMenu", in: app)
        readrAssertNativeControl(app.buttons["aiChatToolbarButton"], app: app)
        app.buttons["aiChatToolbarButton"].tap()
        XCTAssertTrue(aiDone.firstMatch.waitForHittable(timeout: 8))
        aiDone.firstMatch.tap()
        XCTAssertTrue(aiDone.firstMatch.waitForDisappearance(timeout: 5))
        readrCapture(app, "window-wide-restored-after-minimum")

        try await verifyOpenReaderDraftAcrossResize()
        assertLibraryState(bookIdentifier)
    }

    func testReaderDraftAcrossNativeResize() async throws {
        app = readrLaunch(seed: .epubFixture, mockAI: true)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        XCUIDevice.shared.orientation = .landscapeLeft
        // The system persists a window left narrow by a previous session.
        // Restore via the native handle before starting the draft scenario.
        let landscape = await waitUntil { XCUIDevice.shared.orientation == .landscapeLeft }
        XCTAssertTrue(landscape)
        let window = app.windows.firstMatch
        if window.frame.width < 900 {
            _ = nativeResizeGrabber()
            let frame = window.frame
            let origin = window.coordinate(withNormalizedOffset: .zero)
            let handle = origin.withOffset(CGVector(dx: frame.width - 10, dy: frame.height - 10))
            let corner = origin.withOffset(CGVector(
                dx: frame.width + frame.minX - 10, dy: frame.height - 10))
            handle.press(forDuration: 0.2, thenDragTo: corner)
        }
        let isWide = await waitUntil { self.app.windows.firstMatch.frame.width >= 900 }
        XCTAssertTrue(isWide)
        readrShowAllBooks(in: app)
        readrSetYueduSidebar(open: false, in: app)
        try await verifyOpenReaderDraftAcrossResize()
    }

    private func verifyOpenReaderDraftAcrossResize() async throws {
        // Keep this same reader and AI presentation alive through real window changes.
        // Never submit, reopen, reselect Chat, or retype after the resize.
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        readrTap("readerAIButton", in: app)
        _ = readrPresentationPanel("aiReaderPanel", in: app)
        let modePickers = app.segmentedControls.matching(identifier: "aiReaderTabPicker")
        XCTAssertTrue(modePickers.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(modePickers.count, 1)
        let chatModes = modePickers.firstMatch.buttons.matching(NSPredicate(format: "label == 'Chat'"))
        XCTAssertTrue(chatModes.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(chatModes.count, 1)
        chatModes.firstMatch.tap()
        let draft = "Unsent draft retained across native iPad window resizing"
        let draftInputs = app.descendants(matching: .any).matching(identifier: "chatInputField")
        XCTAssertTrue(draftInputs.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(draftInputs.count, 1)
        draftInputs.firstMatch.tap()
        draftInputs.firstMatch.typeText(draft)
        readrTap("chatKeyboardDoneButton", in: app)
        XCTAssertTrue(app.keyboards.firstMatch.waitForDisappearance(timeout: 5))
        assertReaderChatDraft(draft, embeddedHeader: true)
        recordWindow("ai-draft-wide-before-resize")
        readrCapture(app, "window-ai-draft-wide-before-resize")

        _ = nativeResizeGrabber()
        let inspectorWindow = app.windows.firstMatch
        let inspectorWideFrame = inspectorWindow.frame
        XCTAssertGreaterThanOrEqual(inspectorWideFrame.width, 900)
        let inspectorOrigin = inspectorWindow.coordinate(withNormalizedOffset: .zero)
        let inspectorNarrowStart = inspectorOrigin.withOffset(CGVector(
            dx: inspectorWideFrame.width - 10, dy: inspectorWideFrame.height - 10
        ))
        let inspectorNarrowEnd = inspectorOrigin.withOffset(CGVector(
            dx: inspectorWideFrame.width / 2 + 320 / 2 - 10,
            dy: inspectorWideFrame.height - 30
        ))
        inspectorNarrowStart.press(forDuration: 0.2, thenDragTo: inspectorNarrowEnd)
        let inspectorNarrowed = await waitUntil {
            self.app.windows.firstMatch.frame.width > 0
                && self.app.windows.firstMatch.frame.width < 500
        }
        recordWindow("ai-draft-after-native-minimum-drag")
        readrCapture(app, "window-ai-draft-after-native-minimum-drag")
        XCTAssertTrue(inspectorNarrowed, "The open AI inspector must cross into the actual compact window presentation")
        XCTAssertEqual(XCUIDevice.shared.orientation, .landscapeLeft)
        assertReaderChatDraft(draft, embeddedHeader: false)

        _ = nativeResizeGrabber()
        let inspectorNarrowWindow = app.windows.firstMatch
        let inspectorNarrowFrame = inspectorNarrowWindow.frame
        let inspectorRestoreOrigin = inspectorNarrowWindow.coordinate(withNormalizedOffset: .zero)
        let inspectorRestoreStart = inspectorRestoreOrigin.withOffset(CGVector(
            dx: inspectorNarrowFrame.width - 10, dy: inspectorNarrowFrame.height - 10
        ))
        let inspectorRestoreEnd = inspectorRestoreOrigin.withOffset(CGVector(
            dx: inspectorWideFrame.maxX - 10 - inspectorNarrowFrame.minX,
            dy: inspectorWideFrame.maxY - 10 - inspectorNarrowFrame.minY
        ))
        inspectorRestoreStart.press(forDuration: 0.2, thenDragTo: inspectorRestoreEnd)
        let inspectorWidened = await waitUntil { self.app.windows.firstMatch.frame.width >= 900 }
        recordWindow("ai-draft-after-native-widen-drag")
        readrCapture(app, "window-ai-draft-after-native-widen-drag")
        XCTAssertTrue(inspectorWidened)
        XCTAssertEqual(XCUIDevice.shared.orientation, .landscapeLeft)
        assertReaderChatDraft(draft, embeddedHeader: true)
        readrTap("aiPanelDoneButton", in: app)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "aiReaderPanel")
            .firstMatch.waitForDisappearance(timeout: 5))
        readrRevealChrome(in: app)
        readrTap("readerBackButton", in: app)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 8))
    }

    private func assertReaderChatDraft(_ draft: String, embeddedHeader: Bool) {
        _ = readrPresentationPanel("readrReaderInspector", in: app)
        _ = readrPresentationPanel("aiReaderPanel", in: app)
        let headers = app.descendants(matching: .any).matching(identifier: "readrAIInspectorHeader")
        if embeddedHeader {
            XCTAssertTrue(headers.firstMatch.waitForExistence(timeout: 8))
            XCTAssertEqual(headers.count, 1)
        } else {
            XCTAssertTrue(headers.firstMatch.waitForDisappearance(timeout: 8))
            XCTAssertEqual(headers.count, 0)
        }
        let modes = app.segmentedControls.matching(identifier: "aiReaderTabPicker")
        XCTAssertTrue(modes.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(modes.count, 1)
        let chat = modes.firstMatch.buttons.matching(NSPredicate(format: "label == 'Chat'"))
        XCTAssertTrue(chat.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(chat.count, 1)
        XCTAssertTrue(chat.firstMatch.isSelected, "Resizing must retain the selected Chat mode")
        let inputs = app.descendants(matching: .any).matching(identifier: "chatInputField")
        XCTAssertTrue(inputs.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(inputs.count, 1)
        readrAssertNativeControl(inputs.firstMatch, app: app)
        XCTAssertEqual(inputs.firstMatch.value as? String, draft,
                       "The original unsent draft must survive without retyping or submission")
    }

    private func assertNativeSheetControl(
        _ element: XCUIElement,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        // Native sheets can be scaled by iPadOS inside a freeform window.
        // XCUIElement.frame is the composited screen frame, not the unscaled
        // app-authored 44pt target. Keep strict 44pt checks on app chrome/More;
        // here prove exact identity, reachability, bounds, and real dismissal.
        XCTAssertTrue(element.waitForHittable(timeout: 8), file: file, line: line)
        XCTAssertFalse(element.identifier.isEmpty, file: file, line: line)
        XCTAssertEqual(app.buttons.matching(identifier: element.identifier).count, 1,
                       "One native sheet action must expose this exact ID", file: file, line: line)
        XCTAssertTrue(element.isEnabled, file: file, line: line)
        let frame = element.frame
        XCTAssertFalse(frame.isEmpty, file: file, line: line)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(frame),
                      "Native sheet control must fit inside the actual app window: \(frame)",
                      file: file, line: line)
    }

    private func framesMatch(_ actual: CGRect, _ expected: CGRect) -> Bool {
        abs(actual.minX - expected.minX) <= 1 && abs(actual.minY - expected.minY) <= 1
            && abs(actual.width - expected.width) <= 1 && abs(actual.height - expected.height) <= 1
    }

    private func assertFrame(
        _ actual: CGRect, matches expected: CGRect, label: String,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        // One point permits display-coordinate quantization, not a status-bar-height jump.
        XCTAssertEqual(actual.minX, expected.minX, accuracy: 1, label, file: file, line: line)
        XCTAssertEqual(actual.minY, expected.minY, accuracy: 1, label, file: file, line: line)
        XCTAssertEqual(actual.width, expected.width, accuracy: 1, label, file: file, line: line)
        XCTAssertEqual(actual.height, expected.height, accuracy: 1, label, file: file, line: line)
    }

    private func nativeResizeGrabber() -> XCUIElement {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let matches = springboard.otherElements.matching(identifier: "resize-grabber")
        XCTAssertTrue(matches.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(matches.count, 1)
        XCTAssertTrue(matches.firstMatch.isEnabled)
        return matches.firstMatch
    }

    private func assertLibraryState(_ bookIdentifier: String) {
        XCTAssertTrue(app.buttons[bookIdentifier].waitForHittable(timeout: 8))
        XCTAssertEqual(app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'bookRow_'")
        ).count, 1, "List mode and the same real fixture must survive resizing")
        let sort = readrLibrarySortControl(in: app)
        XCTAssertEqual(sort.label, "Sort books")
        readrAssertNativeControl(sort, app: app)
        sort.tap()
        let selectedSort = app.buttons["Date Added"]
        XCTAssertTrue(selectedSort.waitForHittable(timeout: 5))
        XCTAssertTrue(selectedSort.isSelected,
                      "The native Picker must retain Date Added before this dismissal tap")
        selectedSort.tap()
        readrTap("libraryActionsMenu", in: app)
        let source = app.buttons["homeSourceMenu"]
        readrAssertNativeControl(source, app: app)
        XCTAssertEqual(source.label, "Reading source · Library")
        if let value = source.value as? String, !value.isEmpty {
            XCTAssertEqual(value, "Library")
        }
        source.tap()
        let library = app.readingSourceLibraryButton
        let sourceReady = library.waitForHittable(timeout: 5)
        readrCapture(app, "window-source-picker")
        XCTAssertTrue(sourceReady)
        XCTAssertTrue(library.isSelected, "The native picker must retain Library across resize")
        XCTAssertFalse(app.buttons["HebrewBooks"].isSelected)
        library.tap()
    }

    private func recordWindow(_ label: String) {
        let attachment = XCTAttachment(string:
            "orientation=\(XCUIDevice.shared.orientation.rawValue)\n"
                + "window=\(app.windows.firstMatch.frame)\n"
                + "appState=\(app.state.rawValue)\n"
        )
        attachment.name = "native-window-" + label
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func recordRestoredChrome(_ label: String, since started: Date) {
        var lines = ["elapsedSeconds=\(Date().timeIntervalSince(started))"]
        for id in ["readerBackButton", "readerSearchButton", "readerBookmarkButton", "readerMoreButton"] {
            let element = app.buttons[id]
            lines.append("\(id)=\(element.exists ? String(describing: element.frame) : "absent")")
        }
        for statusBar in app.descendants(matching: .statusBar).allElementsBoundByIndex {
            lines.append("statusBar=\(statusBar.frame)")
        }
        let headings = app.webViews["epubReaderContainer"].staticTexts.matching(
            NSPredicate(format: "label == 'CHAPTER ONE' OR label == 'Chapter One'")
        ).allElementsBoundByIndex
        for heading in headings { lines.append("\(heading.label)=\(heading.frame)") }
        let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
        attachment.name = "restored-chrome-geometry-" + label
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func waitUntil(
        timeout: TimeInterval = 8, _ condition: @MainActor () -> Bool
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return condition()
    }
}


/// The section's actual layout picker, UserDefaults round trip, live renderer
/// and navigation are driven through the app with two local TXT documents.
@MainActor
final class ReadrYueduLayoutTests: XCTestCase {
    private var app: XCUIApplication!
    private let locale = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    private let books = ["Per-Book Settings Test One", "Per-Book Settings Test Two"]
    private let collections = ["Yuedu Layout One", "Yuedu Layout Two"]

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        nonisolated(unsafe) let testCase = self
        MainActor.assumeIsolated {
            if let app = testCase.app, app.state == .runningForeground {
                testCase.readrCapture(app, "layout-exit-" + testCase.name)
                app.terminate()
            }
            testCase.app = nil
        }
    }

    func testYueduExploreSourcesReachableAboveCompactTabs() {
        launchFixture()
        XCTAssertLessThan(app.windows.firstMatch.frame.width, 700)
        showExplore()
        // Yuedu's home draws the reader's sections alone. The sources are in their own tab.
        XCTAssertFalse(app.buttons["yueduSource_books"].exists)
        readrYueduTapPrimary(.sources, in: app)
        let booksSource = app.buttons["yueduSource_books"]
        let libraryTab = readrYueduPrimaryControl(.library, in: app)
        XCTAssertTrue(libraryTab.waitForHittable(timeout: 8))
        XCTAssertTrue(booksSource.waitForHittable(timeout: 8))
        XCTAssertLessThanOrEqual(booksSource.frame.maxY, libraryTab.frame.minY)
        XCTAssertEqual(booksSource.value as? String, "2")
        readrCapture(app, "compact-explore-sources-after-scroll")
        booksSource.tap()
        XCTAssertTrue(libraryBooks().firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(libraryBooks().count, 2)
        readrCapture(app, "compact-explore-sources-library")
    }

    func testYueduExploreBookShelfLayoutsPersistAndOpenBooks() {
        verifyBookLayouts(["readingCard", "compactReadingCard", "row", "multiRow", "coverGrid", "list"])
    }

    func testYueduExploreFeaturedLayoutsPersistAndOpenBooks() {
        verifyBookLayouts(["featured", "largeRow", "colorBand", "heroGrid", "heroCards"])
    }

    func testYueduExploreCollectionLayoutsPersistAndOpenRealContent() {
        launchFixture()
        createPopulatedCollections()
        showExplore()
        // Yuedu draws a section's own lists. All Books' lists are the collections.
        openSectionForm("Recently Added")
        readrTap("homeSection.source", in: app)
        readrTap("homePicker.item.All Books", in: app)
        editedSection = "All Books"
        leaveSectionForm()
        exitEditor()

        for style in ["collection", "categoryCards", "collageCards", "bannerCards",
                      "chart", "groupedShelves", "genreList"] {
            XCTContext.runActivity(named: "Explore layout: " + style) { _ in
                let shelf = selectAndRestore(style, showsCollections: true)
                let prefix: String
                switch style {
                case "chart": prefix = "home.chart.header."
                case "groupedShelves": prefix = "home.shelf.header."
                default: prefix = "home.collection.local."
                }
                let collection = shelf.buttons[prefix + collections[0]]
                reveal(collection, in: explore, label: style)
                XCTAssertEqual(shelf.buttons.matching(identifier: prefix + collections[0]).count, 1)
                XCTAssertEqual(collection.label, collections[0])
                if style == "chart" || style == "groupedShelves" {
                    let renderedBook = shelf.buttons.matching(NSPredicate(
                        format: "identifier BEGINSWITH 'home.card.library.' AND label CONTAINS %@", books[0]))
                    XCTAssertTrue(renderedBook.firstMatch.waitForExistence(timeout: 8), style)
                    XCTAssertEqual(renderedBook.count, 1, style)
                }
                readrCapture(app, "yuedu-explore-layout-" + style)
                collection.tap()

                // As Yuedu's shelf groups do, a collection opens its own page over the home.
                XCTAssertTrue(app.navigationBars[collections[0]].waitForExistence(timeout: 8), style)
                let page = app.descendants(matching: .any).matching(identifier: "homeListPage").firstMatch
                XCTAssertTrue(page.waitForExistence(timeout: 8), style)
                let visibleBooks = page.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home.card.library.'"))
                let member = visibleBooks.matching(NSPredicate(format: "label CONTAINS %@", books[0]))
                XCTAssertTrue(member.firstMatch.waitForHittable(timeout: 8), style)
                XCTAssertEqual(visibleBooks.count, 1, "The selected collection must filter the actual library")
                for book in visibleBooks.allElementsBoundByIndex {
                    XCTAssertFalse(book.label.contains(books[1]), style)
                }
                let reader = openRealBook(member.firstMatch)
                XCTAssertTrue(reader.waitForHittable(timeout: 8), style)
                readrTap("readerBackButton", in: app)
                XCTAssertTrue(member.firstMatch.waitForHittable(timeout: 8), style)
                leaveSectionForm()
            }
        }
        restoreDefaultLayout()
        openSectionForm("All Books")
        readrTap("homeSection.source", in: app)
        readrTap("homePicker.item.Recently Added", in: app)
        editedSection = "Recently Added"
        leaveSectionForm()
        exitEditor()
    }

    private func verifyBookLayouts(_ styles: [String]) {
        launchFixture()
        showExplore()
        for style in styles {
            XCTContext.runActivity(named: "Explore layout: " + style) { _ in
                let shelf = selectAndRestore(style, showsCollections: false)
                let book = shelf.buttons.matching(NSPredicate(
                    format: "identifier BEGINSWITH 'recentCard_' AND label CONTAINS %@", books[1]))
                let card = book.firstMatch
                reveal(card, in: explore, label: style)
                XCTAssertEqual(book.count, 1, style)
                assertBookGeometry(style, leadingCard: card, in: shelf)
                readrCapture(app, "yuedu-explore-layout-" + style)
                _ = openRealBook(card)
                readrTap("readerBackButton", in: app)
                XCTAssertTrue(explore.waitForExistence(timeout: 8), style)
            }
        }
        restoreDefaultLayout()
    }

    private func assertBookGeometry(_ style: String, leadingCard: XCUIElement, in shelf: XCUIElement) {
        guard ["row", "multiRow", "coverGrid", "list", "heroGrid"].contains(style) else { return }
        let otherCard = shelf.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'recentCard_' AND label CONTAINS %@", books[0])).firstMatch
        XCTAssertTrue(otherCard.waitForExistence(timeout: 8), style)
        let leading = leadingCard.frame
        let other = otherCard.frame
        XCTAssertFalse(leading.isEmpty, style)
        XCTAssertFalse(other.isEmpty, style)
        switch style {
        case "row", "coverGrid":
            XCTAssertEqual(leading.minY, other.minY, accuracy: 2, style)
            XCTAssertLessThanOrEqual(leading.maxX, other.minX + 2, style)
        case "multiRow", "list":
            XCTAssertEqual(leading.minX, other.minX, accuracy: 2, style)
            XCTAssertLessThanOrEqual(leading.maxY, other.minY + 2, style)
        case "heroGrid":
            XCTAssertGreaterThan(leading.width, other.width, "The lead cover must be larger")
            XCTAssertLessThanOrEqual(leading.maxX, other.minX + 2, style)
        default: break
        }
    }

    private func launchFixture() {
        app = launchApp(seed: .twoBooks, colorScheme: .light, resetPreferences: true,
                        extraLaunchArguments: locale)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 12))
    }

    private var explore: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "readrHomeView").firstMatch
    }

    private var gallery: XCUIElement {
        app.scrollViews["homeSection.layoutChoice.gallery"].firstMatch
    }

    private func showExplore() {
        if !explore.exists { readrYueduTapPrimary(.explore, in: app) }
        XCTAssertTrue(explore.waitForExistence(timeout: 8))
    }

    private func libraryBooks() -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"))
    }

    private func openRealBook(_ book: XCUIElement) -> XCUIElement {
        XCTAssertTrue(book.waitForHittable(timeout: 8))
        book.tap()
        readrRevealChrome(in: app)
        let text = app.textViews.firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 25))
        XCTAssertGreaterThan(((text.value as? String) ?? text.label).count, 40)
        XCTAssertFalse(app.descendants(matching: .any)["txtReaderError"].firstMatch.exists)
        return text
    }

    private func createPopulatedCollections() {
        readrYueduTapPrimary(.library, in: app)
        readrTapLibraryAction("collectionsToolbarButton", in: app)
        for name in collections {
            readrTap("newCollectionButton", in: app)
            let field = app.textFields["newCollectionTextField"]
            XCTAssertTrue(field.waitForHittable(timeout: 8), name)
            field.tap()
            field.typeText(name)
            readrTap("addCollectionButton", in: app)
            XCTAssertTrue(app.buttons["collectionFilterRow_" + name].waitForExistence(timeout: 8))
        }
        readrTap("filterDoneButton", in: app)

        for (name, title) in zip(collections, books) {
            let matches = libraryBooks().matching(NSPredicate(format: "label CONTAINS %@", title))
            XCTAssertTrue(matches.firstMatch.waitForHittable(timeout: 8), title)
            XCTAssertEqual(matches.count, 1, title)
            matches.firstMatch.press(forDuration: 1.2)
            readrTap("addToCollectionMenu", in: app)
            // UIKit projects nested context menus as a separate collection
            // with the action labels and folder icons, stripping SwiftUI IDs.
            let menus = app.collectionViews.containing(.button, identifier: collections[0])
                .containing(.button, identifier: collections[1])
            XCTAssertTrue(menus.firstMatch.waitForExistence(timeout: 8))
            XCTAssertEqual(menus.count, 1)
            let choices = menus.firstMatch.buttons.matching(NSPredicate(format: "label == %@", name))
            XCTAssertEqual(choices.count, 1, name)
            let item = choices.firstMatch
            XCTAssertTrue(item.waitForHittable(timeout: 8), name)
            XCTAssertTrue(item.images["folder"].exists, name)
            item.tap()
            XCTAssertTrue(item.waitForDisappearance(timeout: 8), name)
        }
    }

    private func openHomeEditor(editLabel: String = "Edit Home", doneLabel: String = "Done") {
        let edit = app.buttons["yueduHomeEdit"]
        for _ in 0..<8 where !edit.isHittable { explore.swipeUp() }
        XCTAssertTrue(edit.waitForHittable(timeout: 8))
        XCTAssertEqual(edit.label, editLabel)
        edit.tap()
        XCTAssertTrue(edit.wait(for: \.label, toEqual: doneLabel, timeout: 8))
    }

    func testYueduHebrewHomeEditorFooterAndToolbar() {
        app = launchApp(seed: .twoBooks, colorScheme: .light, resetPreferences: true,
                        extraLaunchArguments: ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"])
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 12))
        showExplore()
        openHomeEditor(editLabel: "עריכת דף הבית", doneLabel: "סיום")
        let done = app.buttons["home.editDoneBar"]
        XCTAssertTrue(done.waitForHittable(timeout: 8))
        XCTAssertEqual(done.label, "סיום")
        done.tap()
        XCTAssertTrue(app.buttons["yueduHomeEdit"].wait(for: \.label, toEqual: "עריכת דף הבית", timeout: 8))
    }

    func testYueduDragSectionPersistsOrderAndRestoresIt() {
        launchFixture()
        func enterEditor() -> [XCUIElement] {
            showExplore()
            openHomeEditor()
            let cards = ["Continue Reading", "Recently Added"].map { title in
                let cards = app.buttons.matching(NSPredicate(
                    format: "identifier BEGINSWITH 'homeEditor.section.' AND label == %@", title))
                XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 8))
                XCTAssertEqual(cards.count, 1)
                return cards.firstMatch
            }
            for _ in 0..<8 where !cards.allSatisfy(\.isHittable) { explore.swipeDown() }
            XCTAssertTrue(cards.allSatisfy(\.isHittable))
            return cards
        }
        func drag(_ cards: [XCUIElement]) {
            let start = cards[0].coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5))
            let end = cards[1].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 1.2, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.6)
            XCTAssertFalse(gallery.exists)
        }
        let initial = enterEditor()
        let identifiers = initial.map(\.identifier)
        let firstWasAbove = initial[0].frame.midY < initial[1].frame.midY
        readrCapture(app, "explore-order-before")
        drag(initial)
        let orderAfterDrop = initial[0].frame.midY < initial[1].frame.midY
        readrCapture(app, "explore-order-immediately-after-drop")
        XCTAssertNotEqual(orderAfterDrop, firstWasAbove)
        exitEditor()
        app.terminate()
        app = launchApp(seed: .keepExisting, colorScheme: .light, extraLaunchArguments: locale)
        let restored = enterEditor()
        XCTAssertEqual(restored.map(\.identifier), identifiers)
        XCTAssertNotEqual(restored[0].frame.midY < restored[1].frame.midY, firstWasAbove)
        readrCapture(app, "explore-order-after-relaunch")
        drag(restored)
        XCTAssertEqual(restored[0].frame.midY < restored[1].frame.midY, firstWasAbove)
        exitEditor()
    }

    /// The name of the section under test: its source's, which the collections' test changes.
    private var editedSection = "Recently Added"

    /// The card opens Yuedu's section form, and the form's layout row the gallery.
    private func openRecentlyAddedGallery() -> String {
        let sectionID = openSectionForm(editedSection)
        let layout = app.buttons["homeSection.layout"]
        let form = app.collectionViews.firstMatch
        for _ in 0..<8 where !layout.isHittable { form.swipeUp() }
        XCTAssertTrue(layout.waitForHittable(timeout: 8))
        layout.tap()
        XCTAssertTrue(gallery.waitForHittable(timeout: 8), "The layout row must open the gallery")
        return sectionID
    }

    /// Back from a page the home pushed, or from the gallery to the form.
    private func goBack() {
        let back = app.navigationBars.firstMatch.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForHittable(timeout: 8))
        back.tap()
    }

    private func leaveSectionForm() {
        goBack()
        XCTAssertTrue(explore.waitForExistence(timeout: 8))
    }

    @discardableResult
    private func openSectionForm(_ title: String) -> String {
        openHomeEditor()

        let editorCards = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH 'homeEditor.section.' AND label == %@", title))
        let card = editorCards.firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        XCTAssertEqual(editorCards.count, 1)
        let sectionID = String(card.identifier.dropFirst("homeEditor.section.".count))
        XCTAssertNotNil(UUID(uuidString: sectionID))
        let window = app.windows.firstMatch
        // The editor's AX overlay supplies VoiceOver actions. A physical
        // tap lands on the section card gesture underneath that overlay.
        for _ in 0..<8 where card.frame.intersection(window.frame).height < 44 { explore.swipeDown() }
        let target = card.frame.intersection(window.frame)
        let visibleCard = !target.isNull && target.height >= 44 && target.width >= 44
        XCTAssertTrue(visibleCard, "The real editor card must be on screen: " + title)
        if visibleCard {
            window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                dx: target.midX - window.frame.minX, dy: target.midY - window.frame.minY)).tap()
        }
        let field = app.textFields["homeSection.title"]
        let form = app.collectionViews.firstMatch
        for _ in 0..<8 where !field.exists { form.swipeUp() }
        if !field.exists { readrCapture(app, "yuedu-section-form-did-not-open") }
        XCTAssertTrue(field.exists, "A physical tap on the card must open the section's form: " + title)
        return sectionID
    }

    private func layoutChoice(_ style: String) -> XCUIElement {
        let identifier = "homeSection.layoutChoice." + style
        let matches = gallery.buttons.matching(identifier: identifier)
        let choice = matches.firstMatch
        reveal(choice, in: gallery, label: style, maxSwipes: 30)
        XCTAssertEqual(matches.count, 1, style)
        return choice
    }

    private func reveal(_ element: XCUIElement, in scroll: XCUIElement,
                        label: String, maxSwipes: Int = 8) {
        XCTAssertTrue(scroll.waitForHittable(timeout: 8), label)
        for _ in 0..<maxSwipes {
            if element.exists && element.isHittable { return }
            scroll.swipeUp()
        }
        XCTAssertTrue(element.waitForHittable(timeout: 8), label)
    }

    private func exitEditor() {
        XCTAssertTrue(gallery.waitForDisappearance(timeout: 8))
        let done = app.buttons["yueduHomeEdit"]
        for _ in 0..<8 where !done.isHittable { explore.swipeUp() }
        XCTAssertTrue(done.waitForHittable(timeout: 8))
        XCTAssertEqual(done.label, "Done")
        done.tap()
        XCTAssertTrue(done.wait(for: \.label, toEqual: "Edit Home", timeout: 8))
    }

    private func selectAndRestore(_ style: String, showsCollections: Bool) -> XCUIElement {
        let sectionID = openRecentlyAddedGallery()
        let choice = layoutChoice(style)
        let layoutTitle = choice.label
        XCTAssertFalse(layoutTitle.isEmpty, style)
        choice.tap()
        XCTAssertTrue(gallery.waitForDisappearance(timeout: 8))
        leaveSectionForm()
        exitEditor()

        let shelfID = showsCollections ? "yueduHomeSection." + sectionID : "recentlyAddedRail"
        let shelf = explore.descendants(matching: .any).matching(identifier: shelfID).firstMatch
        XCTAssertTrue(shelf.waitForExistence(timeout: 8), style)
        XCTAssertEqual(shelf.value as? String, layoutTitle, style)

        app.terminate()
        app = launchApp(seed: .keepExisting, colorScheme: .light, extraLaunchArguments: locale)
        showExplore()
        XCTAssertEqual(openRecentlyAddedGallery(), sectionID, "The same persisted section must reopen")
        let saved = layoutChoice(style)
        XCTAssertTrue(saved.isSelected, "The native layout picker must preserve " + style + " after relaunch")
        XCTAssertEqual(saved.label, layoutTitle)
        goBack()
        XCTAssertTrue(gallery.waitForDisappearance(timeout: 8))
        leaveSectionForm()
        exitEditor()

        let restored = explore.descendants(matching: .any).matching(identifier: shelfID).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 8), style)
        XCTAssertEqual(restored.value as? String, layoutTitle, style)
        return restored
    }

    private func restoreDefaultLayout() {
        _ = openRecentlyAddedGallery()
        layoutChoice("row").tap()
        XCTAssertTrue(gallery.waitForDisappearance(timeout: 8))
        leaveSectionForm()
        exitEditor()
    }
}

@MainActor
private extension XCUIApplication {
    // The selected Library tab and its native child both use the same label
    // as this picker choice. Neither may satisfy the source selection check.
    var readingSourceLibraryButton: XCUIElement {
        buttons.matching(NSPredicate(
            format: "label == %@ AND identifier != %@", "Library", "yueduRootTab_bookshelf"
        )).element
    }
}
