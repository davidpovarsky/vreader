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
        XCTAssertEqual(strip.frame.height, 44, accuracy: 1)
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
        XCTAssertEqual(pdfUnique("pdfThumbnailStrip").frame.height, 44, accuracy: 1)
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

        readrSetYueduSidebar(open: false, in: app)
        XCTAssertTrue(row.waitForHittable(timeout: 8))
        let closedRowFrame = row.frame
        readrSetYueduSidebar(open: true, in: app)
        XCTAssertTrue(readrSidebarRow("readrSidebarLibrary", in: app).waitForHittable(timeout: 8))
        XCTAssertTrue(row.waitForHittable(timeout: 8))
        XCTAssertEqual(rows.count, 1)

        let window = app.windows.element(boundBy: 0)
        let windowFrame = window.frame
        let rowFrame = row.frame
        let sidebarFrame = readrYueduSidebarFrame(in: app)
        let sidebarIsOnLeft = sidebarFrame.midX < windowFrame.midX
        let sidebarEdge = sidebarIsOnLeft ? "left" : "right"
        let bodyStart = sidebarIsOnLeft ? sidebarFrame.maxX : windowFrame.minX
        let bodyEnd = sidebarIsOnLeft ? windowFrame.maxX : sidebarFrame.minX
        XCTAssertGreaterThan(bodyEnd, bodyStart, "The system sidebar must leave a usable reading column")
        let bodyFrame = CGRect(x: bodyStart, y: windowFrame.minY,
                               width: bodyEnd - bodyStart, height: windowFrame.height)
        let visibleRow = rowFrame.intersection(bodyFrame)
        XCTAssertFalse(visibleRow.isNull)
        XCTAssertGreaterThan(visibleRow.width, 400)
        XCTAssertGreaterThanOrEqual(visibleRow.height, 44)
        XCTAssertTrue(visibleRow.contains(title.element.frame))

        // Choose real blank space in the remaining column on either side
        // of the system sidebar. A title/cover tap cannot pass this test.
        // The open button fills the row, so only what is drawn in it counts as occupied.
        let children = row.descendants(matching: .any).allElementsBoundByIndex.filter {
            $0.frame.width < visibleRow.width * 0.8
        }
        XCTAssertFalse(children.isEmpty)
        let occupiedFrames = children.map(\.frame).filter { !$0.isEmpty }.map { $0.insetBy(dx: -2, dy: -2) }
        let candidates = [0.5, 0.42, 0.58, 0.34, 0.66, 0.25, 0.75, 0.18, 0.82].map {
            CGPoint(x: visibleRow.minX + visibleRow.width * $0, y: visibleRow.midY)
        }
        let point = try XCTUnwrap(candidates.first { candidate in
            !occupiedFrames.contains { $0.contains(candidate) }
        }, "Find blank space outside every native row child")
        XCTAssertTrue(windowFrame.contains(point))
        XCTAssertTrue(rowFrame.contains(point))
        XCTAssertFalse(sidebarFrame.contains(point))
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
            "sidebar": rect(sidebarFrame), "sidebarEdge": sidebarEdge,
            "rowWithSidebarClosed": rect(closedRowFrame), "visibleRow": rect(visibleRow),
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
        XCTAssertEqual(readrYueduSidebarFrame(in: app), sidebarFrame,
                       "The opened system sidebar must retain the recorded exclusion frame")

        window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: point.x - windowFrame.minX,
                                 dy: point.y - windowFrame.minY)).tap()
        let back = app.buttons.matching(identifier: "readerBackButton")
        let nativePage = app.descendants(matching: .any).matching(identifier: "pdfPageIndicator").element
        let readingPage = app.descendants(matching: .any).matching(identifier: "pdfReadingPageLabel").element
        let opened = await readrWaitUntil(timeout: 30) {
            back.count == 1 && back.element.isHittable
                && ((nativePage.exists && self.pdfSpokenLabel(nativePage).hasPrefix("עמוד ")
                     && self.pdfSpokenLabel(nativePage).hasSuffix(" מתוך 40"))
                    || (readingPage.exists && readingPage.label.hasSuffix(" of 40")))
        }
        XCTAssertTrue(opened, "A real blank-row tap must open the canonical 40-page PDF")
        for id in ["pdfReaderError", "pdfPasswordField", "fingerprintErrorView", "unsupportedFormatView"] {
            XCTAssertFalse(app.descendants(matching: .any).matching(identifier: id).element.exists, id)
        }
        readrCapture(app, "pdf-library-hebrew-blank-row-opened-reader")
        back.element.tap()
        let header = app.descendants(matching: .any).matching(identifier: "readrLibraryHeader").firstMatch
        XCTAssertTrue(readrLibraryTitle(in: header).waitForHittable(timeout: 20))
        XCTAssertTrue(readrSidebarRow("readrSidebarLibrary", in: app).waitForHittable(timeout: 8),
                      "The same native sidebar must reopen after the PDF is closed")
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

