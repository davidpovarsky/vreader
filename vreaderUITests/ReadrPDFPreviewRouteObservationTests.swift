import XCTest
import CryptoKit

/// Observes the proven system Preview route without guessing any Preview controls.
/// This records navigation and process identity, not a duplicate import or warning fix.
@MainActor
extension ReadrPDFReadingInterfaceTests {
    func testObserveSystemPreviewRouteAndReturnToExistingPDFLibraryInSameProcess() async throws {
        let environment = ProcessInfo.processInfo.environment
        XCTAssertEqual(environment["READR_UI_FIXTURE_ISOLATED"], "1")
        let expectedSHA = "13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3"
        let fingerprint = "pdf:" + expectedSHA + ":103793"
        let path = try XCTUnwrap(environment["READR_PDF_FIXTURE_PATH"],
                                "The native owner must pin the existing real 40-page PDF")
        XCTAssertTrue(path.hasPrefix("/"))
        let fixtureURL = URL(fileURLWithPath: path)
        XCTAssertEqual(fixtureURL.lastPathComponent, "readr-text-40-pages.pdf")
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        XCTAssertEqual(attributes[.type] as? FileAttributeType, .typeRegular)
        let fixtureData = try Data(contentsOf: fixtureURL)
        let actualSHA = SHA256.hash(data: fixtureData)
            .map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(fixtureData.count, 103_793)
        XCTAssertEqual(actualSHA, expectedSHA)

        let application = launchApp(
            seed: .keepExisting, colorScheme: .light, resetPreferences: false,
            extraLaunchArguments: [
                "--disable-kindle-convert", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
            ])
        app = application
        XCTAssertTrue(application.launchArguments.contains("--uitesting-no-seed"))
        XCTAssertFalse(application.launchArguments.contains("--reset-preferences"))
        XCTAssertTrue(application.wait(for: .runningForeground, timeout: 15))
        XCTAssertTrue(application.otherElements["libraryView"].waitForExistence(timeout: 15))
        let header = application.descendants(matching: .any)
            .matching(identifier: "readrLibraryHeader").firstMatch
        let titles = header.staticTexts.matching(identifier: "readrLibraryTitle")
        let title = titles.firstMatch
        if !title.exists || !title.isHittable || title.label != "All Books" {
            readrSelectSidebarDestination("readrSidebarLibrary", in: application)
        }
        // Positive authored-header readiness; do not reuse the failed Home-absence gate.
        readrCapture(application, "preview-observation-existing-library")
        XCTAssertTrue(title.waitForHittable(timeout: 15))
        XCTAssertEqual(titles.count, 1)
        XCTAssertEqual(title.label, "All Books")
        XCTAssertTrue(pdfBookMatches.firstMatch.waitForHittable(timeout: 15))
        XCTAssertEqual(pdfBookMatches.count, 1)
        let originalID = pdfBookMatches.element.identifier
        XCTAssertTrue(["bookCard_" + fingerprint, "bookRow_" + fingerprint].contains(originalID))
        XCTAssertFalse(application.buttons["readerBackButton"].exists)

        let beforeAX = application.debugDescription
        previewObservationAttachText(beforeAX, name: "preview-observation-vreader-before-accessibility")
        let beforePID = try previewObservationPID(beforeAX)
        let preview = XCUIApplication(bundleIdentifier: "com.apple.Preview")
        let requestedAt = Date().timeIntervalSince1970
        // This is XCUISystem.open. app.open/importPDFReadingFixture would relaunch VReader.
        XCUIDevice.shared.system.open(fixtureURL)
        let previewForeground = preview.wait(for: .runningForeground, timeout: 20)
        let previewState = String(describing: preview.state)
        let vreaderStateDuringPreview = String(describing: application.state)
        let previewAX = previewForeground
            ? preview.debugDescription
            : "Preview foreground was not observed; state=" + previewState
        previewObservationAttachText(previewAX, name: "preview-observation-system-preview-accessibility")
        let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screen.name = "preview-observation-system-preview-screen"
        screen.lifetime = .keepAlways
        add(screen)
        // No Preview toolbar, Share, Open In, chooser, alert, or guessed selector is tapped.

        application.activate()
        let returnedForeground = application.wait(for: .runningForeground, timeout: 15)
        let afterAX = returnedForeground
            ? application.debugDescription
            : "VReader foreground was not observed after activate; state="
                + String(describing: application.state)
        previewObservationAttachText(afterAX, name: "preview-observation-vreader-return-accessibility")
        let dispatch = try JSONSerialization.data(withJSONObject: [
            "observationOnly": true,
            "duplicateImportAccepted": false,
            "warningResolved": false,
            "fixtureSHA256": actualSHA,
            "fixtureBytes": fixtureData.count,
            "url": fixtureURL.absoluteString,
            "requestedAt": requestedAt,
            "vreaderPIDBefore": beforePID,
            "previewBundleIdentifier": "com.apple.Preview",
            "previewForegroundObserved": previewForeground,
            "previewStateAtCapture": previewState,
            "vreaderStateDuringPreview": vreaderStateDuringPreview,
            "vreaderForegroundAfterActivate": returnedForeground
        ], options: [.prettyPrinted, .sortedKeys])
        let dispatchAttachment = XCTAttachment(data: dispatch, uniformTypeIdentifier: "public.json")
        dispatchAttachment.name = "preview-observation-route.json"
        dispatchAttachment.lifetime = .keepAlways
        add(dispatchAttachment)

        // Return to VReader before a route assertion can end this observation case.
        XCTAssertTrue(previewForeground, "Require the actual com.apple.Preview foreground route")
        XCTAssertTrue(returnedForeground, "The existing VReader must return after activate")
        let afterPID = try previewObservationPID(afterAX)
        XCTAssertEqual(afterPID, beforePID, "activate must retain the actual original process")
        XCTAssertTrue(application.otherElements["libraryView"].waitForExistence(timeout: 10))
        XCTAssertFalse(application.buttons["readerBackButton"].exists)
        XCTAssertTrue(title.waitForHittable(timeout: 15))
        XCTAssertEqual(titles.count, 1)
        XCTAssertEqual(title.label, "All Books")
        XCTAssertTrue(pdfBookMatches.firstMatch.waitForHittable(timeout: 15))
        XCTAssertEqual(pdfBookMatches.count, 1)
        XCTAssertEqual(pdfBookMatches.element.identifier, originalID,
                       "Keep the exact canonical book and existing grid/list identity")
        previewObservationAttachText(
            "beforePID=\(beforePID)\nafterPID=\(afterPID)\nbookIdentifier=\(originalID)\n",
            name: "preview-observation-same-process-library")
        readrCapture(application, "preview-observation-returned-canonical-library")
    }

