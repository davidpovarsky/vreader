import CryptoKit
import Foundation
import XCTest

/// Actual Hebrew source, imported through the public file-URL route. The UI is
/// English so two-page direction cannot pass by merely mirroring the app locale.
/// The native owner stages the exact committed fixture in an isolated container.
@MainActor
final class ReadrHebrewFacingInterfaceTests: XCTestCase {
    private var app: XCUIApplication!
    private var source = ""
    private let fixtureSHA256 = "c3de7378754d7e1befeb53af647dee1d5db435cb7f869b953a275b7dee2837f4"
    private let fixtureBytes = 56_675

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        // On the XCTest thread: an async main-actor teardown stalls after a failed check.
        nonisolated(unsafe) let testCase = self
        MainActor.assumeIsolated {
            if let app = testCase.app, app.state == .runningForeground {
                testCase.readrCapture(app, "hebrew-facing-lifecycle-end")
                app.terminate()
            }
            testCase.app = nil
        }
    }

    func testHebrewSourceUsesRightFirstFacingPagesAndPreservesPassageOnRealResize() async throws {
        let fixture = try verifiedFixtureURL()
        app = readrLaunchIsolatedFixtureApp()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrShowAllBooks(in: app)
        XCTAssertTrue(app.otherElements["emptyLibraryState"].waitForExistence(timeout: 10))
        XCTAssertEqual(bookRows.count, 0, "Use a fresh isolated library, never an existing user's books")

        // Staging may relaunch the app. Every retained-reader assertion below
        // starts after the importer has created the actual persistent record.
        app.open(fixture)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        readrShowAllBooks(in: app)
        let imported = await readrWaitUntil(timeout: 30) {
            self.bookRows.count == 1 && self.bookRows.element.isHittable
        }
        XCTAssertTrue(imported, "The real TXT importer must create exactly one book")
        let canonical = "txt:\(fixtureSHA256):\(fixtureBytes)"
        let identifier = bookRows.element.identifier
        XCTAssertTrue(identifier == "bookCard_\(canonical)" || identifier == "bookRow_\(canonical)",
                      "The imported book must identify the exact verified UTF-8 bytes")
        readrCapture(app, "hebrew-real-file-url-import")

        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = await readrWaitUntil {
            let frame = self.app.windows.element(boundBy: 0).frame
            return frame.width >= 900 && frame.width > frame.height
        }
        XCTAssertTrue(landscape, "Run on the native resizable wide iPad destination")
        let wideFrame = app.windows.element(boundBy: 0).frame
        bookRows.element.tap()
        readrRevealChrome(in: app)
        await chooseFacingLayout()
        let initial = try await facingSpread(label: "hebrew-wide-initial")

        // RTL content maps a physical LEFT edge tap to logical forward. Source
        // ranges prove actual progression, not only a change in visible text.
        tapEdge(x: 0.04)
        let advanced = await readrWaitUntil { self.renderedText(self.column(0)) != initial.first }
        XCTAssertTrue(advanced, "The left edge must advance an RTL spread")
        let next = try await facingSpread(label: "hebrew-left-edge-logical-forward")
        XCTAssertGreaterThanOrEqual(next.firstRange.location, NSMaxRange(initial.secondRange),
                                    "Forward must continue after both previously displayed source pages")

        tapEdge(x: 0.96)
        let reversed = await readrWaitUntil {
            self.renderedText(self.column(0)) == initial.first
                && self.renderedText(self.column(1)) == initial.second
        }
        XCTAssertTrue(reversed, "The right edge must restore both exact previous Hebrew pages")
        _ = try await facingSpread(label: "hebrew-right-edge-logical-back")

        // Public XCUIAutomation key delivery exercises the real responder and
        // UIKeyCommand route. Reuse the edge-proven source pages so an arrow
        // cannot pass by moving a caret or merely changing the page label.
        XCTAssertFalse(app.keyboards.element.exists)
        XCTAssertFalse(app.descendants(matching: .any)
            .matching(identifier: "selectionPopover").element.exists)
        app.typeKey(XCUIKeyboardKey.leftArrow.rawValue, modifierFlags: [])
        let keyForward = await readrWaitUntil {
            self.renderedText(self.column(0)) == next.first
                && self.renderedText(self.column(1)) == next.second
        }
        XCTAssertTrue(keyForward, "Public left-arrow key input must advance to the exact next RTL spread")
        _ = try await facingSpread(label: "hebrew-keyboard-left-logical-forward")

        app.typeKey(XCUIKeyboardKey.rightArrow.rawValue, modifierFlags: [])
        let keyBack = await readrWaitUntil {
            self.renderedText(self.column(0)) == initial.first
                && self.renderedText(self.column(1)) == initial.second
        }
        XCTAssertTrue(keyBack, "Public right-arrow key input must restore both exact previous Hebrew pages")
        _ = try await facingSpread(label: "hebrew-keyboard-right-logical-back")

        tapEdge(x: 0.04)
        let returned = await readrWaitUntil {
            self.renderedText(self.column(0)) == next.first
                && self.renderedText(self.column(1)) == next.second
        }
        XCTAssertTrue(returned, "A second forward action must restore the exact next spread")
        let anchor = String(next.first.prefix(400))
        _ = try uniqueSourceRange(anchor)

        try await resizeToNarrow(from: wideFrame)
        let narrow = await readrWaitUntil(timeout: 15) {
            self.column(0).exists && self.column(0).isHittable
                && (!self.column(1).exists || !self.column(1).isHittable)
                // The passage may run on to the next page, so its start is what must be here.
                && NSLocationInRange(next.firstRange.location, (self.source as NSString)
                    .range(of: self.renderedText(self.column(0)), options: .literal))
        }
        XCTAssertTrue(narrow, "The real narrow window must retain the unique current Hebrew passage")
        let title = app.staticTexts["txtChapterTitleOverlay"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let firstLine = column(0).textViews.firstMatch
        XCTAssertTrue(firstLine.exists)
        XCTAssertGreaterThanOrEqual(firstLine.frame.minY, title.frame.maxY - 1,
                                    "The chapter's title must not cover the page's first line")
        XCTAssertEqual(app.textViews.matching(identifier: "nativeTextPagedColumn0").count, 1)
        _ = try uniqueSourceRange(renderedText(column(0)))
        readrCapture(app, "hebrew-narrow-single-column-retains-passage")

        await restoreWideFrame(wideFrame)
        let retained = await readrWaitUntil(timeout: 15) {
            self.column(0).isHittable && self.column(1).isHittable
                && (self.renderedText(self.column(0)) + self.renderedText(self.column(1))).contains(anchor)
        }
        XCTAssertTrue(retained, "Restored pagination must finish with the captured Hebrew passage")
        let restored = try await facingSpread(label: "hebrew-wide-rtl-restored")
        XCTAssertTrue((restored.first + restored.second).contains(anchor),
                      "Restoring the real width must keep the same passage and facing preference")
    }

    private func verifiedFixtureURL() throws -> URL {
        let environment = ProcessInfo.processInfo.environment
        XCTAssertEqual(environment["READR_UI_FIXTURE_ISOLATED"], "1")
        let path = try XCTUnwrap(environment["READR_HEBREW_TXT_FIXTURE_PATH"],
                                "Stage scripts/fixtures/readr-hebrew-facing.txt and pass its absolute path")
        XCTAssertTrue(path.hasPrefix("/"))
        let url = URL(fileURLWithPath: path)
        XCTAssertEqual(url.pathExtension.lowercased(), "txt")
        let data = try Data(contentsOf: url)
        let actualSHA = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(data.count, fixtureBytes)
        XCTAssertEqual(actualSHA, fixtureSHA256)
        source = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(source.hasPrefix("שבילי קריאה בעברית\n"))
        let receipt = XCTAttachment(string: "fixture=readr-hebrew-facing.txt\nsha256=\(actualSHA)\nbytes=\(data.count)\n")
        receipt.name = "hebrew-facing-verified-source"
        receipt.lifetime = .keepAlways
        add(receipt)
        return url
    }

    private var bookRows: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format:
            "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"))
    }

    private func column(_ index: Int) -> XCUIElement {
        app.textViews.matching(identifier: "nativeTextPagedColumn\(index)").element
    }

    private func renderedText(_ element: XCUIElement) -> String {
        guard element.exists else { return "" }
        return (element.value as? String ?? element.label).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func chooseFacingLayout() async {
        readrFixtureButton("readerDisplayButton", in: app).tap()
        let panel = readrPresentationPanel("readerSettingsPanel", in: app)
        let choice = app.buttons.matching(identifier: "readrLayout_twoPages").element
        for _ in 0..<5 {
            if choice.exists && choice.isHittable { break }
            panel.swipeUp()
        }
        XCTAssertTrue(choice.waitForHittable(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "readrLayout_twoPages").count, 1)
        choice.tap()
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
    }

    private struct Spread {
        let first: String
        let second: String
        let firstRange: NSRange
        let secondRange: NSRange
    }

    private func facingSpread(label: String) async throws -> Spread {
        let first = column(0), second = column(1)
        let ready = await readrWaitUntil(timeout: 15) {
            first.exists && first.isHittable && second.exists && second.isHittable
                && self.renderedText(first).count > 80 && self.renderedText(second).count > 80
        }
        XCTAssertTrue(ready, "Both actual Hebrew source columns must be mounted")
        for index in 0...1 {
            XCTAssertEqual(app.textViews.matching(identifier: "nativeTextPagedColumn\(index)").count, 1)
        }
        readrAssertInsideWindow(first, app: app)
        readrAssertInsideWindow(second, app: app)
        XCTAssertLessThanOrEqual(second.frame.maxX, first.frame.minX + 1,
                                 "Logical Hebrew page zero must be physically RIGHT of page one")
        XCTAssertEqual(first.frame.width, second.frame.width, accuracy: 1)
        let firstText = renderedText(first), secondText = renderedText(second)
        XCTAssertNotEqual(firstText, secondText, "The columns must show distinct real source pages")
        let firstRange = try uniqueSourceRange(firstText)
        let secondRange = try uniqueSourceRange(secondText)
        XCTAssertLessThan(firstRange.location, secondRange.location)
        XCTAssertLessThanOrEqual(NSMaxRange(firstRange), secondRange.location)
        let evidence = XCTAttachment(string:
            "firstUTF16=\(firstRange)\nfirstFrame=\(first.frame)\n"
                + "secondUTF16=\(secondRange)\nsecondFrame=\(second.frame)\n")
        evidence.name = label + "-source-and-geometry"
        evidence.lifetime = .keepAlways
        add(evidence)
        readrCapture(app, label)
        return Spread(first: firstText, second: secondText, firstRange: firstRange, secondRange: secondRange)
    }

    private func uniqueSourceRange(_ text: String) throws -> NSRange {
        XCTAssertFalse(text.isEmpty)
        let original = source as NSString
        let first = original.range(of: text, options: .literal)
        guard first.location != NSNotFound else {
            XCTFail("Visible Hebrew text must be an exact substring of the imported UTF-8 fixture")
            throw SourceError.notFound
        }
        let afterStart = first.location + 1
        let repeated = original.range(of: text, options: .literal,
            range: NSRange(location: afterStart, length: original.length - afterStart))
        XCTAssertEqual(repeated.location, NSNotFound, "The passage witness must be unique in the source")
        return first
    }

    private enum SourceError: Error { case notFound }

    private func tapEdge(x: CGFloat) {
        readrFixtureElement("nativeTextPagedView", in: app)
            .coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)).tap()
    }

    private func resizeToNarrow(from wide: CGRect) async throws {
        // Same public XCTest drag and observed app-window coordinate basis as
        // ReadrFacingPageInterfaceTests; no simulated size-class injection.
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
        let narrowed = await readrWaitUntil {
            (500...700).contains(self.app.windows.element(boundBy: 0).frame.width)
        }
        XCTAssertTrue(narrowed, "Only an actual app-window resize satisfies the RTL fallback gate")
    }

    private func restoreWideFrame(_ wide: CGRect) async {
        let frame = app.windows.element(boundBy: 0).frame
        let origin = app.windows.element(boundBy: 0).coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: frame.width - 10, dy: frame.height - 10))
            .press(forDuration: 0.2, thenDragTo: origin.withOffset(CGVector(
                dx: wide.maxX - 10 - frame.minX, dy: wide.maxY - 10 - frame.minY)))
        let widened = await readrWaitUntil { self.app.windows.element(boundBy: 0).frame.width >= 900 }
        XCTAssertTrue(widened)
    }
}
