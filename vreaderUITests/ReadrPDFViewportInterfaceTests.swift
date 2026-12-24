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
        XCTAssertEqual(pdfUnique("pdfThumbnailStrip").frame.height, 44, accuracy: 1)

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
        XCTAssertEqual(collapsed.bounds, anchor.bounds)
        XCTAssertEqual(collapsed.frameInWindow, anchor.frameInWindow)
        readrCapture(app, "viewport-strip-collapsed")
        await pdfGapSetThumbnails(true)
        let restored = try await pdfGapState("viewport-strip-restored")
        XCTAssertEqual(restored.bounds, anchor.bounds)
        XCTAssertEqual(restored.frameInWindow, anchor.frameInWindow)
        let strip = pdfUnique("pdfThumbnailStrip")
        XCTAssertTrue(restored.frameInWindow.contains(strip.frame))
        XCTAssertEqual(restored.frameInWindow.height,
                       app.windows.element(boundBy: 0).frame.height, accuracy: 1)
        try assertAnchor(restored)
        readrCapture(app, "viewport-strip-restored")

        let center = pdfUnique("pdfReaderContainer").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let back = app.buttons["readerBackButton"]
        center.tap()
        let hidden = await readrWaitUntil(timeout: 8) { !back.isHittable && !strip.exists }
        XCTAssertTrue(hidden)
        let bare = try await pdfGapState("viewport-both-bars-hidden")
        XCTAssertEqual(bare.frameInWindow, anchor.frameInWindow)
        XCTAssertEqual(bare.bounds, anchor.bounds)
        try assertAnchor(bare)
        readrCapture(app, "viewport-both-bars-hidden")
        center.tap()
        let visible = await readrWaitUntil(timeout: 8) { back.isHittable && strip.isHittable }
        XCTAssertTrue(visible)
        let chrome = try await pdfGapState("viewport-both-bars-restored")
        XCTAssertEqual(chrome.frameInWindow, anchor.frameInWindow)
        XCTAssertEqual(chrome.bounds, anchor.bounds)
        try assertAnchor(chrome)
        await assertOriginalPage(17, total: 40)
        readrCapture(app, "viewport-both-bars-restored")

        let display = pdfButton("readerDisplayButton")
        let attachment = display.frame
        display.tap()
        let settings = pdfUnique("readerSettingsPanel")
        let close = app.buttons["sheetCloseButton"]
        XCTAssertTrue(close.waitForHittable(timeout: 5))
        // The one size of every reader panel in a wide window, 380 by 420.
        XCTAssertLessThanOrEqual(settings.frame.height, 422)
        XCTAssertLessThanOrEqual(settings.frame.width, 382)
        XCTAssertGreaterThan(settings.frame.width, 180)
        XCTAssertLessThan(abs(settings.frame.minY - attachment.maxY), 55)
        XCTAssertTrue(settings.frame.insetBy(dx: -24, dy: 0).minX <= attachment.midX)
        XCTAssertTrue(settings.frame.insetBy(dx: -24, dy: 0).maxX >= attachment.midX)
        readrCapture(app, "viewport-appearance-popover")
        close.tap()
        XCTAssertTrue(settings.waitForDisappearance(timeout: 8))
        let afterAppearance = try await pdfGapState("viewport-appearance-dismissed")
        XCTAssertEqual(afterAppearance.frameInWindow, anchor.frameInWindow)
        XCTAssertEqual(afterAppearance.bounds, anchor.bounds)
        try assertAnchor(afterAppearance)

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
        XCTAssertTrue(readrLibraryTitle(in: header).waitForHittable(timeout: 20))
        XCTAssertEqual(pdfBookMatches.count, 1)
    }
}

