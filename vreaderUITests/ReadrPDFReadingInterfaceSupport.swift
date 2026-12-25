import XCTest

@MainActor
extension ReadrPDFReadingInterfaceTests {
    func launchPDFReadingApp() -> XCUIApplication {
        launchApp(seed: .keepExisting, colorScheme: .light, extraLaunchArguments: [
            "--disable-kindle-convert", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ])
    }

    func importPDFReadingFixture(named filename: String) async throws {
        let path = try XCTUnwrap(ProcessInfo.processInfo.environment["READR_PDF_FIXTURE_PATH"],
                                "The native runner must select this case's real PDF fixture")
        XCTAssertTrue(path.hasPrefix("/"))
        let url = URL(fileURLWithPath: path)
        XCTAssertEqual(url.lastPathComponent, filename)
        app.open(url)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        showPDFReadingLibrary()
        let imported = await readrWaitUntil(timeout: 30) { self.pdfBookMatches.count == 1 }
        XCTAssertTrue(imported, "Exactly one real PDF must be imported into the isolated library")
    }

    private func showPDFReadingLibrary(file: StaticString = #filePath, line: UInt = #line) {
        let header = app.descendants(matching: .any).matching(identifier: "readrLibraryHeader").firstMatch
        let hebrew = app.launchArguments.contains("(he)")
        let allBooks = header.staticTexts[hebrew ? "ספרייה" : "Library"]
        if !allBooks.exists || !allBooks.isHittable {
            readrSelectSidebarDestination("readrSidebarLibrary", in: app, file: file, line: line)
        }
        XCTAssertTrue(allBooks.waitForHittable(timeout: 20),
                      "All Books must present its own visible destination", file: file, line: line)
        let home = app.descendants(matching: .any).matching(identifier: "readrHomeView").firstMatch
        XCTAssertFalse(home.exists && home.isHittable, "The Home shelves must be inactive", file: file, line: line)
    }

