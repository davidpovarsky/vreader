import XCTest
import Darwin

/// Diagnostic only: the host deliberately pauses this exact live process to
/// capture a runtime-warning stack. This is not a timing or no-warning gate.
@MainActor
final class ReadrDuplicateImportWarningDiagnosticTests: XCTestCase {
    private var app: XCUIApplication!
    private var hostDetached = false
    private let fixtureSHA = "13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3"
    private let productUUID = "2CC77B12-73D1-3C35-8212-B48A3BE12246"
    private var fingerprint: String { "pdf:" + fixtureSHA + ":103793" }

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() async throws {
        // No AX or app action while debugger ownership is uncertain. XCTest's
        // framework cleanup is outside this hook; the host must close promptly.
        if hostDetached, (testRun?.failureCount ?? 0) == 0, let app {
            readrCapture(app, "duplicate-import-diagnostic-end")
            app.terminate()
        }
        app = nil
    }

    func testDuplicateCanonicalPDFImportInSameProcessWithOwnedWarningCapture() async throws {
        try await exerciseDuplicateImportWarningCapture(useVisibleAllBooks: false)
    }

    func testDuplicateCanonicalPDFImportFromVisibleAllBooksWithOwnedWarningCapture() async throws {
        try await exerciseDuplicateImportWarningCapture(useVisibleAllBooks: true)
    }

