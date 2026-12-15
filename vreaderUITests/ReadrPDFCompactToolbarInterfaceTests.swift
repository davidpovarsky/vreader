import XCTest

/// Supplements the unchanged full PDF lifecycle case with actual compact
/// toolbar/menu access. Uses the existing isolated, canonical 40-page PDF.
@MainActor
extension ReadrPDFReadingInterfaceTests {
    func testCompactPDFMoreMenuAndReadrActionsSurviveModeChanges() async throws {
        try await verifyCompactPDFMorePreservation(hebrew: false)
    }

    func testCompactPDFMoreMenuAndReadrActionsSurviveHebrewModeChanges() async throws {
        try await verifyCompactPDFMorePreservation(hebrew: true)
    }

    func testPDFThumbnailsFollowToolbarAfterRepeatedMoreDismissal() async throws {
        _ = try openExistingPDFToolbarFixture()
        let initial = try await pdfGapState("pdf-toolbar-visibility-before")
        XCTAssertEqual(initial.pageCount, 40)
        readrRevealChrome(in: app)
        let previous = try XCTUnwrap(readrThumbnailControlState(pdfButton("readerPDFThumbnailsButton")))
        await pdfGapSetThumbnails(true)
        let strips = app.descendants(matching: .any).matching(identifier: "pdfThumbnailStrip")
        let back = app.buttons["readerBackButton"]
        let thumbnailButton = app.buttons["readerPDFThumbnailsButton"]

        for _ in 0..<2 {
            pdfButton("readerMoreButton").tap()
            XCTAssertTrue(readrMoreContainer(in: app).firstMatch.waitForExistence(timeout: 8))
            readrDismissMoreUsingBackdrop(in: app)
            XCTAssertTrue(back.waitForHittable(timeout: 8))
            XCTAssertEqual(readrThumbnailControlState(thumbnailButton), true)
            XCTAssertEqual(strips.count, 1, "Dismissing More must retain the visible thumbnail strip")

            let pdf = pdfUnique("pdfReaderContainer")
            pdf.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let hidden = await readrWaitUntil(timeout: 8) { !back.isHittable && strips.count == 0 }
            XCTAssertTrue(hidden, "Hiding the toolbar must hide the original PDF's thumbnail strip")
            pdf.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let restored = await readrWaitUntil(timeout: 8) {
                back.isHittable && strips.count == 1 && readrThumbnailControlState(thumbnailButton) == true
            }
            XCTAssertTrue(restored, "Showing the toolbar must restore the enabled thumbnail strip")
        }

        let final = try await pdfGapState("pdf-toolbar-visibility-after")
        XCTAssertEqual(final.pageIndex, initial.pageIndex)
        await pdfGapSetThumbnails(previous)
    }

    func testPDFMoreBookDetailsAndExportOpenAgainAfterReaderReopen() async throws {
        let bookID = try openExistingPDFToolbarFixture()
        let initial = try await pdfGapState("pdf-toolbar-more-routes-initial")
        for attempt in 1...2 {
            tapPDFMoreDestination("readerMoreBookDetails")
            let details = readrPresentationPanel("bookDetailsSheet", in: app)
            let title = details.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "readr-text-40-pages"))
            let format = details.descendants(matching: .any).matching(identifier: "bookDetailsMetadataRow_Format")
            XCTAssertTrue(title.firstMatch.waitForExistence(timeout: 8))
            XCTAssertTrue(format.element.waitForExistence(timeout: 8))
            XCTAssertEqual(format.count, 1)
            XCTAssertTrue(format.element.label.contains("PDF"))
            readrCapture(app, "pdf-more-book-details-\(attempt)")
            readrDismissSheetUsingGrabber(in: app)
            XCTAssertTrue(details.waitForDisappearance(timeout: 8))

