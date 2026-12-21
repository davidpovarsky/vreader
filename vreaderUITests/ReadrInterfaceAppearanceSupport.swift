import XCTest

@MainActor
extension XCTestCase {
    func readrVerifyAppearanceControls(in app: XCUIApplication) async throws {
        for label in ["Paper theme", "Sepia theme", "Dark theme", "OLED theme", "Photo theme"] {
            let matches = app.buttons.matching(NSPredicate(format: "label == %@", label))
            XCTAssertTrue(matches.firstMatch.waitForHittable(timeout: 5), label)
            XCTAssertEqual(matches.count, 1, "Every retained theme has one actual control")
            XCTAssertTrue(app.windows.firstMatch.frame.contains(matches.firstMatch.frame))
        }
        let larger = app.buttons["readrFontLarger"]
        let smaller = app.buttons["readrFontSmaller"]
        XCTAssertTrue(larger.waitForHittable(timeout: 5))
        XCTAssertTrue(smaller.waitForHittable(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "readrFontLarger").count, 1)
        XCTAssertEqual(app.buttons.matching(identifier: "readrFontSmaller").count, 1)
        let original = try XCTUnwrap(Double((larger.value as? String) ?? ""),
                                     "The stepper exposes the real stored point size")
        XCTAssertEqual(Double((smaller.value as? String) ?? ""), original)
        let slider = app.sliders["Font size"]
        XCTAssertTrue(slider.waitForHittable(timeout: 5), "The existing font-size slider remains available")
        // The native representation reports the actual stored point size,
        // not an empty proxy value or a normalized percentage.
        let initialSliderReady = await readrWaitUntil {
            Double((slider.value as? String) ?? "") == original
        }
        readrCapture(app, "reader-display-before-initial-slider-assertion")
        XCTAssertTrue(initialSliderReady, "Slider and stepper must expose the same stored point size")
        let originalSliderValue = try XCTUnwrap(Double((slider.value as? String) ?? ""),
                                               "The native slider must expose a numeric font size")
        XCTAssertEqual(originalSliderValue, original)
        larger.tap()
        let increased = await readrWaitUntil {
            Double((larger.value as? String) ?? "") == original + 1
                && Double((slider.value as? String) ?? "") == original + 1
        }
        readrCapture(app, "reader-display-before-increased-slider-assertion")
        XCTAssertTrue(increased, "Larger must update both controls through the existing binding by one point")
        XCTAssertEqual(Double((slider.value as? String) ?? ""), original + 1,
                       "The preserved slider must expose the exact increased point size")
        smaller.tap()
        let restored = await readrWaitUntil {
            Double((larger.value as? String) ?? "") == original
                && Double((slider.value as? String) ?? "") == originalSliderValue
        }
        readrCapture(app, "reader-display-font-roundtrip")
        XCTAssertTrue(restored, "Smaller must restore both controls to the original value")
        XCTAssertEqual(Double((slider.value as? String) ?? ""), original)
        XCTAssertTrue(app.buttons["readrFontFamilyMenu"].waitForHittable(timeout: 5))

        let panel = readrPresentationPanel("readerSettingsPanel", in: app)
        readrTap("sheetCloseButton", in: app)
        XCTAssertTrue(panel.waitForDisappearance(timeout: 5))
        readrRevealChrome(in: app)
        readrTap("readerDisplayButton", in: app)
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["readrFontLarger"].waitForHittable(timeout: 5))
        let reopened = await readrWaitUntil {
            Double((app.buttons["readrFontLarger"].value as? String) ?? "") == original
                && Double((app.sliders["Font size"].value as? String) ?? "") == originalSliderValue
        }
        readrCapture(app, "reader-display-before-reopened-binding-assertions")
        XCTAssertTrue(reopened, "Both controls must retain the restored point size after reopening")
        XCTAssertEqual(Double((app.buttons["readrFontLarger"].value as? String) ?? ""), original,
                       "Closing and reopening Display must retain the restored setting")
        XCTAssertEqual(Double((app.sliders["Font size"].value as? String) ?? ""), originalSliderValue)
    }

    func readrWaitUntil(
        timeout: TimeInterval = 8, _ condition: @escaping @MainActor () -> Bool
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return condition()
    }
}
