import Foundation
import XCTest

/// Drives native OPDS routes, live feeds, and persistent PDF acquisition.
/// The loopback fixtures never create or modify app records.
@MainActor
final class ReadrCatalogLifecycleInterfaceTests: XCTestCase {
    var app: XCUIApplication!
    private let pdfBytes = 103_793

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    // Not async: after a failure an async teardown never returned, and the run stood still.
    override func tearDownWithError() throws {
        nonisolated(unsafe) let testCase = self
        MainActor.assumeIsolated {
            if let app = testCase.app {
                testCase.readrCapture(app, "catalog-lifecycle-end")
                app.terminate()
            }
            testCase.app = nil
        }
    }

    func testTransientCatalogSaveAndUnsavedCleanupUseRealPersistentPDFImport() async throws {
        let fixture = try ReadrUIFixtureServer()
        let initialServer = try await fixture.state()
        XCTAssertEqual(initialServer.pdfDownloads, 0, "This gate needs its own catalog fixture run")
        app = readrLaunchIsolatedFixtureApp()
        assertEmptyLibrary()
        addCatalogThroughExistingForm(fixture)

        // Opening the acquisition from the Library source creates a real
        // transient import. The old OPDSBrowser download screen is not used.
        openCatalogPDF()
        let unsaved = readrFixtureButton("catalogSaveToLibrary", in: app)
        XCTAssertEqual(unsaved.label, "Save to Library")
        XCTAssertGreaterThanOrEqual(unsaved.frame.width, 44)
        XCTAssertGreaterThanOrEqual(unsaved.frame.height, 44)
        readrCapture(app, "catalog-unsaved-real-pdf-single-save")
        closeCatalogReader()
        await waitForEmptyLibrary()
        try await readrAttachFixtureState(fixture, name: "catalog-first-import-then-unsaved-row-cleanup")
        readrCapture(app, "catalog-unsaved-import-removed-from-library")

        // A fresh process must also see no record: this cannot pass by merely
        // hiding an in-memory row. Physical sandbox-file removal is separately
        // inspected by the native evidence owner, not inferred from this UI.
        app.terminate()
        app = readrLaunchIsolatedFixtureApp()
        assertEmptyLibrary()
        openCatalogPDF()
        let save = readrFixtureButton("catalogSaveToLibrary", in: app)
        save.tap()
        XCTAssertTrue(save.waitForDisappearance(timeout: 10),
                      "Save must disappear in the same open reader after the actual save")
        assertOriginalPDFPageOne()
        XCTAssertEqual(app.buttons.matching(identifier: "catalogSaveToLibrary").count, 0)
        readrCapture(app, "catalog-save-committed-button-removed")
        closeCatalogReader()
        let stored = await waitForOneSavedPDF()
        let storedID = stored.identifier
        let canonical = "pdf:\(ReadrUIFixtureServer.pdfSHA256):\(pdfBytes)"
        XCTAssertTrue(storedID == "bookCard_\(canonical)" || storedID == "bookRow_\(canonical)",
                      "The visible book must identify the bytes actually downloaded from the fixture")
        XCTAssertTrue(stored.label.contains(ReadrUIFixtureServer.bookTitle))
        readrCapture(app, "catalog-saved-real-import-in-library")

        app.terminate()
        app = readrLaunchIsolatedFixtureApp()
        let reopened = await waitForOneSavedPDF()
        XCTAssertEqual(reopened.identifier, storedID, "A process restart must preserve the actual imported record")
        reopened.tap()
        assertOriginalPDFPageOne()
        XCTAssertFalse(app.buttons["catalogSaveToLibrary"].exists,
                       "The ordinary local reader must not show a catalog Save action")
        readrCapture(app, "catalog-saved-pdf-reopened-from-local-library")
        closeReader()

        // A later catalog open of the same real bytes is a duplicate import,
        // not a new transient session, and leaving it must retain the book.
        openCatalogPDF()
        XCTAssertFalse(app.buttons["catalogSaveToLibrary"].exists)
        closeCatalogReader()
        let retainedDuplicate = await waitForOneSavedPDF()
        XCTAssertEqual(retainedDuplicate.identifier, storedID)
        let finalServer = try await fixture.state()
        XCTAssertGreaterThanOrEqual(finalServer.feedRequests, 3)
        XCTAssertGreaterThanOrEqual(finalServer.pdfDownloads, 3)
        XCTAssertEqual(finalServer.pdfBytesSent, finalServer.pdfDownloads * pdfBytes)
        try await readrAttachFixtureState(fixture, name: "catalog-real-acquisition-persistence-receipt")
    }