    private func previewObservationPID(_ description: String) throws -> Int {
        // Require one actual root header at the start, never an Optional wrapper
        // or a descendant PID. The caller unwraps XCUIApplication before AX access.
        let header = String(description.split(separator: "\n", omittingEmptySubsequences: false).first ?? "")
        let roots = try NSRegularExpression(pattern: #"(?m)^Attributes: Application,"#)
            .matches(in: description, range: NSRange(location: 0, length: description.utf16.count))
        let pidFields = try NSRegularExpression(pattern: #"\bpid:"#)
            .numberOfMatches(in: header, range: NSRange(location: 0, length: header.utf16.count))
        guard roots.count == 1, roots.first?.range.location == 0, pidFields == 1 else {
            throw previewObservationFailure("Ambiguous or missing actual root AX PID: " + header)
        }
        let expression = try NSRegularExpression(
            pattern: #"^Attributes: Application, 0x[0-9A-Fa-f]+, pid: ([1-9][0-9]*), label: .*$"#)
        let match = try XCTUnwrap(expression.firstMatch(in: header,
            range: NSRange(location: 0, length: header.utf16.count)), "Actual root AX PID: " + header)
        return try XCTUnwrap(Int((header as NSString).substring(with: match.range(at: 1))))
    }

    private func previewObservationAttachText(_ text: String, name: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func previewObservationFailure(_ message: String) -> NSError {
        NSError(domain: "ReadrPreviewRouteObservationSetup", code: 1,
                userInfo: [NSLocalizedDescriptionKey: message])
    }
}
