import XCTest

/// Two additional real-file cases on the shared PDF lifecycle harness. The
/// runner stages the named encrypted fixture and its synthetic user password.
@MainActor
extension ReadrPDFReadingInterfaceTests {
    func testAccessibilityOnlyPDFKeepsReadingAndListenWithoutCopySelection() async throws {
        try await openPermissionPDF(named: "readr-accessibility-only-40-pages.pdf")
        let page = try await navigateOriginalPermissionPDF()
        _ = pdfButton("readerListenButton")
        await choosePDFMode("Reading view", normalizeScroll: true)
        await assertReadingPage(page, total: 40)
        let text = pdfUnique("pdfReadingText")
        let source = text.value as? String ?? text.label
        XCTAssertTrue(source.contains(String(format: "readr-page-%04d-alpha", page)))
        text.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.30)).press(forDuration: 1)
        // Observe beyond the native selection/card debounce. Neither the app
        // menu nor UIKit's default Copy action may expose restricted text.
        let exposedSelection = await readrWaitUntil(timeout: 2) {
            self.app.descendants(matching: .any).matching(identifier: "selectionPopover").element.exists
                || self.app.menuItems["Copy"].exists || self.app.buttons["Copy"].exists
        }
        XCTAssertFalse(exposedSelection, "Accessibility-only reading must not enable native copying")
        readrCapture(app, "pdf-accessibility-only-reading-no-selection")

        pdfButton("pdfReadingNextPage").tap()
        await assertReadingPage(page + 1, total: 40)
        readrRevealChrome(in: app)
        pdfButton("readerListenButton").tap()
        let bar = pdfUnique("ttsControlBar", timeout: 30)
        let sentence = pdfUnique("ttsCurrentSentence", timeout: 30)
        let spoke = await readrWaitUntil(timeout: 15) {
            !sentence.label.replacingOccurrences(of: "Now reading: ", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        XCTAssertTrue(spoke, "The actual accessibility-permitted page must reach the narration service")
        await assertReadingPage(page + 1, total: 40)
        readrCapture(app, "pdf-accessibility-only-listen-current-canonical-page")
        pdfButton("ttsStopButton").tap()
        XCTAssertTrue(bar.waitForDisappearance(timeout: 8))
        await assertPermissionAIEntry()
        await choosePDFMode("Original pages")
        await assertOriginalPage(page + 1, total: 40)
    }

    func testCopyAndAccessibilityDeniedPDFRetainsOriginalNavigationAndDisablesReading() async throws {
        try await openPermissionPDF(named: "readr-no-text-extraction-40-pages.pdf")
        readrRevealChrome(in: app)
        _ = pdfButton("readerPDFThumbnailsButton")
        XCTAssertFalse(app.buttons["readerListenButton"].exists)
        pdfButton("readerDisplayButton").tap()
        let panel = pdfUnique("readerSettingsPanel")
        let modes = app.segmentedControls.matching(identifier: "readrPDFDisplayMode")
        for _ in 0..<8 {
            if modes.element.exists && modes.element.isHittable { break }
            panel.swipeUp()
        }
        XCTAssertTrue(modes.element.waitForExistence(timeout: 8))
        XCTAssertEqual(modes.count, 1)
        let reading = modes.element.buttons.matching(NSPredicate(format: "label == %@", "Reading view"))
        XCTAssertEqual(reading.count, 1)
        XCTAssertFalse(reading.element.isEnabled)
        let original = modes.element.buttons.matching(NSPredicate(format: "label == %@", "Original pages"))
        XCTAssertEqual(original.count, 1)
        XCTAssertTrue(original.element.isSelected)
        let reason = app.staticTexts.matching(NSPredicate(format: "label == %@",
            "This PDF does not allow text extraction. Original pages remain available."))
        XCTAssertTrue(reason.element.waitForExistence(timeout: 5))
        readrCapture(app, "pdf-denied-reading-disabled-with-reason")
        pdfButton("sheetCloseButton").tap()
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
        let page = try await navigateOriginalPermissionPDF()
        XCTAssertGreaterThan(page, 1)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "pdfReadingView").element.exists)
        await assertPermissionAIEntry()
        readrCapture(app, "pdf-denied-original-navigation-retained")
    }

    private func openPermissionPDF(named filename: String) async throws {
        app = launchPDFReadingApp()
        try await importPDFReadingFixture(named: filename)
        XCTAssertTrue(pdfBookMatches.element.waitForHittable(timeout: 20))
        XCTAssertEqual(pdfBookMatches.count, 1)
        pdfBookMatches.element.tap()
        let password = try XCTUnwrap(ProcessInfo.processInfo.environment["READR_PDF_FIXTURE_PASSWORD"])
        XCTAssertEqual(password, "readr-fixture-only", "Use only the documented synthetic fixture password")
        let fields = app.secureTextFields.matching(identifier: "pdfPasswordField")
        XCTAssertTrue(fields.element.waitForHittable(timeout: 20))
        XCTAssertEqual(fields.count, 1)
        fields.element.tap()
        fields.element.typeText(password)
        pdfButton("pdfPasswordSubmit").tap()
        XCTAssertTrue(fields.element.waitForDisappearance(timeout: 20))
        XCTAssertFalse(app.staticTexts["pdfPasswordError"].exists)
        let ready = await readrWaitUntil(timeout: 30) {
            self.app.descendants(matching: .any).matching(identifier: "pdfPageIndicator").element.exists
                || self.app.descendants(matching: .any).matching(identifier: "pdfReadingView").element.exists
        }
        XCTAssertTrue(ready)
        await choosePDFMode("Original pages", normalizeScroll: true)
        await assertOriginalPage(1, total: 40)
        readrCapture(app, "pdf-permission-fixture-actual-unlock")
    }

    private func navigateOriginalPermissionPDF() async throws -> Int {
        let indicator = pdfUnique("pdfPageIndicator")
        let initial = indicator.label
        let original = pdfUnique("pdfReaderContainer")
        XCTAssertTrue(original.waitForHittable(timeout: 8))
        original.swipeUp()
        let moved = await readrWaitUntil(timeout: 15) { indicator.label != initial }
        XCTAssertTrue(moved, "Original PDF navigation remains functional when extraction is restricted")
        let parts = indicator.label.split(separator: " ")
        let page = try XCTUnwrap(parts.count == 4 ? Int(parts[1]) : nil)
        XCTAssertEqual(indicator.label, "Page \(page) of 40")
        XCTAssertGreaterThan(page, 1)
        XCTAssertLessThan(page, 40)
        readrCapture(app, "pdf-permission-original-page-navigation")
        return page
    }

    private func assertPermissionAIEntry() async {
        readrRevealChrome(in: app)
        let ai = app.buttons.matching(identifier: "readerAIButton")
        XCTAssertEqual(ai.count, 1)
        XCTAssertTrue(ai.element.waitForHittable(timeout: 8))
        ai.element.tap()
        let reasons = app.descendants(matching: .any).matching(identifier: "pdfAITextUnavailable")
        let readiness = app.descendants(matching: .any).matching(identifier: "readerAIReadinessView")
        let presented = await readrWaitUntil(timeout: 12) { reasons.count == 1 || readiness.count == 1 }
        XCTAssertTrue(presented, "AI must present either its actual configuration gate or the PDF permission reason")
        if readiness.count == 1 {
            XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "aiReaderTabPicker").element.exists)
            let receipt = XCTAttachment(string: "Existing AI configuration gate was shown. PDF AI permission-panel UI was not exercised in this run; no credentials, consent or provider configuration were changed.")
            receipt.name = "pdf-permission-ai-configuration-gate-receipt"
            receipt.lifetime = .keepAlways
            add(receipt)
            readrCapture(app, "pdf-permission-ai-readiness-no-extraction-controls")
            let bars = app.navigationBars.matching(identifier: "Set up translation")
            XCTAssertTrue(bars.element.waitForHittable(timeout: 8))
            XCTAssertEqual(bars.count, 1)
            let start = bars.element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let window = app.windows.element(boundBy: 0)
            let distance = window.frame.maxY - 24 - bars.element.frame.midY
            XCTAssertGreaterThan(distance, 44)
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)))
            XCTAssertTrue(readiness.element.waitForDisappearance(timeout: 8))
            _ = pdfButton("readerBackButton")
            return
        }
        let reason = pdfUnique("pdfAITextUnavailable")
        XCTAssertEqual(reason.label, "This PDF does not allow text extraction for AI.")
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "aiReaderTabPicker").element.exists)
        readrCapture(app, "pdf-permission-ai-explicit-reason-no-extraction-controls")
        pdfButton("aiPanelDoneButton").tap()
        XCTAssertTrue(reason.waitForDisappearance(timeout: 8))
    }
}
