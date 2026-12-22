import XCTest

/// Drive the native adaptive TabView and the existing destination controls.
@MainActor
extension XCTestCase {
    private var yueduSidebarWitnesses: [String] {
        ["readrSidebarLibrary", "readrSidebarBooks", "readrSidebarPDFs",
         "readrSidebarArticles", "readrSidebarFinished", "readrSidebarNotes",
         "readrSidebarHebrewBooks", "readrSidebarCatalogs", "readrSidebarManageCollections"]
    }

    func readrYueduSecondaryControl(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: identifier)
        return matches.allElementsBoundByIndex.first(where: \.isHittable) ?? matches.firstMatch
    }

    func readrSidebarRow(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        readrYueduSecondaryControl(identifier, in: app)
    }

    func readrYueduSidebarToggle(in app: XCUIApplication) -> XCUIElementQuery {
        // This is the system AX identifier used by Yuedu's iPad reader tests,
        // including when the software is running in Traditional Chinese.
        app.buttons.matching(NSPredicate(format: "identifier IN %@", ["ToggleSidebar", "ToggleSideBar"]))
    }

    /// The Nook workspace keeps its add actions in the iPad sidebar's menu and in the
    /// iPhone Feeds tab, as the original app does. Returns the menu button, on screen.
    func readrNookActionsMenu(in app: XCUIApplication) -> XCUIElement {
        XCTAssertTrue(app.buttons["nookExitToLibrary"].firstMatch.waitForHittable(timeout: 25))
        let feedsTab = app.buttons["nookTab_feeds"]
        if feedsTab.exists {
            feedsTab.tap()
            let menu = app.buttons["nookManageFeedActions"].firstMatch
            XCTAssertTrue(menu.waitForHittable(timeout: 8))
            return menu
        }
        readrSetNookSidebar(open: true, in: app)
        return app.buttons["nookWorkspaceActions"].firstMatch
    }

    func readrSetNookSidebar(open: Bool, in app: XCUIApplication) {
        let menu = app.buttons["nookWorkspaceActions"].firstMatch
        guard (menu.exists && menu.isHittable) != open else { return }
        // The split view's own button has a label in the system language and no identifier.
        let toggle = app.buttons.matching(NSPredicate(
            format: "identifier IN %@ OR label IN %@", ["ToggleSidebar", "ToggleSideBar"],
            ["Show Sidebar", "Hide Sidebar", "הצגת סרגל הצד", "הסתרת סרגל הצד"])).firstMatch
        // The exit button is already there while the first launch still loads the articles.
        XCTAssertTrue(toggle.waitForHittable(timeout: 40))
        toggle.tap()
        XCTAssertTrue(open ? menu.waitForHittable(timeout: 8) : menu.waitForDisappearance(timeout: 8))
    }

    func readrVisibleYueduSidebarRow(in app: XCUIApplication) -> XCUIElement? {
        app.descendants(matching: .any).matching(NSPredicate(format:
            "identifier IN %@ OR identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
            yueduSidebarWitnesses, "readrSidebarCatalog_", "readrSidebarCollection_"))
            .allElementsBoundByIndex.first(where: \.isHittable)
    }

    func readrSetYueduSidebar(
        open: Bool, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let visibleRow = readrVisibleYueduSidebarRow(in: app)
        if (visibleRow != nil) == open { return }
        let toggle = readrYueduSidebarToggle(in: app)
        XCTAssertTrue(toggle.firstMatch.waitForHittable(timeout: 8),
                      "Use the system ToggleSidebar control", file: file, line: line)
        XCTAssertEqual(toggle.count, 1, file: file, line: line)
        readrAssertNativeControl(toggle.element, app: app, file: file, line: line)
        toggle.element.tap()
        if open {
            let allBooks = readrYueduSecondaryControl("readrSidebarLibrary", in: app)
            XCTAssertTrue(allBooks.waitForExistence(timeout: 8),
                          "Secondary destinations must appear", file: file, line: line)
            XCTAssertNotNil(readrVisibleYueduSidebarRow(in: app), file: file, line: line)
        } else if let visibleRow {
            XCTAssertTrue(visibleRow.wait(for: \.isHittable, toEqual: false, timeout: 8),
                          "Secondary destinations must close", file: file, line: line)
        }
    }

    func readrYueduSidebarFrame(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) -> CGRect {
        let window = app.windows.firstMatch.frame
        // Find the system list that owns a visible secondary destination.
        // Require a column inside the window and allow either physical side.
        for identifier in yueduSidebarWitnesses {
            let row = readrYueduSecondaryControl(identifier, in: app)
            guard row.isHittable else { continue }
            let lists = [app.collectionViews, app.outlines, app.tables, app.scrollViews]
            let candidate = lists
                .flatMap { $0.containing(.any, identifier: identifier).allElementsBoundByIndex }
                .map(\.frame)
                .filter {
                    !$0.isEmpty && $0.width < window.width / 2
                    && window.insetBy(dx: -1, dy: -1).contains($0)
                    && $0.contains(CGPoint(x: row.frame.midX, y: row.frame.midY))
                }
                .max { $0.height < $1.height }
            if let candidate { return candidate }
        }
        XCTFail("The native sidebar must have a distinct column in the app window",
                file: file, line: line)
        return .zero
    }

    func readrYueduRevealSecondary(
        _ identifier: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        readrSetYueduSidebar(open: true, in: app, file: file, line: line)
        var row = readrYueduSecondaryControl(identifier, in: app)
        // A partially exposed sidebar footer can be hittable after closing
        // chat. Scroll the native list until the entire target is in view.
        let bounds = app.windows.firstMatch.frame.insetBy(dx: -1, dy: -1)
        func fullyVisible(_ element: XCUIElement) -> Bool {
            guard element.isHittable else { return false }
            let frame = element.frame
            return !frame.isEmpty && bounds.contains(frame)
        }
        if !fullyVisible(row) {
            let sidebar = readrYueduSidebarFrame(in: app, file: file, line: line)
            let window = app.windows.firstMatch
            let origin = window.coordinate(withNormalizedOffset: .zero)
            let x = sidebar.midX - window.frame.minX
            let top = origin.withOffset(CGVector(dx: x, dy: sidebar.minY - window.frame.minY + sidebar.height * 0.25))
            let bottom = origin.withOffset(CGVector(dx: x, dy: sidebar.minY - window.frame.minY + sidebar.height * 0.8))
            for (start, end) in [(bottom, top), (top, bottom)] {
                for _ in 0..<6 {
                    if fullyVisible(row) { break }
                    start.press(forDuration: 0.02, thenDragTo: end)
                    row = readrYueduSecondaryControl(identifier, in: app)
                }
            }
        }
        readrAssertNativeControl(row, app: app, file: file, line: line)
        return row
    }

    func readrTapYueduNavigationRoot(
        _ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let tab: XCUIElement
        let cell = app.cells.matching(identifier: "yueduRootTab_" + id).firstMatch
        if cell.exists && cell.isHittable {
            tab = cell
            readrAssertNativeControl(tab, app: app, file: file, line: line)
        } else {
            let primary = ReadrYueduPrimaryTab(rawValue: id)
            XCTAssertNotNil(primary, file: file, line: line)
            tab = readrYueduPrimaryControl(primary ?? .explore, in: app, file: file, line: line)
        }
        tab.tap()
        return tab
    }

    @discardableResult
    func readrSelectSidebarDestination(
        _ identifier: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        if identifier == "readrSidebarHome" {
            return readrTapYueduNavigationRoot("explore", in: app, file: file, line: line)
        }
        let row: XCUIElement
        if readrVisibleYueduSidebarRow(in: app) != nil || readrYueduSidebarToggle(in: app).firstMatch.isHittable {
            row = readrYueduRevealSecondary(identifier, in: app, file: file, line: line)
        } else {
            // Browse is a submenu of the library pages' options menu. Settings and AI Chat
            // stand in that menu themselves.
            let title = app.staticTexts["readrLibraryTitle"].firstMatch
            if !title.exists || !app.buttons["libraryActionsMenu"].firstMatch.isHittable {
                _ = readrTapYueduNavigationRoot("bookshelf", in: app, file: file, line: line)
            }
            if identifier == "readrSidebarSettings" {
                return readrTapLibraryAction("settingsToolbarButton", in: app, file: file, line: line)
            }
            if identifier == "readrSidebarAI" {
                return readrTapLibraryAction("aiChatToolbarButton", in: app, file: file, line: line)
            }
            readrTapLibraryAction("yueduCompactDestinations", in: app, file: file, line: line)
            readrCapture(app, "compact-browse-" + identifier)
            let command = readrYueduSecondaryControl(identifier, in: app)
            if command.exists {
                row = command
                readrAssertNativeControl(row, app: app, file: file, line: line)
            } else {
                // A toolbar menu may expose just the menu item's title. Never
                // match the underlying screen or a duplicate menu command.
                let titles = ["readrSidebarPDFs": "PDFs", "readrSidebarLibrary": "All Books",
                              "readrSidebarNotes": "Highlights & Notes", "readrSidebarArticles": "Articles",
                              "readrSidebarBooks": "Books", "readrSidebarFinished": "Finished",
                              "readrSidebarCatalogs": "OPDS Catalogs", "readrSidebarHebrewBooks": "HebrewBooks",
                              "readrSidebarBookSources": "Legado Book Sources",
                              "readrSidebarManageCollections": "Manage Collections"]
                let hebrew = ["readrSidebarPDFs": "קובצי PDF", "readrSidebarLibrary": "כל הספרים",
                              "readrSidebarNotes": "הדגשות והערות", "readrSidebarArticles": "מאמרים",
                              "readrSidebarBooks": "ספרים", "readrSidebarFinished": "הסתיימה הקריאה",
                              "readrSidebarCatalogs": "קטלוגי OPDS", "readrSidebarHebrewBooks": "HebrewBooks",
                              "readrSidebarBookSources": "מקורות ספרים של Legado",
                              "readrSidebarManageCollections": "ניהול אוספים"]
                let localized = app.launchArguments.contains("(he)") ? hebrew : titles
                let title = localized[identifier]
                    ?? String(identifier.dropFirst("readrSidebarCollection_".count))
                // iOS 27 exports the open SwiftUI toolbar menu as an
                // AX collection view containing one button per cell.
                let menu = app.collectionViews.containing(NSPredicate(
                    format: "label == %@ AND elementType == %d", localized["readrSidebarPDFs"] ?? "PDFs", XCUIElement.ElementType.button.rawValue))
                XCTAssertEqual(menu.count, 1, "A single visible Browse collection", file: file, line: line)
                let matches = menu.buttons.matching(NSPredicate(format: "label == %@", title))
                let target = matches.firstMatch
                for _ in 0..<4 where !target.isHittable {
                    menu.firstMatch.swipeUp()
                }
                let actions = matches.allElementsBoundByIndex.filter { $0.isHittable }
                XCTAssertEqual(actions.count, 1, "One compact command for " + title, file: file, line: line)
                row = actions.first ?? command
                XCTAssertTrue(row.isEnabled && row.isHittable, file: file, line: line)
                XCTAssertTrue(app.windows.firstMatch.frame.contains(row.frame), file: file, line: line)
            }
        }
        row.tap()
        return row
    }

    func readrShowAllBooks(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        readrSelectSidebarDestination("readrSidebarLibrary", in: app, file: file, line: line)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "readrHomeView").firstMatch.waitForDisappearance(timeout: 5),
                      "All Books is a distinct destination from the Home shelves", file: file, line: line)
    }

    @discardableResult
    func readrTapLibraryAction(
        _ identifier: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        // Yuedu's home has its own menu. The shelf's commands, and the settings sheet, are in the
        // library's.
        if app.descendants(matching: .any).matching(identifier: "readrHomeView").firstMatch.exists {
            let shared = ["opdsCatalogsToolbarButton", "aiChatToolbarButton", "libraryNewWindowButton",
                          "importBooksToolbarButton", "homeReadArticleButton"]
            if shared.contains(identifier) {
                readrTap("libraryActionsMenu", in: app, file: file, line: line)
                return readrTapMenuItem(identifier, in: app, file: file, line: line)
            }
            readrYueduTapPrimary(.library, in: app, file: file, line: line)
        }
        // Collections and catalogs are commands of Browse.
        let browsed = ["collectionsToolbarButton": "readrSidebarManageCollections",
                       "opdsCatalogsToolbarButton": "readrSidebarCatalogs"]
        if let row = browsed[identifier] {
            readrTapLibraryAction("yueduCompactDestinations", in: app, file: file, line: line)
            return readrTapMenuItem(row, in: app, file: file, line: line)
        }
        readrTap("libraryActionsMenu", in: app, file: file, line: line)
        if identifier == "viewModeToggle" {
            // List and grid stand inline; a short screen has them in a submenu.
            let submenu = app.buttons["viewModeToggle"].firstMatch
            if submenu.waitForExistence(timeout: 1) { submenu.tap() }
            let isHebrew = app.launchArguments.contains("(he)")
            let options = (isHebrew ? ["רשימה", "רשת"] : ["List", "Grid"]).map { app.buttons[$0].firstMatch }
            XCTAssertTrue(options[0].waitForHittable(timeout: 8), file: file, line: line)
            let other = options[0].isSelected ? options[1] : options[0]
            XCTAssertFalse(other.isSelected, "One layout is chosen", file: file, line: line)
            other.tap()
            return other
        }
        return readrTapMenuItem(identifier, in: app, file: file, line: line)
    }

    /// An item of the open menu, scrolled to where the menu is taller than the screen.
    @discardableResult
    private func readrTapMenuItem(
        _ identifier: String, in app: XCUIApplication, file: StaticString, line: UInt
    ) -> XCUIElement {
        let matches = app.readrMenuButtons(identifier)
        XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 8), identifier, file: file, line: line)
        for _ in 0..<4 where !matches.firstMatch.isHittable {
            app.collectionViews.containing(NSPredicate(format: "label == %@", matches.firstMatch.label)).firstMatch.swipeUp()
        }
        XCTAssertTrue(matches.firstMatch.waitForHittable(timeout: 8), file: file, line: line)
        XCTAssertEqual(matches.count, 1, "One preserved library action: " + identifier,
                       file: file, line: line)
        // A menu's icon row has labels only (`readrMenuButtons`).
        if matches.firstMatch.identifier.isEmpty {
            XCTAssertTrue(matches.firstMatch.isEnabled, identifier, file: file, line: line)
        } else {
            readrAssertNativeControl(matches.firstMatch, app: app, file: file, line: line)
        }
        matches.firstMatch.tap()
        return matches.firstMatch
    }

    func readrMoreContainer(in app: XCUIApplication) -> XCUIElementQuery {
        // Native popover presentation determines the accessibility element type.
        // The authored container ID and every actionable row remain exact.
        app.descendants(matching: .any).matching(identifier: "readerMorePopover")
    }

    /// Opens the options menu at its sort orders: inline, or in a submenu on a short screen.
    func readrOpenLibrarySort(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        readrTap("libraryActionsMenu", in: app, file: file, line: line)
        let submenu = app.buttons["sortPicker"].firstMatch
        if submenu.waitForExistence(timeout: 1) { submenu.tap() }
        XCTAssertTrue(app.buttons["Date Added"].firstMatch.waitForExistence(timeout: 8), file: file, line: line)
    }

    /// The shelf keeps its tab's title; its group bar names the page. With All alone there is no bar.
    func readrAssertShelfPage(
        _ name: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let title = app.staticTexts["readrLibraryTitle"]
        XCTAssertTrue(title.wait(for: \.label, toEqual: "Library", timeout: 8), name, file: file, line: line)
        let label = name == "All Books" ? "All" : name
        let chips = app.buttons.matching(identifier: "home_group_chip")
        let chip = chips.matching(NSPredicate(format: "label == %@", label)).firstMatch
        if name == "All Books", !chips.firstMatch.exists { return }
        XCTAssertTrue(chip.waitForExistence(timeout: 8), name, file: file, line: line)
        XCTAssertTrue(chip.wait(for: \.isSelected, toEqual: true, timeout: 8), name, file: file, line: line)
    }

    /// The Search tab's system field.
    func readrLibrarySearchField(in app: XCUIElement) -> XCUIElement { app.searchFields.firstMatch }

    /// Makes a collection in the open collections sheet, through its name alert.
    func readrCreateCollection(
        _ name: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        readrTap("newCollectionButton", in: app, file: file, line: line)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.textFields.firstMatch.waitForHittable(timeout: 8), name, file: file, line: line)
        alert.textFields.firstMatch.tap()
        alert.textFields.firstMatch.typeText(name)
        alert.buttons["Create"].tap()
        XCTAssertTrue(app.buttons["collectionFilterRow_" + name].waitForExistence(timeout: 8), name, file: file, line: line)
    }

    func readrPresentationPanel(
        _ identifier: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        // Sheet, popover and inspector hosts choose their own native AX type.
        // Require the exact authored ID once, independent of that host type.
        let matches = app.descendants(matching: .any).matching(identifier: identifier)
        XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertEqual(matches.count, 1, file: file, line: line)
        return matches.firstMatch
    }

    /// The outer Book Details surface owns this ID; its native AX type is not
    /// guaranteed to be the inner ScrollView. Keep identity and real book data strict.
    func readrAssertBookDetailsDestination(
        in app: XCUIApplication, expectedTitle: String, captureName: String,
        file: StaticString = #filePath, line: UInt = #line
    ) async -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: "bookDetailsSheet")
        let details = matches.firstMatch
        let titles = details.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", expectedTitle)
        )
        let formats = details.descendants(matching: .any)
            .matching(identifier: "bookDetailsMetadataRow_Format")
        let ready = await readrWaitUntil(timeout: 8) {
            matches.count == 1 && details.exists && titles.firstMatch.exists
                && formats.count == 1 && formats.firstMatch.label.contains("EPUB")
        }
        readrCapture(app, captureName)
        XCTAssertTrue(ready,
                      "The visible More action must open the existing Book details sheet for this real EPUB",
                      file: file, line: line)
        XCTAssertEqual(matches.count, 1, "One exact Book Details destination", file: file, line: line)
        XCTAssertTrue(titles.firstMatch.exists, "The actual seeded book title must be present",
                      file: file, line: line)
        XCTAssertEqual(formats.count, 1, "Require the actual Format metadata row", file: file, line: line)
        XCTAssertTrue(formats.firstMatch.label.contains("EPUB"), file: file, line: line)
        return details
    }

    func readrAssertNativeControl(
        _ element: XCUIElement, app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        // Native bars, List cells, menus and sheets are composited by iPadOS.
        // Their screen frame is not an unscaled app-authored target dimension.
        // Keep the separate 44pt helper for custom controls and verify native
        // identity, reachability, bounds and real destination taps instead.
        XCTAssertTrue(element.waitForHittable(timeout: 8), file: file, line: line)
        XCTAssertFalse(element.identifier.isEmpty, file: file, line: line)
        XCTAssertEqual(app.descendants(matching: element.elementType)
            .matching(identifier: element.identifier).count, 1,
                       "One native action must expose this exact ID", file: file, line: line)
        XCTAssertTrue(element.isEnabled, file: file, line: line)
        XCTAssertFalse(element.frame.isEmpty, file: file, line: line)
        XCTAssertTrue(app.windows.firstMatch.frame.insetBy(dx: -1, dy: -1).contains(element.frame),
                      "Native control must fit the actual window: \(element.frame)",
                      file: file, line: line)
    }
}

