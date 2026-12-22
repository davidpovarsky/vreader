import XCTest

/// Creates a highlight through the actual native selection gesture, then
/// edits that same persisted record. No injected selection or debug mutation.
@MainActor
final class ReadrAnnotationLifecycleInterfaceTests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    // Like the narration suite, avoid waiting for another MainActor task
    // while XCTest is handling a synchronous assertion failure on that actor.
    override func tearDownWithError() throws {
        nonisolated(unsafe) let testCase = self
        MainActor.assumeIsolated {
            if (testCase.testRun?.failureCount ?? 0) == 0, let app = testCase.app {
                testCase.readrCapture(app, "annotation-lifecycle-complete")
                app.terminate()
            }
            testCase.app = nil
        }
    }

    func testTXTNativeSelectionCopyRecolorNoteCancelSaveDeleteAndReopen() async throws {
        try await exerciseAnnotationLifecycle(seed: .positionTest, dynamicType: .default)
    }

    func testMarkdownNativeAnnotationLifecycleAtAccessibilityTextSize() async throws {
        try await exerciseAnnotationLifecycle(seed: .mdMultiPage, dynamicType: .ax5)
    }

    private func exerciseAnnotationLifecycle(seed: TestSeedState,
                                              dynamicType: TestDynamicType) async throws {
        app = readrLaunch(seed: seed, dynamicType: dynamicType)
        readrShowAllBooks(in: app)
        let books = annBooks()
        XCTAssertTrue(books.element.waitForHittable(timeout: 15))
        XCTAssertEqual(books.count, 1)
        let bookID = books.element.identifier
        readrOpenBook(in: app)
        try await annChooseSinglePage()

        let original = try await annSelectNativeText()
        for id in ["selectionPopoverNote", "selectionPopoverAskAI", "selectionPopoverRead",
                   "selectionPopoverCopy", "selectionPopoverMore", "selectionPopoverColor-yellow"] {
            readrAssertNativeControl(annButton(id), app: app)
        }
        readrCapture(app, "annotation-native-selection-create-strip")
        annButton("selectionPopoverCopy").tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "selectionPopover")
            .element.waitForDisappearance(timeout: 8))
        try await annAssertActualPasteEquals(original)

        let selectedAgain = try await annSelectNativeText()
        XCTAssertEqual(selectedAgain, original,
                       "Search dismissal must keep the selected source passage")
        let selection = annUnique("selectionPopover")
        annButton("selectionPopoverColor-yellow").tap()
        XCTAssertTrue(selection.waitForDisappearance(timeout: 10))
        let firstCard = try await annOpenOnlyPersistedHighlight()
        let highlightID = firstCard.identifier
        XCTAssertTrue(firstCard.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", original))
            .element.waitForExistence(timeout: 5))
        readrCapture(app, "annotation-created-single-persisted-record")
        annCloseNotes()

        // Tap the same actual word that was selected and highlighted above.
        // A Notes-list route alone would not prove the on-page tap bridge.
        annSelectionPoint().tap()
        _ = annPopover()
        XCTAssertTrue(annButton("highlightPopoverColor-yellow").isSelected)
        annButton("highlightPopoverColor-blue").tap()
        let recolored = await readrWaitUntil { self.app.buttons["highlightPopoverColor-blue"].isSelected }
        XCTAssertTrue(recolored)
        readrCapture(app, "annotation-live-highlight-recolored")

        annButton("highlightPopoverAddNote").tap()
        let editor = annUnique("highlightPopoverNoteEditor")
        XCTAssertEqual(editor.value as? String, "")
        editor.tap()
        editor.typeText("Discard this note draft")
        annButton("highlightPopoverEditCancel").tap()
        XCTAssertTrue(editor.waitForDisappearance(timeout: 8))
        annButton("highlightPopoverAddNote").tap()
        XCTAssertTrue(editor.waitForHittable(timeout: 8))
        XCTAssertEqual(editor.value as? String, "", "Cancel must leave the saved note unchanged")
        let savedNote = "שָׁלוֹם 🌍 — a note saved from the native selection"
        editor.tap()
        editor.typeText(savedNote)
        XCTAssertEqual(editor.value as? String, savedNote)
        readrCapture(app, "annotation-controlled-note-before-save")
        annButton("highlightPopoverEditSave").tap()
        XCTAssertTrue(editor.waitForDisappearance(timeout: 15))
        _ = annButton("highlightPopoverReadingNote")
        XCTAssertFalse(app.descendants(matching: .any)
            .matching(identifier: "highlightPopoverMutationError").element.exists)
        annButton("highlightPopoverMore").tap()
        annButton("highlightPopoverDetails").tap()
        XCTAssertEqual(annUnique("highlightPopoverNotePreview").label, savedNote)
        XCTAssertEqual(annUnique("highlightPopoverExcerpt").label, "“\(original)”")
        readrCapture(app, "annotation-saved-note-original-excerpt")
        annButton("highlightPopoverClose").tap()
        XCTAssertTrue(annPopoverMatches().element.waitForDisappearance(timeout: 8))

        try await annReopenBook(bookID: bookID, dynamicType: dynamicType)
        let reopenedCard = try await annOpenOnlyPersistedHighlight()
        XCTAssertEqual(reopenedCard.identifier, highlightID,
                       "Recolor and note edits must preserve the original highlight UUID")
        XCTAssertTrue(reopenedCard.staticTexts[savedNote].waitForExistence(timeout: 8))
        readrCapture(app, "annotation-original-id-and-note-after-process-reopen")
        let more = reopenedCard.buttons.matching(identifier: "notesRowMoreButton")
        XCTAssertTrue(more.element.waitForHittable(timeout: 8))
        XCTAssertEqual(more.count, 1)
        more.element.tap()
        readrCapture(app, "annotation-reopened-card-after-more")
        for id in ["notesActionEdit", "notesActionCopy", "notesActionDelete"] {
            readrAssertNativeControl(annButton(id), app: app)
        }
        annButton("notesActionEdit").tap()
        let reopenedEditor = annUnique("highlightPopoverNoteEditor")
        XCTAssertEqual(reopenedEditor.value as? String, savedNote)
        annButton("highlightPopoverEditCancel").tap()
        XCTAssertTrue(reopenedEditor.waitForDisappearance(timeout: 8))
        XCTAssertTrue(annButton("highlightPopoverColor-blue").isSelected,
                      "The real persisted color must survive process restart")
        annButton("highlightPopoverDelete").tap()
        readrCapture(app, "annotation-native-delete-confirmation")
        annButton("highlightPopoverCancelDelete").tap()
        _ = annButton("highlightPopoverReadingNote")
        annButton("highlightPopoverDelete").tap()
        annButton("highlightPopoverConfirmDelete").tap()
        XCTAssertTrue(annPopoverMatches().element.waitForDisappearance(timeout: 15))
        await annOpenNotes()
        let empty = await readrWaitUntil { self.annHighlightCards().count == 0 }
        XCTAssertTrue(empty)
        _ = annUnique("highlightsEmptyState")
        XCTAssertTrue(app.staticTexts["No highlights yet"].waitForExistence(timeout: 8))
        annCloseNotes()

        try await annReopenBook(bookID: bookID, dynamicType: dynamicType)
        await annOpenNotes()
        XCTAssertEqual(annHighlightCards().count, 0,
                       "A confirmed deletion must remain deleted after a second process restart")
        _ = annUnique("highlightsEmptyState")
        XCTAssertTrue(app.staticTexts["No highlights yet"].waitForExistence(timeout: 8))
        readrCapture(app, "annotation-deletion-persisted-book-retained")
        annCloseNotes()
        readrRevealChrome(in: app)
        annButton("readerBackButton").tap()
        readrShowAllBooks(in: app)
        XCTAssertEqual(annBooks().count, 1)
        XCTAssertEqual(annBooks().element.identifier, bookID)
    }
}
