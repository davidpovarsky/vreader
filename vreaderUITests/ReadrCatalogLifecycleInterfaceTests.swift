import XCTest

/// Drives the Library catalog source through its real downloader, BookImporter
/// and persistent PDF reader. The fixture server never creates app records.
@MainActor
final class ReadrCatalogLifecycleInterfaceTests: XCTestCase {
    var app: XCUIApplication!
    private let pdfBytes = 103_793

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() async throws {
        if let app {
            readrCapture(app, "catalog-lifecycle-end")
            if (testRun?.failureCount ?? 0) == 0 { app.terminate() }
        }
        app = nil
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
        closeReader()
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
        closeReader()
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
        closeReader()
        let retainedDuplicate = await waitForOneSavedPDF()
        XCTAssertEqual(retainedDuplicate.identifier, storedID)
        let finalServer = try await fixture.state()
        XCTAssertGreaterThanOrEqual(finalServer.feedRequests, 3)
        XCTAssertGreaterThanOrEqual(finalServer.pdfDownloads, 3)
        XCTAssertEqual(finalServer.pdfBytesSent, finalServer.pdfDownloads * pdfBytes)
        try await readrAttachFixtureState(fixture, name: "catalog-real-acquisition-persistence-receipt")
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
        _ = readrFixtureElement("opdsEmptyState", in: app)
        readrFixtureButton("opdsAddCatalog", in: app).tap()
        let name = readrFixtureElement("opdsCatalogNameField", in: app)
        name.tap()
        name.typeText(ReadrUIFixtureServer.catalogTitle)
        let url = readrFixtureElement("opdsCatalogURLField", in: app)
        url.tap()
        url.typeText(fixture.catalogURL.absoluteString)
        XCTAssertEqual(url.value as? String, fixture.catalogURL.absoluteString)
        readrCapture(app, "catalog-add-real-loopback-feed")
        readrFixtureButton("opdsCatalogSaveButton", in: app).tap()
        XCTAssertTrue(app.navigationBars["Add Catalog"].waitForDisappearance(timeout: 8))
        XCTAssertTrue(app.keyboards.element.waitForDisappearance(timeout: 8))
        _ = readrFixtureElement("opdsCatalogList", in: app)
        readrFixtureButton("opdsCatalogsDoneButton", in: app).tap()
        XCTAssertTrue(manager.element.waitForDisappearance(timeout: 8))
    }

    private func openCatalogPDF() {
        readrTapLibraryAction("homeSourceMenu", in: app)
        let catalog = app.buttons.matching(NSPredicate(format: "label == %@", ReadrUIFixtureServer.catalogTitle))
        XCTAssertTrue(catalog.element.waitForHittable(timeout: 8))
        XCTAssertEqual(catalog.count, 1)
        catalog.element.tap()
        let entry = app.buttons.matching(NSPredicate(format: "label == %@", "Open " + ReadrUIFixtureServer.bookTitle))
        XCTAssertTrue(entry.element.waitForHittable(timeout: 20))
        XCTAssertEqual(entry.count, 1, "One actual acquisition entry must arrive from the OPDS feed")
        readrCapture(app, "catalog-real-acquisition-entry")
        entry.element.tap()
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

    private func closeReader() {
        readrRevealChrome(in: app)
        readrFixtureButton("readerBackButton", in: app).tap()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
    }
}
