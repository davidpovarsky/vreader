import XCTest
import Darwin

/// The native runner imports exactly one real PDF (at least 12 pages) through
/// the existing importer before running this gate. No metadata-only seed or
/// second PDF renderer is substituted for the live PDFKit reading surface.
@MainActor
final class ReadrPDFInterfaceTests: XCTestCase {
    private var app: XCUIApplication!
    private var preserveAppForPostRunMemoryCapture = false
    private var allBooksNavigationPending = false

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() async throws {
        // Opt-in evidence only, after the unchanged navigation assertion has
        // failed. Save the display first so one stalled AX request cannot hide it.
        // Neither query retries navigation, activates an app, or changes a wait.
        if allBooksNavigationPending,
           ProcessInfo.processInfo.environment["READR_PDF_CAPTURE_ALL_BOOKS_FAILURE"] == "1",
           (testRun?.failureCount ?? 0) > 0, let app {
            let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            screen.name = "pdf-all-books-failure-screen"
            screen.lifetime = .keepAlways
            add(screen)
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "pdf-all-books-failure-accessibility"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }
        // Preserve the failed app for the runner's screenshot/diagnostic pass.
        // A failed AX request can itself stall a second teardown snapshot.
        if (testRun?.failureCount ?? 0) == 0, let app {
            readrCapture(app, "pdf-lifecycle-end")
            if !preserveAppForPostRunMemoryCapture { app.terminate() }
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
        let counterFrame = indicator.frame
        XCTAssertFalse(counterFrame.isEmpty)
        XCTAssertFalse(counterFrame.intersects(strip.frame))
        if counterFrame.maxY > strip.frame.minY + 1 {
            XCTAssertGreaterThanOrEqual(counterFrame.minY, strip.frame.minY)
            XCTAssertLessThanOrEqual(counterFrame.maxY, strip.frame.maxY)
            XCTAssertEqual(counterFrame.midY, strip.frame.midY, accuracy: 1)
        }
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

    func testRealPDFSixReaderClosesKeepProcessForMemoryInspection() async throws {
        // The runner backs up its owned container and stages this real fixture.
        // Existing helpers do not reset the disk-backed library or preferences.
        _ = try XCTUnwrap(ProcessInfo.processInfo.environment["READR_PDF_FIXTURE_PATH"])
        app = launchPDFApp()
        await importFixtureIfRequested()
        let runID = UUID().uuidString
        let baselineURL = try XCTUnwrap(URL(string: "vreader-debug://snapshot?dest=pdfmem-\(runID)-0.json"))
        let baseline = try readrOpenDebugURLInCurrentProcess(baselineURL, app: app, label: "pdf-memory-baseline")
        let fingerprint = "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793"
        var firstBookID: String?
        var lastClosedWitness: ReadrURLDispatchWitness?
        for cycle in 1...6 {
            let bookID = try openOnlyPDF()
            XCTAssertTrue(bookID == "bookCard_\(fingerprint)" || bookID == "bookRow_\(fingerprint)",
                          "Each open must use the verified real 40-page fixture bytes")
            if let firstBookID { XCTAssertEqual(bookID, firstBookID) } else { firstBookID = bookID }
            await setThumbnails(visible: true)
            _ = unique("pdfThumbnailStrip")
            let witness = unique("readrPDFNativeStateWitness", timeout: 20)
            var observed: ReadrPDFObservedState?
            var rawState = ""
            let loaded = await readrWaitUntil(timeout: 10) {
                guard let raw = witness.value as? String,
                      let state = try? JSONDecoder().decode(ReadrPDFObservedState.self, from: Data(raw.utf8))
                else { return false }
                observed = state
                rawState = raw
                return state.pageCount == 40 && (state.nativeCharacterCount ?? 0) > 0
            }
            XCTAssertTrue(loaded, "The mounted PDFKit document must expose actual page text")
            let state = try XCTUnwrap(observed)
            XCTAssertEqual(state.pageCount, 40)
            XCTAssertTrue((0..<40).contains(state.pageIndex))
            XCTAssertFalse(state.viewIdentity.isEmpty)
            XCTAssertFalse(state.documentIdentity.isEmpty)
            let native = XCTAttachment(string: "cycle=\(cycle)\nbookID=\(bookID)\n\(rawState)")
            native.name = "pdf-memory-cycle-\(cycle)-actual-native-state"
            native.lifetime = .keepAlways
            add(native)
            readrCapture(app, "pdf-memory-cycle-\(cycle)-open")
            uniqueButton("readerBackButton").tap()
            XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
            for id in ["pdfReaderContainer", "pdfThumbnailStrip", "readrPDFNativeStateWitness"] {
                XCTAssertTrue(app.descendants(matching: .any).matching(identifier: id)
                    .element.waitForDisappearance(timeout: 10), id)
            }
            let url = try XCTUnwrap(URL(string: "vreader-debug://snapshot?dest=pdfmem-\(runID)-\(cycle).json"))
            let closed = try readrOpenDebugURLInCurrentProcess(url, app: app, label: "pdf-memory-cycle-\(cycle)-closed")
            XCTAssertEqual(closed.processIDBefore, baseline.processIDBefore)
            XCTAssertEqual(closed.processIDAfter, baseline.processIDBefore)
            lastClosedWitness = closed
        }
        XCTAssertTrue(app.otherElements["libraryView"].exists)
        XCTAssertEqual(app.state, .runningForeground)
        // A passing close gate or acknowledged capture is not a deallocation claim.
        // The optional host handshake runs before XCTest can clean up the process.
        guard (testRun?.failureCount ?? 0) == 0 else { return }
        try await awaitHostMemoryCaptureIfRequested(
            runID: runID, fingerprint: fingerprint, bookID: firstBookID,
            baseline: baseline, lastClosed: lastClosedWitness
        )
        preserveAppForPostRunMemoryCapture = true
    }

    /// An opt-in host handshake holds this test open after the real reader has
    /// closed. Waiting touches only task-owned files; it performs no UI actions.
    private func awaitHostMemoryCaptureIfRequested(
        runID: String, fingerprint: String, bookID: String?,
        baseline: ReadrURLDispatchWitness, lastClosed: ReadrURLDispatchWitness?
    ) async throws {
        let environment = ProcessInfo.processInfo.environment
        let requestedPath = environment["READR_PDF_MEMORY_CAPTURE_DIR"]
        let mode = environment["READR_PDF_MEMORY_CAPTURE_MODE"]
        let nonce = environment["READR_PDF_MEMORY_CAPTURE_NONCE"]
        guard requestedPath != nil || mode != nil || nonce != nil else { return }
        let deadline = ProcessInfo.processInfo.systemUptime + 150
        func failure(_ message: String) -> NSError {
            NSError(domain: "ReadrPDFMemoryCaptureSetup", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: message])
        }
        guard let nonce, UUID(uuidString: nonce) != nil,
              mode == nil || mode == "runner-temporary-directory" else {
            throw failure("Provide a unique UUID nonce and a supported capture mode")
        }
        guard let lastClosed, let bookID, baseline.processIDBefore > 0,
              baseline.processIDAfter == baseline.processIDBefore,
              lastClosed.processIDBefore == baseline.processIDBefore,
              lastClosed.processIDAfter == baseline.processIDBefore else {
            throw failure("Require the proven unchanged reader PID")
        }
        let manager = FileManager.default
        let directory: URL
        if mode == "runner-temporary-directory" {
            guard requestedPath == nil else {
                throw failure("Runner temporary mode must not use a pre-install host directory")
            }
            directory = manager.temporaryDirectory.standardizedFileURL
                .appendingPathComponent(nonce, isDirectory: true)
            // mkdir fails on an existing path: never reuse an earlier gate.
            let created = directory.path.withCString { Darwin.mkdir($0, mode_t(0o700)) }
            guard created == 0 else {
                let error = NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
                throw failure("Cannot exclusively create the current runner gate: \(error.localizedDescription)")
            }
        } else {
            guard let requestedPath, requestedPath.hasPrefix("/") else {
                throw failure("Provide an absolute precreated directory or runner temporary mode")
            }
            directory = URL(fileURLWithPath: requestedPath, isDirectory: true).standardizedFileURL
            guard directory.path == requestedPath else {
                throw failure("The explicit host directory must be standardized")
            }
        }
        let path = directory.path
        guard directory.lastPathComponent == nonce else {
            throw failure("Require a nonce-named capture directory")
        }
        let readyURL = directory.appendingPathComponent("ready.json")
        let completedURL = directory.appendingPathComponent("completed.json")
        let snapshotName = "pdfmem-\(runID)-6.json"
        do {
            var isDirectory: ObjCBool = false
            guard manager.fileExists(atPath: path, isDirectory: &isDirectory),
                  isDirectory.boolValue, manager.isWritableFile(atPath: path),
                  try manager.contentsOfDirectory(atPath: path).isEmpty else {
                throw failure("Host directory must already exist, be writable and contain no stale files or acknowledgements")
            }
            let ready: [String: Any] = [
                "schemaVersion": 1, "nonce": nonce, "runID": runID,
                "captureMode": mode ?? "absolute-precreated",
                "captureDirectory": directory.path,
                "runnerProcessID": ProcessInfo.processInfo.processIdentifier,
                "processID": baseline.processIDBefore, "fingerprint": fingerprint,
                "bookID": bookID, "cyclesClosed": 6,
                "lastClosedSnapshotName": snapshotName,
                "lastClosedSnapshotRequestedAt": lastClosed.requestedAt,
                "readyAt": Date().timeIntervalSince1970, "timeoutSeconds": 150
            ]
            let readyData = try JSONSerialization.data(withJSONObject: ready, options: [.sortedKeys])
            try readyData.write(to: readyURL, options: .atomic)
            while ProcessInfo.processInfo.systemUptime < deadline {
                if manager.fileExists(atPath: completedURL.path) {
                    let attributes = try manager.attributesOfItem(atPath: completedURL.path)
                    guard let size = attributes[.size] as? NSNumber, (1...65_536).contains(size.intValue) else {
                        throw failure("Host completion receipt is empty or oversized")
                    }
                    let data = try Data(contentsOf: completedURL)
                    guard let receipt = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                          receipt["schemaVersion"] as? Int == 1,
                          receipt["nonce"] as? String == nonce,
                          receipt["processID"] as? Int == baseline.processIDBefore,
                          receipt["fingerprint"] as? String == fingerprint,
                          receipt["lastClosedSnapshotName"] as? String == snapshotName else {
                        throw failure("Host completion receipt does not match this nonce, PID, fingerprint and closed snapshot")
                    }
                    guard receipt["status"] as? String == "captured",
                          receipt["closedSnapshotValidated"] as? Bool == true else {
                        throw failure("Host did not complete the exact closed-process capture: \(receipt["reason"] as? String ?? "invalid capture status")")
                    }
                    guard let filename = receipt["memgraphFilename"] as? String,
                          filename == URL(fileURLWithPath: filename).lastPathComponent,
                          filename.hasSuffix(".memgraph"),
                          let bytes = receipt["memgraphBytes"] as? Int, bytes > 0 else {
                        throw failure("A captured receipt must identify a nonempty memgraph file")
                    }
                    let graphURL = directory.appendingPathComponent("memgraph", isDirectory: true)
                        .appendingPathComponent(filename)
                    let graphAttributes = try manager.attributesOfItem(atPath: graphURL.path)
                    guard (graphAttributes[.size] as? NSNumber)?.intValue == bytes else {
                        throw failure("The acknowledged memgraph is missing or its byte count differs")
                    }
                    let evidence = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
                    evidence.name = "pdf-memory-host-capture-receipt"
                    evidence.lifetime = .keepAlways
                    add(evidence)
                    return // Captured is not a deallocation or leak-free assertion.
                }
                try await Task.sleep(nanoseconds: 250_000_000)
            }
            throw failure("Timed out after at most 150 seconds waiting for the host capture receipt")
        } catch {
            throw failure("Host capture setup failed: \(error.localizedDescription)")
        }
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
        allBooksNavigationPending = true
        readrShowAllBooks(in: app)
        allBooksNavigationPending = false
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
