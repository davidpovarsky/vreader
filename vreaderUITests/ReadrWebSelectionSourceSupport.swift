import XCTest

@MainActor
extension ReadrWebSelectionInterfaceTests {
    enum Engine: String {
        case readium, foliate, legacy

        var seed: TestSeedState { self == .foliate ? .azw3Fixture : .epubFixture }
        var format: String { self == .foliate ? "azw3" : "epub" }
        var rendererID: String {
            switch self {
            case .readium: "readiumEPUBNavigator"
            case .foliate: "foliateReaderWebView"
            case .legacy: "epubReaderContainer"
            }
        }
        var arguments: [String] {
            ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--reader-default-layout=paged",
             "-com.vreader.featureFlags.readiumEPUBEngine", self == .readium ? "YES" : "NO"]
        }
        var noteEditorID: String { self == .legacy ? "epubNoteTextEditor" : "addNoteTextEditor" }
        var noteCancelID: String { self == .legacy ? "epubNoteCancelButton" : "addNoteCancel" }
        var noteSaveID: String { self == .legacy ? "epubNoteSaveButton" : "addNoteSave" }
        var fixtureReceipt: String {
            self == .foliate
                ? "fixture=mini-azw3.azw3\nbytes=128650\nsha256=fadbaa44ae1f5130992b0c9fa795b90796900c6b56b9d19af4d49c5dccf27d33"
                : "fixture=mini-epub3.epub\nbytes=2198\nsha256=f284fd074ccd1d3c1a78985464d9e1be27975f4029f3c2ddef8428ca10684af4"
        }
    }

    struct SourceBlock {
        let text: String
        let frame: CGRect
    }

    enum WebSelectionFailure: Error { case sourceUnavailable }

    func launchWebFixture() {
        // Both existing seeds write the bundled file and use the real disk
        // store. The second launch preserves that seed rather than rewriting it.
        let clean = launchApp(seed: engine.seed, colorScheme: .light, resetPreferences: true,
                              extraLaunchArguments: engine.arguments)
        clean.terminate()
        app = launchApp(seed: .keepExisting, colorScheme: .light,
                        extraLaunchArguments: engine.arguments)
        let receipt = XCTAttachment(string:
            "route=\(engine.rawValue)\nrenderer=\(engine.rendererID)\n\(engine.fixtureReceipt)\n"
                + "fixtureHashScope=committed bundled bytes; seeded book ID is captured from UI\n")
        receipt.name = "\(engine.rawValue)-bundled-fixture-route"
        receipt.lifetime = .keepAlways
        add(receipt)
    }

    private var webRendererQuery: XCUIElementQuery {
        // The legacy SwiftUI container and its WKWebView expose the same
        // identifier. Require one native web surface with actual text.
        if engine == .legacy {
            return app.webViews.matching(identifier: engine.rendererID)
        }
        return app.descendants(matching: .any).matching(identifier: engine.rendererID)
    }

    func webRenderer() -> XCUIElement {
        let expected = webRendererQuery
        XCTAssertTrue(expected.element.waitForExistence(timeout: 25),
                      "The actual selected engine root must mount, not merely accept a launch flag")
        XCTAssertEqual(expected.count, 1)
        for other in [Engine.readium, .foliate, .legacy] where other != engine {
            XCTAssertFalse(app.descendants(matching: .any)
                .matching(identifier: other.rendererID).element.exists,
                "A different reader engine must not satisfy this route")
        }
        XCTAssertFalse(expected.element.frame.intersection(app.windows.element(boundBy: 0).frame).isEmpty)
        return expected.element
    }

    func visibleSourceElements() -> [XCUIElement] {
        let renderer = webRendererQuery.element
        guard renderer.exists else { return [] }
        let viewport = renderer.frame.intersection(app.windows.element(boundBy: 0).frame)
        return renderer.descendants(matching: .staticText).allElementsBoundByIndex.filter { element in
            let text = element.label, frame = element.frame
            return element.isHittable && text.count >= 60 && text.count <= 2_000
                && frame.width > 80 && frame.height > 14 && frame.height < viewport.height * 0.7
                && viewport.insetBy(dx: -1, dy: -1).contains(frame)
        }.sorted { $0.frame.minY == $1.frame.minY
            ? $0.frame.minX < $1.frame.minX : $0.frame.minY < $1.frame.minY }
    }

    func sourceBlock(excluding excluded: Set<String>) async throws -> SourceBlock {
        let ready = await readrWaitUntil(timeout: 25) {
            self.visibleSourceElements().contains { !excluded.contains($0.label) }
        }
        readrCapture(app, "\(engine.rawValue)-actual-source-before-long-press")
        guard ready, let element = visibleSourceElements().first(where: { !excluded.contains($0.label) }) else {
            XCTFail("No distinct, fully visible source block is reachable through the actual web AX tree")
            throw WebSelectionFailure.sourceUnavailable
        }
        return SourceBlock(text: element.label, frame: element.frame)
    }

    func selectWebText(_ source: SourceBlock) throws -> String {
        // Locate the captured source again after sheets/search have dismissed.
        // The gesture uses its current real AX bounds, never a fixed screen point.
        let candidates = visibleSourceElements().filter { $0.label == source.text }
        guard candidates.count == 1, let element = candidates.first else {
            readrCapture(app, "\(engine.rawValue)-source-reselection-unavailable")
            XCTFail("The captured source block must remain uniquely visible before the native gesture")
            throw WebSelectionFailure.sourceUnavailable
        }
        let actualFrame = element.frame
        element.press(forDuration: 1.2)
        XCTAssertTrue(webElement("selectionPopover").waitForExistence(timeout: 15))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "selectionPopover").count, 1)
        XCTAssertFalse(app.menuItems["Copy"].exists, "The system menu must not duplicate the shared menu")
        webButton("selectionPopoverMore").tap()
        let showText = webButton("selectionPopoverShowText")
        // A native menu can open upwards over the toolbar. Tap the center
        // of this action's live bounds once and verify both state changes.
        let actionFrame = showText.frame
        XCTAssertTrue(app.windows.firstMatch.frame.contains(actionFrame))
        readrCapture(app, "\(engine.rawValue)-before-show-text")
        showText.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(showText.waitForDisappearance(timeout: 5), "Selected text menu stayed open")
        let preview = webElement("selectionPopoverPreview")
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        let selected = preview.label
        XCTAssertFalse(selected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        XCTAssertTrue(source.text.contains(selected),
                      "The shared menu must carry an exact substring of the actual selected source block")
        let evidence = XCTAttachment(string:
            "renderer=\(engine.rendererID)\ncapturedFrame=\(source.frame)\ngestureFrame=\(actualFrame)\n"
                + "source=\(source.text)\nselected=\(selected)\n")
        evidence.name = "\(engine.rawValue)-real-long-press-source-witness"
        evidence.lifetime = .keepAlways
        add(evidence)
        readrCapture(app, "\(engine.rawValue)-real-shared-selection-menu")
        return selected
    }

    var webBookRows: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format:
            "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"))
    }

    func webElement(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).element
    }

    func webButton(_ id: String) -> XCUIElement {
        let matches = app.buttons.matching(identifier: id)
        XCTAssertTrue(matches.element.waitForHittable(timeout: 8), id)
        XCTAssertEqual(matches.count, 1, id)
        return matches.element
    }
}
