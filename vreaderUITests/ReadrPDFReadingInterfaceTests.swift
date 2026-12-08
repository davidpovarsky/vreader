import XCTest

/// Per-test application state stays on MainActor; XCTestCase itself never crosses actors.
@MainActor
private final class ReadrPDFReadingTeardownState {
    var app: XCUIApplication?

    nonisolated init() {}
}

/// Uses the previously staged, real file-URL imports. Exact PDFKit range/zoom
/// checks run in native unit tests; these cases prove the real UI route, source
/// text, original-page identity, persistence and scanned-page fallback.
@MainActor
final class ReadrPDFReadingInterfaceTests: XCTestCase {
    nonisolated private let teardownState = ReadrPDFReadingTeardownState()

    var app: XCUIApplication! {
        get { teardownState.app }
        set { teardownState.app = newValue }
    }

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    nonisolated override func tearDown() {
        let failureCount = testRun?.failureCount ?? 0
        let state = teardownState
        let evidence: (screenshotPNGData: Data, accessibility: String)? =
            MainActor.assumeIsolated { [state, failureCount] in
                guard failureCount == 0, let app = state.app else { return nil }
                return (XCUIScreen.main.screenshot().pngRepresentation, app.debugDescription)
            }
        if let evidence {
            let screenshot = XCTAttachment(data: evidence.screenshotPNGData,
                                           uniformTypeIdentifier: "public.png")
            screenshot.name = "pdf-reading-lifecycle-end"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            let hierarchy = XCTAttachment(string: evidence.accessibility)
            hierarchy.name = "pdf-reading-lifecycle-end-accessibility"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }
        MainActor.assumeIsolated { [state, failureCount] in
            if failureCount == 0, let app = state.app {
                app.terminate()
            }
            state.app = nil
        }
    }


