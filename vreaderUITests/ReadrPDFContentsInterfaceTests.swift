import XCTest

@MainActor
extension ReadrPDFReadingInterfaceTests {
    func testPDFContentsOutlineAndBookmarkCRUDPersistThroughReopen() async throws {
        app = launchPDFReadingApp()
        try await importPDFReadingFixture(named: "readr-text-40-pages.pdf")
        let bookID = try openPDFReadingBook(surface: "pdfPageIndicator")
        await choosePDFMode("Original pages", normalizeScroll: true)
        let original = try await pdfGapState("contents-initial")
        try await searchForUniquePDFAnchor("readr-page-0017-alpha")
        await assertOriginalPage(17, total: 40)
        readrRevealChrome(in: app)
        pdfButton("readerBookmarkButton").tap()

        var panel = pdfGapOpenContents()
        let bookmarksTab = pdfButton("tocSheetBookmarksTab")
        XCTAssertTrue(panel.frame.contains(bookmarksTab.frame),
                      "Bookmarks must remain inside the visible native popover")
        pdfButton("tocSheetContentsTab").tap()
        XCTAssertTrue(bookmarksTab.waitForHittable(timeout: 5),
                      "Section scrolling must not hide the controls")
        XCTAssertTrue(panel.frame.contains(bookmarksTab.frame))
        bookmarksTab.tap()
        var rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tocBookmarkRow-'"))
        XCTAssertTrue(rows.element.waitForHittable(timeout: 10))
        XCTAssertEqual(rows.count, 1, "The toolbar must create one persisted PDF bookmark")
        let bookmarkRowID = rows.element.identifier
        XCTAssertTrue(rows.element.label.contains("Page 17"))
        let editID = "pdfRenameBookmark-" + String(bookmarkRowID.dropFirst("tocBookmarkRow-".count))
        let bookmarkID = String(bookmarkRowID.dropFirst("tocBookmarkRow-".count))
        pdfButton("bookmarkMore-\(bookmarkID)").tap()
        let rename = pdfButton(editID)
        rename.tap()
        let alert = app.alerts["Rename bookmark"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertEqual(alert.textFields.count, 1)
        let title = "Readr saved PDF page seventeen"
        alert.textFields.element.tap()
        alert.textFields.element.typeText(title)
        alert.buttons["Save"].tap()
        XCTAssertTrue(alert.waitForDisappearance(timeout: 8))
        let renamed = await readrWaitUntil { rows.element.label.contains(title) }
        XCTAssertTrue(renamed)
        readrCapture(app, "pdf-bookmark-renamed-real-record")

        // The real outline contains a nested destination and four part headings.
        // Filtering must retain its PDFKit destination and native page identity.
        pdfButton("tocSheetContentsTab").tap()
        let filter = app.searchFields.firstMatch
        XCTAssertTrue(filter.waitForHittable(timeout: 5))
        filter.tap()
        filter.typeText("Part 2")
        let target = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'pdfOutlineRow-' AND label == %@", "Part 2 - page 11"))
        XCTAssertTrue(target.element.waitForHittable(timeout: 8))
        XCTAssertEqual(target.count, 1)
        XCTAssertEqual(target.element.value as? String, "Page 11")
        _ = pdfUnique("tocFilterCount")
        readrCapture(app, "pdf-native-outline-filtered-destination")
        target.element.tap()
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
        await assertOriginalPage(11, total: 40)
        let navigated = try await pdfGapState("outline-page-eleven")
        XCTAssertEqual(navigated.viewIdentity, original.viewIdentity)
        XCTAssertEqual(navigated.documentIdentity, original.documentIdentity)

        panel = pdfGapOpenContents()
        pdfButton("tocSheetBookmarksTab").tap()
        let saved = app.buttons.matching(identifier: bookmarkRowID)
        XCTAssertTrue(saved.element.waitForHittable(timeout: 8))
        XCTAssertEqual(saved.count, 1)
        XCTAssertTrue(saved.element.label.contains(title))
        saved.element.tap()
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
        await assertOriginalPage(17, total: 40)
        readrRevealChrome(in: app)
        pdfButton("readerBackButton").tap()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        app.terminate()
        app = launchPDFReadingApp()
        XCTAssertEqual(try openPDFReadingBook(surface: "pdfPageIndicator"), bookID)
        await assertOriginalPage(17, total: 40)
        panel = pdfGapOpenContents()
        pdfButton("tocSheetBookmarksTab").tap()
        rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tocBookmarkRow-'"))
        XCTAssertTrue(rows.element.waitForHittable(timeout: 10))
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.element.identifier, bookmarkRowID)
        XCTAssertTrue(rows.element.label.contains(title))
        pdfButton("bookmarkMore-\(bookmarkID)").tap()
        pdfButton("pdfRemoveBookmark-\(bookmarkID)").tap()
        XCTAssertTrue(rows.element.waitForDisappearance(timeout: 10))
        _ = pdfUnique("bookmarkEmptyState")
        readrCapture(app, "pdf-bookmark-removed-real-record")
        pdfButton("sheetCloseButton").tap()
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
        panel = pdfGapOpenContents()
        pdfButton("tocSheetBookmarksTab").tap()
        _ = pdfUnique("bookmarkEmptyState")
        XCTAssertEqual(app.buttons.matching(identifier: bookmarkRowID).count, 0)
        pdfButton("sheetCloseButton").tap()
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
        await assertOriginalPage(17, total: 40)
    }

    func testPDFInternalLinkInPagedSideZoneUsesItsNativeDestination() async throws {
        app = launchPDFReadingApp()
        XCTAssertLessThan(app.windows.element(boundBy: 0).frame.width, 700,
                          "Run the side-zone link gate on the compact phone destination")
        try await importPDFReadingFixture(named: "readr-text-40-pages.pdf")
        _ = try openPDFReadingBook(surface: "pdfPageIndicator")
        await choosePDFMode("Original pages", normalizeScroll: true)
        await pdfGapChooseLayout("singlePage")
        await pdfGapSetThumbnails(true)
        let window = app.windows.element(boundBy: 0)
        var snapshot = try await pdfGapState("link-before-scroll")
        var link: ReadrPDFObservedState.Link?
        for _ in 0..<8 {
            link = snapshot.links.first { candidate in
                candidate.destinationPageIndex == 39
                    && snapshot.frameInWindow.insetBy(dx: 2, dy: 20).contains(candidate.frameInWindow)
            }
            if link != nil { break }
            pdfUnique("pdfReaderContainer").swipeUp()
            snapshot = try await pdfGapState("link-observed-after-scroll")
        }
        let actual = try XCTUnwrap(link, "The real PDF link must be visible before its tap")
        let point = CGPoint(x: actual.frameInWindow.minX + 5, y: actual.frameInWindow.midY)
        XCTAssertLessThan(point.x - snapshot.frameInWindow.minX, snapshot.frameInWindow.width / 3,
                          "This specifically exercises a real link in the previous-page side zone")
        readrCapture(app, "pdf-real-internal-link-before-side-zone-tap")
        window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
        readrRevealChrome(in: app)
        await assertOriginalPage(40, total: 40)
        let destination = try await pdfGapState("link-native-destination")
        XCTAssertEqual(destination.pageIndex, 39)
        XCTAssertEqual(destination.viewIdentity, snapshot.viewIdentity)
        XCTAssertEqual(destination.documentIdentity, snapshot.documentIdentity)
        readrCapture(app, "pdf-internal-link-arrived-at-native-destination")
    }
}