    var pdfBookMatches: XCUIElementQuery {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'"
        ))
    }

    func openPDFReadingBook(surface: String) throws -> String {
        showPDFReadingLibrary()
        XCTAssertTrue(pdfBookMatches.element.waitForHittable(timeout: 20))
        XCTAssertEqual(pdfBookMatches.count, 1)
        let book = pdfBookMatches.element
        let id = book.identifier
        XCTAssertTrue(id.hasPrefix("bookCard_pdf:") || id.hasPrefix("bookRow_pdf:"))
        book.tap()
        _ = pdfUnique(surface, timeout: 30)
        let loading = app.descendants(matching: .any).matching(identifier: "pdfReaderLoading").element
        XCTAssertTrue(loading.waitForDisappearance(timeout: 30),
                      "PDF content must not remain hidden by the loading overlay")
        XCTAssertFalse(loading.exists, "A completed PDF open must not restart loading")
        for id in ["pdfReaderError", "pdfPasswordField", "fingerprintErrorView", "unsupportedFormatView"] {
            XCTAssertFalse(app.descendants(matching: .any).matching(identifier: id).element.exists, id)
        }
        return id
    }

    func choosePDFMode(_ title: String, normalizeScroll: Bool = false) async {
        readrRevealChrome(in: app)
        pdfButton("readerDisplayButton").tap()
        var panel = pdfUnique("readerSettingsPanel")
        if normalizeScroll {
            let scroll = app.buttons["readrLayout_scroll"]
            for _ in 0..<8 {
                if scroll.exists && scroll.isHittable { break }
                panel.swipeUp()
            }
            XCTAssertTrue(scroll.waitForHittable(timeout: 5))
            if !scroll.isSelected {
                // The existing layout control commits and dismisses Appearance.
                // Observe that real completion before opening the mode picker.
                scroll.tap()
                XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
                readrRevealChrome(in: app)
                pdfButton("readerDisplayButton").tap()
                panel = pdfUnique("readerSettingsPanel")
            }
            XCTAssertTrue(scroll.isSelected)
        }
        let modes = app.segmentedControls.matching(identifier: "readrPDFDisplayMode")
        for _ in 0..<8 {
            if modes.element.exists && modes.element.isHittable { break }
            panel.swipeUp()
        }
        XCTAssertTrue(modes.element.waitForHittable(timeout: 8))
        XCTAssertEqual(modes.count, 1)
        // Callers name the mode in English; several of them run the app in Hebrew.
        let hebrew = ["Original pages": "עמודי המקור", "Reading view": "תצוגת קריאה"]
        let choice = modes.element.buttons.matching(
            NSPredicate(format: "label IN %@", [title, hebrew[title] ?? title]))
        XCTAssertTrue(choice.element.waitForHittable(timeout: 5))
        XCTAssertEqual(choice.count, 1)
        if !choice.element.isSelected { choice.element.tap() }
        // On iPad the bar is rebuilt for the other view and takes its popover along;
        // the view itself then shows which one was selected.
        let surface = app.descendants(matching: .any).matching(
            identifier: title == "Reading view" ? "pdfReadingView" : "pdfPageIndicator").firstMatch
        let selected = await readrWaitUntil {
            // Reading view adds text settings above this control, which can push it out of the panel.
            surface.exists || (choice.element.exists && choice.element.isSelected)
        }
        XCTAssertTrue(selected, "The visible PDF display control must select \(title)")
        readrCapture(app, title == "Reading view" ? "pdf-display-reading-choice" : "pdf-display-original-choice")
        guard panel.exists else { return }
        // Done scrolls with the short iPad popover.
        let done = app.buttons["sheetCloseButton"]
        for _ in 0..<4 where !(done.exists && done.isHittable) { panel.swipeDown() }
        pdfButton("sheetCloseButton").tap()
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
    }

    func searchForUniquePDFAnchor(_ query: String, submitWithReturn: Bool = false) async throws {
        readrRevealChrome(in: app)
        pdfButton("readerSearchButton").tap()
        let field = readrReaderSearchField(in: app)
        let unavailable = app.descendants(matching: .any).matching(identifier: "pdfSearchUnavailable").element
        XCTAssertTrue(unavailable.waitForDisappearance(timeout: 30),
                      "Search must use the prepared live PDF text source")
        let clear = readrSearchClearButton(in: app)
        if clear.exists && clear.isHittable { clear.tap() }
        field.tap()
        field.typeText(query)
        if submitWithReturn {
            // Return intentionally navigates the current field's first result
            // and closes Search. The caller verifies the exact original page.
            field.typeText("\n")
            XCTAssertTrue(field.waitForDisappearance(timeout: 30))
            readrCapture(app, "pdf-search-current-query-return")
            return
        }
        let results = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'searchResult_'"))
        let ready = await readrWaitUntil(timeout: 30) { results.count == 1 && results.element.isHittable }
        XCTAssertTrue(ready, "The unique live-page query must produce one reachable result")
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "pdfSearchUnavailable").element.exists)
        readrCapture(app, "pdf-search-unique-live-page-anchor")
        results.element.tap()
        XCTAssertTrue(field.waitForDisappearance(timeout: 10))
    }

    func assertOriginalPage(_ page: Int, total: Int) async {
        let indicator = pdfUnique("pdfPageIndicator", timeout: 20)
        let hebrew = app.launchArguments.contains("(he)")
        let expected = hebrew ? "עמוד \(page) מתוך \(total)" : "Page \(page) of \(total)"
        let matches = await readrWaitUntil(timeout: 15) { self.pdfSpokenLabel(indicator) == expected }
        XCTAssertTrue(matches, "Expected \(expected); observed \(indicator.label)")
    }

    /// The label without the invisible marks that keep its numbers in order in Hebrew.
    func pdfSpokenLabel(_ element: XCUIElement) -> String {
        element.label.filter { !["\u{2066}", "\u{2067}", "\u{2068}", "\u{2069}"].contains($0) }
    }

    func assertReadingPage(_ page: Int, total: Int) async {
        _ = pdfUnique("pdfReadingView", timeout: 20)
        let indicator = pdfUnique("pdfReadingPageLabel")
        let hebrew = app.launchArguments.contains("(he)")
        let expected = hebrew ? "עמוד PDF \(page) מתוך \(total)" : "PDF page \(page) of \(total)"
        let matches = await readrWaitUntil(timeout: 15) { self.pdfSpokenLabel(indicator) == expected }
        XCTAssertTrue(matches, "Expected \(expected); observed \(indicator.label)")
    }

    func pdfUnique(_ id: String, timeout: TimeInterval = 8) -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: id)
        XCTAssertTrue(matches.element.waitForExistence(timeout: timeout), id)
        XCTAssertEqual(matches.count, 1, "One PDF reading element: \(id)")
        return matches.element
    }

    func pdfButton(_ id: String) -> XCUIElement {
        let matches = app.buttons.matching(identifier: id)
        XCTAssertTrue(matches.element.waitForHittable(timeout: 8), id)
        XCTAssertEqual(matches.count, 1, "One PDF reading action: \(id)")
        return matches.element
    }
}