extension XCUIApplication {
    /// The buttons of an open menu with this identifier. iOS 27.2 drops the identifiers of most
    /// menu items and keeps their labels, so a menu's items match by label too.
    func readrMenuButtons(_ identifier: String) -> XCUIElementQuery {
        let titles = ["librarySearchToggleButton": ["Search", "חיפוש"],
                     "aiChatToolbarButton": ["AI Chat", "צ׳אט AI"],
                     "settingsToolbarButton": ["Settings", "הגדרות"],
                     "importBooksToolbarButton": ["Import books", "ייבוא ספרים"],
                     "homeReadArticleButton": ["Read article", "קריאת מאמר"],
                     "libraryNewWindowButton": ["New Window", "חלון חדש"],
                     "opdsCatalogsToolbarButton": ["OPDS Catalogs", "קטלוגי OPDS"],
                     "readrSidebarCatalogs": ["OPDS Catalogs", "קטלוגי OPDS"],
                     "readrSidebarManageCollections": ["Manage Collections", "ניהול אוספים"],
                     "yueduCompactDestinations": ["Browse", "עיון"]]
        return collectionViews.buttons.matching(NSPredicate(format: "identifier == %@ OR (identifier == '' AND label IN %@)",
                                            identifier, titles[identifier] ?? []))
    }
}
