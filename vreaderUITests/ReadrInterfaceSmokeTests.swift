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
        readrSettingsDoneButton(in: app).tap()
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
            let panel = app.otherElements[sheet]
            XCTAssertTrue(panel.waitForExistence(timeout: 5), sheet)
            readrCapture(app, capture)
            if sheet == "highlightsSheet" {
                // Annotations preserves its Export-only trailing slot and
                // native sheet dismissal; TOC and Display expose Close.
                XCTAssertTrue(app.buttons["annotationsExportButton"].waitForHittable(timeout: 5))
                readrDismissSheetUsingGrabber(in: app)
            } else {
                readrTap("sheetCloseButton", in: app)
            }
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
        // The modal accessibility trait exposes this container as an Alert.
        let morePopover = app.alerts.matching(identifier: "readerMorePopover")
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
        XCTAssertTrue(app.scrollViews["bookDetailsSheet"].waitForExistence(timeout: 8),
                      "The visible More action must open the existing Book details sheet")
        readrCapture(app, "reader-book-details")
        readrDismissSheetUsingGrabber(in: app)
        XCTAssertTrue(app.scrollViews["bookDetailsSheet"].waitForDisappearance(timeout: 5))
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
    }

    func testHebrewLargeTypeAndLandscapeKeepsControlsReachable() {
        app = readrLaunch(hebrew: true, dynamicType: .xxxLarge)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        for id in ["settingsToolbarButton", "importBooksToolbarButton", "viewModeToggle"] {
            readrAssertInsideWindow(app.buttons[id], app: app)
        }
        readrCapture(app, "library-hebrew-large-type")
        let portraitSize = app.windows.firstMatch.frame.size
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.windows.firstMatch.wait(
            for: \.frame.size,
            toEqual: CGSize(width: portraitSize.height, height: portraitSize.width),
            timeout: 8
        ), "The app window must finish rotating before landscape evidence is captured")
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
        readrAssertInsideWindow(readrSettingsDoneButton(in: app), app: app)
        readrCapture(app, "settings-accessibility-type-ax5-profile")
        readrScrollTo("settingsWebDAV", in: app)
        readrCapture(app, "settings-accessibility-type-ax5")
    }

    func testChatPresentationWithExistingDebugProvider() {
        // Exercises the real composer/coordinator/render path with the existing
        // deterministic DEBUG provider. This does not validate a live AI service.
        app = readrLaunch(seed: .epubFixture, dark: true, mockAI: true)
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        readrTap("readerDisplayButton", in: app)
        let displayPanel = app.otherElements["readerSettingsPanel"]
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
        let tabs = app.segmentedControls.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 8))
        XCTAssertTrue(tabs.buttons["Chat"].exists)
        tabs.buttons["Chat"].tap()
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
