import XCTest
import Vision

/// Native controls and loaded book text. Existing cases retain the speech test
/// adapter; the explicit native-audio case requires automatic Apple speech progress.
/// These UI checks do not measure audible quality or physical audio output.
@MainActor
final class ReadrNarrationInterfaceTests: XCTestCase {
    private var app: XCUIApplication!
    /// The words the card shows, in the language the case launches with.
    private var words = (pause: "Pause", resume: "Resume", reading: "Now reading: ",
                         five: "5 min", remaining: "remaining", off: "Off")

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        // XCTest's synchronous override is nonisolated and its case is not Sendable.
        // Keep this alias local; assumeIsolated checks the executor before UI access.
        nonisolated(unsafe) let testCase = self
        MainActor.assumeIsolated {
            if (testCase.testRun?.failureCount ?? 0) == 0, let app = testCase.app {
                testCase.readrCapture(app, "listen-lifecycle-end")
                app.terminate()
            }
            testCase.app = nil
        }
    }

    func testTXTListenCardUsesRealSourceAndRetainsAllTransportControls() async throws {
        try await exerciseListenCard(seed: .positionTest, dynamicType: .default, hebrew: false)
    }

    func testMarkdownListenCardFitsHebrewAccessibilityLayout() async throws {
        try await exerciseListenCard(seed: .mdMultiPage, dynamicType: .ax5, hebrew: true)
    }

    func testTXTAppleSystemSpeechAdvancesAndSupportsNativeTransportLifecycle() async throws {
        try await exerciseListenCard(seed: .positionTest, dynamicType: .default,
                                     hebrew: false, nativeAudio: true)
    }

    private func exerciseListenCard(seed: TestSeedState, dynamicType: TestDynamicType,
                                    hebrew: Bool, nativeAudio: Bool = false) async throws {
        let speechArguments = nativeAudio ? [] : ["--tts-test-mode"]
        if hebrew {
            words = (pause: "השהיה", resume: "המשך", reading: "נקרא כעת: ",
                     five: "5 דק׳", remaining: "נותרו", off: "כבוי")
        }
        app = launchApp(seed: seed, colorScheme: .light, dynamicType: dynamicType,
            resetPreferences: true, extraLaunchArguments: speechArguments + [
                "-AppleLanguages", hebrew ? "(he)" : "(en)", "-AppleLocale", hebrew ? "he_IL" : "en_US"])
        if nativeAudio {
            XCTAssertFalse(app.launchArguments.contains("--tts-test-mode"))
        }
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        uniqueButton("readerListenButton").tap()
        let bar = unique("ttsControlBar", timeout: 20)
        let pause = uniqueButton("ttsPlayPauseButton")
        let speaking = await readrWaitUntil { pause.label == self.words.pause }
        XCTAssertTrue(speaking, "The live source must reach the existing speech service")
        if nativeAudio {
            await assertAutomaticSpeechProgress("start")
        }
        pause.tap()
        let paused = await readrWaitUntil { pause.label == self.words.resume }
        XCTAssertTrue(paused)
        if nativeAudio {
            pause.tap()
            let resumed = await readrWaitUntil { pause.label == self.words.pause }
            XCTAssertTrue(resumed, "Resume must reactivate native speech")
            await assertAutomaticSpeechProgress("resume")
            pause.tap()
            let pausedAfterResume = await readrWaitUntil { pause.label == self.words.resume }
            XCTAssertTrue(pausedAfterResume)
        }
        // A right-to-left interface can put invisible direction marks around the quoted words.
        let sentence = String(String.UnicodeScalarView(unique("ttsCurrentSentence").label.unicodeScalars
            .filter { !$0.properties.isBidiControl }))
            .replacingOccurrences(of: words.reading, with: "")
        XCTAssertFalse(sentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        let sourceText: String
        let sourceSentence: String
        // TXT exposes restore diagnostics through AX with either speech provider.
        // Prove the quote against only the visible book, never the Listen card.
        if case .positionTest = seed {
            let mounted = try await recognizedTXTReaderText(expectedSentence: sentence)
            sourceText = normalizedWhitespace(mounted)
            sourceSentence = normalizedWhitespace(sentence)
        } else {
            sourceText = app.textViews.allElementsBoundByIndex
                .map { $0.value as? String ?? $0.label }.joined(separator: "\n")
            sourceSentence = sentence
        }
        XCTAssertTrue(sourceText.contains(sourceSentence),
                      "The card must quote the actual mounted reader text: \(sourceSentence.debugDescription), \(sourceText.count) characters mounted")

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
            return current.exists && !current.label.contains(sentence)
        }
        XCTAssertTrue(advanced, "Next sentence must move the real speech cursor")
        if pause.label == words.pause { pause.tap() }
        let pausedAfterNext = await readrWaitUntil { pause.label == self.words.resume }
        XCTAssertTrue(pausedAfterNext)
        uniqueButton("ttsPreviousSentenceButton").tap()
        if pause.label == words.pause { pause.tap() }
        let pausedAfterPrevious = await readrWaitUntil { pause.label == self.words.resume }
        XCTAssertTrue(pausedAfterPrevious)

        uniqueButton("ttsSleepTimerButton").tap()
        let fiveMinutes = app.buttons.matching(NSPredicate(format: "label == %@", words.five))
        XCTAssertTrue(fiveMinutes.element.waitForHittable(timeout: 8))
        XCTAssertEqual(fiveMinutes.count, 1)
        fiveMinutes.element.tap()
        let sleep = uniqueButton("ttsSleepTimerButton")
        let timerStarted = await readrWaitUntil { (sleep.value as? String ?? "").contains(self.words.remaining) }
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
        XCTAssertEqual(uniqueButton("ttsSleepTimerButton").value as? String, words.off,
                       "A new session cannot inherit the previous session's sleep request")
        if nativeAudio {
            await assertAutomaticSpeechProgress("restart-before-reader-close")
        }
        readrRevealChrome(in: app)
        uniqueButton("readerBackButton").tap()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        XCTAssertTrue(uniqueExisting("ttsControlBar").waitForDisappearance(timeout: 8),
                      "Closing the reader must stop its audio session and remove its controls")
    }

    private func assertAutomaticSpeechProgress(_ phase: String) async {
        let firstSentence = unique("ttsCurrentSentence", timeout: 30).label
        let firstText = firstSentence.replacingOccurrences(of: words.reading, with: "")
        XCTAssertFalse(firstText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        // The 100-paragraph TXT fixture has distinct consecutive sentences. No
        // transport tap occurs during this wait: state == speaking is insufficient.
        let progressed = await readrWaitUntil(timeout: 30) {
            let current = self.uniqueExisting("ttsCurrentSentence")
            guard current.exists else { return false }
            let text = current.label.replacingOccurrences(of: self.words.reading, with: "")
            return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && current.label != firstSentence
                && self.uniqueExisting("ttsPlayPauseButton").label == self.words.pause
        }
        XCTAssertTrue(progressed,
                      "Native Apple speech must advance automatically during \(phase), without Next")
        readrCapture(app, "listen-native-automatic-progress-\(phase)")
    }

    private func recognizedTXTReaderText(expectedSentence: String) async throws -> String {
        // TXT's AX value is a restore/chapter diagnostic, not its displayed text.
        // Recognize only the reader element; the Listen card cannot prove itself.
        let readers = app.textViews.matching(identifier: "txtReaderContainer")
        XCTAssertTrue(readers.element.waitForHittable(timeout: 8))
        XCTAssertEqual(readers.count, 1)
        let reader = readers.element
        let readerFrame = reader.frame
        let cardFrame = unique("ttsControlBar").frame
        XCTAssertFalse(readerFrame.intersects(cardFrame),
                       "The OCR crop must exclude the Listen card")
        let screenshot = reader.screenshot()
        let crop = XCTAttachment(screenshot: screenshot)
        crop.name = "listen-native-reader-only-source-crop"
        crop.lifetime = .keepAlways
        add(crop)
        let pngData = screenshot.pngRepresentation
        // Vision works away from XCTest's MainActor. Only the image enters
        // recognition; the expected sentence never biases the OCR request.
        let lines = try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["en-US"]
            request.usesLanguageCorrection = false
            try VNImageRequestHandler(data: pngData, options: [:]).perform([request])
            return (request.results ?? []).sorted {
                if $0.boundingBox.midY != $1.boundingBox.midY {
                    return $0.boundingBox.midY > $1.boundingBox.midY
                }
                return $0.boundingBox.minX < $1.boundingBox.minX
            }.compactMap { $0.topCandidates(1).first?.string }
        }.value
        let recognized = lines.joined(separator: "\n")
        let proof = XCTAttachment(string:
            "Reader frame: \(readerFrame)\nListen card frame: \(cardFrame)\n" +
            "Actual current sentence: \(expectedSentence)\nReader-only OCR:\n\(recognized)")
        proof.name = "listen-native-reader-only-source-ocr"
        proof.lifetime = .keepAlways
        add(proof)
        XCTAssertFalse(normalizedWhitespace(recognized).isEmpty,
                       "The actual reader crop must yield readable text")
        return recognized
    }

    private func normalizedWhitespace(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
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
