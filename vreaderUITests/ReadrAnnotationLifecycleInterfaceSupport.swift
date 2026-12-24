import XCTest

@MainActor
extension ReadrAnnotationLifecycleInterfaceTests {
    func annChooseSinglePage() async throws {
        readrRevealChrome(in: app)
        annButton("readerDisplayButton").tap()
        let panel = annUnique("readerSettingsPanel")
        let choice = app.buttons["readrLayout_singlePage"]
        for _ in 0..<8 {
            if choice.exists && choice.isHittable { break }
            panel.swipeUp()
        }
        XCTAssertTrue(choice.waitForHittable(timeout: 8))
        choice.tap()
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
        let column = app.textViews.matching(identifier: "nativeTextPagedColumn0")
        let loaded = await readrWaitUntil(timeout: 20) {
            column.count == 1 && column.element.isHittable
                && (column.element.value as? String ?? "").count > 40
        }
        XCTAssertTrue(loaded, "The real TextKit source must be loaded before selecting")
        XCTAssertFalse(app.textViews["nativeTextPagedColumn1"].exists)
    }

    func annSelectionPoint() -> XCUICoordinate {
        app.textViews["nativeTextPagedColumn0"]
            .coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.24))
    }

    func annSelectNativeText() async throws -> String {
        let column = app.textViews["nativeTextPagedColumn0"]
        XCTAssertTrue(column.waitForHittable(timeout: 10))
        let source = try XCTUnwrap(column.value as? String)
        annSelectionPoint().press(forDuration: 1.2)
        _ = annUnique("selectionPopover", timeout: 15)
        XCTAssertFalse(app.menuItems["Copy"].exists,
                       "The system Copy menu must not duplicate the shared annotation strip")
        annButton("selectionPopoverMore").tap()
        annButton("selectionPopoverShowText").tap()
        let selected = annUnique("selectionPopoverPreview").label
        XCTAssertFalse(selected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        XCTAssertTrue(source.contains(selected), "Preview must be an exact substring of the actual source")
        return selected
    }

    func annAssertActualPasteEquals(_ selected: String) async throws {
        readrRevealChrome(in: app)
        annButton("readerSearchButton").tap()
        let field = readrReaderSearchField(in: app)
        let clear = readrSearchClearButton(in: app)
        if clear.exists && clear.isHittable { clear.tap() }
        field.tap()
        field.press(forDuration: 1.0)
        let ready = await readrWaitUntil {
            self.app.menuItems["Paste"].isHittable || self.app.buttons["Paste"].isHittable
        }
        XCTAssertTrue(ready, "The app's own copied text must be available through native Paste")
        let paste = app.menuItems["Paste"].isHittable ? app.menuItems["Paste"] : app.buttons["Paste"]
        paste.tap()
        let copiedExactly = await readrWaitUntil { field.value as? String == selected }
        XCTAssertTrue(copiedExactly, "Copy must preserve the selected source text without normalization")
        readrCapture(app, "annotation-copy-verified-by-native-paste")
        readrSearchCloseButton(in: app).tap()
        XCTAssertTrue(field.waitForDisappearance(timeout: 8))
    }

    func annOpenNotes() async {
        readrRevealChrome(in: app)
        annButton("readerNotesButton").tap()
        _ = annUnique("highlightsSheet", timeout: 15)
        readrChooseHighlightFilter("highlightsSheetFilterHighlights", in: app)
    }

    func annOpenOnlyPersistedHighlight() async throws -> XCUIElement {
        await annOpenNotes()
        let loaded = await readrWaitUntil(timeout: 15) {
            self.annHighlightCards().count == 1 && self.annHighlightCards().element.exists
        }
        XCTAssertTrue(loaded, "One selection-color action must create exactly one persisted highlight")
        let card = annHighlightCards().element
        let rawID = String(card.identifier.dropFirst("highlightCard-".count))
        XCTAssertNotNil(UUID(uuidString: rawID), "The row must expose the real persisted highlight ID")
        return card
    }

    func annCloseNotes() {
        let panel = annUnique("highlightsSheet")
        readrCloseHighlights(in: app)
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
    }

    func annReopenBook(bookID: String, dynamicType: TestDynamicType) async throws {
        readrRevealChrome(in: app)
        annButton("readerBackButton").tap()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        app.terminate()
        app = launchApp(seed: .keepExisting, colorScheme: .light, dynamicType: dynamicType,
            extraLaunchArguments: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        readrShowAllBooks(in: app)
        XCTAssertTrue(annBooks().element.waitForHittable(timeout: 15))
        XCTAssertEqual(annBooks().count, 1)
        XCTAssertEqual(annBooks().element.identifier, bookID)
        readrOpenBook(in: app)
        XCTAssertTrue(app.textViews["nativeTextPagedColumn0"].waitForHittable(timeout: 15))
    }

    func annBooks() -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"))
    }

    func annHighlightCards() -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'highlightCard-'"))
    }

    func annPopoverMatches() -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == 'highlightPopoverCard' OR identifier == 'highlightPopoverSheet'"))
    }

    func annPopover() -> XCUIElement {
        let matches = annPopoverMatches()
        XCTAssertTrue(matches.element.waitForExistence(timeout: 12))
        XCTAssertEqual(matches.count, 1, "Only one live highlight surface may be presented")
        return matches.element
    }

    func annUnique(_ id: String, timeout: TimeInterval = 8) -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: id)
        XCTAssertTrue(matches.element.waitForExistence(timeout: timeout), id)
        XCTAssertEqual(matches.count, 1, id)
        return matches.element
    }

    func annButton(_ id: String) -> XCUIElement {
        let matches = app.buttons.matching(identifier: id)
        XCTAssertTrue(matches.element.waitForHittable(timeout: 8), id)
        XCTAssertEqual(matches.count, 1, id)
        return matches.element
    }
}
