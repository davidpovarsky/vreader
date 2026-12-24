import XCTest

/// Exercises the original deferred TOC→Search callback through both native
/// presentation adaptations. Each case keeps the same real book mounted.
@MainActor
final class ReadrInterfacePanelTests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    // Not async: after a failure an async teardown never returned, and the run stood still.
    override func tearDownWithError() throws {
        nonisolated(unsafe) let testCase = self
        MainActor.assumeIsolated {
            if let app = testCase.app, app.state == .runningForeground {
                testCase.readrCapture(app, "panel-handoff-end")
                app.terminate()
            }
            testCase.app = nil
        }
    }

    /// The settings closed at the first upward swipe while the system adapted their popover to a sheet.
    func testAppearanceSheetGrowsWithAnUpwardSwipe() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "Regular widths show a popover")
        app = readrLaunch(seed: .positionTest)
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        readrTap("readerDisplayButton", in: app)
        let close = app.buttons["sheetCloseButton"]
        XCTAssertTrue(close.waitForHittable(timeout: 10))
        let before = close.frame.minY
        app.swipeUp()
        XCTAssertFalse(close.waitForDisappearance(timeout: 3), "A swipe must not close the settings")
        XCTAssertLessThanOrEqual(close.frame.minY, before)
        readrCapture(app, "appearance-after-upward-swipe")
        readrTap("sheetCloseButton", in: app)
        XCTAssertTrue(close.waitForDisappearance(timeout: 8))
    }

    func testTXTEmptyContentsHandsOffToRealSearchAndRetainsReader() async throws {
        app = readrLaunch(seed: .positionTest)
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        let proofRunID = UUID().uuidString
        var renderedCheckpoints: [ReadrTXTRenderCheckpoint] = []
        renderedCheckpoints.append(try await readrRequestTXTRenderProof(
            in: app, runID: proofRunID, phase: "initial", ordinal: 1, timeout: 25
        ))

        let contentsAnchor = app.buttons["readerContentsButton"].frame
        readrTap("readerContentsButton", in: app)
        let contents = readrPresentationPanel("tocSheet", in: app)
        XCTAssertTrue(app.staticTexts["No table of contents"].waitForExistence(timeout: 15),
                      "The real heading-free TXT fixture must reach the loaded empty state")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tocRow-'" )).count, 0)
        XCTAssertFalse(app.searchFields.firstMatch.exists)
        await assertPanelGeometry(contents, anchor: contentsAnchor, label: "txt-empty-contents")
        readrCapture(app, "txt-contents-empty-native-panel")
        tapUniqueButton(label: "Open Search")

        let search = await assertSearchHandoff(from: contents, hasToolbarAnchor: false)
        let field = app.searchFields.firstMatch
        let results = searchResults()
        field.tap()
        field.typeText("Paragraph")
        readrCapture(app, "txt-contents-handoff-after-typing")
        XCTAssertTrue(contents.waitForDisappearance(timeout: 3),
                      "Contents must not return during text entry")
        XCTAssertEqual(field.value as? String, "Paragraph",
                       "The same visible search field must receive the query")
        XCTAssertTrue(results.firstMatch.waitForHittable(timeout: 25),
                      "The existing FTS pipeline must search the real TXT backing file")
        XCTAssertTrue(results.firstMatch.label.localizedCaseInsensitiveContains("Paragraph"))
        readrCapture(app, "txt-contents-to-search-real-results")
        readrSearchClearButton(in: app).tap()
        XCTAssertTrue(results.firstMatch.waitForDisappearance(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any)["searchEmptyPromptView"].waitForExistence(timeout: 8))
        XCTAssertFalse(readrSearchClearButton(in: app).exists)
        XCTAssertFalse(((field.value as? String) ?? "").contains("Paragraph"))
        readrTap("searchCancelButton", in: app)
        XCTAssertTrue(search.waitForDisappearance(timeout: 8))
        XCTAssertTrue(field.waitForDisappearance(timeout: 8))
        readrRevealChrome(in: app)
        renderedCheckpoints.append(try await readrRequestTXTRenderProof(
            in: app, runID: proofRunID, phase: "after-cancel", ordinal: 2
        ))

        readrTap("readerSearchButton", in: app)
        _ = await assertSearchHandoff(from: contents)
        XCTAssertTrue(app.descendants(matching: .any)["searchEmptyPromptView"].exists)
        XCTAssertFalse(results.firstMatch.exists)
        readrTap("searchCancelButton", in: app)
        XCTAssertTrue(field.waitForDisappearance(timeout: 8))

        // The existing DebugBridge route is independent of toolbar visibility.
        // It must remain presentable after moving Search's native anchor.
        readrRevealChrome(in: app)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["readerBackButton"].waitForDisappearance(timeout: 5))
        // The dedicated search command opens the existing panel and leaves
        // it open with real results when no result index is supplied.
        try readrOpenDebugURLInCurrentProcess(
            URL(string: "vreader-debug://search?query=Paragraph")!,
            app: app, label: "txt-hidden-chrome-search"
        )
        _ = await assertSearchHandoff(from: contents, hasToolbarAnchor: false)
        XCTAssertFalse(app.buttons["readerBackButton"].exists,
                       "A search requested with hidden chrome must not remount the toolbar")
        XCTAssertTrue(results.firstMatch.waitForHittable(timeout: 25),
                      "Hidden-chrome search must query the same real TXT document")
        XCTAssertEqual(field.value as? String, "Paragraph")
        XCTAssertTrue(results.firstMatch.label.localizedCaseInsensitiveContains("Paragraph"))
        readrCapture(app, "txt-search-requested-with-hidden-chrome")
        readrTap("searchCancelButton", in: app)
        XCTAssertTrue(field.waitForDisappearance(timeout: 8))
        readrRevealChrome(in: app)
        renderedCheckpoints.append(try await readrRequestTXTRenderProof(
            in: app, runID: proofRunID, phase: "after-hidden-chrome", ordinal: 3
        ))
        // The host must verify all three actual Paragraph 1 payloads before
        // this official XCTest result is accepted as a completed content gate.
        try readrAttachTXTRenderProof(runID: proofRunID, checkpoints: renderedCheckpoints)
    }

    func testEPUBFilteredContentsHandsOffToSearchAndNavigatesRealResult() async throws {
        // Existing four-chapter fixture: each chapter is taller than the viewport.
        // Keep the same mounted reader; only native TOC/Search actions may move it.
        app = readrLaunch(seed: .multiChapterEPUB)
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        let reader = app.webViews["epubReaderContainer"]
        let chapterOneReady = reader.staticTexts["Chapter One — ALPHA"].waitForExistence(timeout: 25)
        readrCapture(app, "epub-tall-fixture-before-initial-heading-assertion")
        XCTAssertTrue(chapterOneReady)
        await assertCurrentChapter(1, reader: reader, title: "Chapter One — ALPHA")
        readrAssertEPUBHeadingOffscreen("Chapter Two — BRAVO", reader: reader, app: app,
                                       label: "epub-chapter-two-before-toc-navigation")
        let bookmark = app.buttons["readerBookmarkButton"]
        XCTAssertEqual(bookmark.label, "Add bookmark")
        readrAssertNativeControl(bookmark, app: app)
        bookmark.tap()
        // The label says the place is marked; the persisted row below is the witness.
        XCTAssertTrue(app.buttons["Remove bookmark"].firstMatch.waitForExistence(timeout: 8))

        let contentsAnchor = app.buttons["readerContentsButton"].frame
        readrTap("readerContentsButton", in: app)
        let contents = readrPresentationPanel("tocSheet", in: app)
        let contentsTab = app.buttons["tocSheetContentsTab"]
        let bookmarksTab = app.buttons["tocSheetBookmarksTab"]
        XCTAssertTrue(contentsTab.waitForHittable(timeout: 8))
        XCTAssertTrue(contentsTab.isSelected)
        await assertPanelGeometry(contents, anchor: contentsAnchor, label: "epub-contents")
        readrTap("tocSheetBookmarksTab", in: app)
        XCTAssertTrue(bookmarksTab.isSelected)
        let bookmarks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tocBookmarkRow-'"))
        XCTAssertTrue(bookmarks.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(bookmarks.count, 1, "The original live bookmark store must populate its tab")
        readrCapture(app, "epub-contents-bookmarks-native-panel")
        readrTap("tocSheetContentsTab", in: app)
        let chapterTwo = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'tocRow-' AND label CONTAINS %@", "Chapter Two"))
        XCTAssertTrue(chapterTwo.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(chapterTwo.count, 1)
        chapterTwo.firstMatch.tap()
        XCTAssertTrue(contents.waitForDisappearance(timeout: 8))
        readrRevealChrome(in: app)
        await assertCurrentChapter(2, reader: reader, title: "Chapter Two — BRAVO")
        readrAssertEPUBHeadingOffscreen("Chapter One — ALPHA", reader: reader, app: app,
                                       label: "epub-chapter-one-before-search-navigation")

        readrTap("readerContentsButton", in: app)
        XCTAssertTrue(contents.waitForExistence(timeout: 8))
        let filter = app.searchFields.firstMatch
        XCTAssertTrue(filter.waitForHittable(timeout: 8))
        filter.tap()
        filter.typeText("qzxy-unmatched-chapter")
        let noMatch = app.descendants(matching: .any)["tocFilterNoMatchState"]
        XCTAssertTrue(noMatch.waitForExistence(timeout: 8))
        readrCapture(app, "epub-no-match-before-pin-readiness")
        let pinnedRows = app.buttons.matching(identifier: "tocPinnedCurrentRow")
        let pinWaitStarted = Date()
        let pinReady = await readrWaitUntil(timeout: 8) {
            pinnedRows.count == 1 && pinnedRows.firstMatch.exists
                && pinnedRows.firstMatch.label == "Reading: Chapter Two"
        }
        let pinObservation = XCTAttachment(string:
            "elapsedSeconds=\(Date().timeIntervalSince(pinWaitStarted))\n"
                + "count=\(pinnedRows.count)\n"
                + "label=\(pinnedRows.firstMatch.exists ? pinnedRows.firstMatch.label : "<absent>")\n"
        )
        pinObservation.name = "epub-pinned-current-readiness"
        pinObservation.lifetime = .keepAlways
        add(pinObservation)
        readrCapture(app, "epub-no-match-before-strict-pin-assertion")
        XCTAssertTrue(pinReady, "The real current-chapter pin must become Reading: Chapter Two")
        XCTAssertEqual(pinnedRows.count, 1)
        XCTAssertEqual(app.buttons["tocPinnedCurrentRow"].label, "Reading: Chapter Two")
        readrSearchClearButton(in: app).tap()
        XCTAssertTrue(noMatch.waitForDisappearance(timeout: 8))
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tocRow-'"))
        XCTAssertEqual(rows.count, 4, "Clearing the chapter filter must restore all four original entries")
        filter.tap()
        filter.typeText("qzxy-unmatched-chapter")
        XCTAssertTrue(noMatch.waitForExistence(timeout: 8))
        readrCapture(app, "epub-contents-filter-no-match")
        tapUniqueButton(label: "Search full text")

        let search = await assertSearchHandoff(from: contents, hasToolbarAnchor: false)
        let field = app.searchFields.firstMatch
        field.tap()
        field.typeText("Chapter One")
        readrCapture(app, "epub-contents-handoff-after-typing")
        XCTAssertTrue(contents.waitForDisappearance(timeout: 3))
        XCTAssertEqual(field.value as? String, "Chapter One")
        let results = searchResults()
        XCTAssertTrue(results.firstMatch.waitForHittable(timeout: 25))
        XCTAssertTrue(results.firstMatch.label.localizedCaseInsensitiveContains("Chapter One"))
        readrCapture(app, "epub-contents-to-search-real-results")
        results.firstMatch.tap()
        XCTAssertTrue(search.waitForDisappearance(timeout: 8))
        XCTAssertTrue(field.waitForDisappearance(timeout: 8))
        readrRevealChrome(in: app)
        await assertCurrentChapter(1, reader: reader, title: "Chapter One — ALPHA")
        XCTAssertFalse(app.descendants(matching: .any)["epubReaderError"].exists)
        readrCapture(app, "epub-search-result-restores-chapter-one")
        readrTap("readerContentsButton", in: app)
        XCTAssertTrue(contents.waitForExistence(timeout: 8))
        XCTAssertTrue(contentsTab.isSelected)
        XCTAssertFalse(noMatch.exists)
        XCTAssertEqual(rows.count, 4)
        readrTap("tocSheetBookmarksTab", in: app)
        XCTAssertTrue(bookmarks.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(bookmarks.count, 1, "Search navigation must preserve the saved bookmark")
        readrTap("sheetCloseButton", in: app)
        XCTAssertTrue(contents.waitForDisappearance(timeout: 8))
        readrRevealChrome(in: app)
    }

    private func searchResults() -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'searchResult_'"))
    }

    private func tapUniqueButton(label: String) {
        let matches = app.buttons.matching(NSPredicate(format: "label == %@", label))
        XCTAssertTrue(matches.firstMatch.waitForHittable(timeout: 8), label)
        XCTAssertEqual(matches.count, 1, "The original CTA must remain one reachable action")
        XCTAssertTrue(matches.firstMatch.isEnabled)
        XCTAssertTrue(app.windows.firstMatch.frame.insetBy(dx: -1, dy: -1).contains(matches.firstMatch.frame))
        matches.firstMatch.tap()
    }

    private func assertSearchHandoff(from contents: XCUIElement, hasToolbarAnchor: Bool = true) async -> XCUIElement {
        XCTAssertTrue(contents.waitForDisappearance(timeout: 8),
                      "TOC dismissal must complete before exposing the queued Search panel")
        let fields = app.searchFields
        XCTAssertTrue(fields.firstMatch.waitForHittable(timeout: 25))
        XCTAssertEqual(fields.count, 1, "The completed handoff must present exactly one search field")
        let search = readrPresentationPanel("searchSheet", in: app)
        let close = readrSearchCloseButton(in: app)
        XCTAssertTrue(close.waitForHittable(timeout: 8))
        // While its field is active an iPhone shows the system's own Close, which has no identifier.
        if close.identifier == "searchCancelButton" { readrAssertNativeControl(close, app: app) }
        let sourceButton = app.buttons["readerSearchButton"]
        // The explicit hidden-chrome route intentionally has no visible tool.
        let sourceFrame = hasToolbarAnchor && sourceButton.exists ? sourceButton.frame : .zero
        await assertPanelGeometry(search, anchor: sourceFrame,
                                  label: "search-after-completed-handoff")
        return search
    }

    private func assertCurrentChapter(_ number: Int, reader: XCUIElement, title: String) async {
        let metric = app.buttons["readerMetricsReadout"]
        let ready = await readrWaitUntil(timeout: 25) {
            metric.label.contains("Chapter \(number) of 4") && reader.staticTexts[title].exists
        }
        readrCapture(app, "epub-chapter-\(number)-before-metric-assertion")
        XCTAssertTrue(ready, "A real locator must move the existing reader to \(title)")
        await readrAssertEPUBHeadingNearTop(title, reader: reader, app: app,
                                          label: "epub-chapter-\(number)-spatial-landing")
    }

    private func assertPanelGeometry(_ panel: XCUIElement, anchor: CGRect, label: String) async {
        let window = app.windows.firstMatch.frame
        let settled = await readrWaitUntil(timeout: 5) {
            !panel.frame.isEmpty && window.insetBy(dx: -1, dy: -1).contains(panel.frame)
        }
        XCTAssertTrue(settled, "The adaptive panel must fit the actual app window")
        let frame = panel.frame
        if frame.width < window.width - 100, !anchor.isEmpty {
            // A native compact popover follows its real source button. This
            // branch uses measured geometry, never a device-name assumption.
            XCTAssertGreaterThanOrEqual(anchor.midX, frame.minX - 32)
            XCTAssertLessThanOrEqual(anchor.midX, frame.maxX + 32)
            if app.keyboards.count == 0 {
                let edgeDistance = min(abs(frame.minY - anchor.maxY), abs(frame.maxY - anchor.minY))
                XCTAssertLessThanOrEqual(edgeDistance, 80,
                                         "An unoccluded popover must remain anchored to its native tool")
            }
        }
        let evidence = XCTAttachment(string: "window=\(window)\npanel=\(frame)\nanchor=\(anchor)")
        evidence.name = label + "-geometry"
        evidence.lifetime = .keepAlways
        add(evidence)
    }
}
