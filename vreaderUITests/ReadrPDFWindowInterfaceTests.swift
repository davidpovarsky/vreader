import XCTest

@MainActor
extension ReadrPDFReadingInterfaceTests {
    func testPDFHebrewChromeRotationAndWindowResizeKeepNativePageAndZoom() async throws {
        app = launchApp(seed: .keepExisting, colorScheme: .light, extraLaunchArguments: [
            "--disable-kindle-convert", "-AppleLanguages", "(he)", "-AppleLocale", "he_IL"
        ])
        try await importPDFReadingFixture(named: "readr-text-40-pages.pdf")
        let wide = await pdfGapEnterWideTablet()
        _ = try openPDFReadingBook(surface: "pdfPageIndicator")
        await choosePDFMode("Original pages", normalizeScroll: true)
        try await searchForUniquePDFAnchor("readr-page-0017-alpha")
        await assertOriginalPage(17, total: 40)
        await pdfGapSetThumbnails(true)
        let strip = pdfUnique("pdfThumbnailStrip")
        XCTAssertEqual(strip.frame.height, 116, accuracy: 1)
        readrRevealChrome(in: app)
        XCTAssertGreaterThan(pdfButton("readerBackButton").frame.midX,
                             pdfButton("readerDisplayButton").frame.midX,
                             "The actual Hebrew toolbar must place its leading action on the right")
        let beforePinch = try await pdfGapState("rtl-before-native-pinch")
        pdfUnique("pdfReaderContainer").pinch(withScale: 1.6, velocity: 1)
        let zoomed = try await pdfGapState("rtl-after-native-pinch")
        XCTAssertGreaterThan(zoomed.scaleFactor, beforePinch.scaleFactor * 1.15,
                             "A real pinch must change the public PDFView scaleFactor")
        XCTAssertFalse(zoomed.autoScales, "An actual manual pinch must leave automatic fit")
        XCTAssertEqual(zoomed.pageIndex, 16)
        XCTAssertEqual(zoomed.viewIdentity, beforePinch.viewIdentity)
        XCTAssertEqual(zoomed.documentIdentity, beforePinch.documentIdentity)
        readrCapture(app, "pdf-hebrew-wide-manual-zoom")

        await pdfGapSetThumbnails(false)
        try await pdfGapAssertSameNativePlace(zoomed, label: "rtl-strip-collapsed")
        await pdfGapSetThumbnails(true)
        try await pdfGapAssertSameNativePlace(zoomed, label: "rtl-strip-restored")

        XCUIDevice.shared.orientation = .portrait
        let portrait = await readrWaitUntil {
            let frame = self.app.windows.element(boundBy: 0).frame
            return frame.height > frame.width
        }
        XCTAssertTrue(portrait, "The actual app window must rotate")
        let rotated = try await pdfGapState("rtl-portrait-native-state")
        XCTAssertNotEqual(rotated.bounds.size, zoomed.bounds.size)
        try await pdfGapAssertSameNativePlace(zoomed, label: "rtl-portrait-place-retained")
        readrCapture(app, "pdf-hebrew-portrait-same-page-and-zoom")

        _ = await pdfGapEnterWideTablet()
        try await pdfGapAssertSameNativePlace(zoomed, label: "rtl-landscape-restored")
        await pdfGapResizeNarrow(from: wide)
        let narrow = try await pdfGapState("rtl-narrow-native-state")
        XCTAssertLessThan(narrow.bounds.width, 700)
        try await pdfGapAssertSameNativePlace(zoomed, label: "rtl-narrow-place-retained")
        readrCapture(app, "pdf-hebrew-real-narrow-window")
        await pdfGapRestoreWide(wide)
        try await pdfGapAssertSameNativePlace(zoomed, label: "rtl-wide-place-restored")

        // The center tap exercises the existing fullscreen chrome transition.
        // The state witness continues reading the same PDFView while bars hide.
        readrRevealChrome(in: app)
        let content = pdfUnique("pdfReaderContainer")
        content.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let back = app.buttons.matching(identifier: "readerBackButton").element
        XCTAssertTrue(back.waitForDisappearance(timeout: 8))
        try await pdfGapAssertSameNativePlace(zoomed, label: "rtl-chrome-hidden")
        readrCapture(app, "pdf-hebrew-chrome-hidden")
        readrRevealChrome(in: app)
        try await pdfGapAssertSameNativePlace(zoomed, label: "rtl-chrome-revealed")
        await assertOriginalPage(17, total: 40)
        XCTAssertEqual(pdfUnique("pdfThumbnailStrip").frame.height, 116, accuracy: 1)
        readrCapture(app, "pdf-hebrew-wide-restored-after-full-lifecycle")
    }
}