            tapPDFMoreDestination("readerMoreExportAnnotations")
            let highlights = readrPresentationPanel("highlightsSheet", in: app)
            _ = pdfButton("annotationsExportButton")
            readrCapture(app, "pdf-more-export-annotations-\(attempt)")
            readrCloseHighlights(in: app)
            XCTAssertTrue(highlights.waitForDisappearance(timeout: 8))
            let page = try await pdfGapState("pdf-toolbar-more-routes-\(attempt)")
            XCTAssertEqual(page.pageIndex, initial.pageIndex)
            if attempt == 1 {
                readrRevealChrome(in: app)
                pdfButton("readerBackButton").tap()
                XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
                XCTAssertEqual(try openPDFReadingBook(surface: "pdfPageIndicator"), bookID)
            }
        }
    }

    func testPDFContentsSearchHandoffNavigatesAgainAfterForeground() async throws {
        _ = try openExistingPDFToolbarFixture()
        let initial = try await pdfGapState("pdf-toolbar-contents-handoff-initial")
        for page in [17, 11] {
            let contents = pdfGapOpenContents()
            let filter = app.textFields["tocFilterField"]
            XCTAssertTrue(filter.waitForHittable(timeout: 8))
            filter.tap()
            filter.typeText("No outline entry for this phrase")
            let empty = pdfUnique("tocFilterNoMatchState")
            let handoff = empty.buttons["Search full text"]
            XCTAssertTrue(handoff.waitForHittable(timeout: 8))
            handoff.tap()
            XCTAssertTrue(contents.waitForDisappearance(timeout: 8))

            let field = pdfUnique("searchTextField", timeout: 30)
            let unavailable = app.descendants(matching: .any).matching(identifier: "pdfSearchUnavailable").element
            XCTAssertTrue(unavailable.waitForDisappearance(timeout: 30))
            let clear = app.buttons["searchClearButton"]
            if clear.exists && clear.isHittable { clear.tap() }
            field.tap()
            field.typeText(String(format: "readr-page-%04d-alpha", page))
            let results = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'searchResult_'"))
            let uniqueResult = await readrWaitUntil(timeout: 30) { results.count == 1 && results.element.isHittable }
            XCTAssertTrue(uniqueResult)
            results.element.tap()
            XCTAssertTrue(field.waitForDisappearance(timeout: 10))
            await assertOriginalPage(page, total: 40)
            let current = try await pdfGapState("pdf-toolbar-contents-handoff-page-\(page)")
            XCTAssertEqual(current.pageIndex, page - 1)
            XCTAssertEqual(current.documentIdentity, initial.documentIdentity)
            readrCapture(app, "pdf-contents-search-destination-\(page)")

            if page == 17 {
                XCUIDevice.shared.press(.home)
                let backgrounded = await readrWaitUntil(timeout: 10) {
                    self.app.state == .runningBackground || self.app.state == .runningBackgroundSuspended
                }
                XCTAssertTrue(backgrounded)
                app.activate()
                XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
                await assertOriginalPage(page, total: 40)
                XCTAssertFalse(contents.exists)
                XCTAssertFalse(field.exists)
            }
        }
    }

    private func openExistingPDFToolbarFixture() throws -> String {
        XCTAssertEqual(ProcessInfo.processInfo.environment["READR_UI_FIXTURE_ISOLATED"], "1",
                       "Use the already-owned isolated PDF library")
        app = launchApp(seed: .keepExisting, colorScheme: .light,
                        resetPreferences: false, extraLaunchArguments: [
            "--disable-kindle-convert", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ])
        let bookID = try openPDFReadingBook(surface: "pdfPageIndicator")
        let fingerprint = "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793"
        XCTAssertTrue(["bookCard_" + fingerprint, "bookRow_" + fingerprint].contains(bookID))
        return bookID
    }

    private func tapPDFMoreDestination(_ id: String) {
        readrRevealChrome(in: app)
        pdfButton("readerMoreButton").tap()
        let matches = readrMoreContainer(in: app)
        let menu = matches.firstMatch
        let appeared = menu.waitForExistence(timeout: 8)
        if !appeared { readrCapture(app, "pdf-more-missing-" + id) }
        XCTAssertTrue(appeared)
        XCTAssertEqual(matches.count, 1)
        let rows = menu.buttons.matching(identifier: id)
        for _ in 0..<5 {
            if rows.firstMatch.exists && rows.firstMatch.isHittable { break }
            menu.swipeUp()
        }
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.element.waitForHittable(timeout: 8))
        rows.element.tap()
        XCTAssertTrue(menu.waitForDisappearance(timeout: 8))
    }

    private func verifyCompactPDFMorePreservation(hebrew: Bool) async throws {
        XCTAssertEqual(ProcessInfo.processInfo.environment["READR_UI_FIXTURE_ISOLATED"], "1",
                       "Use the already-owned isolated PDF library")
        app = launchApp(seed: .keepExisting, colorScheme: .light,
                        resetPreferences: false, extraLaunchArguments: [
            "--disable-kindle-convert", "-AppleLanguages", hebrew ? "(he)" : "(en)",
            "-AppleLocale", hebrew ? "he_IL" : "en_US"
        ])
        let bookID = try openPDFReadingBook(surface: "pdfPageIndicator")
        let fingerprint = "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793"
        XCTAssertTrue(["bookCard_" + fingerprint, "bookRow_" + fingerprint].contains(bookID),
                      "Exercise the exact existing real PDF; do not seed or import a replacement")
        let initial = try await pdfGapState("compact-more-initial-native-page")
        XCTAssertEqual(initial.pageCount, 40)
        XCTAssertTrue((0..<40).contains(initial.pageIndex))
        await assertOriginalPage(initial.pageIndex + 1, total: 40)

        assertCompactPDFToolbar(original: true, hebrew: hebrew, label: "before-more")
        verifyCompactPDFMoreMenuAndDismiss(label: "original-more")
        assertCompactPDFToolbar(original: true, hebrew: hebrew, label: "after-more")

        await choosePDFMode("Reading view")
        await assertReadingPage(initial.pageIndex + 1, total: 40)
        let text = pdfUnique("pdfReadingText")
        let anchor = String(format: "readr-page-%04d-alpha", initial.pageIndex + 1)
        XCTAssertTrue((text.value as? String ?? text.label).contains(anchor))
        assertCompactPDFToolbar(original: false, hebrew: hebrew, label: "reading-view")

        await choosePDFMode("Original pages")
        await assertOriginalPage(initial.pageIndex + 1, total: 40)
        assertCompactPDFToolbar(original: true, hebrew: hebrew, label: "original-restored")
        verifyCompactPDFMoreMenuAndDismiss(label: "original-more-restored")
        assertCompactPDFToolbar(original: true, hebrew: hebrew, label: "final-original")
        let restored = try await pdfGapState("compact-more-final-native-page")
        XCTAssertEqual(restored.pageCount, initial.pageCount)
        XCTAssertEqual(restored.pageIndex, initial.pageIndex,
                       "Popover dismissal and mode changes must retain the actual PDFKit page")
    }

    private func assertCompactPDFToolbar(original: Bool, hebrew: Bool, label: String) {
        readrRevealChrome(in: app)
        readrCapture(app, "compact-pdf-\(hebrew ? "he" : "en")-\(label)")
        let bounds = app.windows.firstMatch.frame
        XCTAssertLessThan(bounds.width, 700, "Run this supplement in a real compact window")
        let bottomIDs = ["readerListenButton", "readerAIButton", "readerContentsButton",
                         "readerBookmarkButton", "readerSearchButton"]
            + (original ? ["readerPDFThumbnailsButton"] : ["readerMoreButton"])
        for id in bottomIDs {
            let control = pdfButton(id)
            readrAssertNativeControl(control, app: app)
            XCTAssertGreaterThan(control.frame.midY, bounds.midY,
                                 "The compact bottom action must actually be visible below the document: \(id)")
        }
        let back = pdfButton("readerBackButton")
        let appearance = pdfButton("readerDisplayButton")
        let notes = pdfButton("readerNotesButton")
        let more = pdfButton("readerMoreButton")
        for control in [back, appearance, notes, more] {
            readrAssertNativeControl(control, app: app)
        }
        XCTAssertLessThan(back.frame.midY, bounds.midY)
        XCTAssertLessThan(appearance.frame.midY, bounds.midY)
        XCTAssertLessThan(notes.frame.midY, bounds.midY)
        if hebrew {
            XCTAssertGreaterThan(back.frame.midX, appearance.frame.midX,
                                 "Require actual mirrored leading controls, not only Hebrew launch arguments")
        } else {
            XCTAssertLessThan(back.frame.midX, appearance.frame.midX)
        }
        if original {
            XCTAssertLessThan(more.frame.midY, bounds.midY)
            XCTAssertLessThan(abs(more.frame.midY - back.frame.midY),
                              max(more.frame.height, back.frame.height),
                              "The single More action must share the native top bar with Back")
            XCTAssertFalse(more.frame.intersects(back.frame))
            if hebrew {
                XCTAssertGreaterThan(more.frame.midX, appearance.frame.midX)
            } else {
                XCTAssertLessThan(more.frame.midX, appearance.frame.midX)
            }
            XCTAssertEqual(app.buttons.matching(identifier: "ToolbarOverflowBarButtonItem").count, 0,
                           "The six real PDF actions must not collapse into native overflow")
        } else {
            XCTAssertFalse(app.buttons["readerPDFThumbnailsButton"].exists)
            XCTAssertGreaterThan(more.frame.midY, bounds.midY,
                                 "Reading View must retain its existing reachable bottom More action")
        }
    }

    private func verifyCompactPDFMoreMenuAndDismiss(label: String) {
        pdfButton("readerMoreButton").tap()
        let matches = readrMoreContainer(in: app)
        XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(matches.count, 1, "One real More presentation must be mounted")
        let menu = matches.firstMatch
        readrCapture(app, "compact-pdf-\(label)-open")
        XCTAssertFalse(app.descendants(matching: .any)
            .matching(identifier: "readerMorePopoverBackdrop").firstMatch.exists,
                       "Use the native anchored presentation, not the legacy overlay")
        let progress = pdfUnique("readerPDFProgressButton")
        readrAssertNativeControl(progress, app: app)
        XCTAssertTrue(menu.frame.contains(progress.frame))

        var rows = ["readerMoreReadAloud", "readerMoreAutoTurn", "readerMoreBilingual"]
        if app.descendants(matching: .any).matching(identifier: "readerMoreBilingualCluster").count > 0 {
            rows += ["readerMoreTranslationSettings", "readerMoreReTranslateChapter"]
        }
        rows += ["readerMoreBookDetails", "readerMoreShareBook", "readerMoreExportAnnotations"]
        for id in rows {
            let row = app.buttons.matching(identifier: id)
            for _ in 0..<5 {
                if row.firstMatch.exists && menu.frame.contains(row.firstMatch.frame) { break }
                menu.swipeUp()
            }
            XCTAssertEqual(row.count, 1, "Retain one existing More action: \(id)")
            XCTAssertTrue(menu.frame.contains(row.firstMatch.frame), id)
            if id == "readerMoreAutoTurn" {
                XCTAssertFalse(row.firstMatch.isEnabled, "PDF without Auto-turn capability must not activate it")
            } else {
                readrAssertNativeControl(row.firstMatch, app: app)
            }
        }
        readrCapture(app, "compact-pdf-\(label)-rows")
        let readAloud = app.buttons["readerMoreReadAloud"]
        for _ in 0..<5 {
            if readAloud.exists && readAloud.isHittable { break }
            menu.swipeDown()
        }
        // Reuse the existing geometry-verified native backdrop interaction.
        readrDismissMoreUsingBackdrop(in: app)
        XCTAssertTrue(menu.waitForDisappearance(timeout: 8))
        XCTAssertEqual(readrMoreContainer(in: app).count, 0)
    }
}
