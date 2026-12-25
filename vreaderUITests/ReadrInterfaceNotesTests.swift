import UIKit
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

        readrChooseHighlightFilter("highlightsSheetFilterNotes", in: app)
        XCTAssertTrue(standalone.waitForExistence(timeout: 5))
        XCTAssertTrue(highlight.waitForDisappearance(timeout: 5),
                      "Whitespace normalizes to nil and removes only the note from the Notes filter")
        XCTAssertEqual(cardMatches("standaloneNoteCard-").count, 1)
        readrChooseHighlightFilter("highlightsSheetFilterHighlights", in: app)
        XCTAssertTrue(highlight.waitForExistence(timeout: 5),
                      "Clearing a note must retain its original highlight UUID and passage")
        XCTAssertEqual(cardMatches("highlightCard-").count, 1)
        XCTAssertTrue(highlight.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", "This is the first paragraph of the first chapter"
        )).firstMatch.exists)
        readrChooseHighlightFilter("highlightsSheetFilterAll", in: app)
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
        XCTAssertTrue(reachedChapter, "The global note must use its real stored chapter-two locator; the reader shows "
                      + (app.buttons["readerMetricsReadout"].firstMatch.exists
                         ? app.buttons["readerMetricsReadout"].firstMatch.label : "no readout"))
        readrCapture(app, "library-note-locator-chapter-two")
        readrTap("readerBackButton", in: app)
        _ = readrPresentationPanel("readrLibraryNotesView", in: app)
        XCTAssertTrue(standalone.staticTexts[editedStandalone].waitForExistence(timeout: 8))
        XCTAssertTrue(highlight.waitForExistence(timeout: 8))

        readrTap("annotationsExportButton", in: app)
        readrTap("annotationsExportJSON", in: app)
        // The system share service may combine the file name and type in
        // a single accessible element. Require both the file and a native action.
        let elements = app.descendants(matching: .any)
        let exportedName = elements.matching(NSPredicate(
            format: "label CONTAINS %@", "annotations-export"
        )).firstMatch
        let saveToFiles = elements.matching(NSPredicate(
            format: "label == %@", "Save to Files"
        )).firstMatch
        let showsFile = exportedName.waitForExistence(timeout: 10)
        readrCapture(app, "library-notes-export-json")
        XCTAssertTrue(showsFile, "Export must present the actual generated JSON file to the native share UI")
        XCTAssertTrue(saveToFiles.waitForHittable(timeout: 5))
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
        let annotatedBooks = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'readrNotesBook_'"))
        XCTAssertTrue(annotatedBooks.firstMatch.waitForHittable(timeout: 10))
        XCTAssertEqual(annotatedBooks.count, 1)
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
        _ = try XCTUnwrap(editor.value as? String)
        editor.tap()
        // A loaded simulator drops some of a long run of deletes, so what is left is deleted again.
        for _ in 0..<3 {
            guard let left = editor.value as? String, !left.isEmpty else { break }
            // The keyboard changes the sheet frame on first focus. Tap past
            // the single line of LTR fixture text in the settled editor.
            editor.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0))
                .withOffset(CGVector(dx: -16, dy: 18)).tap()
            editor.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: left.count))
        }
        XCTAssertEqual(editor.value as? String, "", "The native editor must be empty before replacement")
        editor.typeText(replacement)
        XCTAssertEqual(editor.value as? String, replacement)
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Native input and accessibility-tree checks on the real iPad tab host.
@MainActor
final class ReadrYueduAccessibilityInputTests: XCTestCase {
    private var app: XCUIApplication?

