import UIKit
import Vision
import XCTest

/// Structural acceptance for the corrective Readr composition. These checks
/// intentionally reject the earlier palette-only Library/reader arrangement.
@MainActor
final class ReadrInterfaceStructureTests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        // A failed asynchronous assertion can leave XCTest waiting for the
        // main actor during teardown. Use the same synchronous path as window tests.
        nonisolated(unsafe) let testCase = self
        MainActor.assumeIsolated {
            if (testCase.testRun?.failureCount ?? 0) == 0,
               let app = testCase.app, app.state == .runningForeground {
                testCase.readrCapture(app, "structure-end")
                app.terminate()
                XCUIDevice.shared.orientation = .portrait
            }
            testCase.app = nil
        }
    }

    func testHomeUsesSeparateHorizontalReadingShelves() async throws {
        // Both books have real TXT backing files. No fabricated last-read state.
        app = readrLaunch(seed: .twoBooks)
        let home = exactElement("readrHomeView")
        XCTAssertTrue(home.waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["readrHomeTitle"].label, "Explore",
                       "The page is titled as its tab")
        // The section's header leads to all of it, so it is a button.
        let header = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'home.row.header.' AND label == 'Recently Added'")).firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        let recent = exactElement("recentlyAddedRail")
        let recentCards = recent.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'recentCard_'"))
        XCTAssertTrue(recentCards.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(recentCards.count, 2)
        assertHorizontal(recentCards)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bookCard_'" )).count, 0,
                       "Home shelves must not be the All Books grid with a different title")
        let keys = recentCards.allElementsBoundByIndex.map { String($0.identifier.dropFirst("recentCard_".count)) }
        XCTAssertEqual(Set(keys).count, 2)
        readrCapture(app, "home-recently-added-real-books")

        for key in keys {
            let card = recent.buttons["recentCard_" + key]
            for _ in 0..<5 where !recent.isHittable { home.swipeUp() }
            for _ in 0..<4 where !card.isHittable { recent.swipeLeft() }
            XCTAssertTrue(card.waitForHittable(timeout: 5))
            card.tap()
            readrRevealChrome(in: app)
            XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 25),
                          "Open the real TXT document before claiming it was read")
            XCTAssertFalse(app.descendants(matching: .any)["txtReaderError"].exists)
            readrTap("readerBackButton", in: app)
            XCTAssertTrue(home.waitForExistence(timeout: 8))
        }
        let continuing = exactElement("continueReadingRail")
        let continueCards = continuing.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'continueCard_'"))
        let bothAppear = await readrWaitUntil { continueCards.count == 2 }
        XCTAssertTrue(bothAppear, "Real open/Back must populate Continue Reading from existing state")
        assertHorizontal(continueCards)
        XCTAssertEqual(Set(continueCards.allElementsBoundByIndex.map {
            String($0.identifier.dropFirst("continueCard_".count))
        }), Set(keys))
        XCTAssertEqual(continueCards.firstMatch.identifier, "continueCard_" + keys[1],
                       "Continue Reading must put the most recently opened book first")
        XCTAssertEqual(recentCards.count, 2,
                       "The supplied Home reference retains Recently Added even when a book was opened")
        for key in keys {
            XCTAssertEqual(app.buttons.matching(identifier: "continueCard_" + key).count, 1)
            XCTAssertEqual(app.buttons.matching(identifier: "recentCard_" + key).count, 1)
        }
        for _ in 0..<5 where !continueCards.firstMatch.isHittable { home.swipeDown() }
        XCTAssertTrue(continueCards.firstMatch.waitForHittable(timeout: 5))
        readrCapture(app, "home-continue-and-recently-added")
    }

    func testYueduLegadoManualSourceActivationEditAndPersistence() {
        let url = "http://127.0.0.1:18689/legado-manual"
        let name = "Yuedu P0 Manual Source"
        let group = "Yuedu P0 Manual Group"
        openLegadoInFreshSession()
        removeLeftoverLegadoFixtures()
        XCTAssertFalse(exactElement("bookSource_" + url, requireExistence: false).exists,
                       "Use an isolated app container without the manual fixture")
        // Import must be reachable with no source stored, from the page and from "+".
        XCTAssertTrue(app.buttons["bookSourceLegadoImport"].waitForHittable(timeout: 8),
                      "With every source removed the empty page offers the import")
        assertImportInAddMenu()
        readrTap("bookSourceAdd", in: app)
        readrTap("bookSourceCreate", in: app)
        XCTAssertTrue(app.navigationBars["New Source"].waitForExistence(timeout: 8))
        let save = app.buttons["bookSourceSaveButton"]
        XCTAssertTrue(save.wait(for: \.isEnabled, toEqual: false, timeout: 8))
        typeLegadoField("bookSourceURLField", text: url)
        typeLegadoField("bookSourceNameField", text: name)
        saveLegadoEditor()
        XCTAssertTrue(legadoRow(url, name: name).isHittable)
        assertLegadoEnabled(name, expected: true)
        // And with one stored, when the empty page and its button are gone.
        XCTAssertFalse(app.buttons["bookSourceLegadoImport"].exists)
        assertImportInAddMenu()
        readrCapture(app, "yuedu-legado-created-source")

        editLegadoGroup(url, name: name, group: group)
        setLegadoEnabled(name, to: false)
        XCTAssertTrue(app.buttons["bookSourceSearch"].wait(for: \.isEnabled, toEqual: false, timeout: 8),
                      "After turning off the fixture, Search must be unavailable in the isolated list")

        app.terminate()
        openLegadoInFreshSession()
        assertLegadoEnabled(name, expected: false)
        let restored = legadoRow(url, name: name)
        XCTAssertTrue(restored.staticTexts[group].waitForExistence(timeout: 8))
        openLegadoEditor(url, name: name)
        XCTAssertEqual(app.textFields["Group (optional)"].value as? String, group)
        readrCapture(app, "yuedu-legado-manual-editor-after-relaunch")
        readrTap("Cancel", in: app)
        XCTAssertTrue(app.navigationBars["Edit Source"].waitForDisappearance(timeout: 8))

        setLegadoEnabled(name, to: true)
        openAndCloseLegadoSearch()
        setLegadoEnabled(name, to: false)
    }

    /// Stage Yuedu-Legado-P0.json in the isolated simulator's On My iPad Files location.
    /// It contains one disabled source at the loopback URL below.
    func testYueduLegadoJSONImportActivationAndReopen() {
        let fileName = "Yuedu-Legado-P0"
        let url = "http://127.0.0.1:18689/legado-import"
        let name = "Yuedu P0 Imported Source"
        let group = "Yuedu P0 Imported Group"
        let searchURL = "/search?q={{key}}"
        openLegadoInFreshSession()
        removeLeftoverLegadoFixtures()
        XCTAssertFalse(exactElement("bookSource_" + url, requireExistence: false).exists,
                       "Use an isolated app container without the imported fixture")
        readrTap("bookSourceAdd", in: app)
        readrTap("bookSourceImportMenu", in: app)
        pickLocalLegadoFixture(fileName)

        let outcome = app.alerts["Import Result"]
        XCTAssertTrue(outcome.waitForExistence(timeout: 15))
        XCTAssertTrue(outcome.staticTexts["Imported 1 source(s)."].exists)
        outcome.buttons["OK"].tap()
        XCTAssertTrue(outcome.waitForDisappearance(timeout: 8))
        assertLegadoEnabled(name, expected: false)
        openLegadoEditor(url, name: name)
        XCTAssertEqual(app.textFields["Search URL (use {{key}})"].value as? String, searchURL)
        typeLegadoField("Group (optional)", text: group)
        saveLegadoEditor()
        setLegadoEnabled(name, to: true)
        openAndCloseLegadoSearch()

        app.terminate()
        openLegadoInFreshSession()
        assertLegadoEnabled(name, expected: true)
        let restored = legadoRow(url, name: name)
        XCTAssertTrue(restored.staticTexts[group].waitForExistence(timeout: 8))
        openLegadoEditor(url, name: name)
        XCTAssertEqual(app.textFields["Group (optional)"].value as? String, group)
        XCTAssertEqual(app.textFields["Search URL (use {{key}})"].value as? String, searchURL)
        readrCapture(app, "yuedu-legado-imported-editor-after-relaunch")
        readrTap("Cancel", in: app)
        XCTAssertTrue(app.navigationBars["Edit Source"].waitForDisappearance(timeout: 8))
        setLegadoEnabled(name, to: false)
    }

    private func pickLocalLegadoFixture(_ fileName: String) {
        // Files puts the translated name of the place in its identifier.
        let local = app.cells.matching(NSPredicate(format: "identifier IN %@", [
            "DOC.sidebar.item.On My iPad", "DOC.sidebar.item.ב-iPad שלי"
        ] as NSArray)).firstMatch
        // On a new device Files lists its places only after a while.
        XCTAssertTrue(local.waitForHittable(timeout: 60), "Use the staged local iPad Files fixture")
        local.tap()
        let files = app.cells.matching(NSPredicate(
            format: "label == %@ OR label == %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@",
            fileName, fileName + ".json", fileName + ",", fileName + ".json,"))
        XCTAssertTrue(files.firstMatch.waitForHittable(timeout: 15),
                      "Stage exactly one file named " + fileName + ".json")
        let visibleFiles = files.allElementsBoundByIndex.filter { $0.isHittable }
        XCTAssertEqual(visibleFiles.count, 1)
        readrCapture(app, "yuedu-legado-files-picker")
        files.firstMatch.tap()
        // The single-select importer can dismiss on selection. A Files
        // provider that presents an explicit Open button needs that tap.
        let confirm = app.navigationBars.buttons.matching(NSPredicate(
            format: "label IN %@", ["Open", "פתיחה"] as NSArray)).firstMatch
        if confirm.waitForHittable(timeout: 3) { confirm.tap() }
    }

    /// Use a fresh iPad container with the same disabled JSON fixture as the English flow.
    func testYueduLegadoHebrewSettingsCreateImportSearchAndReopen() {
        let url = "http://127.0.0.1:18689/legado-he"
        let name = "Yuedu RTL"
        let importedURL = "http://127.0.0.1:18689/legado-import"
        let importedName = "Yuedu P0 Imported Source"
        openHebrewSettingsSources()
        XCTAssertTrue(app.staticTexts["אין מקורות ספרים"].waitForExistence(timeout: 8))
        let add = readrFixtureButton("bookSourceAdd", in: app)
        XCTAssertEqual(add.label, "הוספת מקור")
        XCTAssertTrue(app.buttons["bookSourceLegadoImport"].isHittable)
        XCTAssertFalse(app.buttons["bookSourceSearch"].isEnabled)
        readrCapture(app, "yuedu-settings-he-sources-empty")
        add.tap()
        readrFixtureButton("bookSourceCreate", in: app).tap()
        let editor = app.navigationBars["מקור חדש"]
        XCTAssertTrue(editor.waitForExistence(timeout: 8))
        XCTAssertEqual(app.navigationBars.matching(identifier: "מקור חדש").count, 1)
        // Yuedu presents the editor as a sheet: the list stays behind it, out of reach.
        XCTAssertFalse(app.navigationBars["מקורות ספרים"].isHittable)
        XCTAssertFalse(add.isHittable)
        XCTAssertFalse(app.navigationBars["New Source"].exists)
        let save = editor.buttons["bookSourceSaveButton"]
        let cancel = editor.buttons["ביטול"]
        XCTAssertTrue(cancel.waitForHittable(timeout: 8))
        XCTAssertTrue(save.exists)
        XCTAssertFalse(save.isEnabled)
        XCTAssertLessThan(save.frame.midX, cancel.frame.midX, "RTL places the trailing action on the left")
        XCTAssertEqual(app.textFields["bookSourceURLField"].placeholderValue, "כתובת המקור")
        XCTAssertEqual(app.textFields["bookSourceNameField"].placeholderValue, "שם המקור")
        readrCapture(app, "yuedu-settings-he-source-new")
        typeLegadoField("bookSourceURLField", text: url)
        typeLegadoField("bookSourceNameField", text: name)
        saveLegadoEditor()
        XCTAssertTrue(editor.waitForDisappearance(timeout: 8))
        XCTAssertTrue(legadoRow(url, name: name).isHittable)

        readrTap("bookSourceAdd", in: app)
        readrTap("bookSourceImportMenu", in: app)
        pickLocalLegadoFixture("Yuedu-Legado-P0")
        let outcome = app.alerts["תוצאת הייבוא"]
        XCTAssertTrue(outcome.waitForExistence(timeout: 15))
        XCTAssertTrue(outcome.staticTexts["מספר המקורות שיובאו: 1."].exists)
        outcome.buttons["אישור"].tap()
        XCTAssertTrue(outcome.waitForDisappearance(timeout: 8))
        XCTAssertTrue(legadoRow(importedURL, name: importedName).isHittable)
        readrCapture(app, "yuedu-settings-he-sources-populated")
        tapLegadoSearch()
        XCTAssertTrue(app.navigationBars["חיפוש"].searchFields.firstMatch.waitForHittable(timeout: 8))
        readrCapture(app, "yuedu-settings-he-source-search")
        returnFromHebrewSourceScreen("חיפוש", to: "מקורות ספרים")
        returnFromHebrewSourceScreen("מקורות ספרים", to: "הגדרות")

        app.terminate()
        openHebrewSettingsSources()
        XCTAssertTrue(legadoRow(url, name: name).isHittable)
        XCTAssertTrue(legadoRow(importedURL, name: importedName).isHittable)
        XCTAssertEqual(hebrewEnableSwitch(name).value as? String, "1")
        XCTAssertEqual(hebrewEnableSwitch(importedName).value as? String, "0")
        readrCapture(app, "yuedu-settings-he-sources-reopened")
    }

    /// iOS wraps a Latin name inside a Hebrew label in invisible direction marks.
    private func hebrewEnableSwitch(_ name: String) -> XCUIElement {
        app.switches.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@",
                                          "הפעלת ", name)).firstMatch
    }

    private func openHebrewSettingsSources() {
        app = launchApp(seed: .keepExisting, colorScheme: .light,
                        extraLaunchArguments: ["--disable-kindle-convert", "-AppleLanguages", "(he)",
                                               "-AppleLocale", "he_IL"])
        readrTapLibraryAction("settingsToolbarButton", in: app)
        XCTAssertTrue(app.navigationBars["הגדרות"].waitForExistence(timeout: 8))
        readrScrollTo("settingsBookSources", in: app).tap()
        XCTAssertTrue(app.navigationBars["מקורות ספרים"].waitForExistence(timeout: 8))
    }

    private func returnFromHebrewSourceScreen(_ title: String, to previous: String) {
        let back = app.navigationBars[title].buttons.matching(NSPredicate(
            format: "label IN %@", [previous, "חזרה", "הקודם", "Back"] as NSArray))
        XCTAssertTrue(back.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(back.count, 1)
        back.firstMatch.tap()
        XCTAssertTrue(app.navigationBars[previous].waitForExistence(timeout: 8))
        XCTAssertTrue(app.navigationBars[title].waitForDisappearance(timeout: 8))
    }

    private func assertImportInAddMenu() {
        readrTap("bookSourceAdd", in: app)
        let command = app.buttons["bookSourceImportMenu"]
        XCTAssertTrue(command.waitForHittable(timeout: 8), "+ must offer the Legado import")
        // The first tap outside an open menu only closes it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).tap()
        XCTAssertTrue(command.waitForDisappearance(timeout: 8))
    }

    private func openLegadoInFreshSession() {
        app = readrLaunchIsolatedFixtureApp()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrSelectSidebarDestination("readrSidebarBookSources", in: app)
        XCTAssertTrue(app.navigationBars["Book Sources"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["bookSourceAdd"].waitForHittable(timeout: 8))
    }

    /// These tests keep one real store, so an earlier test's enabled source would keep Search
    /// available. Delete leftovers through the app, and only when all are loopback fixtures.
    private func removeLeftoverLegadoFixtures() {
        let rows = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'bookSource_'"))
        let identifiers = Set(rows.allElementsBoundByIndex.map(\.identifier))
        guard !identifiers.isEmpty else { return }
        XCTAssertTrue(identifiers.allSatisfy { $0.hasPrefix("bookSource_http://127.0.0.1:18689/") },
                      "Never delete a source these tests did not create")
        readrTap("Select All", in: app)
        let deletes = app.buttons.matching(NSPredicate(format: "label == 'Delete'"))
        let toolbarDelete = deletes.firstMatch.frame
        readrTap("Delete", in: app)
        let deadline = Date().addingTimeInterval(8)
        var dialogDelete: XCUIElement?
        while dialogDelete == nil && Date() < deadline {
            dialogDelete = deletes.allElementsBoundByIndex.first { $0.isHittable && $0.frame != toolbarDelete }
        }
        guard let confirm = dialogDelete else { return XCTFail("The app must confirm the deletion") }
        confirm.tap()
        XCTAssertTrue(rows.firstMatch.waitForDisappearance(timeout: 8))
    }

    private func typeLegadoField(_ identifier: String, text: String) {
        let field = app.textFields[identifier]
        XCTAssertTrue(field.waitForHittable(timeout: 8), identifier)
        field.tap()
        field.typeText(text)
        XCTAssertEqual(field.value as? String, text, identifier)
    }

    private func saveLegadoEditor() {
        let save = app.buttons["bookSourceSaveButton"]
        XCTAssertTrue(save.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        readrTap("bookSourceSaveButton", in: app)
        XCTAssertTrue(save.waitForDisappearance(timeout: 8))
    }

    private func legadoRow(_ url: String, name: String) -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: "bookSource_" + url)
        let row = matches.firstMatch
        XCTAssertTrue(row.waitForHittable(timeout: 8), name)
        XCTAssertEqual(matches.count, 1, name)
        XCTAssertTrue(row.staticTexts[name].exists)
        XCTAssertTrue(row.staticTexts[url].exists)
        return row
    }

    private func openLegadoEditor(_ url: String, name: String) {
        // The title is in the row's tap area, away from the Enable switch.
        legadoRow(url, name: name).staticTexts[name].tap()
        XCTAssertTrue(app.navigationBars["Edit Source"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.textFields["bookSourceURLField"].value as? String, url)
        XCTAssertEqual(app.textFields["bookSourceNameField"].value as? String, name)
    }

    private func editLegadoGroup(_ url: String, name: String, group: String) {
        openLegadoEditor(url, name: name)
        typeLegadoField("Group (optional)", text: group)
        saveLegadoEditor()
        XCTAssertTrue(legadoRow(url, name: name).staticTexts[group].waitForExistence(timeout: 8))
    }

    private func assertLegadoEnabled(_ name: String, expected: Bool) {
        let toggle = app.switches["Enable " + name]
        XCTAssertTrue(toggle.waitForHittable(timeout: 8), name)
        XCTAssertEqual(toggle.value as? String, expected ? "1" : "0", name)
    }

    private func setLegadoEnabled(_ name: String, to enabled: Bool) {
        assertLegadoEnabled(name, expected: !enabled)
        app.switches["Enable " + name].tap()
        assertLegadoEnabled(name, expected: enabled)
    }

    /// Beside the tab strip of an upright iPad the bar has room for two of its three buttons,
    /// and iOS moves this one into its overflow menu, where it has a title and no identifier.
    private func tapLegadoSearch() {
        let button = app.buttons["bookSourceSearch"].firstMatch
        let overflow = app.buttons["TopOverflowBarButtonItem"].firstMatch
        if !button.waitForHittable(timeout: 3), overflow.exists {
            overflow.tap()
            let command = app.collectionViews.buttons.matching(
                NSPredicate(format: "identifier == %@ OR label IN %@", "bookSourceSearch",
                            ["Search books", "חיפוש ספרים"])).firstMatch
            XCTAssertTrue(command.waitForHittable(timeout: 8), "The overflow must offer the search")
            command.tap()
            return
        }
        readrTap("bookSourceSearch", in: app)
    }

    private func openAndCloseLegadoSearch() {
        tapLegadoSearch()
        let field = app.navigationBars["Search"].searchFields.firstMatch
        XCTAssertTrue(field.waitForHittable(timeout: 8), "Open the real enabled source's Search view")
        readrCapture(app, "yuedu-legado-enabled-source-search")
        let back = app.navigationBars["Search"].buttons.matching(NSPredicate(
            format: "label == 'Book Sources' OR label == 'Back'"))
        XCTAssertTrue(back.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(back.count, 1)
        back.firstMatch.tap()
        XCTAssertTrue(field.waitForDisappearance(timeout: 8))
        XCTAssertTrue(app.buttons["bookSourceAdd"].waitForHittable(timeout: 8))
    }

    func testReaderUsesNativeGroupsSlimFooterAndRetainedSidebar() async throws {
        app = readrLaunch(seed: .epubFixture)
        let portrait = app.windows.firstMatch.frame.size
        let isPad = portrait.width >= 700
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
            XCTAssertTrue(app.windows.firstMatch.wait(
                for: \.frame.size,
                toEqual: CGSize(width: portrait.height, height: portrait.width), timeout: 8))
        }
        readrShowAllBooks(in: app)
        let sidebarBefore: CGRect?
        if isPad {
            readrSetYueduSidebar(open: true, in: app)
            let allBooks = readrYueduRevealSecondary("readrSidebarLibrary", in: app)
            XCTAssertTrue(allBooks.isHittable)
            sidebarBefore = readrYueduSidebarFrame(in: app)
        } else {
            sidebarBefore = nil
        }
        readrOpenBook(in: app)
        readrRevealChrome(in: app)
        let reader = app.webViews["epubReaderContainer"]
        XCTAssertTrue(reader.staticTexts["Chapter One"].waitForExistence(timeout: 25))
        XCTAssertFalse(app.descendants(matching: .any)["epubReaderError"].exists)

        let allActions = ["readerBackButton", "readerContentsButton", "readerBookmarkButton",
                          "readerSearchButton", "readerDisplayButton", "readerListenButton",
                          "readerAIButton", "readerNotesButton", "readerMoreButton"]
        for id in allActions { readrAssertNativeControl(app.buttons[id], app: app) }
        // Readr's original controls belong to a UIKit-backed navigation bar.
        // The previous custom HStack satisfied row geometry but not this gate.
        let nativeBack = app.navigationBars.buttons.matching(identifier: "readerBackButton")
        XCTAssertEqual(nativeBack.count, 1, "Back must be a real system toolbar item")
        for id in ["readerDisplayButton", "readerNotesButton"] {
            XCTAssertEqual(app.navigationBars.buttons.matching(identifier: id).count, 1,
                           "The actual native top bar must own " + id)
        }
        let back = app.buttons["readerBackButton"].frame
        let window = app.windows.firstMatch.frame
        XCTAssertLessThan(back.midY, window.midY)
        XCTAssertFalse(readrYueduSecondaryControl("yueduRootTab_bookshelf", in: app).isHittable,
                       "Focused reading must hide the primary tab bar")
        if isPad {
            XCTAssertFalse(readrYueduSidebarToggle(in: app).firstMatch.isHittable,
                           "The native sidebar toggle must be out of the focused reader")
            XCTAssertFalse(readrSidebarRow("readrSidebarLibrary", in: app).isHittable,
                           "The open sidebar must withdraw while the reader is focused")
            XCTAssertGreaterThanOrEqual(reader.frame.width, 700,
                                        "This lane must actually exercise the wide reader composition")
            for id in allActions { assertSameRow(app.buttons[id].frame, back, label: id) }
            XCTAssertLessThanOrEqual(app.buttons["readerBookmarkButton"].frame.maxX,
                                     app.buttons["readerSearchButton"].frame.minX,
                                     "Leading navigation and trailing reading tools must be separate groups")
        } else {
            for id in ["readerDisplayButton", "readerNotesButton"] {
                assertSameRow(app.buttons[id].frame, back, label: id)
            }
            let bottom = app.buttons["readerContentsButton"].frame
            XCTAssertGreaterThan(bottom.midY, window.midY)
            for id in ["readerBookmarkButton", "readerSearchButton", "readerListenButton",
                       "readerAIButton", "readerMoreButton"] {
                assertSameRow(app.buttons[id].frame, bottom, label: id)
            }
        }
        let footer = exactElement("readrReaderProgressFooter")
        XCTAssertFalse(footer.frame.isEmpty)
        XCTAssertLessThanOrEqual(footer.frame.height, 72,
                                "Normal text must use a slim progress footer rather than the old action dock")
        XCTAssertGreaterThan(footer.frame.midY, window.midY)
        XCTAssertTrue(window.insetBy(dx: -1, dy: -1).contains(footer.frame))
        for id in allActions {
            XCTAssertEqual(footer.buttons.matching(identifier: id).count, 0,
                           "Reading actions belong to native bars, not the progress footer")
        }
        let scrubber = app.descendants(matching: .any).matching(identifier: "readingProgressScrubber").firstMatch
        XCTAssertTrue(scrubber.waitForExistence(timeout: 5))
        XCTAssertTrue(footer.frame.insetBy(dx: -1, dy: -1).contains(scrubber.frame))
        XCTAssertTrue(app.descendants(matching: .any)["readerMetricsReadout"].exists)
        if !isPad {
            XCTAssertLessThanOrEqual(footer.frame.maxY, app.buttons["readerContentsButton"].frame.minY + 1,
                                     "The progress strip must remain separate from the compact native bottom bar")
        }
        readrCapture(app, isPad ? "reader-native-wide-groups" : "reader-native-compact-groups")
        readrTap("readerBackButton", in: app)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bookCard_'"))
            .firstMatch.waitForHittable(timeout: 8), "Back must return to the same real library")
        if let sidebarBefore {
            XCTAssertTrue(readrSidebarRow("readrSidebarLibrary", in: app).waitForHittable(timeout: 8),
                          "Back must restore the previously open system sidebar without another tap")
            let sidebarAfter = readrYueduSidebarFrame(in: app)
            XCTAssertEqual(sidebarAfter.minX, sidebarBefore.minX, accuracy: 1)
            XCTAssertEqual(sidebarAfter.width, sidebarBefore.width, accuracy: 1)
            readrCapture(app, "reader-back-restored-native-sidebar")
            readrSetYueduSidebar(open: false, in: app)
        }
        XCTAssertTrue(readrYueduSecondaryControl("yueduRootTab_bookshelf", in: app).waitForHittable(timeout: 8),
                      "The primary Library tab must return when the system sidebar is closed")
    }

    func testNewLibraryWindowKeepsIndependentDestinationsThroughSwitching() async throws {
        app = readrLaunch(seed: .empty)
        let libraryWindows = app.windows.containing(.any, identifier: "readrLibraryHeader")
        XCTAssertTrue(libraryWindows.firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(libraryWindows.count, 1, "Start with one library window on a clean test device")
        if UIDevice.current.userInterfaceIdiom != .pad {
            readrTap("libraryActionsMenu", in: app)
            XCTAssertFalse(app.buttons["libraryNewWindowButton"].exists)
            return
        }

        let first = libraryWindows.element
        let search = first.descendants(matching: .any).matching(identifier: "yueduRootTab_search").firstMatch
        XCTAssertTrue(search.waitForHittable(timeout: 10))
        search.tap()
        let initialField = first.searchFields.firstMatch
        XCTAssertTrue(initialField.waitForHittable(timeout: 10))
        initialField.tap()
        initialField.typeText("first window")
        XCTAssertEqual(initialField.value as? String, "first window")
        // The tabs must stay in reach during a search: an iPad has no Cancel to bring them back.

        // The search page has no toolbar. New Window is in the library's options.
        let firstLibrary = first.descendants(matching: .any).matching(identifier: "yueduRootTab_bookshelf").firstMatch
        XCTAssertTrue(firstLibrary.waitForHittable(timeout: 8))
        firstLibrary.tap()
        let firstActions = first.buttons["libraryActionsMenu"]
        XCTAssertTrue(firstActions.waitForHittable(timeout: 8))
        firstActions.tap()
        let newWindow = app.buttons.matching(identifier: "libraryNewWindowButton")
        XCTAssertTrue(newWindow.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(newWindow.count, 1)
        newWindow.element.tap()
        let openedSecond = await readrWaitUntil(timeout: 15) { libraryWindows.count == 2 }
        XCTAssertTrue(openedSecond, "New Window must create a second native UIWindow")

        let searchWindows = libraryWindows.containing(.any, identifier: "librarySearchView")
        let exploreWindows = libraryWindows.containing(.any, identifier: "readrHomeView")
        let allBooksWindows = libraryWindows.containing(NSPredicate(
            format: "identifier == %@ AND label == %@", "readrLibraryTitle", "Library"))
        XCTAssertTrue(exploreWindows.firstMatch.waitForHittable(timeout: 10))
        XCTAssertEqual(exploreWindows.count, 1, "The new scene must start independently at Explore")
        XCTAssertEqual(allBooksWindows.count, 1, "The first scene stays in its library")
        XCTAssertEqual(libraryWindows.count, 2)
        readrCapture(app, "two-native-library-windows")

        // Overlapping scenes can report identical AX frames, even for a
        // covered title. Select the scene through the system window picker.
        let firstTitle = allBooksWindows.element.staticTexts["readrLibraryTitle"]
        XCTAssertTrue(firstTitle.waitForExistence(timeout: 8))
        let libraryCard = try await readrSelectLibraryWindow(title: firstTitle, step: "search")
        XCTAssertTrue(firstTitle.waitForHittable(timeout: 8))
        allBooksWindows.element.descendants(matching: .any)
            .matching(identifier: "yueduRootTab_search").firstMatch.tap()
        XCTAssertTrue(searchWindows.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(searchWindows.count, 1)
        let firstField = searchWindows.element.searchFields.firstMatch
        XCTAssertTrue(firstField.waitForHittable(timeout: 8))
        XCTAssertEqual(firstField.value as? String, "first window", "A window keeps its own search text")
        XCTAssertEqual(exploreWindows.count, 1)
        firstField.tap()
        readrCapture(app, "two-native-windows-before-edit")
        firstField.typeText(" kept")
        // The field belongs to a scene that has just become foreground.
        // Observe the single edit reaching accessibility without retyping it.
        let editPublished = await readrWaitUntil(timeout: 2) {
            firstField.value as? String == "first window kept"
        }
        readrCapture(app, "two-native-windows-after-single-edit")
        XCTAssertTrue(editPublished, "The first scene must accept the edit after one tap")
        XCTAssertEqual(firstField.value as? String, "first window kept")
        XCTAssertEqual(exploreWindows.count, 1)

        // Interact with the second window. The first keeps its search.
        let homeTitle = exploreWindows.element.staticTexts["readrHomeTitle"]
        XCTAssertTrue(homeTitle.waitForExistence(timeout: 8))
        _ = try await readrSelectLibraryWindow(title: homeTitle, step: "library", requiredCard: libraryCard)
        exploreWindows.element.descendants(matching: .any)
            .matching(identifier: "yueduRootTab_bookshelf").firstMatch.tap()
        XCTAssertTrue(allBooksWindows.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(allBooksWindows.count, 1)
        let secondActions = allBooksWindows.element.buttons["libraryActionsMenu"]
        XCTAssertTrue(secondActions.waitForHittable(timeout: 8))
        secondActions.tap()
        let secondSettings = app.readrMenuButtons("settingsToolbarButton")
        XCTAssertTrue(secondSettings.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(secondSettings.count, 1)
        secondSettings.element.tap()
        let done = app.buttons.matching(identifier: "settingsDoneButton")
        XCTAssertTrue(done.firstMatch.waitForHittable(timeout: 8))
        XCTAssertEqual(done.count, 1)
        done.element.tap()
        XCTAssertTrue(done.firstMatch.waitForDisappearance(timeout: 8))
        XCTAssertTrue(secondActions.waitForHittable(timeout: 8))
        XCTAssertEqual(allBooksWindows.count, 1)
        XCTAssertEqual(firstField.value as? String, "first window kept")
        XCTAssertEqual(libraryWindows.count, 2)
        readrCapture(app, "two-native-windows-after-return")
        readrCapture(app, "two-windows-retain-destinations-after-switching")
    }

    // SpringBoard labels both cards with the app's name. Try each scene ID at most
    // once, then return the other card for the subsequent Settings switch.
    private func readrSelectLibraryWindow(
        title: XCUIElement, step: String, requiredCard: String? = nil
    ) async throws -> String {
        let expected = title.label
        XCTAssertFalse(expected.isEmpty)
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let switcher = system.windows["SBSwitcherWindow:Main"]
        let cards = switcher.otherElements.matching(
            NSPredicate(format: "identifier BEGINSWITH 'card:com.vreader.' AND identifier CONTAINS ':sceneID:'")
        )
        var originalIDs: [String] = []
        for attempt in 0..<(requiredCard == nil ? 2 : 1) {
            let prefix = "two-native-windows-" + step + (attempt == 0 ? "" : "-other-card")
            readrCapture(app, prefix + "-before-switch")
            XCUIDevice.shared.press(.home)
            let icon = system.icons.matching(NSPredicate(format: "label IN {'Asufot', 'אסופות'}")).firstMatch
            let iconReady = icon.waitForHittable(timeout: 5)
            readrCapture(system, prefix + "-home")
            XCTAssertTrue(iconReady, "Expected the app's Home Screen or Dock icon")
            icon.press(forDuration: 1)
            let showAll = system.buttons["com.apple.springboardhome.application-shortcut-item.show-all-windows"]
            let canShowAll = showAll.waitForHittable(timeout: 4)
            readrCapture(system, prefix + "-open-windows-menu")
            XCTAssertTrue(canShowAll)
            showAll.tap()
            let ready = await readrWaitUntil(timeout: 5) { cards.count == 2 }
            readrCapture(system, prefix + "-expose")
            XCTAssertTrue(ready, "Expected exactly two native vreader scene cards")
            let screenSize = switcher.frame.size
            let ids = cards.allElementsBoundByIndex.map(\.identifier).sorted()
            XCTAssertEqual(Set(ids).count, 2)
            if attempt == 0 { originalIDs = ids }
            XCTAssertEqual(ids, originalIDs, "The two scene IDs must survive reselection")
            let id = try XCTUnwrap(requiredCard ?? ids.dropFirst(attempt).first)
            let target = cards.matching(identifier: id)
            XCTAssertEqual(target.count, 1)
            XCTAssertTrue(target.element.waitForHittable(timeout: 5))
            target.element.tap()
            let activated = app.wait(for: .runningForeground, timeout: 8)
            readrCapture(system, prefix + "-after-selection")
            XCTAssertTrue(activated)
            readrCapture(app, prefix + "-after-switch")
            if try await readrVisibleTitle(title, matches: expected, screenSize: screenSize,
                                           card: id, prefix: prefix) {
                return try XCTUnwrap(ids.first { $0 != id })
            }
        }
        throw NSError(domain: "ReadrWindowSelection", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "No selected card displayed the exact title \(expected)"
        ])
    }

    // A covered window can still be hittable. Read only the physical screen
    // pixels at the title, without giving Vision an expected word list.
    private func readrVisibleTitle(
        _ title: XCUIElement, matches expected: String, screenSize: CGSize, card: String, prefix: String
    ) async throws -> Bool {
        let frame = title.frame
        let image = try XCTUnwrap(XCUIScreen.main.screenshot().image.cgImage)
        XCTAssertGreaterThan(screenSize.width, 0)
        XCTAssertGreaterThan(screenSize.height, 0)
        let transform = CGAffineTransform(scaleX: CGFloat(image.width) / screenSize.width,
                                          y: CGFloat(image.height) / screenSize.height)
        let crop = UIImage(cgImage: try XCTUnwrap(image.cropping(to: frame.applying(transform).integral)))
        let data = try XCTUnwrap(crop.pngData())
        let proof = XCTAttachment(image: crop)
        proof.name = prefix + "-title"
        proof.lifetime = .keepAlways
        add(proof)
        let recognized = try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["en-US"]
            request.usesLanguageCorrection = false
            try VNImageRequestHandler(data: data, options: [:]).perform([request])
            return (request.results ?? []).sorted { $0.boundingBox.minX < $1.boundingBox.minX }
                .compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
        }.value
        let receipt = XCTAttachment(string: "card=\(card) frame=\(frame) expected=\(expected) OCR=\(recognized)")
        receipt.name = prefix + "-title-ocr"
        receipt.lifetime = .keepAlways
        add(receipt)
        return recognized.split(whereSeparator: \.isWhitespace) == expected.split(whereSeparator: \.isWhitespace)
    }

    private func exactElement(_ identifier: String, requireExistence: Bool = true) -> XCUIElement {
        let query = app.descendants(matching: .any).matching(identifier: identifier)
        if requireExistence {
            XCTAssertTrue(query.firstMatch.waitForExistence(timeout: 10), identifier)
            XCTAssertEqual(query.count, 1, "One structural component: " + identifier)
        }
        return query.firstMatch
    }

    private func assertHorizontal(_ cards: XCUIElementQuery) {
        XCTAssertGreaterThanOrEqual(cards.count, 2)
        let first = cards.element(boundBy: 0).frame
        let second = cards.element(boundBy: 1).frame
        XCTAssertFalse(first.isEmpty)
        XCTAssertFalse(second.isEmpty)
        XCTAssertEqual(first.minY, second.minY, accuracy: 1,
                       "Shelf cards must share a horizontal rail, not become vertical rows")
        XCTAssertGreaterThanOrEqual(second.minX, first.maxX)
    }

    private func assertSameRow(_ actual: CGRect, _ row: CGRect, label: String) {
        XCTAssertEqual(actual.midY, row.midY, accuracy: 4, label)
        XCTAssertFalse(actual.isEmpty, label)
    }
}


/// Exercises the real Nook workspace with runner-owned RSS and HTML fixtures.
@MainActor
final class ReadrNookArticleInteractionTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testFeedRecoveryAndMoreRemainActionableAcrossArticleSelection() throws {
        let fixture = try fixtureBaseURL()
        let app = openArticles()
        defer { readrCapture(app, "nook-feed-more-final") }
        tapWorkspaceAction("nookFollowSiteAction", titled: "Follow a Site", in: app)
        let field = app.textFields["nookFollowSiteURL"]
        let invalid = "ftp://example.invalid/feed"
        replaceText(in: field, with: invalid)
        readrFixtureButton("nookFollowSiteSubmit", in: app).tap()
        XCTAssertTrue(app.descendants(matching: .any)["nookFollowSiteError"].waitForExistence(timeout: 10))
        XCTAssertEqual(field.value as? String, invalid, "Keep the failing address editable")
        replaceText(in: field, with: fixture.appendingPathComponent("feed.xml").absoluteString, replacing: invalid)
        readrFixtureButton("nookFollowSiteSubmit", in: app).tap()
        XCTAssertTrue(field.waitForDisappearance(timeout: 25))
        showAllArticles(in: app)
        // The feed routes to the exact real parser records. Select a different
        // record even when the regular workspace has already opened its first.
        openArticle(guid: "nook-a", title: "Nook QA Article A", in: app)
        assertMoreOpensInfo(in: app)
        openArticle(guid: "nook-b", title: "Nook QA Article B", in: app)
        assertMoreOpensInfo(in: app)
        XCTAssertEqual(app.staticTexts["nookArticleTitle"].label, "Nook QA Article B")
        verifyArticleScroll(in: app)
    }

    private func verifyArticleScroll(in app: XCUIApplication) {
        // The article and the feed list scroll independently on iPad.
        let paragraph = NSPredicate(format: "label CONTAINS %@", "Nook QA Article B paragraph 18.")
        let body = app.staticTexts.matching(paragraph).firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 10))
        let reader = app.scrollViews.containing(paragraph).firstMatch
        XCTAssertTrue(reader.waitForExistence(timeout: 5))
        let share = app.buttons["Share"].firstMatch
        XCTAssertTrue(share.waitForHittable(timeout: 5))
        let originalY = body.frame.minY
        readrCapture(app, "nook-feed-before-scroll")
        let from = reader.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.73))
        let to = reader.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.33))
        from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(share.waitForNonExistence(timeout: 5) || !share.isHittable)
        XCTAssertLessThan(body.frame.minY, originalY - 100)
        readrCapture(app, "nook-feed-scrolled-body")
        reader.swipeDown()
        XCTAssertTrue(share.waitForHittable(timeout: 8))
        XCTAssertTrue(app.buttons["nookArticleMore"].waitForHittable(timeout: 8))
        XCTAssertEqual(app.staticTexts["nookArticleTitle"].label, "Nook QA Article B")
    }

    func testSavedWebURLRetriesInlineAndOpensAfterSheetDismissal() throws {
        let fixture = try fixtureBaseURL()
        let app = openArticles()
        defer { readrCapture(app, "nook-saved-url-more-final") }
        tapWorkspaceAction("nookSaveArticleAction", titled: "Save Web Article", in: app)
        let field = app.textFields["nookSaveArticleURL"]
        let invalid = "ftp://example.invalid/article"
        replaceText(in: field, with: invalid)
        readrFixtureButton("nookSaveArticleSubmit", in: app).tap()
        XCTAssertTrue(app.staticTexts["nookSaveArticleError"].waitForExistence(timeout: 10))
        XCTAssertEqual(field.value as? String, invalid, "Retry must use the same sheet and field")
        replaceText(in: field, with: fixture.appendingPathComponent("saved.html").absoluteString, replacing: invalid)
        readrFixtureButton("nookSaveArticleSubmit", in: app).tap()
        XCTAssertTrue(field.waitForDisappearance(timeout: 25))
        let title = app.staticTexts["nookArticleTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        XCTAssertEqual(title.label, "Nook QA Saved URL")
        assertMoreOpensInfo(in: app)
        XCTAssertEqual(title.label, "Nook QA Saved URL")
    }

    private func fixtureBaseURL() throws -> URL {
        let environment = ProcessInfo.processInfo.environment
        guard environment["READR_NOOK_FIXTURE_ISOLATED"] == "1",
              let raw = environment["READR_NOOK_FIXTURE_URL"],
              let url = URL(string: raw),
              ["http", "https"].contains(url.scheme ?? ""),
              url.host != nil, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil else {
            throw ReadrUIFixtureServer.FixtureError.configuration(
                "Set READR_NOOK_FIXTURE_URL to the owned fixture server in an isolated app container")
        }
        return url
    }

    private func openArticles() -> XCUIApplication {
        let app = readrLaunchIsolatedFixtureApp()
        readrSelectSidebarDestination("readrSidebarArticles", in: app)
        readrCapture(app, "nook-workspace-on-entry")
        _ = readrNookActionsMenu(in: app)
        return app
    }

    private func tapWorkspaceAction(_ id: String, titled title: String, in app: XCUIApplication) {
        readrNookActionsMenu(in: app).tap()
        menuButton(id, titled: title, in: app).tap()
    }

    /// The list beside the reader on iPad, or Home's All segment on iPhone.
    private func showAllArticles(in app: XCUIApplication) {
        let home = app.buttons["nookTab_home"]
        guard home.exists else { return readrSetNookSidebar(open: false, in: app) }
        home.tap()
        readrTap("All", in: app)
    }

    private func menuButton(_ id: String, titled title: String, in app: XCUIApplication) -> XCUIElement {
        let matches = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", id, title))
        XCTAssertTrue(matches.firstMatch.waitForHittable(timeout: 8), title)
        XCTAssertEqual(matches.count, 1)
        return matches.element
    }

    private func replaceText(in field: XCUIElement, with value: String, replacing previous: String = "") {
        XCTAssertTrue(field.waitForHittable(timeout: 8))
        field.tap()
        if !previous.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count))
        }
        field.typeText(value)
    }

    private func openArticle(guid: String, title: String, in app: XCUIApplication) {
        let heading = app.staticTexts["nookArticleTitle"]
        if heading.exists, heading.label != title, !app.buttons["nookToggleArticleList"].exists {
            // Compact width uses the existing navigation-stack Back control.
            let back = app.navigationBars.buttons.firstMatch
            XCTAssertTrue(back.waitForHittable(timeout: 8))
            back.tap()
        }
        let row = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@", "nookArticleRow_", "#" + guid))
        XCTAssertTrue(row.firstMatch.waitForHittable(timeout: 15))
        XCTAssertEqual(row.count, 1)
        if !heading.exists || heading.label != title { row.element.tap() }
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        XCTAssertEqual(heading.label, title)
    }

    private func assertMoreOpensInfo(in app: XCUIApplication) {
        let skip = app.buttons["Skip"].firstMatch
        if skip.exists && skip.isHittable {
            skip.tap()
            XCTAssertTrue(skip.waitForDisappearance(timeout: 8))
        }
        readrCapture(app, "nook-article-before-more")
        let more = readrFixtureButton("nookArticleMore", in: app, timeout: 15)
        more.tap()
        let info = menuButton("nookArticleInfoAction", titled: "Article Info", in: app)
        _ = menuButton("nookArticleCategories", titled: "Categories", in: app)
        _ = menuButton("nookArticleDelete", titled: "Delete Article", in: app)
        info.tap()
        let done = readrFixtureButton("nookArticleInfoDone", in: app)
        XCTAssertTrue(app.navigationBars["Article Info"].exists)
        XCTAssertTrue(app.switches["Starred"].exists)
        done.tap()
        XCTAssertTrue(done.waitForDisappearance(timeout: 8))
        XCTAssertTrue(more.waitForHittable(timeout: 8))
    }
}