    private func exerciseDuplicateImportWarningCapture(useVisibleAllBooks: Bool) async throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["READR_IMPORT_WARNING_MODE"] == "runner-temporary-directory",
              let nonce = environment["READR_IMPORT_WARNING_NONCE"], UUID(uuidString: nonce) != nil,
              environment["READR_IMPORT_WARNING_FIXTURE_SHA256"] == fixtureSHA,
              let path = environment["READR_IMPORT_WARNING_FIXTURE_PATH"],
              path == "/Users/m1/builds/vreader-native-acceptance-2c29b841-mac2-20261207/payload/readr-text-40-pages.pdf" else {
            throw setupFailure("Require the owned runner-temp protocol and host-verified existing PDF; never seed")
        }
        app = launchApp(seed: .keepExisting, colorScheme: .light, resetPreferences: false,
                        extraLaunchArguments: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        XCTAssertTrue(app.launchArguments.contains("--uitesting-no-seed"))
        XCTAssertFalse(app.launchArguments.contains("--reset-preferences"))
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        if useVisibleAllBooks {
            try showVisibleAllBooks()
        } else {
            // Preserve the original selector and its strict Home-disappearance gate.
            readrShowAllBooks(in: app)
        }
        let books = libraryBooks
        XCTAssertTrue(books.firstMatch.waitForHittable(timeout: 15))
        XCTAssertEqual(books.count, 1)
        let originalID = books.element.identifier
        XCTAssertTrue(["bookCard_" + fingerprint, "bookRow_" + fingerprint].contains(originalID))
        XCTAssertFalse(app.buttons["readerBackButton"].exists)
        let beforeAX = try XCTUnwrap(app).debugDescription
        let processID = try applicationPID(beforeAX)
        attachText(beforeAX, name: "duplicate-import-before-accessibility")
        readrCapture(app, "duplicate-import-existing-library")

        let directory = FileManager.default.temporaryDirectory.standardizedFileURL
            .appendingPathComponent(nonce, isDirectory: true)
        let created = directory.path.withCString { Darwin.mkdir($0, mode_t(0o700)) }
        guard created == 0,
              try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty else {
            throw setupFailure("Require a newly and exclusively created current runner gate")
        }
        let deadline = ProcessInfo.processInfo.systemUptime + 150
        let readyAt = Date().timeIntervalSince1970
        let identity: [String: Any] = [
            "schemaVersion": 1, "protocol": "duplicate-import-warning-v1", "nonce": nonce,
            "processID": processID, "fingerprint": fingerprint, "bookIdentifier": originalID,
            "runnerProcessID": ProcessInfo.processInfo.processIdentifier,
            "captureDirectory": directory.path, "fixtureSHA256": fixtureSHA
        ]
        func write(_ name: String, _ fields: [String: Any]) throws {
            let url = directory.appendingPathComponent(name + ".json")
            guard !FileManager.default.fileExists(atPath: url.path) else {
                throw setupFailure("Refuse a preexisting phase file: " + name)
            }
            let value = identity.merging(fields) { _, value in value }
            try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
                .write(to: url, options: .atomic)
        }
        func wait(_ name: String, status: String) async throws -> [String: Any] {
            let url = directory.appendingPathComponent(name + ".json")
            while ProcessInfo.processInfo.systemUptime < deadline {
                if FileManager.default.fileExists(atPath: url.path) {
                    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
                    guard attributes[.type] as? FileAttributeType == .typeRegular,
                          let size = attributes[.size] as? NSNumber, (1...65_536).contains(size.intValue) else {
                        throw setupFailure("Invalid host receipt file: " + name)
                    }
                    let data = try Data(contentsOf: url)
                    guard let receipt = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                          receipt["schemaVersion"] as? Int == 1,
                          receipt["protocol"] as? String == "duplicate-import-warning-v1",
                          receipt["nonce"] as? String == nonce,
                          receipt["processID"] as? Int == processID,
                          receipt["fingerprint"] as? String == fingerprint,
                          receipt["status"] as? String == status,
                          let at = receipt["at"] as? TimeInterval,
                          at >= readyAt, at <= Date().timeIntervalSince1970 + 2 else {
                        throw setupFailure("Receipt does not match this fresh phase, nonce, PID and book: " + name)
                    }
                    let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
                    attachment.name = "duplicate-import-host-" + name
                    attachment.lifetime = .keepAlways
                    add(attachment)
                    return receipt
                }
                try await Task.sleep(nanoseconds: 200_000_000)
            }
            throw setupFailure("150-second total handshake deadline expired at " + name)
        }
        try write("ready", ["phase": "ready", "at": readyAt, "timeoutSeconds": 150])
        let armed = try await wait("armed", status: "armed-running")
        guard armed["appUUID"] as? String == productUUID,
              armed["captureOwned"] as? Bool == true,
              armed["runningConfirmed"] as? Bool == true else {
            throw setupFailure("The exact loaded product must be armed and running before URL dispatch")
        }

        // Same OS URL operation as ReadrInterfaceURLSupport, split so no AX work
        // occurs after dispatch until the host has proven disarm and detach.
        let requestedAt = Date().timeIntervalSince1970
        try write("dispatch-requested", ["phase": "dispatch-requested", "at": requestedAt,
                                          "url": URL(fileURLWithPath: path).absoluteString])
        XCUIDevice.shared.system.open(URL(fileURLWithPath: path))
        try write("ui-quiescent", ["phase": "ui-quiescent", "at": Date().timeIntervalSince1970,
                                  "dispatchRequestedAt": requestedAt])
        let detached = try await wait("detached", status: "detached")
        guard detached["captureDisarmed"] as? Bool == true,
              detached["sameProcessAlive"] as? Bool == true,
              detached["detachVerified"] as? Bool == true,
              detached["relayClosed"] as? Bool == true else {
            throw setupFailure("Require verified same-process debugger closure before any UI observation")
        }
        hostDetached = true
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 8))
        let afterAX = try XCTUnwrap(app).debugDescription
        attachText(afterAX, name: "duplicate-import-after-accessibility")
        XCTAssertEqual(try applicationPID(afterAX), processID, "System URL delivery must retain the actual process")
        XCTAssertTrue(app.otherElements["libraryView"].exists)
        XCTAssertFalse(app.buttons["readerBackButton"].exists, "Import must not open a reader")
        XCTAssertEqual(libraryBooks.count, 1, "The preexisting canonical PDF must remain the sole book")
        XCTAssertEqual(libraryBooks.element.identifier, originalID, "Preserve identity and the original grid/list mode")
        try write("ui-verified", ["phase": "ui-verified", "at": Date().timeIntervalSince1970,
                                 "samePID": true, "canonicalBookCount": 1, "readerOpened": false])
        let complete = try await wait("completed", status: "completed")
        XCTAssertEqual(complete["routerDuplicateObserved"] as? Bool, true,
                       "Book count alone cannot prove the production import finished")
        XCTAssertEqual(complete["provenanceOnlyWriteVerified"] as? Bool, true)
        XCTAssertEqual(complete["protectedDataPreserved"] as? Bool, true)
        XCTAssertEqual(complete["detachVerified"] as? Bool, true)
        // The host receipt distinguishes a captured stack from a real import
        // with no reproduced warning. Neither outcome asserts a warning fix.
        XCTAssertTrue(["warning-stop-captured", "import-completed-no-matching-stop"]
            .contains(complete["captureOutcome"] as? String ?? ""))
    }

    /// Separate diagnostic: targeted open may replace the launch process.
    /// Original same-process selectors and their assertions remain unchanged.
    func testTargetedCanonicalPDFOpenCapturesSecondLaunchPublicCombineSend() async throws {
        let environment = ProcessInfo.processInfo.environment
        func boundSHA(_ name: String) throws -> String {
            guard let value = environment[name],
                  value.range(of: #"^[0-9a-f]{64}$"#, options: .regularExpression) != nil else {
                throw setupFailure("Missing closed whole-product binding: " + name)
            }
            return value
        }
        guard environment["READR_IMPORT_WARNING_MODE"] == "targeted-file-open-second-pid",
              let nonce = environment["READR_IMPORT_WARNING_NONCE"],
              UUID(uuidString: nonce)?.uuidString.lowercased() == nonce,
              environment["READR_IMPORT_WARNING_FIXTURE_SHA256"] == fixtureSHA,
              let path = environment["READR_IMPORT_WARNING_FIXTURE_PATH"],
              path.hasPrefix("/Users/m1/builds/vreader-native-acceptance-2c29b841-mac2-20261207/candidates/"),
              path.hasSuffix("/payload/readr-text-40-pages.pdf"),
              URL(fileURLWithPath: path).standardizedFileURL.path == path,
              let expectedUUID = environment["READR_PUBLIC_COMBINE_APP_UUID"],
              UUID(uuidString: expectedUUID)?.uuidString == expectedUUID else {
            throw setupFailure("Require the bound targeted-open protocol; no seed or guessed product")
        }
        let wholeReady = try boundSHA("READR_PUBLIC_COMBINE_WHOLE_READY_SHA256")
        let sourceManifest = try boundSHA("READR_PUBLIC_COMBINE_SOURCE_MANIFEST_SHA256")
        let appDylibSHA = try boundSHA("READR_PUBLIC_COMBINE_APP_DYLIB_SHA256")
        let fixtureURL = URL(fileURLWithPath: path)
        app = launchApp(seed: .keepExisting, colorScheme: .light, resetPreferences: false,
                        extraLaunchArguments: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        let application = try XCTUnwrap(app)
        XCTAssertTrue(application.launchArguments.contains("--uitesting-no-seed"))
        XCTAssertFalse(application.launchArguments.contains("--reset-preferences"))
        XCTAssertTrue(application.otherElements["libraryView"].waitForExistence(timeout: 15))
        try showVisibleAllBooks()
        XCTAssertTrue(libraryBooks.firstMatch.waitForHittable(timeout: 15))
        XCTAssertEqual(libraryBooks.count, 1)
        let originalID = libraryBooks.element.identifier
        XCTAssertTrue(["bookCard_" + fingerprint, "bookRow_" + fingerprint].contains(originalID))
        XCTAssertFalse(application.buttons["readerBackButton"].exists)
        let beforeAX = application.debugDescription
        let firstPID = try applicationPID(beforeAX)
        attachText(beforeAX, name: "targeted-import-first-launch-accessibility")
        readrCapture(application, "targeted-import-existing-library")

        let directory = FileManager.default.temporaryDirectory.standardizedFileURL
            .appendingPathComponent(nonce, isDirectory: true)
        let created = directory.path.withCString { Darwin.mkdir($0, mode_t(0o700)) }
        guard created == 0,
              try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty else {
            throw setupFailure("Require a fresh exclusive runner gate for the second-launch protocol")
        }
        let readyAt = Date().timeIntervalSince1970
        let deadline = ProcessInfo.processInfo.systemUptime + 150
        let identity: [String: Any] = [
            "schemaVersion": 1, "protocol": "targeted-file-open-second-pid-v1", "nonce": nonce,
            "firstProcessID": firstPID, "fingerprint": fingerprint, "bookIdentifier": originalID,
            "runnerProcessID": ProcessInfo.processInfo.processIdentifier,
            "captureDirectory": directory.path, "fixtureSHA256": fixtureSHA,
            "appUUID": expectedUUID, "appDylibSHA256": appDylibSHA,
            "wholeReadySHA256": wholeReady, "sourceManifestSHA256": sourceManifest
        ]
        func write(_ name: String, _ fields: [String: Any]) throws {
            let url = directory.appendingPathComponent(name + ".json")
            guard !FileManager.default.fileExists(atPath: url.path) else {
                throw setupFailure("Refuse a preexisting targeted-open phase: " + name)
            }
            try JSONSerialization.data(withJSONObject: identity.merging(fields) { _, value in value },
                                       options: [.sortedKeys]).write(to: url, options: .atomic)
        }
        func wait(_ name: String, status: String) async throws -> [String: Any] {
            let url = directory.appendingPathComponent(name + ".json")
            while ProcessInfo.processInfo.systemUptime < deadline {
                if FileManager.default.fileExists(atPath: url.path) {
                    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
                    guard attributes[.type] as? FileAttributeType == .typeRegular,
                          let size = attributes[.size] as? NSNumber, (1...65_536).contains(size.intValue) else {
                        throw setupFailure("Invalid targeted-open host receipt: " + name)
                    }
                    let data = try Data(contentsOf: url)
                    guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                          value["schemaVersion"] as? Int == 1,
                          value["protocol"] as? String == "targeted-file-open-second-pid-v1",
                          value["nonce"] as? String == nonce,
                          value["firstProcessID"] as? Int == firstPID,
                          value["fingerprint"] as? String == fingerprint,
                          value["appUUID"] as? String == expectedUUID,
                          value["appDylibSHA256"] as? String == appDylibSHA,
                          value["wholeReadySHA256"] as? String == wholeReady,
                          value["sourceManifestSHA256"] as? String == sourceManifest,
                          value["status"] as? String == status,
                          let at = value["at"] as? TimeInterval,
                          at >= readyAt, at <= Date().timeIntervalSince1970 + 2 else {
                        throw setupFailure("Targeted-open receipt does not match nonce, first PID and product: " + name)
                    }
                    let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
                    attachment.name = "targeted-import-host-" + name
                    attachment.lifetime = .keepAlways
                    add(attachment)
                    return value
                }
                try await Task.sleep(nanoseconds: 200_000_000)
            }
            throw setupFailure("150-second total second-launch handshake expired at " + name)
        }
        try write("ready", ["phase": "ready", "at": readyAt, "timeoutSeconds": 150])
        let prepared = try await wait("prepared", status: "prepared-unattached")
        guard prepared["debuggerAttached"] as? Bool == false,
              prepared["captureOwned"] as? Bool == false,
              prepared["processID"] == nil else {
            throw setupFailure("Preparation must not attach to the first launch or name a future PID")
        }

        let requestedAt = Date().timeIntervalSince1970
        try write("dispatch-requested", ["phase": "targeted-file-open-requested", "at": requestedAt,
                                          "uptime": ProcessInfo.processInfo.systemUptime,
                                          "url": fixtureURL.absoluteString])
        application.open(fixtureURL)
        try write("ui-quiescent", ["phase": "ui-quiescent", "at": Date().timeIntervalSince1970,
                                  "dispatchRequestedAt": requestedAt, "targetedOpenReturned": true])
        // No AX or app-state read occurs between dispatch and verified detach.
        let detached = try await wait("detached", status: "detached")
        guard let secondPID = detached["processID"] as? Int, secondPID > 1, secondPID != firstPID,
              detached["secondProcessID"] as? Int == secondPID,
              detached["secondProcessIdentityVerified"] as? Bool == true,
              detached["captureDisarmed"] as? Bool == true,
              detached["sameProcessAlive"] as? Bool == true,
              detached["detachVerified"] as? Bool == true,
              detached["relayClosed"] as? Bool == true,
              let detachedAt = detached["at"] as? TimeInterval, detachedAt >= requestedAt else {
            throw setupFailure("Require closure of the fresh second process before observing UI")
        }
        hostDetached = true
        XCTAssertTrue(application.wait(for: .runningForeground, timeout: 8))
        let afterAX = application.debugDescription
        attachText(afterAX, name: "targeted-import-second-launch-accessibility")
        XCTAssertNotEqual(secondPID, firstPID, "This diagnostic must bind the fresh targeted-open process")
        XCTAssertEqual(try applicationPID(afterAX), secondPID, "Observe the exact process detached by the host")
        try showVisibleAllBooks()
        XCTAssertTrue(application.otherElements["libraryView"].exists)
        XCTAssertFalse(application.buttons["readerBackButton"].exists, "Import must not open a reader")
        XCTAssertEqual(libraryBooks.count, 1, "The preexisting canonical PDF must remain the sole book")
        XCTAssertEqual(libraryBooks.element.identifier, originalID, "Preserve identity and the original grid/list mode")
        try write("ui-verified", ["phase": "ui-verified", "at": Date().timeIntervalSince1970,
                                 "processID": secondPID, "secondProcessID": secondPID,
                                 "canonicalBookCount": 1, "readerOpened": false])
        let complete = try await wait("completed", status: "completed")
        XCTAssertEqual(complete["processID"] as? Int, secondPID)
        XCTAssertEqual(complete["routerDuplicateObserved"] as? Bool, true,
                       "Book count alone cannot prove the production import finished")
        XCTAssertEqual(complete["provenanceOnlyWriteVerified"] as? Bool, true)
        XCTAssertEqual(complete["protectedDataPreserved"] as? Bool, true)
        XCTAssertEqual(complete["detachVerified"] as? Bool, true)
        XCTAssertEqual(complete["publicCombineResolved"] as? Bool, true)
        XCTAssertEqual(complete["armedForSecondProcess"] as? Bool, true)
        let outcome = complete["captureOutcome"] as? String ?? ""
        guard outcome != "late-attach-inconclusive" else {
            throw setupFailure("The actual warning preceded arming; diagnostic coverage is inconclusive")
        }
        XCTAssertTrue(["warning-stop-captured", "import-completed-no-matching-stop"].contains(outcome))
        if outcome == "warning-stop-captured" {
            XCTAssertEqual(complete["armedBeforeWarning"] as? Bool, true)
        }
    }

    private func showVisibleAllBooks() throws {
        try captureLibraryReadiness("duplicate-import-library-before-navigation")
        let header = app.descendants(matching: .any).matching(identifier: "readrLibraryHeader").firstMatch
        let titles = header.staticTexts.matching(identifier: "readrLibraryTitle")
        let title = titles.firstMatch
        if !title.exists || !title.isHittable || title.label != "All Books" {
            readrSelectSidebarDestination("readrSidebarLibrary", in: app)
        }
        // Capture evidence before asserting readiness, so a failed gate remains reviewable.
        try captureLibraryReadiness("duplicate-import-visible-all-books")
        XCTAssertTrue(title.waitForHittable(timeout: 15), "The actual All Books heading must be visible")
        XCTAssertEqual(titles.count, 1, "Exactly one authored library title inside the current header")
        XCTAssertEqual(title.label, "All Books")
    }

    private func captureLibraryReadiness(_ name: String) throws {
        let application = try XCTUnwrap(app)
        let screenshot = XCTAttachment(screenshot: application.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let description = application.debugDescription
        let identifiers = ["readrLibraryHeader", "readrLibraryTitle", "readrHomeTitle",
                           "readrHomeView", "readrSidebarLibrary", "bookCard_", "bookRow_"]
        let lines = description.split(separator: "\n", omittingEmptySubsequences: false)
        let selected = lines.enumerated().filter { index, line in
            index == 0 || identifiers.contains { line.contains($0) }
        }.prefix(80).map { String($0.element) }
        attachText(selected.joined(separator: "\n"), name: name + "-accessibility")
    }

    private var libraryBooks: XCUIElementQuery {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"))
    }

    private func applicationPID(_ description: String) throws -> Int {
        // Require one actual root header at the start, never an Optional wrapper
        // or a descendant PID. The caller unwraps XCUIApplication before AX access.
        let header = String(description.split(separator: "\n", omittingEmptySubsequences: false).first ?? "")
        let roots = try NSRegularExpression(pattern: #"(?m)^Attributes: Application,"#)
            .matches(in: description, range: NSRange(location: 0, length: description.utf16.count))
        let pidFields = try NSRegularExpression(pattern: #"\bpid:"#)
            .numberOfMatches(in: header, range: NSRange(location: 0, length: header.utf16.count))
        guard roots.count == 1, roots.first?.range.location == 0, pidFields == 1 else {
            throw setupFailure("Ambiguous or missing actual root AX PID: " + header)
        }
        let expression = try NSRegularExpression(
            pattern: #"^Attributes: Application, 0x[0-9A-Fa-f]+, pid: ([1-9][0-9]*), label: .*$"#)
        let match = try XCTUnwrap(expression.firstMatch(in: header,
            range: NSRange(location: 0, length: header.utf16.count)), "Actual root AX PID: " + header)
        return try XCTUnwrap(Int((header as NSString).substring(with: match.range(at: 1))))
    }

    private func attachText(_ text: String, name: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func setupFailure(_ message: String) -> NSError {
        NSError(domain: "ReadrDuplicateImportWarningCaptureSetup", code: 1,
                userInfo: [NSLocalizedDescriptionKey: message])
    }
}