    func testNativeSidebarOPDSCatalogRoutesPaginationAndOfflineRecovery() async throws {
        let fixture = try ReadrSidebarOPDSFixture()
        let initial = try await fixture.state()
        XCTAssertFalse(initial.online)
        XCTAssertTrue(initial.requests.isEmpty, "Start a fresh sidebar OPDS fixture for this test")
        app = readrLaunchIsolatedFixtureApp()
        assertEmptyLibrary()

        readrYueduRevealSecondary("readrSidebarCatalogs", in: app).tap()
        let manager = app.navigationBars["OPDS Catalogs"]
        XCTAssertTrue(manager.waitForExistence(timeout: 8))
        saveCatalogInOpenManager(named: fixture.catalogName, url: fixture.catalogURL)
        let catalogID = try savedCatalogID(named: fixture.catalogName)
        readrFixtureButton("opdsCatalogsDoneButton", in: app).tap()
        XCTAssertTrue(manager.waitForDisappearance(timeout: 8))

        let firstPage = feedBook(ReadrSidebarOPDSFixture.firstTitle)
        let secondPage = feedBook(ReadrSidebarOPDSFixture.secondTitle)
        let loadMore = app.buttons["opdsLoadMore"]

        openSidebarCatalog(catalogID, named: fixture.catalogName)
        assertCatalogFetchFailed()
        XCTAssertFalse(firstPage.exists)
        let cold = try await fixture.state()
        XCTAssertTrue(cold.requests.contains(.init(page: 1, served: false)))
        readrCapture(app, "opds-sidebar-cold-origin-unreachable")

        try await fixture.setOnline(true)
        app.buttons["Retry"].tap()
        XCTAssertTrue(firstPage.waitForHittable(timeout: 15))
        XCTAssertTrue(loadMore.waitForHittable(timeout: 8))
        XCTAssertFalse(secondPage.exists)

        try await fixture.setOnline(false)
        XCTAssertTrue(firstPage.isHittable, "The open browser still has its already-loaded first page")
        loadMore.tap()
        XCTAssertTrue(app.staticTexts["opdsPaginationError"].waitForExistence(timeout: 40))
        XCTAssertTrue(loadMore.wait(for: \.label, toEqual: "Retry", timeout: 8))
        XCTAssertTrue(firstPage.isHittable, "A failed next page must leave the existing catalog entries usable")
        XCTAssertFalse(secondPage.exists)
        XCTAssertFalse(feedError.exists)
        let warm = try await fixture.state()
        XCTAssertTrue(warm.requests.dropFirst(cold.requests.count).contains(.init(page: 2, served: false)))
        readrCapture(app, "opds-sidebar-warm-pagination-origin-unreachable")

        try await fixture.setOnline(true)
        loadMore.tap()
        XCTAssertTrue(secondPage.waitForHittable(timeout: 15))
        XCTAssertTrue(firstPage.exists, "The second page must append to the first")
        XCTAssertFalse(feedBook(ReadrSidebarOPDSFixture.repeatedTitle).exists,
                       "The second page repeats the first book's Atom ID with a different title")
        XCTAssertTrue(loadMore.waitForDisappearance(timeout: 8), "The second page has no next link")
        XCTAssertFalse(app.staticTexts["opdsPaginationError"].exists)
        let paged = try await fixture.state()
        XCTAssertEqual(paged.requests.filter(\.served).map(\.page), [1, 2],
                       "Retry must fetch the failed second page without reloading page one")
        readrCapture(app, "opds-sidebar-real-next-page-appended")

        // Page two lives under another directory. Opening a page-one book
        // after appending must still acquire it relative to page one's URL.
        XCTAssertTrue(firstPage.waitForHittable(timeout: 8))
        firstPage.tap()
        readrFixtureButton("opdsBookRead", in: app).tap()
        let page = readrFixtureElement("pdfPageIndicator", in: app, timeout: 30)
        XCTAssertEqual(page.label, "Page 1 of 1")
        readrCapture(app, "opds-sidebar-page-one-acquisition-after-append")
        closeCatalogReader()
        XCTAssertTrue(firstPage.waitForHittable(timeout: 15))
        XCTAssertTrue(secondPage.waitForHittable(timeout: 15))
        XCTAssertFalse(loadMore.exists)
        let returned = try await fixture.state()
        XCTAssertEqual(returned.requests, paged.requests, "Returning from PDF must preserve both pages")
        await waitForEmptyLibrary()
        assertLibraryTitle("Library")
        XCTAssertFalse(firstPage.exists)
        XCTAssertFalse(secondPage.exists)

        try await fixture.setOnline(false)
        app.terminate()
        app = readrLaunchIsolatedFixtureApp()
        openSidebarCatalog(catalogID, named: fixture.catalogName)
        assertCatalogFetchFailed()
        XCTAssertFalse(feedBook(ReadrSidebarOPDSFixture.firstTitle).exists,
                       "A process restart requires the origin to load the feed again")
        XCTAssertFalse(feedBook(ReadrSidebarOPDSFixture.secondTitle).exists)
        let final = try await fixture.state()
        XCTAssertTrue(final.requests.dropFirst(paged.requests.count).contains(.init(page: 1, served: false)))
        XCTAssertEqual(final.requests.filter(\.served).map(\.page), [1, 2])
        XCTAssertEqual(final.downloads, ["catalog/current/books/first.pdf"])
        let receipt = XCTAttachment(data: try JSONEncoder().encode(final),
                                    uniformTypeIdentifier: "public.json")
        receipt.name = "opds-sidebar-origin-request-receipt"
        receipt.lifetime = .keepAlways
        add(receipt)
        readrCapture(app, "opds-sidebar-saved-catalog-after-restart-origin-unreachable")
        assertEmptyLibrary()
        assertLibraryTitle("Library")
        XCTAssertFalse(feedError.exists)
        readrCapture(app, "opds-sidebar-return-to-all-books")

        // The second public feed explicitly permits HTTP caching. Leave it
        // and reopen it offline so a retained view alone cannot pass.
        try await fixture.setOnline(true)
        let cachedName = fixture.catalogName + " Public"
        let publicURL = fixture.catalogURL.deletingLastPathComponent()
            .appendingPathComponent("current/public.xml")
        readrYueduRevealSecondary("readrSidebarCatalogs", in: app).tap()
        XCTAssertTrue(manager.waitForExistence(timeout: 8))
        saveCatalogInOpenManager(named: cachedName, url: publicURL, existingCatalog: catalogID)
        let publicID = try savedCatalogID(named: cachedName)
        readrFixtureButton("opdsCatalogsDoneButton", in: app).tap()
        XCTAssertTrue(manager.waitForDisappearance(timeout: 8))
        openSidebarCatalog(publicID, named: cachedName)
        let cachedEntry = feedBook(ReadrSidebarOPDSFixture.firstTitle)
        XCTAssertTrue(cachedEntry.waitForHittable(timeout: 15))
        let primed = try await fixture.state()
        XCTAssertEqual(primed.requests.dropFirst(final.requests.count).map(\.page), [3])
        assertEmptyLibrary()
        XCTAssertTrue(cachedEntry.waitForDisappearance(timeout: 8))
        try await fixture.setOnline(false)
        openSidebarCatalog(publicID, named: cachedName)
        XCTAssertTrue(cachedEntry.waitForHittable(timeout: 15))
        let offline = try await fixture.state()
        XCTAssertEqual(offline.requests, primed.requests, "Fresh public feed must not contact the offline origin")
        readrCapture(app, "opds-sidebar-public-feed-offline")
        assertEmptyLibrary()
    }

