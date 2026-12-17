import XCTest

/// Real long presses on the bundled documents. The only database setup is the
/// existing real-file book seed; annotations are created entirely through UI.
@MainActor
final class ReadrWebSelectionInterfaceTests: XCTestCase {
    var app: XCUIApplication!
    var engine: Engine!

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    // A synchronous failed assertion can keep the main actor occupied
    // while XCTest waits for async teardown. Preserve the failing UI first.
    override func tearDownWithError() throws {
        nonisolated(unsafe) let testCase = self
        MainActor.assumeIsolated {
            if let app = testCase.app, app.state == .runningForeground {
                let passed = (testCase.testRun?.failureCount ?? 0) == 0
                testCase.readrCapture(app, passed ? "web-selection-lifecycle-complete" : "web-selection-failure")
                app.terminate()
            }
            testCase.app = nil
        }
    }

    func testReadiumEPUBRealSelectionCopyHighlightAndNoteSurviveReopen() async throws {
        try await exerciseSelection(.readium)
    }

    func testFoliateAZW3RealSelectionCopyHighlightAndNoteSurviveReopen() async throws {
        try await exerciseSelection(.foliate)
    }

    func testLegacyEPUBRealSelectionCopyHighlightAndNoteSurviveReopen() async throws {
        try await exerciseSelection(.legacy)
    }

    private func exerciseSelection(_ selectedEngine: Engine) async throws {
        engine = selectedEngine
        launchWebFixture()
        readrShowAllBooks(in: app)
        XCTAssertTrue(webBookRows.element.waitForHittable(timeout: 15))
        XCTAssertEqual(webBookRows.count, 1)
        let bookID = webBookRows.element.identifier
        XCTAssertTrue(bookID.contains("_\(engine.format):"))
        readrOpenBook(in: app)
        _ = webRenderer()

        let copySource = try await sourceBlock(excluding: [])
        let copied = try selectWebText(copySource)
        for id in ["selectionPopoverCopy", "selectionPopoverNote", "selectionPopoverColor-blue"] {
            readrAssertNativeControl(webButton(id), app: app)
        }
        webButton("selectionPopoverCopy").tap()
        XCTAssertTrue(webElement("selectionPopover").waitForDisappearance(timeout: 8))
        try await assertNativePaste(copied)

        // Each create uses a different observed block. This avoids making
        // cross-engine deduplication semantics part of a selection UI gate.
        let colorSource = try await sourceBlock(excluding: [copySource.text])
        let colorQuote = try selectWebText(colorSource)
        webButton("selectionPopoverColor-blue").tap()
        XCTAssertTrue(webElement("selectionPopover").waitForDisappearance(timeout: 8))
        await openWebNotes()
        let firstIDs = try await persistedHighlightIDs(count: 1)
        let colorID = try XCTUnwrap(firstIDs.first)
        assertRecord(id: colorID, quote: colorQuote, note: nil)
        readrCapture(app, "\(engine.rawValue)-selection-created-one-blue-highlight")
        closeWebNotes()

        let noteSource = try await sourceBlock(excluding: [colorSource.text])
        let noteQuote = try selectWebText(noteSource)
        webButton("selectionPopoverNote").tap()
        let editor = webElement(engine.noteEditorID)
        XCTAssertTrue(editor.waitForHittable(timeout: 10))
        XCTAssertTrue(webElement("selectionPopover").waitForDisappearance(timeout: 8))
        XCTAssertEqual(editor.value as? String, "")
        readrCapture(app, "\(engine.rawValue)-selection-note-editor")
        let previews = app.descendants(matching: .any).matching(identifier: "\(engine.noteEditorID)-quote")
        let preview = previews.firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertEqual(previews.count, 1)
        XCTAssertEqual(preview.label, "“\(noteQuote)”")
        XCTAssertTrue(preview.frame.intersects(app.frame))
        XCTAssertLessThanOrEqual(preview.frame.maxY, editor.frame.minY)
        editor.tap()
        editor.typeText("Discard this web selection note")
        webButton(engine.noteCancelID).tap()
        XCTAssertTrue(editor.waitForDisappearance(timeout: 8))
        await openWebNotes()
        let afterCancel = try await persistedHighlightIDs(count: 1)
        XCTAssertEqual(afterCancel, [colorID], "Cancel must not create a second persisted record")
        closeWebNotes()

        let selectedAgain = try selectWebText(noteSource)
        XCTAssertEqual(selectedAgain, noteQuote, "Cancel must preserve the actual selected passage")
        webButton("selectionPopoverNote").tap()
        XCTAssertTrue(editor.waitForHittable(timeout: 10))
        XCTAssertEqual(editor.value as? String, "", "A cancelled draft must not leak into a new editor")
        let note = "\(engine.rawValue): שָׁלוֹם 🌍 — saved from the real selected passage"
        editor.tap()
        editor.typeText(note)
        XCTAssertEqual(editor.value as? String, note)
        readrCapture(app, "\(engine.rawValue)-native-selection-note-before-save")
        webButton(engine.noteSaveID).tap()
        XCTAssertTrue(editor.waitForDisappearance(timeout: 15))
        await openWebNotes()
        let savedIDs = try await persistedHighlightIDs(count: 2)
        XCTAssertTrue(savedIDs.contains(colorID))
        let noteID = try XCTUnwrap(savedIDs.subtracting([colorID]).first)
        XCTAssertNotEqual(colorID, noteID)
        assertRecord(id: colorID, quote: colorQuote, note: nil)
        assertRecord(id: noteID, quote: noteQuote, note: note)
        readrCapture(app, "\(engine.rawValue)-two-real-annotation-records")
        closeWebNotes()

        try await reopenWebBook(bookID: bookID)
        _ = webRenderer()
        await openWebNotes()
        let reopenedIDs = try await persistedHighlightIDs(count: 2)
        XCTAssertEqual(reopenedIDs, savedIDs,
                       "The same two record UUIDs must survive process termination without reseeding")
        assertRecord(id: colorID, quote: colorQuote, note: nil)
        assertRecord(id: noteID, quote: noteQuote, note: note)
        readrCapture(app, "\(engine.rawValue)-same-ids-source-and-note-after-reopen")

        // Read the actual saved color through the existing Notes Edit handoff;
        // a screenshot of a transient painted selection alone is insufficient.
        let colorCard = webElement("highlightCard-\(colorID.uuidString)")
        let more = colorCard.buttons.matching(identifier: "notesRowMoreButton")
        XCTAssertTrue(more.element.waitForHittable(timeout: 8))
        XCTAssertEqual(more.count, 1)
        more.element.tap()
        webButton("notesActionEdit").tap()
        let reopenedEditor = webElement("highlightPopoverNoteEditor")
        XCTAssertTrue(reopenedEditor.waitForHittable(timeout: 10))
        XCTAssertEqual(reopenedEditor.value as? String, "")
        webButton("highlightPopoverEditCancel").tap()
        XCTAssertTrue(reopenedEditor.waitForDisappearance(timeout: 8))
        XCTAssertTrue(webButton("highlightPopoverColor-blue").isSelected,
                      "The selection's saved blue color must survive process reopening")
        readrCapture(app, "\(engine.rawValue)-saved-highlight-color-restored")
        webButton("highlightPopoverMore").tap()
        webButton("highlightPopoverClose").tap()
        readrRevealChrome(in: app)
        webButton("readerBackButton").tap()
        readrShowAllBooks(in: app)
        XCTAssertEqual(webBookRows.count, 1)
        XCTAssertEqual(webBookRows.element.identifier, bookID)
    }
}
