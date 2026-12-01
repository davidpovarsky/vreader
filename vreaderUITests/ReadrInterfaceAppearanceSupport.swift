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

    func readrVerifyProviderDraftCancel(in app: XCUIApplication) {
        readrScrollTo("aiProvidersNavLink", in: app).tap()
        let navigation = app.navigationBars["AI Providers"]
        XCTAssertTrue(navigation.waitForExistence(timeout: 5))
        XCTAssertEqual(app.navigationBars.matching(identifier: "AI Providers").count, 1)
        let emptyStates = app.descendants(matching: .any)
            .matching(identifier: "aiProvidersEmptyState")
        let empty = emptyStates.firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        XCTAssertEqual(emptyStates.count, 1)
        let profiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'providerProfileRow_'"))
        XCTAssertEqual(profiles.count, 0)
        readrCapture(app, "settings-providers-empty")
        readrTap("emptyAddProviderButton", in: app)
        XCTAssertTrue(app.navigationBars["Add Provider"].waitForExistence(timeout: 5))
        let name = app.textFields["editProviderName"]
        XCTAssertTrue(name.waitForHittable(timeout: 5))
        name.tap()
        name.typeText("Readr UI discarded draft")
        readrCapture(app, "settings-provider-draft")
        readrTap("editProviderCancel", in: app)
        XCTAssertTrue(app.navigationBars["Add Provider"].waitForDisappearance(timeout: 5))
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        XCTAssertEqual(profiles.count, 0, "Cancel must not create a provider profile")
        readrTap("emptyAddProviderButton", in: app)
        XCTAssertTrue(name.waitForHittable(timeout: 5))
        XCTAssertFalse(((name.value as? String) ?? "").contains("Readr UI discarded draft"),
                       "An explicitly cancelled draft must not leak into the next editor")
        readrTap("editProviderCancel", in: app)
        XCTAssertTrue(navigation.waitForExistence(timeout: 5))
        let back = navigation.buttons.matching(NSPredicate(format: "label == 'Back' OR label == 'Settings'"))
        XCTAssertTrue(back.firstMatch.waitForHittable(timeout: 5))
        XCTAssertEqual(back.count, 1)
        back.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        XCTAssertTrue(readrSettingsDoneButton(in: app).isHittable)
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