    /// Diagnostic evidence only: preserve the original acceptance case below.
    func testInspectCompactOriginalPDFToolbarOnExistingBook() async throws {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let confirmation = springboard.alerts["Open in “vreader”?"]
        if confirmation.exists {
            let open = confirmation.buttons["Open"]
            XCTAssertTrue(open.waitForHittable(timeout: 5))
            open.tap()
            XCTAssertTrue(confirmation.waitForDisappearance(timeout: 8))
        }
        let diagnosticApp = launchApp(seed: .keepExisting, colorScheme: .light,
                                      resetPreferences: false, extraLaunchArguments: [
            "--disable-kindle-convert", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ])
        app = diagnosticApp
        let bookID = try openPDFReadingBook(surface: "pdfPageIndicator")
        await assertOriginalPage(1, total: 40)
        readrRevealChrome(in: diagnosticApp)
        readrCapture(diagnosticApp, "compact-pdf-original-toolbar-before-search")
        let ids = ["readerBackButton", "readerContentsButton",
                   "readerPDFThumbnailsButton", "readerBookmarkButton",
                   "readerSearchButton", "readerDisplayButton",
                   "readerNotesButton", "readerListenButton",
                   "readerAIButton", "readerMoreButton"]
        let actions: [[String: Any]] = ids.map { id in
            let matches = diagnosticApp.descendants(matching: .any).matching(identifier: id)
            var value: [String: Any] = ["identifier": id, "count": matches.count]
            if matches.count == 1 {
                let element = matches.element
                value["isHittable"] = element.isHittable
                value["isEnabled"] = element.isEnabled
                value["label"] = element.label
                value["frame"] = String(describing: element.frame)
            }
            return value
        }
        let data = try JSONSerialization.data(withJSONObject: [
            "diagnosticOnly": true, "acceptanceClaim": false,
            "bookIdentifier": bookID, "actions": actions
        ], options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(string: try XCTUnwrap(String(data: data, encoding: .utf8)))
        attachment.name = "compact-pdf-toolbar-actual-accessibility.json"
        attachment.lifetime = .keepAlways
        add(attachment)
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


    /// Continues only the persisted state left by the interrupted native case.
    /// The original end-to-end case remains separate and is still NOT PASS.
    /// No import, note creation, database reset or preference reset occurs here.
    func testPersistedPDFNoteAndRemainingReadingLifecycleAfterInterruptedRun() async throws {
        XCTAssertEqual(ProcessInfo.processInfo.environment["READR_UI_FIXTURE_ISOLATED"], "1",
                       "This continuation requires the already-owned isolated fixture library")
        app = launchPDFReadingApp()
        XCTAssertTrue(app.launchArguments.contains("--uitesting-no-seed"))
        XCTAssertFalse(app.launchArguments.contains("--reset-preferences"))

        let fingerprint = "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793"
        let bookID = try openPDFReadingBook(surface: "pdfReadingView")
        XCTAssertTrue(["bookCard_" + fingerprint, "bookRow_" + fingerprint].contains(bookID),
                      "Continue only the one canonical real 40-page PDF; never import a replacement")

        // Post-timeout screenshot and the frozen persisted database both prove
        // Reading page 18. Require that exact state before any navigation.
        let initialLabel = pdfUnique("pdfReadingPageLabel").label
        let initialText = pdfUnique("pdfReadingText")
        let initialSource = initialText.value as? String ?? initialText.label
        let initialEvidence = XCTAttachment(string:
            "bookID=\(bookID)\nobservedReadingLabel=\(initialLabel)\nsource=\(initialSource)")
        initialEvidence.name = "pdf-continuation-initial-persisted-reading-state"
        initialEvidence.lifetime = .keepAlways
        add(initialEvidence)
        readrCapture(app, "pdf-continuation-initial-persisted-reading-state")
        XCTAssertEqual(initialLabel, "PDF page 18 of 40",
                       "The continuation must retain the independently observed persisted Reading page 18")
        await assertReadingPage(18, total: 40)
        XCTAssertTrue(initialSource.contains("readr-page-0018-alpha"),
                      "The actual Reading text must agree with the observed and persisted page 18")
        XCTAssertFalse(initialSource.contains("readr-page-0017-alpha"),
                       "Do not accept page 17 as a fallback for the independently proven page 18")

        let savedNote = "Readr PDF page 17 note saved from its actual text selection"
        readrRevealChrome(in: app)
        pdfButton("readerNotesButton").tap()
        let inspector = pdfUnique("readrReaderInspector")
        let note = app.staticTexts.matching(NSPredicate(format: "label == %@", savedNote))
        XCTAssertTrue(note.element.waitForExistence(timeout: 12),
                      "Require the real note saved by the interrupted case")
        XCTAssertEqual(note.count, 1, "The exact existing note must remain unique")
        readrCapture(app, "pdf-continuation-existing-note-persisted-in-inspector")
        readrCloseHighlights(in: app)
        XCTAssertTrue(inspector.waitForDisappearance(timeout: 8))
        await assertReadingPage(18, total: 40)

        // Retain the original remaining interaction path and its real keyboard,
        // unique-result, display-control and native-page checks.
        try await searchForUniquePDFAnchor("readr-page-0017-alpha")
        await assertReadingPage(17, total: 40)
        let searchedText = pdfUnique("pdfReadingText")
        XCTAssertTrue((searchedText.value as? String ?? searchedText.label).contains("readr-page-0017-alpha"))
        await choosePDFMode("Original pages")
        await assertOriginalPage(17, total: 40)
        _ = pdfButton("readerPDFThumbnailsButton")
        readrCapture(app, "pdf-continuation-returned-to-original-page-17")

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
        readrCapture(app, "pdf-continuation-page-and-mode-after-process-reopen")
        await choosePDFMode("Original pages")
        await assertOriginalPage(17, total: 40)
        let actualOriginal = try await pdfGapState("pdf-continuation-reopened-original-native-page")
        XCTAssertEqual(actualOriginal.pageCount, 40)
        XCTAssertEqual(actualOriginal.pageIndex, 16,
                       "The actual PDFKit page, not only its indicator, must survive")
        readrCapture(app, "pdf-continuation-final-original-native-page-17")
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
