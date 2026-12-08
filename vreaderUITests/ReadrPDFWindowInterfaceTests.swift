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

@MainActor
extension ReadrPDFReadingInterfaceTests {
    /// Exercise the actual blank part of the plain list button in the same
    /// Hebrew landscape geometry as the preserved window-case failure.
    func testPDFLibraryListBlankSpaceOpensCanonicalBookInHebrewLandscape() async throws {
        app = launchApp(seed: .keepExisting, colorScheme: .light,
                        resetPreferences: false, extraLaunchArguments: [
            "--disable-kindle-convert", "-AppleLanguages", "(he)", "-AppleLocale", "he_IL"
        ])
        try await importPDFReadingFixture(named: "readr-text-40-pages.pdf")
        _ = await pdfGapEnterWideTablet()

        let fingerprint = "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793"
        let grid = app.buttons.matching(identifier: "bookCard_" + fingerprint)
        let originallyGrid = grid.count == 1
        if originallyGrid {
            readrTapLibraryAction("viewModeToggle", in: app)
        }
        let rows = app.buttons.matching(identifier: "bookRow_" + fingerprint)
        XCTAssertTrue(rows.element.waitForHittable(timeout: 20))
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(pdfBookMatches.count, 1, "The tap must target the one canonical imported PDF")
        let row = rows.element
        let title = row.staticTexts.matching(NSPredicate(format: "label == %@", "readr-text-40-pages"))
        XCTAssertEqual(title.count, 1)
        XCTAssertTrue(title.element.isHittable)

        let window = app.windows.element(boundBy: 0)
        let windowFrame = window.frame
        let rowFrame = row.frame
        let sidebar = pdfUnique("readrLibrarySidebar")
        let sidebarFrame = sidebar.frame
        XCTAssertTrue(sidebar.isHittable)
        XCTAssertGreaterThan(sidebarFrame.midX, windowFrame.midX,
                             "The real Hebrew sidebar must be on the right")
        let bodyFrame = CGRect(x: windowFrame.minX, y: windowFrame.minY,
                               width: sidebarFrame.minX - windowFrame.minX,
                               height: windowFrame.height)
        let visibleRow = rowFrame.intersection(bodyFrame)
        XCTAssertFalse(visibleRow.isNull)
        XCTAssertGreaterThan(visibleRow.width, 400)
        XCTAssertGreaterThanOrEqual(visibleRow.height, 44)
        let point = CGPoint(x: visibleRow.midX, y: visibleRow.midY)
        XCTAssertTrue(windowFrame.contains(point))
        XCTAssertTrue(rowFrame.contains(point))
        XCTAssertFalse(sidebarFrame.contains(point))
        XCTAssertTrue(visibleRow.contains(title.element.frame))

        // The closed baseline exposes the cover, title, progress ring and
        // metadata as direct children. Require the chosen point to miss each
        // actual child, so a title/cover tap cannot stand in for blank space.
        let children = row.children(matching: .any).allElementsBoundByIndex
        XCTAssertFalse(children.isEmpty)
        for child in children where !child.frame.isEmpty {
            XCTAssertFalse(child.frame.insetBy(dx: -2, dy: -2).contains(point),
                           "The acceptance tap must be outside the row's visible content")
        }
        func rect(_ value: CGRect) -> [String: Double] {
            ["x": Double(value.minX), "y": Double(value.minY),
             "width": Double(value.width), "height": Double(value.height)]
        }
        let witness: [String: Any] = [
            "fingerprint": fingerprint, "rowIdentifier": row.identifier,
            "window": rect(windowFrame), "row": rect(rowFrame),
            "sidebar": rect(sidebarFrame), "visibleRow": rect(visibleRow),
            "tapPoint": ["x": Double(point.x), "y": Double(point.y)],
            "originallyGrid": originallyGrid,
            "children": children.map { child in
                ["type": String(describing: child.elementType), "label": child.label,
                 "frame": rect(child.frame)] as [String: Any]
            }
        ]
        let data = try JSONSerialization.data(withJSONObject: witness, options: [.sortedKeys, .prettyPrinted])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "pdf-library-blank-row-tap-geometry"
        attachment.lifetime = .keepAlways
        add(attachment)
        readrCapture(app, "pdf-library-hebrew-blank-row-before-tap")
        XCTAssertEqual(window.frame, windowFrame, "Capture must not change window coordinates")
        XCTAssertEqual(row.frame, rowFrame, "The tapped row must retain the recorded frame")

        window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: point.x - windowFrame.minX,
                                 dy: point.y - windowFrame.minY)).tap()
        let back = app.buttons.matching(identifier: "readerBackButton")
        let nativePage = app.descendants(matching: .any).matching(identifier: "pdfPageIndicator").element
        let readingPage = app.descendants(matching: .any).matching(identifier: "pdfReadingPageLabel").element
        let opened = await readrWaitUntil(timeout: 30) {
            back.count == 1 && back.element.isHittable
                && ((nativePage.exists && nativePage.label.hasSuffix(" of 40"))
                    || (readingPage.exists && readingPage.label.hasSuffix(" of 40")))
        }
        XCTAssertTrue(opened, "A real blank-row tap must open the canonical 40-page PDF")
        for id in ["pdfReaderError", "pdfPasswordField", "fingerprintErrorView", "unsupportedFormatView"] {
            XCTAssertFalse(app.descendants(matching: .any).matching(identifier: id).element.exists, id)
        }
        readrCapture(app, "pdf-library-hebrew-blank-row-opened-reader")
        back.element.tap()
        let header = app.descendants(matching: .any).matching(identifier: "readrLibraryHeader").firstMatch
        XCTAssertTrue(header.staticTexts["All Books"].waitForHittable(timeout: 20))
        XCTAssertTrue(rows.element.waitForHittable(timeout: 20))
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(pdfBookMatches.count, 1)
        if originallyGrid {
            readrTapLibraryAction("viewModeToggle", in: app)
            XCTAssertTrue(grid.element.waitForHittable(timeout: 10))
            XCTAssertEqual(grid.count, 1)
        }
        readrCapture(app, "pdf-library-hebrew-blank-row-returned-library")
    }
}
