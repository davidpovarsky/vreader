import XCTest

/// The reader's AI button over a Hebrew TXT book, on iPhone (sheet) and iPad (inspector column).
/// The QA tour of 2026-12-21 found no panel on either, a blank page and the library's tab bar
/// over the iPhone reader. Runs on whichever device the scheme picks.
@MainActor
final class ReaderAIEntryInterfaceTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() async throws {
        if let app {
            readrCapture(app, "reader-ai-entry-end")
            app.terminate()
        }
        app = nil
    }

    func testAIButtonOpensThePanelOverAHebrewTXTBook() async throws {
        try await openHebrewTXT()
        try await openAIAndAssertPanel(evidence: "reader-ai-entry-direct")
    }

    /// The tour's order: the in-book search was opened and cancelled just before.
    func testAIButtonOpensThePanelAfterSearchWasCancelled() async throws {
        try await openHebrewTXT()
        readrRevealChrome(in: app)
        app.buttons["readerSearchButton"].tap()
        let cancel = readrSearchCloseButton(in: app)
        XCTAssertTrue(cancel.waitForHittable(timeout: 8))
        cancel.tap()
        XCTAssertTrue(cancel.waitForDisappearance(timeout: 8))
        try await openAIAndAssertPanel(evidence: "reader-ai-entry-after-search")
    }

    // MARK: - Steps

    private func openHebrewTXT() async throws {
        app = readrLaunch(seed: .empty, hebrew: true)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        app.open(try XCTUnwrap(URL(string: "vreader-debug://seed?fixture=bloom-sample")))
        readrOpenBook(in: app)
        XCTAssertTrue(page.waitForExistence(timeout: 25), "The TXT page must be on screen")
        await assertRootTabBarHidden("after opening the book")
    }

    private func openAIAndAssertPanel(evidence: String) async throws {
        readrRevealChrome(in: app)
        let ai = app.buttons["readerAIButton"]
        XCTAssertTrue(ai.waitForHittable(timeout: 8))
        let pageBefore = page.value as? String
        ai.tap()
        let panel = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN %@",
            ["hanlin-native-sheet", "hanlin-native-inspector"])).firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "The AI panel must open: a sheet on iPhone, a column on iPad")
        // Longer than every presentation animation and the presenter's own 350 ms recovery.
        let stays = await readrWaitUntil(timeout: 2) { !panel.exists }
        XCTAssertFalse(stays, "The AI panel must stay open")
        readrCapture(app, evidence)
        await assertRootTabBarHidden("with the AI panel open")
        XCTAssertTrue(page.exists, "The book's page must stay")
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertTrue(app.navigationBars.staticTexts["bloom-sample"].exists,
                          "The book's bar must keep its own title beside the panel")
        }
        XCTAssertEqual(page.value as? String, pageBefore, "Opening the AI panel must not reload the page")
        // On iPad Hanlin's own button moves the same chat between the column and a sheet.
        let move = app.buttons["hanlin-presentation-switch"]
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertTrue(move.waitForHittable(timeout: 5))
            move.tap()
            XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "hanlin-native-sheet").firstMatch
                .waitForExistence(timeout: 8))
            readrCapture(app, evidence + "-moved")
        }
        let close = app.buttons["hanlin-presentation-close"].firstMatch
        XCTAssertTrue(close.waitForHittable(timeout: 5))
        close.tap()
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
        XCTAssertTrue(page.exists, "Closing the AI panel must leave the book open")
        readrRevealChrome(in: app)
        XCTAssertTrue(ai.waitForHittable(timeout: 8))
        ai.tap()
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "The AI panel must open again")
        // The host retries for two seconds before it reports a chat that never finished closing.
        XCTAssertFalse(app.buttons["navonRetryButton"].firstMatch.waitForExistence(timeout: 4),
                       "The chat must open again, not an error")
    }

    private var page: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "txtReaderContainer").firstMatch
    }

    private func assertRootTabBarHidden(_ moment: String, file: StaticString = #filePath, line: UInt = #line) async {
        // The bar leaves with the opening animation, which the page can precede on a busy machine.
        let hidden = await readrWaitUntil(timeout: 4) {
            ["explore", "bookshelf", "library", "settings", "search"].allSatisfy { tab in
                let button = self.app.buttons["yueduRootTab_" + tab]
                return !(button.exists && button.isHittable)
            }
        }
        XCTAssertTrue(hidden, "The library's tab bar must stay hidden \(moment)", file: file, line: line)
    }
}
