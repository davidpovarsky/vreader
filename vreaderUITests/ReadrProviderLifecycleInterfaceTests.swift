import XCTest

/// Actual provider forms, keychain save, activation and HTTP failure/retry.
/// Requires a fresh task-owned simulator container and the loopback fixture.
@MainActor
final class ReadrProviderLifecycleInterfaceTests: XCTestCase {
    var app: XCUIApplication!
    private let baselineName = "Readr Fixture Baseline"
    private let candidateName = "Readr Fixture Candidate"

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() async throws {
        if let app {
            readrCapture(app, "provider-lifecycle-end")
            if (testRun?.failureCount ?? 0) == 0 { app.terminate() }
        }
        app = nil
    }

    func testProviderDraftFailureRetrySaveActivationAndReopen() async throws {
        let fixture = try ReadrUIFixtureServer()
        let initialServer = try await fixture.state()
        XCTAssertTrue(initialServer.providerAttempts.isEmpty, "This gate needs its own provider fixture run")
        app = readrLaunchIsolatedFixtureApp(enableAI: true)
        openProviders()
        _ = readrFixtureElement("aiProvidersEmptyState", in: app)
        XCTAssertEqual(profileRows.count, 0, "Never change an existing user's provider profiles")

        readrFixtureButton("emptyAddProviderButton", in: app).tap()
        fillNewProfile(name: baselineName, fixture: fixture)
        saveProviderEditor(title: "Add Provider")
        let baseline = profile(named: baselineName)
        let baselineID = try profileID(baseline)
        XCTAssertEqual(baseline.value as? String, "Active")
        XCTAssertTrue(baseline.isSelected)

        readrFixtureButton("addProviderProfileButton", in: app).tap()
        fillNewProfile(name: candidateName, fixture: fixture)
        readrCapture(app, "provider-unsaved-draft-before-background")
        XCUIDevice.shared.press(.home)
        let backgrounded = await readrWaitUntil {
            self.app.state == .runningBackground || self.app.state == .runningBackgroundSuspended
        }
        XCTAssertTrue(backgrounded)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 8))
        assertEditorTitle("Add Provider")
        assertProfileFields(name: candidateName, fixture: fixture)
        readrCapture(app, "provider-unsaved-draft-after-background")

        // The server holds each actual request until this test has observed the
        // native loading state. Distinct response markers prove a real retry.
        try await exerciseFailure(attempt: 1, fixture: fixture)
        try await exerciseFailure(attempt: 2, fixture: fixture)
        assertProfileFields(name: candidateName, fixture: fixture)
        XCTAssertFalse(app.alerts["Profile Error"].exists)
        saveProviderEditor(title: "Add Provider")
        let candidate = profile(named: candidateName)
        let candidateID = try profileID(candidate)
        XCTAssertEqual(profileRows.count, 2)
        XCTAssertFalse(candidate.isSelected)
        XCTAssertEqual(candidate.value as? String, "Not active")
        candidate.tap()
        let activated = await readrWaitUntil {
            candidate.isSelected && candidate.value as? String == "Active"
                && !baseline.isSelected && baseline.value as? String == "Not active"
        }
        XCTAssertTrue(activated, "Activating the second real profile must replace the active selection")
        readrCapture(app, "provider-second-profile-activated")

        app.terminate()
        app = readrLaunchIsolatedFixtureApp(enableAI: true)
        openProviders()
        let reopened = profile(named: candidateName)
        XCTAssertEqual(try profileID(reopened), candidateID)
        XCTAssertEqual(profileRows.count, 2)
        XCTAssertTrue(reopened.isSelected)
        XCTAssertEqual(reopened.value as? String, "Active")
        XCTAssertEqual(try profileID(profile(named: baselineName)), baselineID)

        readrFixtureButton("editProviderProfileButton_\(candidateID)", in: app).tap()
        assertEditorTitle("Edit Provider")
        assertProfileFields(name: candidateName, fixture: fixture)
        let testConnection = scrollToProviderElement("editProviderTestConnection")
        XCTAssertTrue(testConnection.isEnabled, "The saved synthetic key must be available after process relaunch")
        let name = scrollToProviderElement("editProviderName", towardTop: true)
        name.tap()
        name.typeText(" - cancelled draft")
        XCTAssertNotEqual(name.value as? String, candidateName)
        readrCapture(app, "provider-edit-draft-before-cancel")
        readrFixtureButton("editProviderCancel", in: app).tap()
        XCTAssertTrue(app.navigationBars["Edit Provider"].waitForDisappearance(timeout: 8))
        XCTAssertTrue(app.keyboards.element.waitForDisappearance(timeout: 8))
        XCTAssertEqual(profile(named: candidateName).identifier, reopened.identifier)
        readrFixtureButton("editProviderProfileButton_\(candidateID)", in: app).tap()
        assertProfileFields(name: candidateName, fixture: fixture)
        readrFixtureButton("editProviderCancel", in: app).tap()
        XCTAssertTrue(app.navigationBars["Edit Provider"].waitForDisappearance(timeout: 8))

        // Only the UUIDs created above are removed; no reset/migration or
        // pre-existing account is used to make the assertions pass.
        deleteCreatedProfile(id: candidateID, name: candidateName)
        deleteCreatedProfile(id: baselineID, name: baselineName)
        _ = readrFixtureElement("aiProvidersEmptyState", in: app)
        XCTAssertEqual(profileRows.count, 0)
        let finalServer = try await fixture.waitForCompletedProviderAttempts(2)
        XCTAssertEqual(finalServer.providerAttempts.map(\.number), [1, 2])
        XCTAssertTrue(finalServer.providerAttempts.allSatisfy {
            $0.validFixtureRequest && $0.released && $0.completed
        })
        try await readrAttachFixtureState(fixture, name: "provider-real-http-retry-receipt")
        readrCapture(app, "provider-created-fixtures-removed")
    }

    private var profileRows: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'providerProfileRow_'"))
    }

    private func openProviders() {
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrTapLibraryAction("settingsToolbarButton", in: app)
        readrScrollTo("aiProvidersNavLink", in: app).tap()
        assertEditorTitle("AI Providers")
    }

    private func assertEditorTitle(_ title: String) {
        let bars = app.navigationBars.matching(identifier: title)
        XCTAssertTrue(bars.element.waitForExistence(timeout: 8))
        XCTAssertEqual(bars.count, 1, "One native navigation owner for \(title)")
    }

    private func fillNewProfile(name: String, fixture: ReadrUIFixtureServer) {
        assertEditorTitle("Add Provider")
        for (id, value) in [("editProviderName", name),
                            ("editProviderBaseURL", fixture.providerBaseURL.absoluteString),
                            ("editProviderModel", ReadrUIFixtureServer.model)] {
            let field = scrollToProviderElement(id)
            field.tap()
            field.typeText(value)
            XCTAssertEqual(field.value as? String, value)
        }
        let key = scrollToProviderElement("editProviderAPIKey")
        key.tap()
        key.typeText(ReadrUIFixtureServer.dummyKey)
        XCTAssertTrue(app.keyboards.element.waitForExistence(timeout: 5))
        key.typeText("\n")
        XCTAssertTrue(app.keyboards.element.waitForDisappearance(timeout: 8),
                      "The actual secure-field Return action must dismiss the keyboard")
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "editProviderBaseURLError").element.exists)
    }

    private func assertProfileFields(name: String, fixture: ReadrUIFixtureServer) {
        XCTAssertEqual(scrollToProviderElement("editProviderName", towardTop: true).value as? String, name)
        XCTAssertEqual(scrollToProviderElement("editProviderBaseURL").value as? String,
                       fixture.providerBaseURL.absoluteString)
        XCTAssertEqual(scrollToProviderElement("editProviderModel").value as? String, ReadrUIFixtureServer.model)
    }

    private func saveProviderEditor(title: String) {
        let save = readrFixtureButton("editProviderSave", in: app)
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(app.navigationBars[title].waitForDisappearance(timeout: 10))
        XCTAssertTrue(app.keyboards.element.waitForDisappearance(timeout: 8))
        assertEditorTitle("AI Providers")
        XCTAssertFalse(app.alerts["Profile Error"].exists)
    }

    private func exerciseFailure(attempt number: Int, fixture: ReadrUIFixtureServer) async throws {
        let test = scrollToProviderElement("editProviderTestConnection")
        XCTAssertTrue(test.isEnabled)
        test.tap()
        let attempt = try await fixture.waitForProviderAttempt(number)
        XCTAssertTrue(attempt.validFixtureRequest, "Test Connection must send the typed model/key through the real provider")
        XCTAssertTrue(attempt.waiting)
        XCTAssertFalse(attempt.released)
        let waiting = await readrWaitUntil { !test.isEnabled }
        XCTAssertTrue(waiting)
        readrCapture(app, "provider-request-\(number)-native-loading")
        try await fixture.releaseProviderAttempt(number)
        let result = app.staticTexts.matching(identifier: "editProviderTestResult")
        let failed = await readrWaitUntil(timeout: 20) {
            result.count == 1 && result.element.label.contains("readr-provider-attempt-\(number)")
                && result.element.label.hasPrefix("Failed:") && test.isEnabled
        }
        XCTAssertTrue(failed, "The current HTTP failure must appear and enable a real retry")
        readrCapture(app, "provider-request-\(number)-actionable-failure")
    }

    private func profile(named name: String) -> XCUIElement {
        let rows = profileRows.matching(NSPredicate(format: "label == %@", name))
        XCTAssertTrue(rows.element.waitForHittable(timeout: 10), name)
        XCTAssertEqual(rows.count, 1)
        return rows.element
    }

    private func profileID(_ row: XCUIElement) throws -> String {
        let id = String(row.identifier.dropFirst("providerProfileRow_".count))
        _ = try XCTUnwrap(UUID(uuidString: id), "The saved row must expose its real profile UUID")
        return id
    }

    private func deleteCreatedProfile(id: String, name: String) {
        let row = profile(named: name)
        XCTAssertEqual(row.identifier, "providerProfileRow_\(id)")
        row.swipeLeft()
        readrFixtureButton("deleteProviderProfile_\(id)", in: app).tap()
        XCTAssertTrue(row.waitForDisappearance(timeout: 10))
        XCTAssertFalse(app.alerts["Profile Error"].exists)
    }

    private func scrollToProviderElement(_ id: String, towardTop: Bool = false) -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: id)
        for _ in 0..<10 {
            if matches.element.exists && matches.element.isHittable { break }
            if towardTop { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(matches.element.waitForHittable(timeout: 5), id)
        XCTAssertEqual(matches.count, 1)
        return matches.element
    }
}
