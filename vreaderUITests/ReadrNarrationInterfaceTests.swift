import XCTest

/// Real native controls and loaded book text; the existing speech test adapter
/// replaces audio output only. This is not a physical audio/energy measurement.
@MainActor
final class ReadrNarrationInterfaceTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() async throws {
        if (testRun?.failureCount ?? 0) == 0, let app {
            readrCapture(app, "listen-lifecycle-end")
            app.terminate()
        }
        app = nil
    }

    func testTXTListenCardUsesRealSourceAndRetainsAllTransportControls() async throws {
        try await exerciseListenCard(seed: .positionTest, dynamicType: .default, hebrew: false)
    }

    func testMarkdownListenCardFitsHebrewAccessibilityLayout() async throws {
        try await exerciseListenCard(seed: .mdMultiPage, dynamicType: .ax5, hebrew: true)
    }

    private func exerciseListenCard(seed: TestSeedState, dynamicType: TestDynamicType,
                                    hebrew: Bool) async throws {
        app = launchApp(seed: seed, colorScheme: .light, dynamicType: dynamicType,
            resetPreferences: true, extraLaunchArguments: ["--tts-test-mode",
                "-AppleLanguages", hebrew ? "(he)" : "(en)", "-AppleLocale", hebrew ? "he_IL" : "en_US"])
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        uniqueButton("readerListenButton").tap()
        let bar = unique("ttsControlBar", timeout: 20)
        let pause = uniqueButton("ttsPlayPauseButton")
        let speaking = await readrWaitUntil { pause.label == "Pause" }
        XCTAssertTrue(speaking, "The live source must reach the existing speech service")
        pause.tap()
        let paused = await readrWaitUntil { pause.label == "Resume" }
        XCTAssertTrue(paused)
        let sentence = unique("ttsCurrentSentence").label
            .replacingOccurrences(of: "Now reading: ", with: "")
        XCTAssertFalse(sentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        let mountedText = app.textViews.allElementsBoundByIndex
            .map { $0.value as? String ?? $0.label }.joined(separator: "\n")
        XCTAssertTrue(mountedText.contains(sentence), "The card must quote the actual mounted reader text")

        let bounds = app.windows.element(boundBy: 0).frame
        XCTAssertTrue(bounds.insetBy(dx: -1, dy: -1).contains(bar.frame),
                      "The whole Listen card must fit in the actual app window")
        for id in ["ttsPlayPauseButton", "ttsNextSentenceButton", "ttsPreviousSentenceButton",
                   "ttsStopButton", "ttsSpeedMenuButton", "ttsSleepTimerButton"] {
            let control = app.buttons.matching(identifier: id).element
            XCTAssertTrue(control.waitForExistence(timeout: 8), id)
            XCTAssertEqual(app.buttons.matching(identifier: id).count, 1, id)
            XCTAssertGreaterThanOrEqual(control.frame.width, 44, id)
            XCTAssertGreaterThanOrEqual(control.frame.height, 44, id)
        }
        readrCapture(app, "listen-paused-source-and-controls")

        let next = uniqueButton("ttsNextSentenceButton")
        XCTAssertTrue(next.isEnabled)
        next.tap()
        let advanced = await readrWaitUntil {
            let current = self.uniqueExisting("ttsCurrentSentence")
            return current.exists && current.label != "Now reading: \(sentence)"
        }
        XCTAssertTrue(advanced, "Next sentence must move the real speech cursor")
        if pause.label == "Pause" { pause.tap() }
        let pausedAfterNext = await readrWaitUntil { pause.label == "Resume" }
        XCTAssertTrue(pausedAfterNext)
        uniqueButton("ttsPreviousSentenceButton").tap()
        if pause.label == "Pause" { pause.tap() }
        let pausedAfterPrevious = await readrWaitUntil { pause.label == "Resume" }
        XCTAssertTrue(pausedAfterPrevious)

        uniqueButton("ttsSleepTimerButton").tap()
        let fiveMinutes = app.buttons.matching(NSPredicate(format: "label == %@", "5 min"))
        XCTAssertTrue(fiveMinutes.element.waitForHittable(timeout: 8))
        XCTAssertEqual(fiveMinutes.count, 1)
        fiveMinutes.element.tap()
        let sleep = uniqueButton("ttsSleepTimerButton")
        let timerStarted = await readrWaitUntil { (sleep.value as? String ?? "").contains("remaining") }
        XCTAssertTrue(timerStarted)
        readrCapture(app, "listen-sleep-timer-on")

        readrRevealChrome(in: app)
        uniqueButton("readerDisplayButton").tap()
        let panel = unique("readerSettingsPanel")
        let voice = app.buttons.matching(identifier: "readrNarrationVoicePicker").element
        for _ in 0..<6 {
            if voice.exists && voice.isHittable { break }
            panel.swipeUp()
        }
        XCTAssertTrue(voice.waitForHittable(timeout: 8))
        XCTAssertEqual(app.buttons.matching(identifier: "readrNarrationVoicePicker").count, 1)
        readrCapture(app, "listen-voice-in-appearance")
        uniqueButton("sheetCloseButton").tap()
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
        uniqueButton("ttsStopButton").tap()
        XCTAssertTrue(bar.waitForDisappearance(timeout: 8))
        readrCapture(app, "listen-stopped-reading-surface-restored")
        readrRevealChrome(in: app)
        uniqueButton("readerListenButton").tap()
        _ = unique("ttsControlBar", timeout: 20)
        XCTAssertEqual(uniqueButton("ttsSleepTimerButton").value as? String, "Off",
                       "A new session cannot inherit the previous session's sleep request")
        readrRevealChrome(in: app)
        uniqueButton("readerBackButton").tap()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        XCTAssertTrue(uniqueExisting("ttsControlBar").waitForDisappearance(timeout: 8),
                      "Closing the reader must stop its audio session and remove its controls")
    }

    private func uniqueExisting(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).element
    }

    private func unique(_ id: String, timeout: TimeInterval = 8) -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: id)
        XCTAssertTrue(matches.element.waitForExistence(timeout: timeout), id)
        XCTAssertEqual(matches.count, 1, id)
        return matches.element
    }

    private func uniqueButton(_ id: String) -> XCUIElement {
        let matches = app.buttons.matching(identifier: id)
        XCTAssertTrue(matches.element.waitForHittable(timeout: 8), id)
        XCTAssertEqual(matches.count, 1, id)
        return matches.element
    }
}
