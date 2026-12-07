import XCTest
import UIKit

/// Real local-file UI traversal. The host must separately validate the cache
/// witness and inspect the attached image crops before accepting cover pixels.
/// This case does not seed metadata, alter preferences, or create custom covers.
@MainActor
final class ReadrLocalCoverInterfaceTests: XCTestCase {
    private var app: XCUIApplication!
    private var frames: [[String: Any]] = []
    private var fingerprint = ""
    private var fixturePath = ""

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        // Match the checked synchronous teardown used by native narration tests.
        // A failed UI assertion must leave the app available without another AX read.
        nonisolated(unsafe) let testCase = self
        try MainActor.assumeIsolated {
            defer { testCase.app = nil }
            if !testCase.frames.isEmpty {
                try testCase.attachEvidence(fixturePath: testCase.fixturePath)
            }
            if (testCase.testRun?.failureCount ?? 0) == 0, let app = testCase.app {
                testCase.readrCapture(app, "local-cover-end")
                app.terminate()
            }
        }
    }

    func testRealPDFCoversAcrossHomeLibraryAndPDFsAfterRelaunch() async throws {
        let environment = ProcessInfo.processInfo.environment
        XCTAssertEqual(environment["READR_LOCAL_COVER_FIXTURE_ISOLATED"], "1",
                       "The host must back up and isolate this library and its cover caches")
        let path = try XCTUnwrap(environment["READR_PDF_FIXTURE_PATH"])
        fixturePath = path
        XCTAssertTrue(path.hasPrefix("/"))
        let url = URL(fileURLWithPath: path)
        XCTAssertEqual(url.lastPathComponent, "readr-text-40-pages.pdf")
        app = launchApp(seed: .keepExisting, colorScheme: .light,
                        extraLaunchArguments: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrShowAllBooks(in: app)
        XCTAssertEqual(libraryBooks.count, 0, "Do not mix the fixture with another library")

        // This is the real importer; the host retains the file's original hash.
        app.open(url)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        readrSelectSidebarDestination("readrSidebarHome", in: app)
        let recent = element("recentlyAddedRail")
        // The original closed AX tree places this ID on an Other wrapper.
        let cards = recent.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH 'recentCard_'"))
        let imported = await readrWaitUntil(timeout: 30) { cards.count == 1 }
        if !imported { try captureImportQueryMismatch(rail: recent) }
        XCTAssertTrue(imported, "Exactly one real PDF must reach Recently Added")
        fingerprint = String(cards.element.identifier.dropFirst("recentCard_".count))
        XCTAssertEqual(fingerprint,
                       "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793",
                       "The importer must retain the exact canonical identity of the real fixture")
        let recentCard = homeCard(prefix: "recentCard_", shelf: "recentlyAddedRail")
        let initial = try captureCard(recentCard, stage: "home-recent-first-visible")
        try await assertStableFrame(recentCard, expected: initial)
        _ = try captureCard(recentCard, stage: "home-recent-settled")

        try await openAndReturn(recentCard)
        let continuing = homeCard(prefix: "continueCard_", shelf: "continueReadingRail")
        _ = try captureCard(continuing, stage: "home-continue-after-real-open")
        let recentAfterOpen = homeCard(prefix: "recentCard_", shelf: "recentlyAddedRail")
        _ = try captureCard(recentAfterOpen, stage: "home-recent-after-real-open")

        try await captureLibrary(destination: "readrSidebarLibrary", title: "All Books",
                                 stage: "all-books")
        try await captureLibrary(destination: "readrSidebarPDFs", title: "PDFs",
                                 stage: "pdfs")

        app.terminate()
        app.launch()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrSelectSidebarDestination("readrSidebarHome", in: app)
        let reopenedRecent = homeCard(prefix: "recentCard_", shelf: "recentlyAddedRail")
        _ = try captureCard(reopenedRecent, stage: "relaunch-home-recent")
        let reopenedContinue = homeCard(prefix: "continueCard_", shelf: "continueReadingRail")
        _ = try captureCard(reopenedContinue, stage: "relaunch-home-continue")
        try await openAndReturn(reopenedContinue)
        try await captureLibrary(destination: "readrSidebarLibrary", title: "All Books",
                                 stage: "relaunch-all-books")
        try await captureLibrary(destination: "readrSidebarPDFs", title: "PDFs",
                                 stage: "relaunch-pdfs")
    }

    private func captureImportQueryMismatch(rail: XCUIElement) throws {
        // Diagnostics only: retain strict semantic ID counts and the original Button comparison.
        readrCapture(app, "local-cover-import-query-mismatch")
        let predicate = NSPredicate(format: "identifier BEGINSWITH 'recentCard_'")
        let globalAny = app.descendants(matching: .any).matching(predicate)
        let scopedAny = rail.descendants(matching: .any).matching(predicate)
        let globalButtons = app.buttons.matching(predicate)
        let scopedButtons = rail.buttons.matching(predicate)
        let matches = globalAny.allElementsBoundByIndex.prefix(12).map { item -> [String: Any] in
            ["identifier": item.identifier, "element_type": Int(item.elementType.rawValue),
             "label": item.label, "value": String(describing: item.value),
             "hittable": item.isHittable, "frame_points": rect(item.frame)]
        }
        let evidence: [String: Any] = [
            "captured_at": Date().ISO8601Format(),
            "failed_predicate": "recentlyAddedRail.descendants(.any)(recentCard_*).count == 1",
            "original_r2_predicate": "recentlyAddedRail.buttons(recentCard_*).count == 1",
            "rail_type": Int(rail.elementType.rawValue), "rail_frame_points": rect(rail.frame),
            "scoped_button_count": scopedButtons.count, "scoped_any_count": scopedAny.count,
            "global_button_count": globalButtons.count, "global_any_count": globalAny.count,
            "global_recent_matches": matches,
            "expected_canonical_fingerprint":
                "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793",
            "status": "DIAGNOSTIC_ONLY_STRICT_ID_ASSERTION_RETAINED"
        ]
        let json = try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: json, uniformTypeIdentifier: "public.json")
        attachment.name = "local-cover-import-query-mismatch.json"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private var libraryBooks: XCUIElementQuery {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"))
    }

    private func element(_ identifier: String, timeout: TimeInterval = 10) -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: identifier)
        XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: timeout), identifier)
        XCTAssertEqual(matches.count, 1, "One actual component: " + identifier)
        return matches.firstMatch
    }

    private func homeCard(prefix: String, shelf: String) -> XCUIElement {
        let home = element("readrHomeView")
        let rail = element(shelf)
        // Keep exact identity and uniqueness without assuming a native AX host type.
        let matches = rail.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@", prefix + fingerprint))
        XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(matches.count, 1, "Keep the exact imported identity on each shelf")
        let card = matches.firstMatch
        for _ in 0..<6 {
            if card.isHittable && home.frame.contains(card.frame) { break }
            if prefix == "continueCard_" { home.swipeDown() } else { home.swipeUp() }
        }
        XCTAssertTrue(card.waitForHittable(timeout: 5))
        XCTAssertTrue(home.frame.contains(card.frame), "Capture the entire visible card")
        return card
    }

    private func openAndReturn(_ card: XCUIElement) async throws {
        card.tap()
        readrRevealChrome(in: app)
        let ready = await readrWaitUntil(timeout: 30) {
            self.app.staticTexts["pdfPageIndicator"].exists
                || self.app.staticTexts["pdfReadingPageLabel"].exists
        }
        XCTAssertTrue(ready, "The actual PDF must expose its native or reading-view page count")
        let label = app.staticTexts["pdfPageIndicator"].exists
            ? app.staticTexts["pdfPageIndicator"] : app.staticTexts["pdfReadingPageLabel"]
        XCTAssertTrue(label.label.hasSuffix("40"), "The exact real fixture has 40 pages")
        let loading = app.descendants(matching: .any).matching(identifier: "pdfReaderLoading").firstMatch
        XCTAssertTrue(loading.waitForDisappearance(timeout: 30))
        for identifier in ["pdfReaderError", "pdfPasswordField",
                           "fingerprintErrorView", "unsupportedFormatView"] {
            XCTAssertFalse(app.descendants(matching: .any).matching(identifier: identifier).firstMatch.exists)
        }
        readrCapture(app, "local-cover-real-pdf-open")
        readrTap("readerBackButton", in: app)
        XCTAssertTrue(element("readrHomeView").waitForExistence(timeout: 10))
    }

    private func captureLibrary(destination: String, title: String, stage: String) async throws {
        readrSelectSidebarDestination(destination, in: app)
        XCTAssertEqual(element("readrLibraryTitle").label, title)
        XCTAssertTrue(libraryBooks.firstMatch.waitForHittable(timeout: 15))
        XCTAssertEqual(libraryBooks.count, 1, "Only the imported real PDF belongs to this fixture")
        if !app.buttons["bookCard_" + fingerprint].exists {
            readrTapLibraryAction("viewModeToggle", in: app)
        }
        let grid = app.buttons.matching(identifier: "bookCard_" + fingerprint)
        XCTAssertTrue(grid.firstMatch.waitForHittable(timeout: 10))
        XCTAssertEqual(grid.count, 1)
        let gridFrame = grid.firstMatch.frame
        try await assertStableFrame(grid.firstMatch, expected: gridFrame)
        _ = try captureCard(grid.firstMatch, stage: stage + "-grid")
        readrTapLibraryAction("viewModeToggle", in: app)
        let list = app.buttons.matching(identifier: "bookRow_" + fingerprint)
        XCTAssertTrue(list.firstMatch.waitForHittable(timeout: 10))
        XCTAssertEqual(list.count, 1)
        let listFrame = list.firstMatch.frame
        try await assertStableFrame(list.firstMatch, expected: listFrame)
        _ = try captureCard(list.firstMatch, stage: stage + "-list")
    }

    private func assertStableFrame(_ card: XCUIElement, expected: CGRect) async throws {
        // This observes layout stability. It does not infer image completion.
        for _ in 0..<8 {
            try await Task.sleep(for: .milliseconds(250))
            let actual = card.frame
            XCTAssertEqual(actual.minX, expected.minX, accuracy: 1)
            XCTAssertEqual(actual.minY, expected.minY, accuracy: 1)
            XCTAssertEqual(actual.width, expected.width, accuracy: 1)
            XCTAssertEqual(actual.height, expected.height, accuracy: 1)
        }
    }

    private func captureCard(_ card: XCUIElement, stage: String) throws -> CGRect {
        XCTAssertTrue(card.waitForHittable(timeout: 10))
        let frame = card.frame
        XCTAssertFalse(frame.isEmpty)
        let window = app.windows.firstMatch.frame
        XCTAssertTrue(window.contains(frame), "Do not crop a clipped or offscreen card")
        let screenshot = XCUIScreen.main.screenshot()
        let screenBitmap = try XCTUnwrap(screenshot.image.cgImage)
        // XCUI performs the native element crop using the real display scale.
        // UIImage.size is not assumed to use the same coordinates as AX frames.
        let cardScreenshot = card.screenshot()
        let cardBitmap = try XCTUnwrap(cardScreenshot.image.cgImage)
        XCTAssertGreaterThan(cardBitmap.width, 0)
        XCTAssertGreaterThan(cardBitmap.height, 0)
        let frameAfterCapture = card.frame
        XCTAssertEqual(frameAfterCapture.minX, frame.minX, accuracy: 1)
        XCTAssertEqual(frameAfterCapture.minY, frame.minY, accuracy: 1)
        XCTAssertEqual(frameAfterCapture.width, frame.width, accuracy: 1)
        XCTAssertEqual(frameAfterCapture.height, frame.height, accuracy: 1)
        let full = XCTAttachment(screenshot: screenshot)
        full.name = stage + "-full"
        full.lifetime = .keepAlways
        add(full)
        let crop = XCTAttachment(screenshot: cardScreenshot)
        crop.name = stage + "-exact-card-crop"
        crop.lifetime = .keepAlways
        add(crop)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = stage + "-accessibility"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        frames.append(["stage": stage, "identifier": card.identifier,
                       "fingerprint": fingerprint, "frame_points": rect(frame),
                       "frame_after_capture_points": rect(frameAfterCapture),
                       "window_frame_points": rect(window),
                       "native_card_crop_pixels": [cardBitmap.width, cardBitmap.height],
                       "full_screen_pixels": [screenBitmap.width, screenBitmap.height],
                       "crop_method": "XCUIElement.screenshot"])
        return frame
    }

    private func rect(_ value: CGRect) -> [String: Double] {
        ["x": Double(value.minX), "y": Double(value.minY),
         "width": Double(value.width), "height": Double(value.height)]
    }

    private func attachEvidence(fixturePath: String) throws {
        let data: [String: Any] = [
            "fixture_path": fixturePath,
            "expected_fixture_sha256": "13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3",
            "fingerprint": fingerprint,
            "ui_scope": "Real import, open/Back, identity, frame stability and captured pixels",
            "cover_pixel_acceptance": "PENDING_HOST_CACHE_WITNESS_AND_VISUAL_REVIEW",
            "manual_cover_picker": "NOT_EXERCISED",
            "frames": frames
        ]
        let json = try JSONSerialization.data(withJSONObject: data, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: json, uniformTypeIdentifier: "public.json")
        attachment.name = "local-cover-frame-and-identity-evidence.json"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
