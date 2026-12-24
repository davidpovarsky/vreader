import XCTest

/// Uses real seeded backing files and native app-window resizing. Native unit
/// tests separately prove exact UTF-16 anchors; these checks prove mounted text,
/// controls, selection cancellation and preferences through the actual UI.
@MainActor
final class ReadrFacingPageInterfaceTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        // On the XCTest thread: an async main-actor teardown stalls after a failed check.
        nonisolated(unsafe) let testCase = self
        MainActor.assumeIsolated {
            if let app = testCase.app, app.state == .runningForeground {
                testCase.readrCapture(app, "facing-lifecycle-end")
                app.terminate()
            }
            testCase.app = nil
        }
    }

    func testTabletTXTSelectionAndPlaceSurviveRealNarrowAndWideWindow() async throws {
        app = readrLaunch(seed: .positionTest)
        let wideFrame = try await enterLandscapeTablet()
        readrOpenBook(in: app)
        await chooseLayout("twoPages")
        let first = try await assertColumns(2)
        let second = app.textViews.matching(identifier: "nativeTextPagedColumn1").element
        let before = renderedText(first) + renderedText(second)
        let surface = unique("nativeTextPagedView")
        surface.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.5)).tap()
        let advanced = await readrWaitUntil {
            self.renderedText(first) + self.renderedText(second) != before
        }
        XCTAssertTrue(advanced, "A real edge tap must advance the entire visible spread")
        let anchor = try excerpt(first)
        readrCapture(app, "txt-wide-facing-next-spread")

        // Select actual text in the second native column and inspect the
        // shared menu's source excerpt before forcing a real re-pagination.
        second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.24)).press(forDuration: 1)
        let selectionPopover = unique("selectionPopover")
        for id in ["selectionPopoverNote", "selectionPopoverAskAI",
                   "selectionPopoverRead", "selectionPopoverCopy", "selectionPopoverMore"] {
            _ = uniqueButton(id)
        }
        uniqueButton("selectionPopoverMore").tap()
        uniqueButton("selectionPopoverShowText").tap()
        let selected = unique("selectionPopoverPreview").label
        XCTAssertFalse(selected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        XCTAssertTrue(renderedText(second).contains(selected),
                      "The shared menu must contain actual selected text from column two")
        readrCapture(app, "txt-wide-second-column-selection")

        try await resizeToNarrow(from: wideFrame)
        let narrowText = try await assertColumns(1)
        let keptNarrowPassage = await readrWaitUntil { self.renderedText(narrowText).contains(anchor) }
        XCTAssertTrue(keptNarrowPassage,
                      "Real resize must retain the source passage")
        XCTAssertTrue(selectionPopover.waitForDisappearance(timeout: 5),
                      "A selection from the replaced column cannot remain actionable")
        readrCapture(app, "txt-native-narrow-facing-fallback")

        try await restoreWideFrame(wideFrame)
        _ = try await assertColumns(2)
        let retained = await readrWaitUntil { self.visibleText().contains(anchor) }
        XCTAssertTrue(retained, "Widening must keep the same passage and two-page preference")
        readrCapture(app, "txt-native-wide-restored-facing")
    }

    func testTabletMarkdownLayoutAndRealTextSurviveScrollAndProcessReopen() async throws {
        app = readrLaunch(seed: .mdMultiPage)
        _ = try await enterLandscapeTablet()
        readrOpenBook(in: app)
        await chooseLayout("twoPages")
        _ = try await assertColumns(2)
        let surface = unique("nativeTextPagedView")
        let original = visibleText()
        surface.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.5)).tap()
        let advanced = await readrWaitUntil { self.visibleText() != original }
        XCTAssertTrue(advanced)
        let anchor = try excerpt(app.textViews["nativeTextPagedColumn0"])
        readrCapture(app, "markdown-facing-before-scroll")
        await chooseLayout("scroll")
        XCTAssertTrue(surface.waitForDisappearance(timeout: 8))
        readrCapture(app, "markdown-scrolling-from-facing-source")
        await chooseLayout("twoPages")
        _ = try await assertColumns(2)
        let retained = await readrWaitUntil { self.visibleText().contains(anchor) }
        XCTAssertTrue(retained, "Scroll/paged handoff cannot return to the book's initial position")
        readrRevealChrome(in: app)
        uniqueButton("readerBackButton").tap()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 8))
        app.terminate()
        app = launchApp(seed: .keepExisting, extraLaunchArguments: [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ])
        readrOpenBook(in: app)
        _ = try await assertColumns(2)
        let reopened = await readrWaitUntil { self.visibleText().contains(anchor) }
        XCTAssertTrue(reopened, "The actual saved source position and preference must survive relaunch")
        readrCapture(app, "markdown-facing-after-process-reopen")
    }

    /// One lost tap leaves the reader on the same pages with nothing to say why.
    func testTabletEveryEdgeTapTurnsThePages() async throws {
        app = readrLaunch(seed: .mdMultiPage)
        _ = try await enterLandscapeTablet()
        try await assertEveryEdgeTapTurns("twoPages", columns: 2)
    }

    func testEveryEdgeTapTurnsASinglePage() async throws {
        app = readrLaunch(seed: .mdMultiPage)
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        try await assertEveryEdgeTapTurns("singlePage", columns: 1)
    }

    private func assertEveryEdgeTapTurns(_ layout: String, columns: Int) async throws {
        readrOpenBook(in: app)
        await chooseLayout(layout)
        _ = try await assertColumns(columns)
        let surface = unique("nativeTextPagedView")
        var lost: [String] = []
        for step in ["next 1", "next 2", "back 1", "back 2", "next 3", "back 3"] {
            let shown = visibleText()
            surface.coordinate(withNormalizedOffset: CGVector(dx: step.hasPrefix("next") ? 0.96 : 0.04, dy: 0.5)).tap()
            let turned = await readrWaitUntil { self.visibleText() != shown }
            if !turned { lost.append(step) }
        }
        readrCapture(app, "markdown-after-edge-taps-" + layout)
        XCTAssertEqual(lost, [], "Every tap at the edge must turn the pages")
    }

    func testPhoneTwoPagePreferenceShowsOneRealColumn() async throws {
        app = readrLaunch(seed: .positionTest, hebrew: true)
        XCTAssertLessThan(app.windows.element(boundBy: 0).frame.width, 700,
                          "Run this compact gate on the phone destination")
        readrOpenBook(in: app)
        await chooseLayout("twoPages")
        _ = try await assertColumns(1)
        readrCapture(app, "phone-hebrew-facing-narrow-fallback")
        await openAppearance()
        let choice = scrollToLayout("twoPages")
        XCTAssertTrue(choice.isSelected, "Narrow fallback must retain the requested two-page preference")
        uniqueButton("sheetCloseButton").tap()
        _ = try await assertColumns(1)
    }

    private func enterLandscapeTablet() async throws -> CGRect {
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        XCUIDevice.shared.orientation = .landscapeLeft
        let wide = await readrWaitUntil {
            self.app.windows.element(boundBy: 0).frame.width >= 900
                && self.app.windows.element(boundBy: 0).frame.width > self.app.windows.element(boundBy: 0).frame.height
        }
        XCTAssertTrue(wide, "Run this gate on the real wide iPad destination")
        return app.windows.element(boundBy: 0).frame
    }

    private func openAppearance() async {
        readrRevealChrome(in: app)
        uniqueButton("readerDisplayButton").tap()
        _ = unique("readerSettingsPanel")
    }

    private func scrollToLayout(_ name: String) -> XCUIElement {
        let button = app.buttons.matching(identifier: "readrLayout_\(name)").element
        let panel = unique("readerSettingsPanel")
        for _ in 0..<5 {
            if button.exists && button.isHittable { break }
            panel.swipeUp()
        }
        XCTAssertTrue(button.waitForHittable(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "readrLayout_\(name)").count, 1)
        return button
    }

    private func chooseLayout(_ name: String) async {
        await openAppearance()
        let panel = unique("readerSettingsPanel")
        scrollToLayout(name).tap()
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
    }

    private func assertColumns(_ count: Int) async throws -> XCUIElement {
        let first = app.textViews.matching(identifier: "nativeTextPagedColumn0").element
        let second = app.textViews.matching(identifier: "nativeTextPagedColumn1").element
        let ready = await readrWaitUntil(timeout: 15) {
            first.exists && first.isHittable && self.renderedText(first).count > 40
                && (count == 2 ? second.exists && second.isHittable && self.renderedText(second).count > 40
                    : !second.exists || !second.isHittable)
        }
        XCTAssertTrue(ready, "The actual mounted TextKit columns must match the available window")
        XCTAssertEqual(app.textViews.matching(identifier: "nativeTextPagedColumn0").count, 1)
        if count == 2 {
            XCTAssertEqual(app.textViews.matching(identifier: "nativeTextPagedColumn1").count, 1)
            XCTAssertNotEqual(renderedText(first), renderedText(second), "Two columns must contain different source pages")
            XCTAssertLessThanOrEqual(first.frame.maxX, second.frame.minX + 1)
        }
        return first
    }

    private func renderedText(_ element: XCUIElement) -> String {
        guard element.exists else { return "" }
        return element.value as? String ?? element.label
    }

    private func visibleText() -> String {
        // One page has no second column.
        ["nativeTextPagedColumn0", "nativeTextPagedColumn1"].map { app.textViews[$0] }
            .filter(\.exists).map(renderedText).joined()
    }

    private func excerpt(_ element: XCUIElement) throws -> String {
        let text = renderedText(element).trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertGreaterThan(text.count, 60)
        return String(text.prefix(60))
    }

    private func resizeToNarrow(from wide: CGRect) async throws {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let handles = springboard.otherElements.matching(identifier: "resize-grabber")
        XCTAssertTrue(handles.element.waitForHittable(timeout: 8))
        XCTAssertEqual(handles.count, 1)
        // The label also names the app, which may be renamed.
        XCTAssertTrue(handles.element.label.hasPrefix("Resize "), handles.element.label)
        let origin = app.windows.element(boundBy: 0).coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: wide.width - 10, dy: wide.height - 10))
            .press(forDuration: 0.2, thenDragTo: origin.withOffset(CGVector(
                dx: wide.width / 2 + 280 - 10, dy: wide.height - 30)))
        let resized = await readrWaitUntil {
            (500...700).contains(self.app.windows.element(boundBy: 0).frame.width)
        }
        XCTAssertTrue(resized, "Only an actual app-window resize satisfies the narrow gate")
    }

    private func restoreWideFrame(_ wide: CGRect) async throws {
        let frame = app.windows.element(boundBy: 0).frame
        let origin = app.windows.element(boundBy: 0).coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: frame.width - 10, dy: frame.height - 10))
            .press(forDuration: 0.2, thenDragTo: origin.withOffset(CGVector(
                dx: wide.maxX - 10 - frame.minX, dy: wide.maxY - 10 - frame.minY)))
        let resized = await readrWaitUntil { self.app.windows.element(boundBy: 0).frame.width >= 900 }
        XCTAssertTrue(resized)
    }

    private func unique(_ id: String) -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: id)
        XCTAssertTrue(matches.element.waitForExistence(timeout: 15), id)
        XCTAssertEqual(matches.count, 1, id)
        return matches.element
    }

    private func uniqueButton(_ id: String) -> XCUIElement {
        let matches = app.buttons.matching(identifier: id)
        XCTAssertTrue(matches.element.waitForHittable(timeout: 8), id)
        XCTAssertEqual(matches.count, 1, id)
        return matches.element
    }
}
