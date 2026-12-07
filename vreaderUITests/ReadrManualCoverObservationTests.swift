import XCTest

/// Opens the real PhotosPicker entry and records the resulting UI.
/// Successful execution proves only the route and observation capture.
/// It does not select an asset or qualify manual-cover creation/preservation.
@MainActor
final class ReadrManualCoverObservationTests: XCTestCase {
    private var app: XCUIApplication!
    private var observations: [[String: Any]] = []
    private let fingerprint =
        "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793"

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        // Use the checked synchronous native-narration teardown pattern.
        // Metadata attachment is safe after failure; do not request another AX tree.
        nonisolated(unsafe) let testCase = self
        try MainActor.assumeIsolated {
            defer { testCase.app = nil }
            try testCase.attachObservationMetadata()
            if (testCase.testRun?.failureCount ?? 0) == 0, let app = testCase.app {
                testCase.readrCapture(app, "manual-cover-observation-end")
                app.terminate()
            }
        }
    }

    func testObserveRealPhotosPickerFromCanonicalPDFContextMenu() async throws {
        XCTAssertEqual(
            ProcessInfo.processInfo.environment["READR_LOCAL_COVER_FIXTURE_ISOLATED"], "1",
            "Host must retain the backed-up, owned one-PDF fixture library")
        // readrLaunch resets preferences; use the existing no-seed launch directly.
        app = launchApp(
            seed: .keepExisting, colorScheme: .light, resetPreferences: false,
            extraLaunchArguments: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.launchArguments.contains("--uitesting-no-seed"))
        XCTAssertFalse(app.launchArguments.contains("--reset-preferences"))

        readrShowAllBooks(in: app)
        let libraryBooks = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"))
        let ready = await readrWaitUntil(timeout: 15) { libraryBooks.count == 1 }
        readrCapture(app, "manual-cover-existing-library")
        XCTAssertTrue(ready, "Exactly one existing real PDF must be present; do not seed or import")
        XCTAssertEqual(libraryBooks.count, 1)

        // Both exact product IDs are already used by the library navigation helpers.
        // Preserve the current grid/list preference instead of toggling layout.
        let expectedIDs = ["bookCard_" + fingerprint, "bookRow_" + fingerprint]
        let matches = app.buttons.matching(NSPredicate(
            format: "identifier == %@ OR identifier == %@", expectedIDs[0], expectedIDs[1]))
        let book = matches.firstMatch
        XCTAssertTrue(book.waitForHittable(timeout: 10))
        XCTAssertEqual(matches.count, 1, "The existing PDF must retain its canonical identity")
        XCTAssertTrue(expectedIDs.contains(book.identifier))
        XCTAssertEqual(libraryBooks.element.identifier, book.identifier)
        let prefix = book.identifier.hasPrefix("bookCard_") ? "bookCard_" : "bookRow_"
        XCTAssertEqual(String(book.identifier.dropFirst(prefix.count)), fingerprint)
        observations.append(elementRecord(book, stage: "canonical-book-before-menu"))

        // Reuse the exact 1.2-second context-menu gesture from the preserved smoke case.
        book.press(forDuration: 1.2)
        let actions = app.buttons.matching(identifier: "Set Cover")
        let action = actions.firstMatch
        XCTAssertTrue(action.waitForHittable(timeout: 8), "The real Set Cover action must be reachable")
        XCTAssertEqual(actions.count, 1, "Exactly one Set Cover action must target this book")
        XCTAssertEqual(action.label, "Set Cover")
        XCTAssertTrue(action.isEnabled)
        observations.append(elementRecord(action, stage: "actual-set-cover-entry"))
        readrCapture(app, "manual-cover-context-menu-before-request")

        action.tap()
        // These bounded observation times do not infer picker presentation or image loading.
        // The native picker hierarchy and asset identity are deliberately not guessed.
        try await Task.sleep(for: .seconds(2))
        captureObservation(stage: "manual-cover-after-request-2s")
        try await Task.sleep(for: .seconds(3))
        captureObservation(stage: "manual-cover-after-request-5s")
    }

    private func captureObservation(stage: String) {
        readrCapture(app, stage)
        observations.append([
            "stage": stage,
            "at_unix_seconds": Date().timeIntervalSince1970,
            "app_state_raw": app.state.rawValue,
            "picker_presence": "REQUIRES_SCREENSHOT_AND_AX_REVIEW",
            "asset_interaction": "NONE"
        ])
    }

    private func elementRecord(_ element: XCUIElement, stage: String) -> [String: Any] {
        let frame = element.frame
        return [
            "stage": stage,
            "identifier": element.identifier,
            "label": element.label,
            "element_type_raw": element.elementType.rawValue,
            "is_hittable": element.isHittable,
            "frame_points": [
                "x": Double(frame.minX), "y": Double(frame.minY),
                "width": Double(frame.width), "height": Double(frame.height)
            ]
        ]
    }

    private func attachObservationMetadata() throws {
        let evidence: [String: Any] = [
            "scope": "OBSERVATION_ONLY_REAL_ENTRY_NO_MEDIA_SELECTION",
            "expected_canonical_fingerprint": fingerprint,
            "library_seed": "keepExisting",
            "preferences_reset": false,
            "manual_cover_acceptance": "NOT_EXERCISED",
            "native_asset_selectors_authored": false,
            "observations": observations
        ]
        let data = try JSONSerialization.data(
            withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "manual-cover-observation-metadata.json"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