    /// A catalog's card on the home opens the book's page, as upstream; its long press still
    /// reads at once. Needs a fresh container and the loopback fixture, as the tests above.
    func testHomeCatalogCardOpensItsBookPageBeforeTheReader() async throws {
        let fixture = try ReadrUIFixtureServer()
        app = readrLaunchIsolatedFixtureApp()
        assertEmptyLibrary()
        addCatalogThroughExistingForm(fixture)

        _ = readrTapYueduNavigationRoot("explore", in: app)
        readrTap("libraryActionsMenu", in: app)
        readrTap("explore.editHome", in: app)
        readrTap("homeEditor.addSection", in: app)
        readrTap("homeNewSection.layout.row", in: app)
        readrTap("homeSection.source", in: app)
        let catalog = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'homePicker.catalog.' AND label CONTAINS %@", ReadrUIFixtureServer.catalogTitle)).firstMatch
        XCTAssertTrue(catalog.waitForHittable(timeout: 8))
        catalog.tap()
        readrTap("homePicker.item." + ReadrUIFixtureServer.catalogTitle, in: app)
        readrTap("homeSection.add", in: app)
        readrTap("home.editDoneBar", in: app)

        let card = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'home.card.' AND label CONTAINS %@", ReadrUIFixtureServer.bookTitle)).firstMatch
        XCTAssertTrue(card.waitForHittable(timeout: 20))
        let before = try await fixture.state()
        card.tap()
        XCTAssertTrue(app.buttons["opdsBookSave"].waitForHittable(timeout: 8))
        XCTAssertFalse(app.descendants(matching: .any)["pdfPageIndicator"].firstMatch.exists)
        let onPage = try await fixture.state()
        XCTAssertEqual(onPage.pdfDownloads, before.pdfDownloads, "The page downloads nothing by itself")
        readrCapture(app, "home-catalog-book-page")
        readrFixtureButton("opdsBookRead", in: app).tap()
        assertOriginalPDFPageOne()
        closeCatalogReader()

        XCTAssertTrue(card.waitForHittable(timeout: 10), "Back leads to the home the card is on")
        card.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Save to Library"].waitForHittable(timeout: 5))
        let read = app.buttons["Start reading"].firstMatch
        XCTAssertTrue(read.waitForHittable(timeout: 5))
        read.tap()
        assertOriginalPDFPageOne()
        closeReader()
        XCTAssertTrue(card.waitForHittable(timeout: 10), "A long press reads without the book's page")
        XCTAssertFalse(app.buttons["opdsBookRead"].exists)
        await waitForEmptyLibrary()
    }

