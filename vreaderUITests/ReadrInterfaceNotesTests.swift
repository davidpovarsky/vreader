import XCTest

/// The new library-wide review uses real persisted records and the existing
/// editors/exporter/locator route. No provider or external account is involved.
@MainActor
final class ReadrInterfaceNotesTests: XCTestCase {
    private var app: XCUIApplication!
    private let originalStandalone = "Readr fixture standalone note"
    private let originalHighlightNote = "Readr fixture highlight note"
    private let editedStandalone = "Readr standalone note saved through the library editor"

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    override func tearDown() async throws {
        if (testRun?.failureCount ?? 0) == 0, let app, app.state == .runningForeground {
            readrCapture(app, "library-notes-end")
            app.terminate()
        }
        app = nil
    }

    func testGlobalNotesEditingClearingExportAndLocatorPreserveRecords() async throws {
        let ids = try openSeededNotes()
        let standalone = card(ids.standalone)
        let highlight = card(ids.highlight)
        XCTAssertTrue(standalone.staticTexts[originalStandalone].exists)
        XCTAssertTrue(highlight.staticTexts[originalHighlightNote].exists)
        readrCapture(app, "library-notes-populated")

        openEdit(standalone, captureName: "library-notes-standalone-action-menu")
        let standaloneEditor = app.textViews["annotationEditContent"]
        XCTAssertTrue(standaloneEditor.waitForHittable(timeout: 5))
        XCTAssertEqual(standaloneEditor.value as? String, originalStandalone)
        try replaceText(in: standaloneEditor, with: "Discarded standalone draft")
        readrTap("annotationEditCancel", in: app)
        XCTAssertTrue(standaloneEditor.waitForDisappearance(timeout: 5))
        XCTAssertTrue(standalone.staticTexts[originalStandalone].waitForExistence(timeout: 5))

        openEdit(standalone)
        XCTAssertTrue(standaloneEditor.waitForHittable(timeout: 5))
        XCTAssertEqual(standaloneEditor.value as? String, originalStandalone,
                       "Cancel must leave the persisted standalone record unchanged")
        try replaceText(in: standaloneEditor, with: editedStandalone)
        readrCapture(app, "library-notes-standalone-editor")
        readrTap("annotationEditSave", in: app)
        XCTAssertTrue(standaloneEditor.waitForDisappearance(timeout: 8))
        XCTAssertTrue(standalone.staticTexts[editedStandalone].waitForExistence(timeout: 8))
        XCTAssertEqual(cardMatches("standaloneNoteCard-").count, 1)
        openEdit(standalone)
        XCTAssertTrue(standaloneEditor.waitForHittable(timeout: 5))
        XCTAssertEqual(standaloneEditor.value as? String, editedStandalone,
                       "Reopening the same UUID must show the successfully saved note")
        readrTap("annotationEditCancel", in: app)
        XCTAssertTrue(standaloneEditor.waitForDisappearance(timeout: 5))

        openEdit(highlight, captureName: "library-notes-highlight-action-menu")
        let highlightEditor = app.textViews["highlightPopoverNoteEditor"]
        XCTAssertTrue(highlightEditor.waitForHittable(timeout: 5))
        XCTAssertEqual(highlightEditor.value as? String, originalHighlightNote)
        try replaceText(in: highlightEditor, with: "Discarded highlight draft")
        readrTap("highlightPopoverEditCancel", in: app)
        XCTAssertTrue(highlightEditor.waitForDisappearance(timeout: 5))
        XCTAssertTrue(highlight.staticTexts[originalHighlightNote].waitForExistence(timeout: 5))
        openEdit(highlight)
        XCTAssertTrue(highlightEditor.waitForHittable(timeout: 5))
        XCTAssertEqual(highlightEditor.value as? String, originalHighlightNote)
        try replaceText(in: highlightEditor, with: " \n ")
        readrCapture(app, "library-notes-highlight-clear-editor")
        readrTap("highlightPopoverEditSave", in: app)
        XCTAssertTrue(highlightEditor.waitForDisappearance(timeout: 8))
        XCTAssertTrue(highlight.waitForExistence(timeout: 8))
        XCTAssertTrue(highlight.staticTexts[originalHighlightNote].waitForDisappearance(timeout: 5))

        readrTap("highlightsSheetFilterNotes", in: app)
        XCTAssertTrue(standalone.waitForExistence(timeout: 5))
        XCTAssertTrue(highlight.waitForDisappearance(timeout: 5),
                      "Whitespace normalizes to nil and removes only the note from the Notes filter")
        XCTAssertEqual(cardMatches("standaloneNoteCard-").count, 1)
        readrTap("highlightsSheetFilterHighlights", in: app)
        XCTAssertTrue(highlight.waitForExistence(timeout: 5),
                      "Clearing a note must retain its original highlight UUID and passage")
        XCTAssertEqual(cardMatches("highlightCard-").count, 1)
        XCTAssertTrue(highlight.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", "This is the first paragraph of the first chapter"
        )).firstMatch.exists)
        readrTap("highlightsSheetFilterAll", in: app)
        XCTAssertTrue(standalone.waitForExistence(timeout: 5))
        readrCapture(app, "library-notes-saved-and-cleared")

        // The standalone fixture points at chapter two; the native reader's
        // current-spine metric is a second witness beyond a text-node match.
        let annotationUUID = String(ids.standalone.dropFirst("standaloneNoteCard-".count))
        XCTAssertNotNil(UUID(uuidString: annotationUUID))
        let showInBook = app.buttons.matching(identifier: "standaloneNoteShowInBook-" + annotationUUID)
        XCTAssertTrue(showInBook.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(showInBook.count, 1)
        readrAssertNativeControl(showInBook.firstMatch, app: app)
        readrAssertInsideWindow(showInBook.firstMatch, app: app)
        showInBook.firstMatch.tap()
        XCTAssertTrue(app.buttons["readerBackButton"].waitForHittable(timeout: 25))
        readrRevealChrome(in: app)
        let reachedChapter = await readrWaitUntil(timeout: 25) {
            self.app.buttons["readerMetricsReadout"].label.contains("Chapter 2 of 2")
                && self.app.webViews["epubReaderContainer"].staticTexts["Chapter Two"].exists
        }
        XCTAssertTrue(reachedChapter, "The global note must use its real stored chapter-two locator")
        readrCapture(app, "library-note-locator-chapter-two")
        readrTap("readerBackButton", in: app)
        _ = readrPresentationPanel("readrLibraryNotesView", in: app)
        XCTAssertTrue(standalone.staticTexts[editedStandalone].waitForExistence(timeout: 8))
        XCTAssertTrue(highlight.waitForExistence(timeout: 8))

        readrTap("annotationsExportButton", in: app)
        let exportedName = app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", "annotations-export"
        )).firstMatch
        XCTAssertTrue(exportedName.waitForExistence(timeout: 10),
                      "Export must present the actual generated JSON file to the native share UI")
        readrCapture(app, "library-notes-export-json")
        // The serial host harness also reads this synthetic annotations-export.json
        // after XCTest stops and verifies both payload records and cleared note.
    }

    func testGlobalNotesRemovalPreservesTheBookAndOtherRecord() throws {
        let ids = try openSeededNotes()
        let standalone = card(ids.standalone)
        let highlight = card(ids.highlight)
        openMenu(standalone, captureName: "library-notes-delete-action-menu")
        readrTap("notesActionDelete", in: app)
        readrTap("notesDeleteCancel", in: app)
        XCTAssertTrue(standalone.waitForExistence(timeout: 5))
        XCTAssertTrue(highlight.exists)

        openMenu(standalone)
        readrTap("notesActionDelete", in: app)
        readrTap("notesDeleteConfirm", in: app)
        XCTAssertTrue(standalone.waitForDisappearance(timeout: 8))
        XCTAssertTrue(highlight.waitForExistence(timeout: 8))
        XCTAssertTrue(highlight.staticTexts[originalHighlightNote].exists)
        readrCapture(app, "library-notes-after-standalone-delete")

        openMenu(highlight)
        readrTap("notesActionDelete", in: app)
        readrTap("notesDeleteConfirm", in: app)
        XCTAssertTrue(highlight.waitForDisappearance(timeout: 8))
        XCTAssertTrue(app.staticTexts["Nothing highlighted yet"].waitForExistence(timeout: 8))
        readrShowAllBooks(in: app)
        let books = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bookCard_'"))
        XCTAssertTrue(books.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(books.count, 1, "Deleting annotations must retain the real imported book")
        readrCapture(app, "library-notes-delete-retains-book")
    }

    private func openSeededNotes() throws -> (highlight: String, standalone: String) {
        app = readrLaunch(seed: .epubFixture, seedAnnotations: true)
        readrSelectSidebarDestination("readrSidebarNotes", in: app)
        _ = readrPresentationPanel("readrLibraryNotesView", in: app)
        let annotatedBooks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'readrNotesBook_'"))
        XCTAssertTrue(annotatedBooks.firstMatch.waitForHittable(timeout: 10))
        XCTAssertEqual(annotatedBooks.count, 1)
        annotatedBooks.firstMatch.tap()
        let highlights = cardMatches("highlightCard-")
        let notes = cardMatches("standaloneNoteCard-")
        XCTAssertTrue(highlights.firstMatch.waitForExistence(timeout: 8))
        XCTAssertTrue(notes.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(highlights.count, 1)
        XCTAssertEqual(notes.count, 1)
        return (try XCTUnwrap(highlights.firstMatch.identifier.nilIfEmpty),
                try XCTUnwrap(notes.firstMatch.identifier.nilIfEmpty))
    }

    private func cardMatches(_ prefix: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
    }

    private func card(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func openMenu(_ card: XCUIElement, captureName: String? = nil) {
        let more = card.buttons.matching(identifier: "notesRowMoreButton")
        XCTAssertTrue(more.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(more.count, 1, "Use the action belonging to this exact persisted record")
        more.firstMatch.tap()
        XCTAssertTrue(app.buttons["notesActionEdit"].waitForHittable(timeout: 5))
        if let captureName {
            readrCapture(app, captureName)
            // The fixed card overlay must keep every existing menu row in-window.
            for id in ["notesActionEdit", "notesActionCopy", "notesActionDelete"] {
                readrAssertNativeControl(app.buttons[id], app: app)
            }
        }
    }

    private func openEdit(_ card: XCUIElement, captureName: String? = nil) {
        openMenu(card, captureName: captureName)
        readrTap("notesActionEdit", in: app)
    }

    private func replaceText(in editor: XCUIElement, with replacement: String) throws {
        XCTAssertTrue(editor.waitForHittable(timeout: 5))
        let existing = try XCTUnwrap(editor.value as? String)
        editor.tap()
        editor.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.utf16.count))
        XCTAssertEqual(editor.value as? String, "", "The native editor must be empty before replacement")
        editor.typeText(replacement)
        XCTAssertEqual(editor.value as? String, replacement)
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