@MainActor
extension ReadrPDFReadingInterfaceTests {
    /// A real PDFKit canvas tap after manual zoom and an actual portrait
    /// transition. The original lifecycle and viewport cases stay unchanged.
    func testPreimportedPDFNativeThumbnailTapAfterPinchAndPortraitRotation() async throws {
        // Match the existing keepExisting launch without its immediate launch:
        // set the target-app trace override first, without resetting any data.
        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting", "--uitesting-no-seed", "--force-light",
            "--disable-kindle-convert", "-AppleLanguages", "(he)", "-AppleLocale", "he_IL"
        ]
        app.launchEnvironment["READR_PDF_VIEWPORT_TRACE"] = "0"
        app.launch()
        XCTAssertEqual(app.state, .runningForeground)

        // This gate requires the already imported canonical fixture. It never
        // calls the importer, a seed/reset route, or a page-navigation bridge.
        _ = await pdfGapEnterWideTablet()
        let fingerprint = "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793"
        let bookID = try openPDFReadingBook(surface: "readerBackButton")
        XCTAssertTrue(bookID == "bookCard_" + fingerprint || bookID == "bookRow_" + fingerprint)
        await choosePDFMode("Original pages", normalizeScroll: true)
        try await searchForUniquePDFAnchor("readr-page-0017-alpha")
        await assertOriginalPage(17, total: 40)
        let originallyVisible = try XCTUnwrap(readrThumbnailControlState(pdfButton("readerPDFThumbnailsButton")))
        await pdfGapSetThumbnails(true)

        let beforePinch = try await pdfGapState("thumbnail-post-resize-before-pinch")
        pdfUnique("pdfReaderContainer").pinch(withScale: 1.6, velocity: 1)
        let zoomed = try await pdfGapState("thumbnail-post-resize-manual-zoom")
        XCTAssertGreaterThan(zoomed.scaleFactor, beforePinch.scaleFactor * 1.15)
        XCTAssertFalse(zoomed.autoScales)
        XCTAssertEqual(zoomed.pageIndex, 16)
        XCTAssertEqual(zoomed.pageCount, 40)
        XCTAssertEqual(zoomed.viewIdentity, beforePinch.viewIdentity)
        XCTAssertEqual(zoomed.documentIdentity, beforePinch.documentIdentity)
        readrCapture(app, "thumbnail-post-resize-landscape-manual-zoom")

        XCUIDevice.shared.orientation = .portrait
        let portraitReady = await readrWaitUntil {
            let frame = self.app.windows.element(boundBy: 0).frame
            return frame.height > frame.width
        }
        XCTAssertTrue(portraitReady, "The real app window must rotate before the thumbnail tap")
        let beforeTouch = try await pdfGapState("thumbnail-post-resize-portrait-before-touch")
        XCTAssertNotEqual(beforeTouch.bounds.size, zoomed.bounds.size)
        XCTAssertEqual(beforeTouch.viewIdentity, zoomed.viewIdentity)
        XCTAssertEqual(beforeTouch.documentIdentity, zoomed.documentIdentity)
        XCTAssertEqual(beforeTouch.pageCount, 40)
        XCTAssertEqual(beforeTouch.pageIndex, zoomed.pageIndex)
        XCTAssertEqual(beforeTouch.scaleFactor, zoomed.scaleFactor, accuracy: 0.001)
        XCTAssertFalse(beforeTouch.autoScales)
        await assertOriginalPage(17, total: 40)

        let raw = try XCTUnwrap(pdfUnique("readrPDFNativeStateWitness").value as? String)
        let stateJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        XCTAssertNil(stateJSON["viewportDiagnostics"], "This touch gate runs with viewport trace off")