    private var bookRows: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format:
            "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"))
    }

    private func assertEmptyLibrary() {
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrShowAllBooks(in: app)
        XCTAssertTrue(app.otherElements["emptyLibraryState"].waitForExistence(timeout: 10))
        XCTAssertEqual(bookRows.count, 0, "The runner must supply an isolated empty library")
    }

    private func waitForEmptyLibrary() async {
        readrShowAllBooks(in: app)
        let removed = await readrWaitUntil(timeout: 15) {
            self.bookRows.count == 0 && self.app.otherElements["emptyLibraryState"].exists
        }
        XCTAssertTrue(removed, "Leaving an unsaved catalog reader must complete real record cleanup")
    }

    private func waitForOneSavedPDF() async -> XCUIElement {
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrShowAllBooks(in: app)
        let persisted = await readrWaitUntil(timeout: 15) {
            self.bookRows.count == 1 && self.bookRows.element.isHittable
        }
        XCTAssertTrue(persisted, "Exactly one real saved PDF must remain")
        return bookRows.element
    }

    private func addCatalogThroughExistingForm(_ fixture: ReadrUIFixtureServer) {
        readrTapLibraryAction("opdsCatalogsToolbarButton", in: app)
        let manager = app.navigationBars.matching(identifier: "OPDS Catalogs")
        XCTAssertTrue(manager.element.waitForExistence(timeout: 8))
        XCTAssertEqual(manager.count, 1)
        saveCatalogInOpenManager(named: ReadrUIFixtureServer.catalogTitle, url: fixture.catalogURL)
        readrFixtureButton("opdsCatalogsDoneButton", in: app).tap()
        XCTAssertTrue(manager.element.waitForDisappearance(timeout: 8))
    }

    private func saveCatalogInOpenManager(named catalogName: String, url catalogURL: URL,
                                          existingCatalog: UUID? = nil) {
        if let existingCatalog {
            _ = readrFixtureElement("opdsCatalogList", in: app)
            XCTAssertTrue(app.descendants(matching: .any)["opdsCatalog_" + existingCatalog.uuidString]
                .firstMatch.waitForExistence(timeout: 8))
        } else {
            // With nothing saved the page is the same list, holding only the row that adds one.
            _ = readrFixtureElement("opdsCatalogList", in: app)
            XCTAssertEqual(app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'opdsCatalog_'")).count, 0)
        }
        readrFixtureButton("opdsAddCatalog", in: app).tap()
        let name = readrFixtureElement("opdsCatalogNameField", in: app)
        name.tap()
        name.typeText(catalogName)
        let url = readrFixtureElement("opdsCatalogURLField", in: app)
        url.tap()
        url.typeText(catalogURL.absoluteString)
        XCTAssertEqual(url.value as? String, catalogURL.absoluteString)
        readrCapture(app, "catalog-add-real-loopback-feed")
        readrFixtureButton("opdsCatalogSaveButton", in: app).tap()
        XCTAssertTrue(app.navigationBars["Add Catalog"].waitForDisappearance(timeout: 8))
        XCTAssertTrue(app.keyboards.element.waitForDisappearance(timeout: 8))
        _ = readrFixtureElement("opdsCatalogList", in: app)
    }

    private func savedCatalogID(named name: String) throws -> UUID {
        let prefix = "opdsCatalog_"
        let matches = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", prefix, name))
        XCTAssertTrue(matches.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(matches.count, 1)
        return try XCTUnwrap(UUID(uuidString: String(matches.firstMatch.identifier.dropFirst(prefix.count))))
    }

    private func openSidebarCatalog(_ id: UUID, named name: String) {
        let row = readrYueduRevealSecondary("readrSidebarCatalog_" + id.uuidString, in: app)
        XCTAssertEqual(row.label, name)
        row.tap()
        assertLibraryTitle(name)
        XCTAssertFalse(app.navigationBars["OPDS Catalogs"].exists, "The catalog opens in the root tab")
    }

    private func assertLibraryTitle(_ expected: String) {
        let title = app.staticTexts["readrLibraryTitle"]
        XCTAssertTrue(title.wait(for: \.label, toEqual: expected, timeout: 8), expected)
    }

    private func assertCatalogFetchFailed() {
        XCTAssertTrue(feedError.waitForExistence(timeout: 40))
        XCTAssertTrue(app.buttons["Retry"].waitForHittable(timeout: 8))
    }

    private func openCatalogPDF() {
        // Each saved catalog is a card of the Sources tab.
        readrYueduTapPrimary(.sources, in: app)
        let catalog = app.buttons.matching(NSPredicate(
            format: "label == %@ AND identifier BEGINSWITH 'yueduSource_opds-'", ReadrUIFixtureServer.catalogTitle))
        XCTAssertTrue(catalog.element.waitForHittable(timeout: 8))
        XCTAssertEqual(catalog.count, 1)
        catalog.element.tap()
        let entry = feedBooks(ReadrUIFixtureServer.bookTitle)
        XCTAssertTrue(entry.element.waitForHittable(timeout: 20))
        XCTAssertEqual(entry.count, 1, "One actual acquisition entry must arrive from the OPDS feed")
        readrCapture(app, "catalog-real-acquisition-entry")
        entry.element.tap()
        // The book's own page, where reading starts and saving is a separate action.
        XCTAssertTrue(app.buttons["opdsBookSave"].waitForHittable(timeout: 8))
        readrFixtureButton("opdsBookRead", in: app).tap()
        assertOriginalPDFPageOne()
    }

    private func assertOriginalPDFPageOne() {
        let page = readrFixtureElement("pdfPageIndicator", in: app, timeout: 30)
        XCTAssertEqual(page.label, "Page 1 of 40")
        for id in ["pdfReaderError", "pdfPasswordField", "unsupportedFormatView", "fingerprintErrorView"] {
            XCTAssertFalse(app.descendants(matching: .any).matching(identifier: id).element.exists, id)
        }
        readrRevealChrome(in: app)
    }

    private var feedError: XCUIElement {
        app.descendants(matching: .any)["opdsErrorState"].firstMatch
    }

    /// The feed's rows for a book, whose label also names its author and formats.
    private func feedBooks(_ title: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'opdsAcqEntry_' AND label CONTAINS %@", title))
    }

    private func feedBook(_ title: String) -> XCUIElement { feedBooks(title).firstMatch }

    /// Closes a reader opened from a catalog, then the book's page under it, back to the feed.
    private func closeCatalogReader() {
        closeReader()
        let read = app.buttons["opdsBookRead"]
        XCTAssertTrue(read.waitForHittable(timeout: 10), "The reader returns to the page it was opened from")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(read.waitForDisappearance(timeout: 8))
    }

    private func closeReader() {
        readrRevealChrome(in: app)
        readrFixtureButton("readerBackButton", in: app).tap()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
    }
}

private struct ReadrSidebarOPDSFixture: Sendable {
    static let firstTitle = "Sidebar OPDS First Book"
    static let secondTitle = "Sidebar OPDS Second Book"
    static let repeatedTitle = "Sidebar OPDS Repeated Entry"

    private let fixture: ReadrUIFixtureServer

    init() throws {
        fixture = try ReadrUIFixtureServer()
    }

    var catalogName: String { "OPDS Fixture " + String(fixture.baseURL.lastPathComponent.prefix(8)) }
    var catalogURL: URL { fixture.catalogURL }

    func state() async throws -> State {
        try await control("state")
    }

    func setOnline(_ online: Bool) async throws {
        let result = try await control(online ? "online" : "offline", method: "POST")
        guard result.online == online else {
            throw ReadrUIFixtureServer.FixtureError.configuration("Sidebar OPDS origin did not change mode")
        }
    }

    private func control(_ command: String, method: String = "GET") async throws -> State {
        let url = fixture.baseURL.appendingPathComponent("control/" + command)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        request.httpMethod = method
        if method == "POST" { request.httpBody = Data() }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw ReadrUIFixtureServer.FixtureError.configuration("Start the sidebar OPDS fixture server")
        }
        let result = try JSONDecoder().decode(State.self, from: data)
        guard result.runID == fixture.baseURL.lastPathComponent else {
            throw ReadrUIFixtureServer.FixtureError.configuration("Sidebar OPDS receipt belongs to another run")
        }
        return result
    }

    struct State: Codable, Sendable {
        let runID: String
        let online: Bool
        let requests: [Request]
        let downloads: [String]
    }

    struct Request: Codable, Equatable, Sendable {
        let page: Int
        let served: Bool
    }
}
