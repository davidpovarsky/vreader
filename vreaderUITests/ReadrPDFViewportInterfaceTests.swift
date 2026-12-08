import XCTest

@MainActor
extension ReadrPDFReadingInterfaceTests {
    /// The link belongs to source page17; its destination is page40. Comparing
    /// its converted rectangle measures the reading position, not a new target.
    func testPDFManualViewportRetainsActualLinkThroughStripAndRotation() async throws {
        app = launchApp(seed: .keepExisting, colorScheme: .light,
                        resetPreferences: false, extraLaunchArguments: [
            "--disable-kindle-convert", "-AppleLanguages", "(he)", "-AppleLocale", "he_IL"
        ])
        try await importPDFReadingFixture(named: "readr-text-40-pages.pdf")
        _ = await pdfGapEnterWideTablet()
        _ = try openPDFReadingBook(surface: "readerBackButton")
        await choosePDFMode("Original pages", normalizeScroll: true)
        try await searchForUniquePDFAnchor("readr-page-0017-alpha")
        await assertOriginalPage(17, total: 40)
        await pdfGapSetThumbnails(true)
        XCTAssertEqual(pdfUnique("pdfThumbnailStrip").frame.height, 116, accuracy: 1)

        let beforePinch = try await pdfGapState("viewport-before-pinch")
        pdfUnique("pdfReaderContainer").pinch(withScale: 1.6, velocity: 1)
        let anchor = try await pdfGapState("viewport-manual-anchor")
        XCTAssertGreaterThan(anchor.scaleFactor, beforePinch.scaleFactor * 1.15)
        XCTAssertFalse(anchor.autoScales)
        XCTAssertEqual(anchor.pageIndex, 16)
        XCTAssertEqual(anchor.links.count, 1)
        XCTAssertEqual(anchor.links.first?.destinationPageIndex, 39)
        readrCapture(app, "viewport-manual-anchor")

        func assertAnchor(_ actual: ReadrPDFObservedState,
                          file: StaticString = #filePath, line: UInt = #line) throws {
            XCTAssertEqual(actual.viewIdentity, anchor.viewIdentity, file: file, line: line)
            XCTAssertEqual(actual.documentIdentity, anchor.documentIdentity, file: file, line: line)
            XCTAssertEqual(actual.pageIndex, 16, file: file, line: line)
            XCTAssertEqual(actual.scaleFactor, anchor.scaleFactor, accuracy: 0.001, file: file, line: line)
            XCTAssertFalse(actual.autoScales, file: file, line: line)
            XCTAssertEqual(actual.links.count, 1, file: file, line: line)
            let before = try XCTUnwrap(anchor.links.first, file: file, line: line)
            let after = try XCTUnwrap(actual.links.first, file: file, line: line)
            XCTAssertEqual(after.destinationPageIndex, before.destinationPageIndex, file: file, line: line)
            XCTAssertEqual(after.frameInWindow.minX - actual.frameInWindow.minX,
                           before.frameInWindow.minX - anchor.frameInWindow.minX,
                           accuracy: 0.5, "The actual source-page link must keep its horizontal viewport point",
                           file: file, line: line)
            XCTAssertEqual(after.frameInWindow.minY - actual.frameInWindow.minY,
                           before.frameInWindow.minY - anchor.frameInWindow.minY,
                           accuracy: 0.5, "The actual source-page link must keep its vertical viewport point",
                           file: file, line: line)
            XCTAssertEqual(after.frameInWindow.width, before.frameInWindow.width,
                           accuracy: 0.5, file: file, line: line)
            XCTAssertEqual(after.frameInWindow.height, before.frameInWindow.height,
                           accuracy: 0.5, file: file, line: line)
        }

        await pdfGapSetThumbnails(false)
        let collapsed = try await pdfGapState("viewport-strip-collapsed")
        try assertAnchor(collapsed)
        await pdfGapSetThumbnails(true)
        let restored = try await pdfGapState("viewport-strip-restored")
        XCTAssertEqual(restored.bounds, anchor.bounds)
        try assertAnchor(restored)
        readrCapture(app, "viewport-strip-restored")

        XCUIDevice.shared.orientation = .portrait
        let portraitReady = await readrWaitUntil {
            let frame = self.app.windows.element(boundBy: 0).frame
            return frame.height > frame.width
        }
        XCTAssertTrue(portraitReady)
        let portrait = try await pdfGapState("viewport-portrait")
        try assertAnchor(portrait)
        readrCapture(app, "viewport-portrait")
        _ = await pdfGapEnterWideTablet()
        let wide = try await pdfGapState("viewport-landscape-restored")
        XCTAssertEqual(wide.bounds, anchor.bounds)
        try assertAnchor(wide)
        await assertOriginalPage(17, total: 40)
        readrCapture(app, "viewport-landscape-restored")
        pdfButton("readerBackButton").tap()
        let header = app.descendants(matching: .any).matching(identifier: "readrLibraryHeader").firstMatch
        XCTAssertTrue(header.staticTexts["All Books"].waitForHittable(timeout: 20))
        XCTAssertEqual(pdfBookMatches.count, 1)
    }
}