        // PDFKit owns the native thumbnail children. Reuse the original83e
        // canvas coordinate, now measured AFTER rotation, without guessed labels.
        let strip = pdfUnique("pdfThumbnailStrip")
        XCTAssertTrue(strip.waitForHittable(timeout: 5))
        let window = app.windows.element(boundBy: 0)
        let windowFrame = window.frame
        let stripFrame = strip.frame
        let indicator = pdfUnique("pdfPageIndicator")
        let previousLabel = indicator.label
        XCTAssertEqual(stripFrame.height, 44, accuracy: 1)
        XCTAssertGreaterThan(stripFrame.width, 200)
        XCTAssertTrue(windowFrame.contains(stripFrame))
        let counterFrame = indicator.frame
        XCTAssertFalse(counterFrame.isEmpty)
        XCTAssertFalse(counterFrame.intersects(stripFrame))
        // Below the top bar at the left, away from the strip, as in Apple Books.
        XCTAssertLessThan(counterFrame.maxY, app.windows.element(boundBy: 0).frame.midY)
        XCTAssertLessThan(counterFrame.midX, app.windows.element(boundBy: 0).frame.midX)
        let touch = strip.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5))
        let point = touch.screenPoint
        XCTAssertTrue(point.x.isFinite && point.y.isFinite)
        XCTAssertTrue(windowFrame.contains(point) && stripFrame.contains(point))
        XCTAssertEqual(point.x, stripFrame.minX + stripFrame.width * 0.75, accuracy: 1)
        XCTAssertEqual(point.y, stripFrame.midY, accuracy: 1)
        XCTAssertFalse(indicator.frame.contains(point))
        func rect(_ value: CGRect) -> [String: Double] {
            ["x": Double(value.minX), "y": Double(value.minY),
             "width": Double(value.width), "height": Double(value.height)]
        }
        let geometry: [String: Any] = [
            "bookIdentifier": bookID, "fingerprint": fingerprint,
            "stage": "after-real-pinch-and-portrait-before-one-native-touch",
            "window": rect(windowFrame), "strip": rect(stripFrame),
            "screenPoint": ["x": Double(point.x), "y": Double(point.y)],
            "pageIndexBefore": beforeTouch.pageIndex, "pageCount": beforeTouch.pageCount,
            "viewIdentity": beforeTouch.viewIdentity, "documentIdentity": beforeTouch.documentIdentity,
            "manualScale": beforeTouch.scaleFactor, "traceEnabled": false
        ]
        let data = try JSONSerialization.data(withJSONObject: geometry, options: [.sortedKeys, .prettyPrinted])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "thumbnail-post-resize-actual-touch-geometry"
        attachment.lifetime = .keepAlways
        add(attachment)
        readrCapture(app, "thumbnail-post-resize-immediately-before-touch")
        XCTAssertEqual(window.frame, windowFrame)
        XCTAssertEqual(strip.frame, stripFrame)
        XCTAssertEqual(indicator.label, previousLabel)
        XCTAssertEqual(touch.screenPoint.x, point.x, accuracy: 0.5)
        XCTAssertEqual(touch.screenPoint.y, point.y, accuracy: 0.5)

        // Exactly one genuine UI touch. No seek/search/open occurs between the
        // recorded pre-touch state and the changed-page assertions below.
        touch.tap()
        let immediateScreen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        immediateScreen.name = "thumbnail-post-resize-immediately-after-touch"
        immediateScreen.lifetime = .keepAlways
        add(immediateScreen)
        let changed = await readrWaitUntil(timeout: 10) { indicator.label != previousLabel }
        let afterTouch = try await pdfGapState("thumbnail-post-resize-after-touch")
        readrCapture(app, "thumbnail-post-resize-changed-page")
        XCTAssertTrue(changed, "The post-rotation native thumbnail touch must navigate")
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertEqual(afterTouch.viewIdentity, beforeTouch.viewIdentity)
        XCTAssertEqual(afterTouch.documentIdentity, beforeTouch.documentIdentity)
        XCTAssertEqual(afterTouch.pageCount, 40)
        XCTAssertTrue((0..<40).contains(afterTouch.pageIndex))
        XCTAssertNotEqual(afterTouch.pageIndex, beforeTouch.pageIndex)
        XCTAssertEqual(afterTouch.scaleFactor, beforeTouch.scaleFactor, accuracy: 0.001)
        XCTAssertFalse(afterTouch.autoScales)
        await assertOriginalPage(afterTouch.pageIndex + 1, total: 40)
        let settled = try await pdfGapState("thumbnail-post-resize-selected-page-retained")
        XCTAssertEqual(settled.viewIdentity, afterTouch.viewIdentity)
        XCTAssertEqual(settled.documentIdentity, afterTouch.documentIdentity)
        XCTAssertEqual(settled.pageIndex, afterTouch.pageIndex,
                       "A later layout must not restore the pre-touch page")
        XCTAssertEqual(settled.scaleFactor, afterTouch.scaleFactor, accuracy: 0.001)

        await pdfGapSetThumbnails(originallyVisible)
        await assertOriginalPage(afterTouch.pageIndex + 1, total: 40)
        pdfButton("readerBackButton").tap()
        let header = app.descendants(matching: .any).matching(identifier: "readrLibraryHeader").firstMatch
        XCTAssertTrue(readrLibraryTitle(in: header).waitForHittable(timeout: 20))
        XCTAssertEqual(pdfBookMatches.count, 1)
        XCTAssertEqual(pdfBookMatches.element.identifier, bookID)
        readrCapture(app, "thumbnail-post-resize-returned-to-canonical-library")
    }
}
