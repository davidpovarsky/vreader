import XCTest

@MainActor
extension ReadrWebSelectionInterfaceTests {
    func assertNativePaste(_ selected: String) async throws {
        readrRevealChrome(in: app)
        webButton("readerSearchButton").tap()
        let field = webElement("searchTextField")
        XCTAssertTrue(field.waitForHittable(timeout: 8))
        let clear = app.buttons["searchClearButton"]
        if clear.exists && clear.isHittable { clear.tap() }
        field.tap()
        field.press(forDuration: 1)
        let pasteReady = await readrWaitUntil {
            self.app.menuItems["Paste"].isHittable || self.app.buttons["Paste"].isHittable
        }
        XCTAssertTrue(pasteReady, "Verify Copy through the actual native Paste action")
        let paste = app.menuItems["Paste"].isHittable ? app.menuItems["Paste"] : app.buttons["Paste"]
        paste.tap()
        let exact = await readrWaitUntil { field.value as? String == selected }
        XCTAssertTrue(exact, "The clipboard must preserve the exact source selection")
        readrCapture(app, "\(engine.rawValue)-copy-verified-through-native-paste")
        // Do not submit a search or assume that a selected word has one result.
        webButton("searchCancelButton").tap()
        XCTAssertTrue(field.waitForDisappearance(timeout: 8))
    }

    func openWebNotes() async {
        readrRevealChrome(in: app)
        webButton("readerNotesButton").tap()
        XCTAssertTrue(webElement("highlightsSheet").waitForExistence(timeout: 15))
        readrChooseHighlightFilter("highlightsSheetFilterHighlights", in: app)
    }

    func closeWebNotes() {
        let sheet = webElement("highlightsSheet")
        readrCloseHighlights(in: app)
        XCTAssertTrue(sheet.waitForDisappearance(timeout: 8))
    }

    func persistedHighlightIDs(count: Int) async throws -> Set<UUID> {
        let rows = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH 'highlightCard-'"))
        let ready = await readrWaitUntil(timeout: 15) { rows.count == count }
        XCTAssertTrue(ready, "Each actual create must contribute exactly one persisted highlight record")
        let ids = try rows.allElementsBoundByIndex.map { element in
            try XCTUnwrap(UUID(uuidString: String(element.identifier.dropFirst("highlightCard-".count))))
        }
        XCTAssertEqual(ids.count, count)
        XCTAssertEqual(Set(ids).count, count, "Count real UUIDs, not duplicate accessibility text nodes")
        return Set(ids)
    }

    func assertRecord(id: UUID, quote: String, note: String?) {
        let card = webElement("highlightCard-\(id.uuidString)")
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        // XCUIElementQuery's identifier subscript rejects text over 128
        // characters. Compare full labels within this UUID's card instead.
        func assertLabel(_ text: String, _ message: String) {
            let labels = card.staticTexts.matching(NSPredicate(format: "label == %@", text))
            XCTAssertTrue(labels.firstMatch.waitForExistence(timeout: 8), message)
            XCTAssertEqual(labels.count, 1, message)
            XCTAssertEqual(labels.firstMatch.label, text, message)
        }
        assertLabel("“\(quote)”", "The saved record must retain the exact selected source excerpt")
        if let note {
            assertLabel(note, "The saved note must retain its Unicode draft after persistence")
        }
    }

    func reopenWebBook(bookID: String) async throws {
        readrRevealChrome(in: app)
        webButton("readerBackButton").tap()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 10))
        app.terminate()
        app = launchApp(seed: .keepExisting, colorScheme: .light,
                        extraLaunchArguments: engine.arguments)
        readrShowAllBooks(in: app)
        XCTAssertTrue(webBookRows.element.waitForHittable(timeout: 15))
        XCTAssertEqual(webBookRows.count, 1)
        XCTAssertEqual(webBookRows.element.identifier, bookID)
        readrOpenBook(in: app)
    }
}
