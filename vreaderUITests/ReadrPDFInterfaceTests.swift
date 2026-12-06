import XCTest

/// The native runner imports exactly one real PDF (at least 12 pages) through
/// the existing importer before running this gate. No metadata-only seed or
/// second PDF renderer is substituted for the live PDFKit reading surface.
@MainActor
final class ReadrPDFInterfaceTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() async throws {
        // Preserve the failed app for the runner's screenshot/diagnostic pass.
        // A failed AX request can itself stall a second teardown snapshot.
        if (testRun?.failureCount ?? 0) == 0, let app {
            readrCapture(app, "pdf-lifecycle-end")
            app.terminate()
        }
        app = nil
    }

    func testPreimportedPDFThumbnailProgressAndReopenLifecycle() async throws {
        app = launchPDFApp()
        await importFixtureIfRequested()
        let bookID = try openOnlyPDF()
        let indicator = unique("pdfPageIndicator")
        let totalPages = try pageNumbers(indicator.label).total
        XCTAssertGreaterThanOrEqual(totalPages, 12, "Stage the real multi-page PDF fixture")

        // Normalize preferences by using the controls themselves. Launch-domain
        // defaults would mask the persistent values that this test must verify.
        await setThumbnails(visible: false)
        await setProgress(visible: true)
        let scrubber = unique("readingProgressScrubber")
        XCTAssertTrue(scrubber.waitForHittable(timeout: 5))
        scrubber.coordinate(withNormalizedOffset: CGVector(dx: 0.001, dy: 0.5)).tap()
        await assertPageLabel("Page 1 of \(totalPages)")
        readrCapture(app, "pdf-progress-seek-first-page")
        await setProgress(visible: false)

        await setThumbnails(visible: true)
        let strip = unique("pdfThumbnailStrip")
        XCTAssertEqual(strip.frame.height, 116, accuracy: 1,
                       "Readr's native horizontal strip retains its 116pt height")
        XCTAssertGreaterThan(strip.frame.width, 200)
        XCTAssertLessThanOrEqual(indicator.frame.maxY, strip.frame.minY + 1,
                                 "The floating page label must remain above the thumbnail strip")
        readrCapture(app, "pdf-native-thumbnails-first-page")

        // PDFKit owns the thumbnail children and their accessibility labels.
        // Its horizontal page canvas has no app-owned cell identifiers. Tap a
        // visible position in that real canvas and require an actual page jump.
        strip.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)).tap()
        let navigated = await readrWaitUntil(timeout: 10) {
            indicator.label != "Page 1 of \(totalPages)"
        }
        XCTAssertTrue(navigated, "Tapping the native thumbnail strip must navigate the PDF")
        let selectedPage = try pageNumbers(indicator.label)
        XCTAssertGreaterThan(selectedPage.current, 1)
        XCTAssertLessThanOrEqual(selectedPage.current, totalPages)
        XCTAssertEqual(selectedPage.total, totalPages)
        let selectedLabel = indicator.label
        readrCapture(app, "pdf-native-thumbnail-selected-page")

        // Exercise a real pinch before unmounting/remounting the strip. The
        // companion PDFKit integration test also checks exact scaleFactor and
        // PDFView/PDFDocument identity, which XCUITest does not expose.
        let content = unique("pdfReaderContainer")
        XCTAssertTrue(content.waitForHittable(timeout: 5))
        content.pinch(withScale: 1.5, velocity: 1)
        await assertPageLabel(selectedLabel)
        readrCapture(app, "pdf-pinched-with-thumbnails")
        await setThumbnails(visible: false)
        await assertPageLabel(selectedLabel)
        readrCapture(app, "pdf-pinched-thumbnails-collapsed")
        await setThumbnails(visible: true)
        await assertPageLabel(selectedLabel)
        await setProgress(visible: true)
        await assertPageLabel(selectedLabel)
        readrCapture(app, "pdf-page-and-progress-before-reopen")

        uniqueButton("readerBackButton").tap()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons.matching(identifier: bookID).element.waitForHittable(timeout: 10))
        app.terminate()

        // A process relaunch tests the persisted toggles and real PDF locator,
        // not only a SwiftUI view's in-memory presentation state.
        app = launchPDFApp()
        XCTAssertEqual(try openOnlyPDF(), bookID)
        await assertPageLabel(selectedLabel)
        XCTAssertEqual(readrThumbnailControlState(uniqueButton("readerPDFThumbnailsButton")), true)
        XCTAssertEqual(unique("pdfThumbnailStrip").frame.height, 116, accuracy: 1)
        _ = unique("readrReaderProgressFooter")
        _ = unique("readingProgressScrubber")
        readrCapture(app, "pdf-page-and-preferences-after-relaunch")

        // Leave the imported fixture available with the compact default chrome.
        await setProgress(visible: false)
        await setThumbnails(visible: false)
        await assertPageLabel(selectedLabel)
    }

    private func launchPDFApp() -> XCUIApplication {
        launchApp(seed: .keepExisting, colorScheme: .light,
                  extraLaunchArguments: ["--disable-kindle-convert",
                                         "-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
    }

    private func importFixtureIfRequested() async {
        guard let path = ProcessInfo.processInfo.environment["READR_PDF_FIXTURE_PATH"] else { return }
        XCTAssertTrue(path.hasPrefix("/"), "The runner must provide an absolute task-owned fixture path")
        let url = URL(fileURLWithPath: path)
        XCTAssertEqual(url.pathExtension.lowercased(), "pdf")
        // This optional initial staging deliberately uses the real file-URL
        // importer. XCUIApplication.open may relaunch; every retained-session
        // assertion starts after this import, and this path never runs again.
        app.open(url)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        readrShowAllBooks(in: app)
        let books = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"
        ))
        let imported = await readrWaitUntil(timeout: 30) { books.count == 1 }
        XCTAssertTrue(imported, "Real file-URL import must create exactly one book in the isolated fixture library")
        readrCapture(app, "pdf-fixture-imported-through-file-url")
    }

    private func openOnlyPDF() throws -> String {
        readrShowAllBooks(in: app)
        let books = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"
        ))
        XCTAssertTrue(books.element.waitForHittable(timeout: 20))
        XCTAssertEqual(books.count, 1, "The isolated runner must import exactly one real PDF")
        let book = books.element
        let identifier = book.identifier
        XCTAssertTrue(identifier.hasPrefix("bookCard_pdf:") || identifier.hasPrefix("bookRow_pdf:"),
                      "The fixture must open the existing PDF host: \(identifier)")
        book.tap()
        unlockFixtureIfRequested()
        _ = unique("pdfPageIndicator", timeout: 30)
        let loading = app.descendants(matching: .any).matching(identifier: "pdfReaderLoading").element
        XCTAssertTrue(loading.waitForDisappearance(timeout: 30),
                      "PDF content must not remain hidden by the loading overlay")
        XCTAssertFalse(loading.exists, "A completed PDF open must not restart loading")
        for id in ["pdfReaderError", "pdfPasswordField", "fingerprintErrorView", "unsupportedFormatView"] {
            XCTAssertFalse(app.descendants(matching: .any).matching(identifier: id).element.exists, id)
        }
        _ = uniqueButton("readerPDFThumbnailsButton")
        return identifier
    }

    private func unlockFixtureIfRequested() {
        guard let password = ProcessInfo.processInfo.environment["READR_PDF_FIXTURE_PASSWORD"] else { return }
        XCTAssertFalse(password.isEmpty, "Use only the synthetic fixture's documented password")
        let fields = app.secureTextFields.matching(identifier: "pdfPasswordField")
        XCTAssertTrue(fields.element.waitForHittable(timeout: 20),
                      "The protected fixture must reach the real PDF password prompt")
        XCTAssertEqual(fields.count, 1)
        let field = fields.element
        field.tap()
        field.typeText(password)
        uniqueButton("pdfPasswordSubmit").tap()
        XCTAssertTrue(field.waitForDisappearance(timeout: 20),
                      "The synthetic password must unlock the same live PDF")
        XCTAssertFalse(app.staticTexts["pdfPasswordError"].exists)
    }

    private func setThumbnails(visible: Bool) async {
        let button = uniqueButton("readerPDFThumbnailsButton")
        XCTAssertNotNil(readrThumbnailControlState(button),
                        "The actual toolbar toggle must expose its state or action")
        if readrThumbnailControlState(button) != visible { button.tap() }
        let changed = await readrWaitUntil {
            readrThumbnailControlState(button) == visible
                && self.app.descendants(matching: .any)
                    .matching(identifier: "pdfThumbnailStrip").count == (visible ? 1 : 0)
        }
        XCTAssertTrue(changed, "The thumbnail control must mount/dismantle the native strip")
    }

    private func setProgress(visible: Bool) async {
        uniqueButton("readerMoreButton").tap()
        let matches = app.switches.matching(identifier: "readerPDFProgressButton")
        XCTAssertTrue(matches.element.waitForHittable(timeout: 8))
        XCTAssertEqual(matches.count, 1, "More exposes one PDF Reading progress toggle")
        let toggle = matches.element
        let expected = visible ? "1" : "0"
        XCTAssertTrue(["0", "1"].contains(toggle.value as? String ?? ""))
        if toggle.value as? String != expected { toggle.tap() }
        let changed = await readrWaitUntil { toggle.value as? String == expected }
        XCTAssertTrue(changed)
        dismissMore()
        let updated = await readrWaitUntil {
            self.app.descendants(matching: .any)
                .matching(identifier: "readrReaderProgressFooter").count == (visible ? 1 : 0)
        }
        XCTAssertTrue(updated, "The original seek/metrics surface must follow the persisted toggle")
    }

    private func dismissMore() {
        let card = unique("readerMorePopover")
        let window = app.windows.element(boundBy: 0)
        let bounds = window.frame
        let frame = card.frame
        XCTAssertTrue(bounds.contains(frame))
        // PDF has no Read aloud row. Dismiss from the observed native card's
        // outside region without depending on another format's optional row.
        let regions = [
            CGRect(x: bounds.minX, y: bounds.minY, width: frame.minX - bounds.minX, height: bounds.height),
            CGRect(x: frame.maxX, y: bounds.minY, width: bounds.maxX - frame.maxX, height: bounds.height),
            CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: frame.minY - bounds.minY),
            CGRect(x: bounds.minX, y: frame.maxY, width: bounds.width, height: bounds.maxY - frame.maxY)
        ].filter { $0.width > 0 && $0.height > 0 }
        let outside = regions.max { $0.width * $0.height < $1.width * $1.height } ?? .zero
        XCTAssertFalse(outside.isEmpty)
        let point = CGPoint(x: outside.midX, y: outside.midY)
        XCTAssertFalse(frame.contains(point))
        window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: point.x - bounds.minX, dy: point.y - bounds.minY)).tap()
        XCTAssertTrue(card.waitForDisappearance(timeout: 5))
    }

    private func assertPageLabel(_ label: String) async {
        let indicator = unique("pdfPageIndicator")
        let restored = await readrWaitUntil(timeout: 15) { indicator.label == label }
        XCTAssertTrue(restored, "PDF page must remain \(label), observed \(indicator.label)")
    }

    private func pageNumbers(_ label: String) throws -> (current: Int, total: Int) {
        let components = label.split(separator: " ")
        XCTAssertEqual(components.count, 4, "The accessible PDF capsule must report Page X of Y")
        let current = try XCTUnwrap(components.count == 4 ? Int(components[1]) : nil)
        let total = try XCTUnwrap(components.count == 4 ? Int(components[3]) : nil)
        return (current, total)
    }

    private func unique(_ id: String, timeout: TimeInterval = 8) -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: id)
        XCTAssertTrue(matches.element.waitForExistence(timeout: timeout), id)
        XCTAssertEqual(matches.count, 1, "One accessible PDF element: \(id)")
        return matches.element
    }

    private func uniqueButton(_ id: String) -> XCUIElement {
        let matches = app.buttons.matching(identifier: id)
        XCTAssertTrue(matches.element.waitForHittable(timeout: 8), id)
        XCTAssertEqual(matches.count, 1, "One reachable PDF action: \(id)")
        return matches.element
    }
}