    override func setUp() async throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Run on iPad")
        XCUIDevice.shared.orientation = .landscapeLeft
    }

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

    func testYueduKeyboardImportFromClosedAndOpenSidebarRoutes() async {
        let app = await launchRegular()
        readrSetYueduSidebar(open: false, in: app)
        readrYueduTapPrimary(.library, in: app)
        assertLibraryHeading("Library", in: app)
        openFilesWithKeyboard(in: app, evidence: "yuedu-keyboard-closed-library")
        assertLibraryHeading("Library", in: app)

        readrSetYueduSidebar(open: true, in: app)
        readrSelectSidebarDestination("readrSidebarBooks", in: app)
        assertBooksFilter(in: app)
        let books = readrYueduSecondaryControl("readrSidebarBooks", in: app)
        XCTAssertTrue(books.isHittable, "The native sidebar must remain open for Command-I")
        openFilesWithKeyboard(in: app, evidence: "yuedu-keyboard-open-books")
        assertBooksFilter(in: app)
        XCTAssertTrue(books.isHittable, "Dismissing Files must preserve the expanded sidebar")
    }

    func testYueduNativeAccessibilityAuditWithSidebarClosedAndOpen() async throws {
        let app = await launchRegular()
        readrSetYueduSidebar(open: false, in: app)
        readrYueduTapPrimary(.library, in: app)
        assertLibraryHeading("Library", in: app)
        readrYueduAssertPrimaryTabs(in: app, regular: true)
        XCTAssertTrue(readrYueduPrimaryControl(.library, in: app).isSelected)
        let toggle = readrYueduSidebarToggle(in: app)
        XCTAssertEqual(toggle.count, 1)
        readrAssertNativeControl(toggle.element, app: app)
        XCTAssertFalse(toggle.element.label.isEmpty)
        readrCapture(app, "yuedu-native-audit-closed-library")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait])

        readrSetYueduSidebar(open: true, in: app)
        let notes = readrSelectSidebarDestination("readrSidebarNotes", in: app)
        XCTAssertTrue(notes.isHittable, "The Notes row remains reachable in the native sidebar")
        XCTAssertTrue(notes.label.contains("Highlights & Notes"), notes.label)
        _ = readrPresentationPanel("readrLibraryNotesView", in: app)
        XCTAssertEqual(toggle.count, 1)
        readrAssertNativeControl(toggle.element, app: app)
        XCTAssertFalse(toggle.element.label.isEmpty)
        readrCapture(app, "yuedu-native-audit-open-notes")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait])
    }

    func testYueduHebrewRTLTopRowWithLargestDynamicType() async {
        let small = await launchRegular(hebrew: true, dynamicType: .xSmall)
        let smallTabsWidth = inspectHebrewTopRow(in: small, evidence: "yuedu-hebrew-rtl-xs")
        small.terminate()
        let enlarged = await launchRegular(hebrew: true, dynamicType: .ax5)
        let enlargedTabsWidth = inspectHebrewTopRow(in: enlarged, evidence: "yuedu-hebrew-rtl-ax5")
        // The system keeps the size of a bar title; the tabs beside it grow.
        XCTAssertGreaterThan(enlargedTabsWidth, smallTabsWidth + 1,
                             "The tabs must grow at accessibility Dynamic Type size")
    }

    private func launchRegular(
        hebrew: Bool = false, dynamicType: TestDynamicType = .default
    ) async -> XCUIApplication {
        let launched = launchApp(seed: .epubFixture, colorScheme: .light, dynamicType: dynamicType,
                                 resetPreferences: true, extraLaunchArguments: [
                                    "-AppleLanguages", hebrew ? "(he)" : "(en)",
                                    "-AppleLocale", hebrew ? "he_IL" : "en_US"
                                 ])
        app = launched
        let ready = await readrWaitUntil(timeout: 15) {
            let frame = launched.windows.firstMatch.frame
            return frame.width >= 900 && frame.width > frame.height
                && self.readrYueduSidebarToggle(in: launched).firstMatch.isHittable
        }
        XCTAssertTrue(ready, "Use the native adaptive tab host in a regular landscape iPad window")
        return launched
    }

    private func assertLibraryHeading(_ title: String, in app: XCUIApplication) {
        let header = app.staticTexts["readrLibraryTitle"]
        XCTAssertTrue(header.waitForExistence(timeout: 8))
        XCTAssertTrue(header.wait(for: \.label, toEqual: title, timeout: 8))
    }

    /// Yuedu keeps the Library title and marks the filter under it.
    private func assertBooksFilter(in app: XCUIApplication) {
        assertLibraryHeading("Library", in: app)
        let chip = app.buttons.matching(NSPredicate(format: "label == 'Books' AND selected == true")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 8), "The Books filter must be the selected one")
    }

    private func openFilesWithKeyboard(in app: XCUIApplication, evidence: String) {
        let importButton = app.buttons["importBooksToolbarButton"]
        XCTAssertTrue(importButton.waitForHittable(timeout: 8))
        let cancel = app.buttons.matching(identifier: "Cancel")
        XCTAssertFalse(cancel.firstMatch.exists)
        app.typeKey("i", modifierFlags: .command)
        readrRequireFilesPicker(app, evidence: evidence)
        XCTAssertEqual(cancel.count, 1)
        cancel.element.tap()
        XCTAssertTrue(cancel.firstMatch.waitForNonExistence(timeout: 10))
        XCTAssertTrue(importButton.waitForHittable(timeout: 8))
    }

    private func inspectHebrewTopRow(in app: XCUIApplication, evidence: String) -> CGFloat {
        readrSetYueduSidebar(open: false, in: app)
        let window = app.windows.firstMatch.frame
        let destinations = ReadrYueduPrimaryTab.allCases
        let controls = destinations.map { hebrewPrimaryTab($0, in: app) }
        let frames = controls.map(\.frame)

        XCTAssertTrue(frames.allSatisfy { window.insetBy(dx: -1, dy: -1).contains($0) && $0.midY < window.midY })
        XCTAssertTrue(frames.dropFirst().allSatisfy { abs($0.midY - frames[0].midY) <= 8 },
                      "All five destinations must remain on one native top row")
        for (leading, trailing) in zip(frames, frames.dropFirst()) {
            XCTAssertGreaterThan(leading.midX, trailing.midX,
                                 "Hebrew must place Explore through Search in logical right-to-left order")
        }

        let library = hebrewPrimaryTab(.library, in: app)
        library.tap()
        let heading = app.staticTexts["readrLibraryTitle"]
        XCTAssertTrue(heading.waitForExistence(timeout: 8))
        XCTAssertTrue(hebrewPrimaryTab(.library, in: app).isSelected)
        XCTAssertTrue(window.insetBy(dx: -1, dy: -1).contains(heading.frame))
        readrCapture(app, evidence)
        return frames.map(\.width).reduce(0, +)
    }

    private func hebrewPrimaryTab(_ tab: ReadrYueduPrimaryTab, in app: XCUIApplication) -> XCUIElement {
        // The shared resolver expects English labels. In Hebrew, use the same
        // authored ID and collapse only the system's identical wrapper pair.
        let query = app.buttons.matching(identifier: tab.accessibilityID)
        XCTAssertTrue(query.firstMatch.waitForExistence(timeout: 8), tab.accessibilityID)
        var matches = query.allElementsBoundByIndex.filter(\.isHittable)
        if matches.count == 2, matches[0].frame == matches[1].frame,
           matches[0].label == matches[1].label, matches[0].isSelected == matches[1].isSelected,
           matches[0].buttons.matching(identifier: tab.accessibilityID).count == 1 {
            matches = [matches[0]]
        }
        XCTAssertEqual(matches.count, 1, tab.accessibilityID)
        let control = matches.first ?? query.firstMatch
        XCTAssertTrue(control.isHittable && control.isEnabled && !control.frame.isEmpty)
        XCTAssertFalse(control.label.isEmpty)
        if tab == .sources { XCTAssertEqual(control.label, "מקורות") }
        return control
    }
}