@MainActor
extension ReadrPDFReadingInterfaceTests {
    /// An additive presentation gate. The original page/preference and
    /// rotation cases remain unchanged and retain their separate outcomes.
    func testPDFManualPresentationSurvivesReaderAndProcessReopen() async throws {
        @MainActor func launchExisting() -> XCUIApplication {
            launchApp(seed: .keepExisting, colorScheme: .light,
                resetPreferences: false, extraLaunchArguments: [
                    "--disable-kindle-convert", "-AppleLanguages", "(he)", "-AppleLocale", "he_IL"
                ])
        }
        @MainActor func actualPID(_ label: String) throws -> Int {
            let text = try XCTUnwrap(app).debugDescription
            let rawProcessDescription = XCTAttachment(string: text)
            rawProcessDescription.name = label + "-raw-process-description"
            rawProcessDescription.lifetime = .keepAlways
            add(rawProcessDescription)
            let regex = try NSRegularExpression(
                pattern: #"(?m)^Attributes: Application, 0x[0-9a-fA-F]+, pid: ([1-9][0-9]*),"#)
            let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            XCTAssertEqual(matches.count, 1, "Require one actual application PID, not an inferred launch")
            let match = try XCTUnwrap(matches.first)
            let range = try XCTUnwrap(Range(match.range(at: 1), in: text))
            let pid = try XCTUnwrap(Int(text[range]))
            let attachment = XCTAttachment(string: "pid=\(pid)\n" + text)
            attachment.name = label + "-process-identity"
            attachment.lifetime = .keepAlways
            add(attachment)
            return pid
        }
        func assertPresentation(_ actual: ReadrPDFObservedState, _ expected: ReadrPDFObservedState,
                                file: StaticString = #filePath, line: UInt = #line) throws {
            // Object addresses are process-local and may be reused. They are
            // deliberately not used as persisted identity or a reopen oracle.
            XCTAssertEqual(actual.pageIndex, expected.pageIndex, file: file, line: line)
            XCTAssertEqual(actual.pageCount, expected.pageCount, file: file, line: line)
            XCTAssertEqual(actual.bounds, expected.bounds, file: file, line: line)
            XCTAssertEqual(actual.scaleFactor, expected.scaleFactor, accuracy: 0.001, file: file, line: line)
            XCTAssertFalse(actual.autoScales, file: file, line: line)
            XCTAssertEqual(actual.links.count, 1, file: file, line: line)
            let oldLink = try XCTUnwrap(expected.links.first, file: file, line: line)
            let newLink = try XCTUnwrap(actual.links.first, file: file, line: line)
            XCTAssertEqual(newLink.destinationPageIndex, oldLink.destinationPageIndex, file: file, line: line)
            XCTAssertEqual(newLink.frameInWindow.minX - actual.frameInWindow.minX,
                oldLink.frameInWindow.minX - expected.frameInWindow.minX,
                accuracy: 0.5, "The real source-page point must survive reopen horizontally", file: file, line: line)
            XCTAssertEqual(newLink.frameInWindow.minY - actual.frameInWindow.minY,
                oldLink.frameInWindow.minY - expected.frameInWindow.minY,
                accuracy: 0.5, "The real source-page point must survive reopen vertically", file: file, line: line)
            XCTAssertEqual(newLink.frameInWindow.width, oldLink.frameInWindow.width,
                accuracy: 0.5, file: file, line: line)
            XCTAssertEqual(newLink.frameInWindow.height, oldLink.frameInWindow.height,
                accuracy: 0.5, file: file, line: line)
        }

        app = launchExisting()
        try await importPDFReadingFixture(named: "readr-text-40-pages.pdf")
        _ = await pdfGapEnterWideTablet()
        let bookID = try openPDFReadingBook(surface: "readerBackButton")
        await choosePDFMode("Original pages", normalizeScroll: true)
        try await searchForUniquePDFAnchor("readr-page-0017-alpha")
        await assertOriginalPage(17, total: 40)
        await pdfGapSetThumbnails(true)
        let fit = try await pdfGapState("resume-before-manual-pinch")
        pdfUnique("pdfReaderContainer").pinch(withScale: 1.6, velocity: 1)
        let manual = try await pdfGapState("resume-manual-before-reader-close")
        XCTAssertGreaterThan(manual.scaleFactor, fit.scaleFactor * 1.15)
        XCTAssertFalse(manual.autoScales)
        XCTAssertEqual(manual.pageIndex, 16)
        XCTAssertEqual(manual.links.count, 1)
        XCTAssertEqual(manual.links.first?.destinationPageIndex, 39)
        let firstPID = try actualPID("resume-before-reader-close")
        readrCapture(app, "resume-manual-before-reader-close")

        readrRevealChrome(in: app)
        pdfButton("readerBackButton").tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "pdfReaderContainer")
            .firstMatch.waitForDisappearance(timeout: 10))
        XCTAssertEqual(try openPDFReadingBook(surface: "readerBackButton"), bookID)
        let reopened = try await pdfGapState("resume-after-reader-reopen")
        readrCapture(app, "resume-after-reader-reopen")
        try assertPresentation(reopened, manual)
        XCTAssertEqual(try actualPID("resume-after-reader-reopen"), firstPID)

        // Change the within-page position after that close saved it. The
        // next check therefore needs background capture, not the old record.
        let content = pdfUnique("pdfReaderContainer")
        content.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            .press(forDuration: 0.05, thenDragTo:
                content.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)))
        let backgroundAnchor = try await pdfGapState("resume-before-background")
        XCTAssertEqual(backgroundAnchor.pageIndex, 16)
        XCTAssertEqual(backgroundAnchor.scaleFactor, manual.scaleFactor, accuracy: 0.001)
        let beforeDrag = try XCTUnwrap(reopened.links.first)
        let afterDrag = try XCTUnwrap(backgroundAnchor.links.first)
        XCTAssertGreaterThan(abs(afterDrag.frameInWindow.minY - backgroundAnchor.frameInWindow.minY
            - (beforeDrag.frameInWindow.minY - reopened.frameInWindow.minY)), 10,
            "The real drag must establish a newer within-page position")
        readrCapture(app, "resume-before-background")
        XCUIDevice.shared.press(.home)
        let backgrounded = await readrWaitUntil(timeout: 10) {
            self.app.state == .runningBackground || self.app.state == .runningBackgroundSuspended
        }
        XCTAssertTrue(backgrounded)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))

        // No second import, reset, seed or programmatic PDF navigation.
        app = launchExisting()
        XCTAssertNotEqual(try actualPID("resume-after-process-relaunch"), firstPID)
        XCTAssertEqual(try openPDFReadingBook(surface: "readerBackButton"), bookID)
        await assertOriginalPage(17, total: 40)
        let relaunched = try await pdfGapState("resume-after-process-relaunch")
        try assertPresentation(relaunched, backgroundAnchor)
        XCTAssertEqual(readrThumbnailControlState(pdfButton("readerPDFThumbnailsButton")), true)
        readrCapture(app, "resume-after-process-relaunch")
    }
}
