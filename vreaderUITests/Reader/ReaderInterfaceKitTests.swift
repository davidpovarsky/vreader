// The Yuedu reading interface: its bars, its panels, and the choice between the two interfaces.

import XCTest

@MainActor
final class ReaderInterfaceKitTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws { app = nil }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func openBook(kit: String?) {
        app = LaunchHelper.launchApp(seed: .epubFixture,
            extraLaunchArguments: kit.map { ["-readerInterfaceKit", $0] } ?? [])
        showLibrary(in: app)
        let book = app.buttons.matching(NSPredicate(format:
            "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'")).firstMatch
        for _ in 0..<3 where !app.buttons[AccessibilityID.readerBackButton].exists {
            XCTAssertTrue(book.waitForExistence(timeout: 20))
            book.tap()
            if app.buttons[AccessibilityID.readerBackButton].waitForExistence(timeout: 20) { break }
        }
        XCTAssertTrue(app.buttons[AccessibilityID.readerBackButton].exists)
    }

    private func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(id)
        XCTAssertTrue(target.waitForHittable(timeout: 10), "\(id) cannot be tapped", file: file, line: line)
        target.tap()
    }

    func testYueduBarsReplaceTheOthers() {
        openBook(kit: "yuedu")
        for id in ["yueduReaderToolContents", "yueduReaderToolDark", "yueduReaderToolTheme", "yueduReaderToolMore",
                   "yueduReaderCover", "yueduReaderProgressSlider"] {
            XCTAssertTrue(element(id).waitForExistence(timeout: 10), id)
        }
        XCTAssertFalse(element("readrReaderProgressFooter").exists)
        XCTAssertFalse(app.buttons[AccessibilityID.readerContentsButton].exists)
    }

    func testYueduPanelsOpenAndClose() {
        openBook(kit: "yuedu")
        tap("yueduReaderToolContents")
        XCTAssertTrue(element("yueduContentsRow").waitForExistence(timeout: 10))
        tap("yueduContentsDone")

        tap("yueduReaderToolTheme")
        XCTAssertTrue(element("yueduReaderFontSize").waitForExistence(timeout: 10))
        tap("yueduReaderCustomize")
        // The full settings follow only after the small panel has gone.
        XCTAssertTrue(element("readerSettingsPanel").waitForExistence(timeout: 10))
        app.swipeDown(velocity: .fast)
    }

    func testBookmarkFromMoreAppearsInItsList() {
        openBook(kit: "yuedu")
        tap("yueduReaderToolMore")
        tap("yueduReaderMoreToggleBookmark")
        tap("yueduReaderToolMore")
        tap("yueduReaderMoreBookmarks")
        XCTAssertTrue(element("yueduMarkCard").waitForExistence(timeout: 10))
        tap("yueduMarksEdit")
        XCTAssertTrue(element("yueduMarksDeleteSelected").waitForExistence(timeout: 5))
        tap("yueduMarksEdit")
        tap("yueduMarksDone")
        XCTAssertTrue(element("yueduReaderToolMore").waitForHittable(timeout: 10))
    }

    func testDraggingTheSliderMovesThroughTheBook() {
        openBook(kit: "yuedu")
        let slider = element("yueduReaderProgressSlider"), caption = element("yueduReaderProgressCaption")
        XCTAssertTrue(slider.waitForHittable(timeout: 10))
        let before = caption.label
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        let moved = expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: caption)
        wait(for: [moved], timeout: 10)
    }

    func testBookCardOpensSearchAfterItCloses() {
        openBook(kit: "yuedu")
        tap("yueduReaderCover")
        tap("yueduBookCard_search")
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
    }

    func testChoosingTheInterfaceInsideTheReader() {
        openBook(kit: nil)
        XCTAssertFalse(element("yueduReaderBottomBar").exists, "Asufot's own interface is the default")
        tap(AccessibilityID.readerSettingsButton)
        let picker = element("readerInterfaceKitPicker")
        for _ in 0..<5 where !picker.isHittable { element("readerSettingsPanel").swipeUp() }
        tap("readerInterfaceKitPicker")
        app.buttons["Yuedu"].firstMatch.tap()
        XCTAssertTrue(element("yueduReaderToolTheme").waitForHittable(timeout: 15))
    }
}
