import XCTest

/// Uses the previously staged, real file-URL imports. Exact PDFKit range/zoom
/// checks run in native unit tests; these cases prove the real UI route, source
/// text, original-page identity, persistence and scanned-page fallback.
@MainActor
final class ReadrPDFReadingInterfaceTests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() async throws {
        if (testRun?.failureCount ?? 0) == 0, let app {
            readrCapture(app, "pdf-reading-lifecycle-end")
            app.terminate()
        }
        app = nil
    }

    func testTextPDFSearchSelectionAndReadingModeRetainOriginalPageThroughReopen() async throws {
        app = launchPDFReadingApp()
        try await importPDFReadingFixture(named: "readr-text-40-pages.pdf")
        let bookID = try openPDFReadingBook(surface: "pdfPageIndicator")
        await assertOriginalPage(1, total: 40)

        try await searchForUniquePDFAnchor("readr-page-0017-alpha", submitWithReturn: true)
        await assertOriginalPage(17, total: 40)
        readrCapture(app, "pdf-exact-search-original-page-17")

        await choosePDFMode("Reading view", normalizeScroll: true)
        await assertReadingPage(17, total: 40)
        let text = pdfUnique("pdfReadingText")
        let source = text.value as? String ?? text.label
        XCTAssertTrue(source.contains("readr-page-0017-alpha"),
                      "Reading view must show the actual selected PDF page's text")
        XCTAssertFalse(app.buttons["readerPDFThumbnailsButton"].exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "pdfReaderContainer").element.exists,
                       "The retained original renderer must be hidden from accessibility in Reading view")
        readrCapture(app, "pdf-reading-verified-page-17")

        text.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.30)).press(forDuration: 1)
        _ = pdfUnique("selectionPopover")
        for id in ["selectionPopoverCopy", "selectionPopoverNote", "selectionPopoverAskAI",
                   "selectionPopoverRead", "selectionPopoverMore"] {
            _ = pdfButton(id)
        }
        pdfButton("selectionPopoverMore").tap()
        pdfButton("selectionPopoverShowText").tap()
        let selected = pdfUnique("selectionPopoverPreview").label
        XCTAssertFalse(selected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        XCTAssertTrue(source.contains(selected), "The shared menu must retain original page text")
        readrCapture(app, "pdf-reading-shared-native-selection")
        pdfButton("selectionPopoverNote").tap()
        let editor = app.textViews["pdfNoteTextEditor"]
        XCTAssertTrue(editor.waitForHittable(timeout: 8), "PDF note editor was not hittable. Native hierarchy: \(app.debugDescription)")
        let savedNote = "Readr PDF page 17 note saved from its actual text selection"
        editor.tap()
        editor.typeText(savedNote)
        readrCapture(app, "pdf-reading-note-editor")
        let save = pdfButton("pdfNoteSaveButton")
        XCTAssertTrue(save.isEnabled, "The visible note draft must retain its source selection")
        save.tap()
        XCTAssertTrue(editor.waitForDisappearance(timeout: 15))
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "pdfNoteSaveError").element.exists)

        readrRevealChrome(in: app)
        pdfButton("readerNotesButton").tap()
        let inspector = pdfUnique("readrReaderInspector")
        let note = app.staticTexts.matching(NSPredicate(format: "label == %@", savedNote))
        XCTAssertTrue(note.element.waitForExistence(timeout: 12))
        XCTAssertEqual(note.count, 1, "The persisted selection must create exactly one note")
        readrCapture(app, "pdf-reading-note-persisted-in-inspector")
        // Readr's native wide inspector is dismissed by the Notes toolbar
        // action; compact presentations retain the existing Done action.
        // Still require actual dismissal, then verify the same PDF place.
        readrCloseHighlights(in: app)
        XCTAssertTrue(inspector.waitForDisappearance(timeout: 8))
        await assertReadingPage(17, total: 40)

        pdfButton("pdfReadingNextPage").tap()
        await assertReadingPage(18, total: 40)
        let nextText = pdfUnique("pdfReadingText")
        XCTAssertTrue((nextText.value as? String ?? nextText.label).contains("readr-page-0018-alpha"))
        try await searchForUniquePDFAnchor("readr-page-0017-alpha")
        await assertReadingPage(17, total: 40)
        await choosePDFMode("Original pages")
        await assertOriginalPage(17, total: 40)
        _ = pdfButton("readerPDFThumbnailsButton")
        readrCapture(app, "pdf-reading-returned-to-original-page-17")

        await choosePDFMode("Reading view")
        await assertReadingPage(17, total: 40)
        readrRevealChrome(in: app)
        pdfButton("readerBackButton").tap()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        app.terminate()
        app = launchPDFReadingApp()
        XCTAssertEqual(try openPDFReadingBook(surface: "pdfReadingView"), bookID)
        await assertReadingPage(17, total: 40)
        let reopenedText = pdfUnique("pdfReadingText")
        XCTAssertTrue((reopenedText.value as? String ?? reopenedText.label).contains("readr-page-0017-alpha"))
        readrCapture(app, "pdf-reading-page-and-mode-after-process-reopen")
        await choosePDFMode("Original pages")
        await assertOriginalPage(17, total: 40)
        let actualOriginal = try await pdfGapState("pdf-reopened-original-native-page")
        XCTAssertEqual(actualOriginal.pageIndex, 16,
                       "The actual PDFKit page, not only its indicator, must survive")
    }

    func testPDFNotesInspectorCloseFitsWindowAndKeepsPage() async throws {
        app = launchPDFReadingApp()
        try await importPDFReadingFixture(named: "readr-text-40-pages.pdf")
        _ = try openPDFReadingBook(surface: "pdfPageIndicator")
        await assertOriginalPage(1, total: 40)

        readrRevealChrome(in: app)
        pdfButton("readerNotesButton").tap()
        let inspector = pdfUnique("readrReaderInspector")
        XCTAssertTrue(inspector.staticTexts["Highlights"].waitForExistence(timeout: 8))
        if min(app.windows.firstMatch.frame.width, app.windows.firstMatch.frame.height) >= 700 {
            XCTAssertTrue(inspector.buttons["readrInspectorTabNotes"].exists)
            XCTAssertTrue(inspector.buttons["readrInspectorTabAI"].exists)
        }
        XCTAssertTrue(inspector.buttons["notes.createArticle"].exists)
        readrCapture(app, "pdf-native-highlights-inspector")
        let close = inspector.buttons.matching(identifier: "sheetCloseButton")
        let window = app.windows.firstMatch
        if close.count == 1 && close.element.isHittable {
            XCTAssertTrue(window.frame.contains(close.element.frame))
            close.element.tap()
        } else {
            let notes = pdfButton("readerNotesButton")
            XCTAssertTrue(notes.isHittable)
            XCTAssertTrue(window.frame.contains(notes.frame))
            notes.tap()
        }
        XCTAssertTrue(inspector.waitForDisappearance(timeout: 8))
        await assertOriginalPage(1, total: 40)
    }

    func testImageOnlyPDFReadingViewExplainsMissingTextAndReturnsToSameOriginalPage() async throws {
        app = launchPDFReadingApp()
        try await importPDFReadingFixture(named: "readr-scanned-12-pages.pdf")
        _ = try openPDFReadingBook(surface: "pdfPageIndicator")
        await assertOriginalPage(1, total: 12)
        await choosePDFMode("Reading view", normalizeScroll: true)
        await assertReadingPage(1, total: 12)
        _ = pdfUnique("pdfReadingNoText")
        XCTAssertFalse(app.textViews["pdfReadingText"].exists,
                       "An image-only source cannot acquire invented extracted text")
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "selectionPopover").element.exists)
        readrCapture(app, "pdf-scanned-reading-view-explicit-empty-page")
        pdfButton("pdfReadingNextPage").tap()
        await assertReadingPage(2, total: 12)
        _ = pdfUnique("pdfReadingNoText")
        pdfButton("pdfReadingShowOriginalButton").tap()
        await assertOriginalPage(2, total: 12)
        _ = pdfUnique("pdfReaderContainer")
        readrCapture(app, "pdf-scanned-reading-fallback-original-page-2")
    }
}
