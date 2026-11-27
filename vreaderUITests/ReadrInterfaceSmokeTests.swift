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

    @MainActor
    override func tearDown() async throws {
        if let app, app.state == .runningForeground {
            readrCapture(app, "end-" + name)
            app.terminate()
        }
        XCUIDevice.shared.orientation = .portrait
        app = nil
    }

    func testLibraryLightKeepsSearchSortingSourcesAndActions() {
        app = readrLaunch()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        readrAssertToolbarControls(in: app)
        readrCapture(app, "library-light-grid")

        readrTap("librarySearchToggleButton", in: app)
        let search = app.textFields["librarySearchField"]
        XCTAssertTrue(search.waitForHittable(timeout: 5))
        search.tap()
        search.typeText("Test EPUB")
        XCTAssertTrue(app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'bookCard_'")
        ).firstMatch.waitForExistence(timeout: 5))
        readrCapture(app, "library-search")
        readrTap("librarySearchClearButton", in: app)
        readrTap("librarySearchToggleButton", in: app)

        readrTap("sortPicker", in: app)
        for label in ["Title", "Date Added", "Last Read", "Reading Time"] {
            XCTAssertTrue(app.buttons[label].waitForExistence(timeout: 3), label)
        }
        app.buttons["Title"].tap()
        readrTap("homeSourceMenu", in: app)
        XCTAssertTrue(app.buttons["HebrewBooks"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Manage Catalogs…"].exists)
        readrCapture(app, "library-reading-sources")
        app.buttons["Library"].tap()

        readrTap("collectionsToolbarButton", in: app)
        XCTAssertTrue(app.buttons["newCollectionButton"].waitForExistence(timeout: 5))
        readrCapture(app, "library-collections")
        readrTap("filterDoneButton", in: app)
        readrTap("opdsCatalogsToolbarButton", in: app)
        XCTAssertTrue(app.buttons["opdsAddCatalog"].waitForExistence(timeout: 5))
        readrCapture(app, "library-opds")
    }

    func testEmptyLibraryRetainsImport() {
        app = readrLaunch(seed: .empty)
        XCTAssertTrue(app.otherElements["emptyLibraryState"].waitForExistence(timeout: 10))
        readrAssertInsideWindow(app.buttons["importBooksButton"], app: app)
        readrCapture(app, "library-empty")
        readrTap("importBooksButton", in: app)
        // The system document picker is a real route; no file or account is used.
        let picker = app.navigationBars.firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 8), "Import must still present the document picker")
        readrCapture(app, "library-import-picker")
    }

    func testDarkLibraryListPreservesBookContextMenu() {
        app = readrLaunch(seed: .positionTest, dark: true)
        readrTap("viewModeToggle", in: app)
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

    func testSettingsRetainsStorageReadingAndAIEntries() {
        app = readrLaunch()
        readrTap("settingsToolbarButton", in: app)
        XCTAssertTrue(app.otherElements["settingsView"].waitForExistence(timeout: 5))
        readrCapture(app, "settings-overview")
        for id in ["settingsProfileStatsButton", "settingsWebDAV", "settingsBookSources",
                   "aiProvidersNavLink", "aiAgentSettingsNavLink", "settingsReplacementRules",
                   "settingsHTTPTTS", "settingsDiagnostics", "settingsHelpFeedback", "settingsVersion"] {
            readrScrollTo(id, in: app)
        }
        readrCapture(app, "settings-support")
        readrTap("settingsDoneButton", in: app)
        readrTap("settingsToolbarButton", in: app)
        readrScrollTo("aiAgentSettingsNavLink", in: app).tap()
        XCTAssertTrue(app.switches["agenticToolsToggle"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches["ocrToggle"].exists)
        XCTAssertTrue(app.buttons["mcpServersNavLink"].exists)
        readrCapture(app, "settings-ai-capabilities")
        readrScrollTo("semanticSearchToggle", in: app)
        readrCapture(app, "settings-semantic-model")
    }

    func testEPUBReaderRetainsAllChromeAndSheetRoutes() {
        app = readrLaunch(seed: .epubFixture)
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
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
            XCTAssertTrue(app.otherElements[sheet].waitForExistence(timeout: 5), sheet)
            readrCapture(app, capture)
            readrTap("sheetCloseButton", in: app)
        }
        readrRevealChrome(in: app)
        readrTap("readerSearchButton", in: app)
        XCTAssertTrue(app.textFields["searchTextField"].waitForHittable(timeout: 5))
        readrCapture(app, "reader-search")
        readrTap("searchCancelButton", in: app)

        readrRevealChrome(in: app)
        readrTap("readerMoreButton", in: app)
        for id in ["readerMoreReadAloud", "readerMoreBilingual",
                   "readerMoreBookDetails", "readerMoreShareBook", "readerMoreExportAnnotations"] {
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5), id)
        }
        readrCapture(app, "reader-more-menu")
    }

    func testHebrewLargeTypeAndLandscapeKeepsControlsReachable() {
        app = readrLaunch(hebrew: true, dynamicType: .xxxLarge)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        for id in ["settingsToolbarButton", "importBooksToolbarButton", "viewModeToggle"] {
            readrAssertInsideWindow(app.buttons[id], app: app)
        }
        readrCapture(app, "library-hebrew-large-type")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["settingsToolbarButton"].waitForHittable(timeout: 6))
        readrCapture(app, "library-hebrew-landscape")
        readrTap("settingsToolbarButton", in: app)
        XCTAssertTrue(app.otherElements["settingsView"].waitForExistence(timeout: 5))
        readrCapture(app, "settings-hebrew-landscape")
    }

    func testAccessibilityTypeKeepsEveryLibraryToolbarActionReachable() {
        app = readrLaunch(dynamicType: .ax5, enableSync: true)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        readrAssertToolbarControls(in: app)
        readrCapture(app, "library-accessibility-type-ax5-with-sync")
        readrTap("settingsToolbarButton", in: app)
        XCTAssertTrue(app.otherElements["settingsView"].waitForExistence(timeout: 5))
        readrAssertInsideWindow(app.buttons["settingsDoneButton"], app: app)
        readrScrollTo("settingsWebDAV", in: app)
        readrCapture(app, "settings-accessibility-type-ax5")
    }

    func testChatPresentationWithExistingDebugProvider() {
        // Exercises the real composer/coordinator/render path with the existing
        // deterministic DEBUG provider. This does not validate a live AI service.
        app = readrLaunch(seed: .epubFixture, dark: true, mockAI: true)
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        readrTap("readerAIButton", in: app)
        let tabs = app.segmentedControls.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 8))
        XCTAssertTrue(tabs.buttons["Chat"].exists)
        tabs.buttons["Chat"].tap()
        readrCapture(app, "reader-ai-chat-empty")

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
    }
}
