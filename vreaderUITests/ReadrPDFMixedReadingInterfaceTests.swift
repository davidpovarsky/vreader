import XCTest

private struct ReadrPDFObservedTypography {
    let fontSize: String
    let lineSpacing: String
}

@MainActor
extension ReadrPDFReadingInterfaceTests {
    func testMixedPDFTextAndImagePagesKeepTheirOriginalPageAcrossModes() async throws {
        app = launchPDFReadingApp()
        try await importPDFReadingFixture(named: "readr-mixed-text-image-3-pages.pdf")
        _ = try openPDFReadingBook(surface: "pdfPageIndicator")
        await choosePDFMode("Original pages", normalizeScroll: true)
        let original = try await pdfGapState("mixed-original-page-one")
        let originalCharacters = try XCTUnwrap(original.nativeCharacterCount)
        XCTAssertGreaterThan(originalCharacters, 5000)
        await choosePDFMode("Reading view", normalizeScroll: true)
        await assertReadingPage(1, total: 3)
        let firstText = pdfUnique("pdfReadingText")
        XCTAssertTrue((firstText.value as? String ?? firstText.label).contains("mixed-source-page-one"))
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "pdfReadingNoText").element.exists)
        readrCapture(app, "mixed-real-text-page-one")

        pdfButton("pdfReadingNextPage").tap()
        await assertReadingPage(2, total: 3)
        _ = pdfUnique("pdfReadingNoText")
        XCTAssertFalse(app.textViews["pdfReadingText"].exists)
        XCTAssertFalse(app.textViews["nativeTextPagedColumn0"].exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "selectionPopover").element.exists)
        readrCapture(app, "mixed-image-page-two-explicit-fallback")
        pdfButton("pdfReadingShowOriginalButton").tap()
        await assertOriginalPage(2, total: 3)
        let imagePage = try await pdfGapState("mixed-native-image-page-two")
        XCTAssertEqual(imagePage.pageIndex, 1)
        XCTAssertEqual(imagePage.nativeCharacterCount, 0,
                       "The actual PDFKit page must have no characters; this is not inferred from pixels")
        XCTAssertEqual(imagePage.viewIdentity, original.viewIdentity)
        XCTAssertEqual(imagePage.documentIdentity, original.documentIdentity)
        readrCapture(app, "mixed-original-image-page-two")

        await choosePDFMode("Reading view")
        await assertReadingPage(2, total: 3)
        _ = pdfUnique("pdfReadingNoText")
        pdfButton("pdfReadingNextPage").tap()
        await assertReadingPage(3, total: 3)
        let lastText = pdfUnique("pdfReadingText")
        XCTAssertTrue((lastText.value as? String ?? lastText.label).contains("mixed-source-page-three"))
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "pdfReadingNoText").element.exists)
        readrCapture(app, "mixed-real-text-after-image-page")
        await choosePDFMode("Original pages")
        await assertOriginalPage(3, total: 3)
        let lastPage = try await pdfGapState("mixed-native-text-page-three")
        XCTAssertEqual(lastPage.pageIndex, 2)
        let lastCharacters = try XCTUnwrap(lastPage.nativeCharacterCount)
        XCTAssertGreaterThan(lastCharacters, 400)
        XCTAssertEqual(lastPage.viewIdentity, original.viewIdentity)
        XCTAssertEqual(lastPage.documentIdentity, original.documentIdentity)
        readrCapture(app, "mixed-original-page-three-same-document")
    }

    func testPDFReadingSingleAndFacingPagesKeepVisiblePassageAfterStyleResizeAndReopen() async throws {
        app = launchPDFReadingApp()
        try await importPDFReadingFixture(named: "readr-mixed-text-image-3-pages.pdf")
        let wide = await pdfGapEnterWideTablet()
        let bookID = try openPDFReadingBook(surface: "pdfPageIndicator")
        await choosePDFMode("Reading view", normalizeScroll: true)
        let sourceView = pdfUnique("pdfReadingText")
        let wholeSourcePage = sourceView.value as? String ?? sourceView.label
        XCTAssertGreaterThan(wholeSourcePage.count, 5000)
        await pdfGapChooseLayout("singlePage")
        await assertReadingPage(1, total: 3)
        await pdfGapAssertColumns(1)
        let initial = pdfGapVisiblePagedText()
        pdfButton("pdfReadingNextPage").tap()
        let advanced = await readrWaitUntil { self.pdfGapVisiblePagedText() != initial }
        XCTAssertTrue(advanced, "Next must advance real TextKit content within the long PDF source page")
        await assertReadingPage(1, total: 3)
        let beforeStyleRaw = pdfGapVisiblePagedText()
        let beforeStyle = beforeStyleRaw.trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertGreaterThan(beforeStyle.count, 80)
        let anchor = String(beforeStyle.prefix(60))
        XCTAssertEqual(wholeSourcePage.components(separatedBy: anchor).count - 1, 1,
                       "The observed passage must be unique within this actual PDF source page")
        readrCapture(app, "pdf-reading-single-page-advanced-source")

        let style = try await pdfGapChangeTypography()
        await pdfGapAssertColumns(1)
        let reflowed = await readrWaitUntil {
            let text = self.pdfGapVisiblePagedText()
            return text != beforeStyleRaw && text.contains(anchor)
        }
        XCTAssertTrue(reflowed, "The changed font and spacing must retain the visible source passage")
        readrCapture(app, "pdf-reading-single-page-serif-sepia")
        await pdfGapChooseLayout("twoPages")
        await pdfGapAssertColumns(2)
        let retainedSpread = await readrWaitUntil { self.pdfGapVisiblePagedText().contains(anchor) }
        XCTAssertTrue(retainedSpread)
        let first = app.textViews["nativeTextPagedColumn0"]
        let second = app.textViews["nativeTextPagedColumn1"]
        XCTAssertNotEqual(first.value as? String, second.value as? String)
        readrCapture(app, "pdf-reading-two-real-columns-serif-sepia")

        await pdfGapResizeNarrow(from: wide)
        await pdfGapAssertColumns(1)
        let retainedNarrow = await readrWaitUntil { self.pdfGapVisiblePagedText().contains(anchor) }
        XCTAssertTrue(retainedNarrow, "A real narrow window must retain the source passage")
        readrCapture(app, "pdf-reading-real-narrow-single-column")
        await pdfGapRestoreWide(wide)
        await pdfGapAssertColumns(2)
        let restored = await readrWaitUntil { self.pdfGapVisiblePagedText().contains(anchor) }
        XCTAssertTrue(restored)
        await assertReadingPage(1, total: 3)
        readrCapture(app, "pdf-reading-real-wide-facing-restored")

        readrRevealChrome(in: app)
        pdfButton("readerBackButton").tap()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        app.terminate()
        app = launchPDFReadingApp()
        _ = await pdfGapEnterWideTablet()
        XCTAssertEqual(try openPDFReadingBook(surface: "pdfReadingView"), bookID)
        await assertReadingPage(1, total: 3)
        await pdfGapAssertColumns(2)
        let reopened = await readrWaitUntil { self.pdfGapVisiblePagedText().contains(anchor) }
        XCTAssertTrue(reopened, "Process reopen must restore the actual source passage and facing preference")
        try pdfGapAssertTypography(style)
        readrCapture(app, "pdf-reading-source-style-and-facing-after-process-reopen")
    }

    private func pdfGapChangeTypography() async throws -> ReadrPDFObservedTypography {
        readrRevealChrome(in: app)
        pdfButton("readerDisplayButton").tap()
        let panel = pdfUnique("readerSettingsPanel")
        let size = app.sliders["Font size"]
        pdfGapReach(size, in: panel)
        XCTAssertEqual(app.sliders.matching(NSPredicate(format: "label == 'Font size'")).count, 1)
        size.adjust(toNormalizedSliderPosition: 0.15)
        let larger = app.buttons["readrFontLarger"]
        pdfGapReach(larger, in: panel)
        let before = try XCTUnwrap(Double(try XCTUnwrap(larger.value as? String)))
        XCTAssertTrue(larger.isEnabled)
        larger.tap()
        larger.tap()
        let increased = await readrWaitUntil {
            Double(larger.value as? String ?? "") == before + 2
        }
        XCTAssertTrue(increased)
        let fontSize = try XCTUnwrap(larger.value as? String)
        let sepia = app.buttons.matching(NSPredicate(format: "label == 'Sepia theme'"))
        XCTAssertEqual(sepia.count, 1)
        pdfGapReach(sepia.element, in: panel)
        sepia.element.tap()
        XCTAssertTrue(sepia.element.isSelected)
        let family = app.buttons["readrFontFamilyMenu"]
        pdfGapReach(family, in: panel)
        family.tap()
        let serif = app.buttons.matching(NSPredicate(format: "label == 'Serif'"))
        XCTAssertTrue(serif.element.waitForHittable(timeout: 5))
        XCTAssertEqual(serif.count, 1)
        serif.element.tap()
        XCTAssertEqual(family.value as? String, "Serif")
        let spacing = app.sliders["Line spacing"]
        pdfGapReach(spacing, in: panel)
        XCTAssertEqual(app.sliders.matching(NSPredicate(format: "label == 'Line spacing'")).count, 1)
        let oldSpacing = try XCTUnwrap(Double(try XCTUnwrap(spacing.value as? String)))
        spacing.adjust(toNormalizedSliderPosition: oldSpacing < 1.6 ? 0.85 : 0.2)
        let changed = await readrWaitUntil {
            guard let value = Double(spacing.value as? String ?? "") else { return false }
            return abs(value - oldSpacing) >= 0.2 && (1...2).contains(value)
        }
        XCTAssertTrue(changed)
        let lineSpacing = try XCTUnwrap(spacing.value as? String)
        readrCapture(app, "pdf-reading-actual-typography-controls")
        pdfButton("sheetCloseButton").tap()
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
        return .init(fontSize: fontSize, lineSpacing: lineSpacing)
    }

    private func pdfGapAssertTypography(_ expected: ReadrPDFObservedTypography) throws {
        readrRevealChrome(in: app)
        pdfButton("readerDisplayButton").tap()
        let panel = pdfUnique("readerSettingsPanel")
        let font = app.buttons["readrFontLarger"]
        pdfGapReach(font, in: panel)
        XCTAssertEqual(font.value as? String, expected.fontSize)
        let sepia = app.buttons.matching(NSPredicate(format: "label == 'Sepia theme'"))
        XCTAssertEqual(sepia.count, 1)
        pdfGapReach(sepia.element, in: panel)
        XCTAssertTrue(sepia.element.isSelected)
        let family = app.buttons["readrFontFamilyMenu"]
        pdfGapReach(family, in: panel)
        XCTAssertEqual(family.value as? String, "Serif")
        let spacing = app.sliders["Line spacing"]
        pdfGapReach(spacing, in: panel)
        XCTAssertEqual(spacing.value as? String, expected.lineSpacing)
        let facing = app.buttons["readrLayout_twoPages"]
        pdfGapReach(facing, in: panel)
        XCTAssertTrue(facing.isSelected)
        readrCapture(app, "pdf-reading-persisted-typography-and-layout-controls")
        pdfButton("sheetCloseButton").tap()
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
    }

    private func pdfGapReach(_ element: XCUIElement, in panel: XCUIElement) {
        for _ in 0..<6 {
            if element.exists && element.isHittable { return }
            panel.swipeDown()
        }
        for _ in 0..<8 {
            if element.exists && element.isHittable { return }
            panel.swipeUp()
        }
        XCTAssertTrue(element.waitForHittable(timeout: 5))
    }
}
