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
        XCTAssertEqual(ProcessInfo.processInfo.environment["READR_UI_FIXTURE_ISOLATED"], "1",
                       "Use the already-owned isolated PDF library")
        app = launchApp(seed: .keepExisting, colorScheme: .light,
                        resetPreferences: false, extraLaunchArguments: ["--disable-kindle-convert"])
        let bookID = try openPDFReadingBook(surface: "pdfPageIndicator")
        let fingerprint = "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793"
        XCTAssertTrue(["bookCard_" + fingerprint, "bookRow_" + fingerprint].contains(bookID))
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
                if row.firstMatch.exists && row.firstMatch.isHittable { break }
                menu.swipeUp()
            }
            XCTAssertEqual(row.count, 1, "Retain one existing More action: \(id)")
            readrAssertNativeControl(row.firstMatch, app: app)
            XCTAssertTrue(menu.frame.contains(row.firstMatch.frame), id)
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
