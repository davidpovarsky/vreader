import XCTest

enum ReadrYueduPrimaryTab: String, CaseIterable {
    case explore
    case library = "bookshelf"
    case sources = "library"
    case settings
    case search

    var title: String {
        switch self {
        case .explore: "Explore"
        case .library: "Library"
        case .sources: "Sources"
        case .settings: "Settings"
        case .search: "Search"
        }
    }

    /// The visible title in the language this app was launched in.
    @MainActor
    func title(in app: XCUIApplication) -> String {
        guard app.launchArguments.contains("(he)") else { return title }
        switch self {
        case .explore: return "גילוי"
        case .library: return "ספרייה"
        case .sources: return "מקורות"
        case .settings: return "הגדרות"
        case .search: return "חיפוש"
        }
    }

    var accessibilityID: String { "yueduRootTab_" + rawValue }
}

@MainActor
extension XCTestCase {
    /// SwiftUI's native Tab may expose its label in place of the authored ID.
    /// Resolve one actionable element and reject duplicate visible tab controls.
    func readrYueduPrimaryControl(
        _ tab: ReadrYueduPrimaryTab, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let predicate = NSPredicate(format: "identifier == %@ OR label == %@",
                                    tab.accessibilityID, tab.title(in: app))
        let nativeTabs = app.tabBars.buttons.matching(predicate)
        let authored = app.buttons.matching(identifier: tab.accessibilityID)
        let labeled = app.buttons.matching(NSPredicate(
            format: "label == %@ AND identifier != 'settingsToolbarButton'", tab.title(in: app)))
        let matches = firstHittableQuery([nativeTabs, authored, labeled],
                                         identifier: tab.accessibilityID)
        if matches.count != 1 { readrCapture(app, "ambiguous-tab-" + tab.rawValue) }
        XCTAssertEqual(matches.count, 1, "One visible system tab for \(tab.title(in: app))",
                       file: file, line: line)
        let button = matches.first ?? nativeTabs.firstMatch
        XCTAssertTrue(button.exists && button.isHittable && button.isEnabled,
                      "System tab must be actionable: \(tab.title(in: app))", file: file, line: line)
        XCTAssertEqual(button.label, tab.title(in: app), file: file, line: line)
        return button
    }

    func readrYueduTapPrimary(
        _ tab: ReadrYueduPrimaryTab, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let cell = app.cells.matching(identifier: tab.accessibilityID).firstMatch
        if cell.exists && cell.isHittable {
            readrAssertNativeControl(cell, app: app, file: file, line: line)
            XCTAssertEqual(cell.label, tab.title(in: app), file: file, line: line)
            cell.tap()
        } else {
            readrYueduPrimaryControl(tab, in: app, file: file, line: line).tap()
        }
    }

    func readrYueduAssertPrimaryTabs(
        in app: XCUIApplication, regular: Bool,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let window = app.windows.firstMatch.frame
        for tab in ReadrYueduPrimaryTab.allCases {
            let control = readrYueduPrimaryControl(tab, in: app, file: file, line: line)
            XCTAssertTrue(window.insetBy(dx: -1, dy: -1).contains(control.frame),
                          tab.title(in: app), file: file, line: line)
            if regular {
                XCTAssertLessThan(control.frame.midY, window.midY, tab.title(in: app), file: file, line: line)
            } else {
                XCTAssertGreaterThan(control.frame.midY, window.midY, tab.title(in: app), file: file, line: line)
            }
        }
        XCTAssertFalse(app.descendants(matching: .any)["readrLibrarySidebar"].firstMatch.exists,
                       "The system tab sidebar is the only sidebar", file: file, line: line)
        XCTAssertFalse(app.buttons["readrSidebarHome"].firstMatch.exists, file: file, line: line)
    }

    private func canonicalTabButtons(_ matches: [XCUIElement], identifier: String) -> [XCUIElement] {
        // In the iPadOS 27 top strip, a native button wraps its label in
        // another AX button. Require an actual parent-child pair and one
        // identical hit region. Two independent buttons still fail.
        if matches.count == 2, matches[0].identifier == identifier,
           matches[1].identifier == identifier,
           matches[0].frame == matches[1].frame,
           matches[0].label == matches[1].label,
           matches[0].isSelected == matches[1].isSelected,
           matches[0].buttons.matching(identifier: identifier).count == 1 {
            return [matches[0]]
        }
        return matches
    }

    private func firstHittableQuery(
        _ queries: [XCUIElementQuery], identifier: String
    ) -> [XCUIElement] {
        // On foregrounding, the native wrapper and its label can finish
        // animating on different frames. Wait for one usable hit region
        // within the existing deadline, retaining duplicate evidence.
        let deadline = Date().addingTimeInterval(8)
        var observed: [XCUIElement] = []
        var captured = false
        repeat {
            for query in queries {
                let matches = query.allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
                guard !matches.isEmpty else { continue }
                observed = canonicalTabButtons(matches, identifier: identifier)
                if observed.count == 1 { return observed }
                if !captured {
                    let details = observed.map { $0.debugDescription }.joined(separator: "\n")
                    let evidence = XCTAttachment(string: details)
                    evidence.name = "unsettled-native-" + identifier
                    evidence.lifetime = .keepAlways
                    add(evidence)
                    captured = true
                }
                // Do not fall through to another query when the more
                // specific one contains multiple actionable controls.
                break
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline
        return observed
    }
}

/// Real app interactions and retained evidence for the Readr presentation layer.
/// CI uses bundled fixtures because the real-book folder is gitignored.
@MainActor
extension XCTestCase {
    func readrLaunch(
        seed: TestSeedState = .books,
        dark: Bool = false,
        hebrew: Bool = false,
        dynamicType: TestDynamicType = .default,
        enableSync: Bool = false,
        mockAI: Bool = false,
        seedAnnotations: Bool = false,
        realText: Bool = false
    ) -> XCUIApplication {
        // `realText`: the reader reports the text a user hears, not its state for tests.
        let localeArguments = (realText ? ["--reader-real-text-value"] : []) + [
            "-AppleLanguages", hebrew ? "(he)" : "(en)",
            "-AppleLocale", hebrew ? "he_IL" : "en_US"
        ]
        // Existing app startup applies --enable-ai before --reset-preferences.
        // Reset in a separate launch, then let the existing AI setup grant
        // consent normally; do not bypass or alter the real consent gate.
        let cleanApp = launchApp(
            seed: seed,
            colorScheme: dark ? .dark : .light,
            dynamicType: dynamicType,
            resetPreferences: true,
            extraLaunchArguments: localeArguments
        )
        cleanApp.terminate()
        return launchApp(
            seed: seed,
            colorScheme: dark ? .dark : .light,
            dynamicType: dynamicType,
            enableAI: true,
            enableSync: enableSync,
            extraLaunchArguments: localeArguments + (mockAI ? ["--mock-ai"] : [])
                + (seedAnnotations ? ["--seed-readr-annotations"] : [])
        )
    }

    /// The Files picker's own bar. iOS 27.2 renamed it on iPhone.
    func readrFilesPickerBar(in app: XCUIApplication) -> XCUIElement {
        app.navigationBars.matching(NSPredicate(format: "identifier IN %@", [
            "UIDocumentPickerView", "FullDocumentManagerViewControllerNavigationBar"
        ] as NSArray)).firstMatch
    }

    /// The host navigation bar can exist while the Files extension is blank.
    /// Query hit testing only after the provider has laid out its own controls.
    func readrRequireFilesPicker(_ app: XCUIApplication, evidence: String,
                                 file: StaticString = #filePath, line: UInt = #line) {
        let started = ProcessInfo.processInfo.systemUptime
        let deadline = started + 12
        let provider = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "DOC.browsingRoot Source:")).firstMatch
        let cancel = app.buttons.matching(NSPredicate(format: "label == %@", "Cancel"))
        let ready = provider.waitForExistence(timeout: 12)
        let providerChecked = ProcessInfo.processInfo.systemUptime
        // A first XCTest waiter poll can take a full second. Probe immediately
        // when Files mounts, then wait only out of the original shared budget.
        let button = cancel.firstMatch
        var actionable = ready && providerChecked < deadline && button.isHittable
        let remaining = deadline - ProcessInfo.processInfo.systemUptime
        if ready && !actionable && remaining > 0 {
            actionable = button.waitForHittable(timeout: remaining)
        }
        let checked = ProcessInfo.processInfo.systemUptime
        actionable = actionable && checked <= deadline
        let timing = XCTAttachment(string: """
            providerSeconds=\(providerChecked - started)
            cancelProbeSeconds=\(checked - providerChecked)
            totalSeconds=\(checked - started)
            ready=\(ready) actionable=\(actionable)
            """)
        timing.name = evidence + "-timing"
        timing.lifetime = .keepAlways
        add(timing)
        readrCapture(app, evidence)
        XCTAssertTrue(readrFilesPickerBar(in: app).exists,
                      "Expected the system document picker", file: file, line: line)
        XCTAssertTrue(ready, "Files did not load its browsing view", file: file, line: line)
        XCTAssertTrue(actionable, "Files Cancel must be hittable within 12 seconds", file: file, line: line)
        XCTAssertEqual(cancel.count, 1, file: file, line: line)
        XCTAssertTrue(cancel.firstMatch.isEnabled, file: file, line: line)
    }

    func readrCapture(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        // XCTest can truncate a label between UTF-16 surrogates. Encode through
        // Swift to repair a split scalar without losing the rest of the AX tree.
        let hierarchy = XCTAttachment(
            data: Data(app.debugDescription.utf8),
            uniformTypeIdentifier: "public.utf8-plain-text"
        )
        hierarchy.name = name + "-accessibility"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    @discardableResult
    func readrTap(
        _ identifier: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        if identifier == "sheetCloseButton",
           app.descendants(matching: .any)["highlightsSheet"].firstMatch.exists,
           !app.buttons[identifier].firstMatch.isHittable {
            let notes = app.buttons["readerNotesButton"].firstMatch
            readrCloseHighlights(in: app, file: file, line: line)
            return notes
        }
        let element = identifier == "searchCancelButton"
            ? readrSearchCloseButton(in: app) : app.buttons[identifier].firstMatch
        XCTAssertTrue(element.waitForHittable(timeout: 8),
                      "Action must remain reachable: \(identifier)", file: file, line: line)
        element.tap()
        return element
    }

    @discardableResult
    func readrScrollTo(
        _ identifier: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let element = app.descendants(matching: .any)[identifier].firstMatch
        for _ in 0..<8 {
            if element.exists && element.isHittable { return element }
            app.swipeUp()
        }
        XCTAssertTrue(element.exists && element.isHittable,
                      "Settings destination must remain reachable: \(identifier)",
                      file: file, line: line)
        return element
    }

    func readrOpenBook(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        readrCapture(app, "library-before-opening-first-book")
        if app.descendants(matching: .any).matching(identifier: "readrHomeView").firstMatch.exists {
            readrShowAllBooks(in: app, file: file, line: line)
        }
        let book = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'bookCard_' OR identifier BEGINSWITH 'bookRow_'")
        ).firstMatch
        XCTAssertTrue(book.waitForHittable(timeout: 15), file: file, line: line)
        // The cover, as upstream: with accessibility text sizes the card's middle is its title,
        // which opens nothing.
        book.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.2)).tap()
        XCTAssertTrue(app.buttons["readerBackButton"].waitForHittable(timeout: 25),
                      "A real seeded book must open", file: file, line: line)
    }

    func readrRevealChrome(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let back = app.buttons["readerBackButton"]
        let contents = app.buttons["readerContentsButton"]
        // The shared native bar directly reflects visibility. Keep the
        // Contents readiness assertion after a real document has loaded.
        if !back.waitForExistence(timeout: 3) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(back.waitForHittable(timeout: 8),
                      "Shared reader chrome must be reachable", file: file, line: line)
        XCTAssertTrue(contents.waitForHittable(timeout: 25),
                      "The loaded reader must expose its Contents action", file: file, line: line)
    }

    func readrDismissSheetUsingGrabber(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let matches = app.buttons.matching(NSPredicate(format: "label == 'Sheet Grabber'"))
        let grabber = matches.firstMatch
        XCTAssertTrue(grabber.waitForHittable(timeout: 5), file: file, line: line)
        XCTAssertEqual(matches.count, 1, "One native sheet grabber must be active", file: file, line: line)
        let distance = app.windows.firstMatch.frame.maxY - 24 - grabber.frame.midY
        XCTAssertGreaterThan(distance, 44, "The sheet must have room to dismiss downward", file: file, line: line)
        let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)))
    }


    func readrDismissMoreUsingBackdrop(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let matches = readrMoreContainer(in: app)
        let popover = matches.firstMatch
        XCTAssertTrue(popover.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertEqual(matches.count, 1, file: file, line: line)
        let row = app.buttons["readerMoreReadAloud"]
        XCTAssertTrue(row.waitForHittable(timeout: 5), file: file, line: line)
        let window = app.windows.firstMatch
        let bounds = window.frame
        let card = popover.frame
        let rowFrame = row.frame
        XCTAssertTrue(card.contains(rowFrame), file: file, line: line)
        XCTAssertTrue(bounds.contains(card), file: file, line: line)
        let regions = [
            CGRect(x: bounds.minX, y: bounds.minY, width: card.minX - bounds.minX, height: bounds.height),
            CGRect(x: card.maxX, y: bounds.minY, width: bounds.maxX - card.maxX, height: bounds.height),
            CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: card.minY - bounds.minY),
            CGRect(x: bounds.minX, y: card.maxY, width: bounds.width, height: bounds.maxY - card.maxY)
        ].filter { $0.width > 0 && $0.height > 0 }
        let outside = regions.max { $0.width * $0.height < $1.width * $1.height } ?? .zero
        XCTAssertFalse(outside.isEmpty, "The native popover must leave a dismissal region",
                       file: file, line: line)
        let point = CGPoint(x: outside.midX, y: outside.midY)
        XCTAssertTrue(bounds.contains(point), file: file, line: line)
        XCTAssertFalse(card.contains(point), file: file, line: line)
        // Exercise native outside-popover dismissal, never a coordinate row tap.
        window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: point.x - bounds.minX, dy: point.y - bounds.minY)).tap()
        XCTAssertTrue(popover.waitForDisappearance(timeout: 5), file: file, line: line)
    }

    func readrSettingsDoneButton(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        // The sheet container must preserve its child's exact identifier.
        // Reject a regression that propagates settingsView onto the Done action.
        let matches = app.buttons.matching(NSPredicate(
            format: "label == 'Done' AND identifier == 'settingsDoneButton'"
        ))
        let done = matches.firstMatch
        XCTAssertTrue(done.waitForHittable(timeout: 8), file: file, line: line)
        XCTAssertEqual(matches.count, 1, "Settings must expose one Done action", file: file, line: line)
        return done
    }

    func readrAssertToolbarControls(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertFalse(app.buttons["TopOverflowBarButtonItem"].exists,
                       "The system must not fold the library's buttons away", file: file, line: line)
        for identifier in ["importBooksToolbarButton", "libraryActionsMenu"] {
            let matches = app.buttons.matching(identifier: identifier)
            let control = matches.firstMatch
            XCTAssertTrue(control.waitForHittable(timeout: 8), identifier, file: file, line: line)
            XCTAssertEqual(matches.count, 1,
                           "Adaptive toolbar must expose exactly one action: \(identifier)",
                           file: file, line: line)
            readrAssertNativeControl(control, app: app, file: file, line: line)
        }
        readrTap("libraryActionsMenu", in: app, file: file, line: line)
        // Upstream's options, then the host's commands. A short menu is a submenu for each
        // picker; a long one may scroll, but no command may be missing from it.
        for identifier in ["librarySearchToggleButton", "aiChatToolbarButton", "settingsToolbarButton",
                           "home_select", "yueduCompactDestinations"] {
            let matches = app.readrMenuButtons(identifier)
            XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 8), identifier, file: file, line: line)
            for _ in 0..<4 where !matches.firstMatch.isHittable {
                app.collectionViews.containing(.button, identifier: identifier).firstMatch.swipeUp()
            }
            XCTAssertTrue(matches.firstMatch.isHittable, identifier, file: file, line: line)
            XCTAssertEqual(matches.count, 1, "The native menu must preserve one action: " + identifier,
                           file: file, line: line)
        }
        // Leave the menu by its Search command, which opens the Search tab, and come back.
        for _ in 0..<4 where !app.readrMenuButtons("librarySearchToggleButton").firstMatch.isHittable {
            app.collectionViews.containing(.button, identifier: "home_select").firstMatch.swipeDown()
        }
        app.readrMenuButtons("librarySearchToggleButton").firstMatch.tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 8), file: file, line: line)
        XCTAssertFalse(app.buttons["libraryActionsMenu"].firstMatch.exists,
                       "The search page has no library toolbar", file: file, line: line)
        _ = readrTapYueduNavigationRoot("bookshelf", in: app, file: file, line: line)
        XCTAssertTrue(app.buttons["libraryActionsMenu"].firstMatch.waitForHittable(timeout: 8), file: file, line: line)
    }

    func readrAssertInsideWindow(
        _ element: XCUIElement, app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(element.waitForHittable(timeout: 8), file: file, line: line)
        let frame = element.frame
        let window = app.windows.firstMatch.frame.insetBy(dx: -1, dy: -1)
        XCTAssertTrue(window.contains(frame),
                      "Control \(element.identifier) must fit on screen: \(frame)",
                      file: file, line: line)
        XCTAssertGreaterThanOrEqual(frame.height, 44,
                                    "Action must retain a 44pt touch target", file: file, line: line)
    }

    /// A system bar reports its items' accessibility frames scaled down: the 44pt glass
    /// button measures 36pt. So prove the 44pt target by touching it: a tap just inside
    /// each edge of that circle must act.
    func readrAssertBarButtonTouchTarget(
        _ button: XCUIElement, app: XCUIApplication, opensAndCloses: (String) -> Void,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let reach: CGFloat = 21.5
        for (side, offset) in [("top", CGVector(dx: 0, dy: -reach)), ("bottom", CGVector(dx: 0, dy: reach)),
                               ("left", CGVector(dx: -reach, dy: 0)), ("right", CGVector(dx: reach, dy: 0))] {
            XCTAssertTrue(button.waitForHittable(timeout: 10), side, file: file, line: line)
            button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(offset).tap()
            opensAndCloses(side)
        }
    }
}


/// The system search field of a reader panel, once a touch can reach it.
@MainActor
func readrReaderSearchField(in app: XCUIApplication, timeout: TimeInterval = 30,
                            file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
    let field = app.searchFields.firstMatch
    XCTAssertTrue(field.waitForHittable(timeout: timeout), "The search field", file: file, line: line)
    return field
}

/// The clear button inside the system search field.
@MainActor
func readrSearchClearButton(in app: XCUIApplication) -> XCUIElement {
    app.searchFields.firstMatch.buttons.firstMatch
}

@MainActor
func readrChooseHighlightFilter(_ identifier: String, in app: XCUIApplication,
                                file: StaticString = #filePath, line: UInt = #line) {
    let menu = app.buttons["readrHighlightsFilterMenu"]
    let usesMenu = menu.waitForExistence(timeout: 3) && menu.isHittable
    if usesMenu {
        menu.tap()
    }
    let action = app.buttons[identifier]
    XCTAssertTrue(action.waitForHittable(timeout: 5), identifier, file: file, line: line)
    action.tap()
    guard usesMenu else { return }

    // An empty list can look identical under different filters. Require the
    // native menu to dismiss and the selected value to reach the panel.
    XCTAssertTrue(action.waitForDisappearance(timeout: 5),
                  "Filter menu stayed open after selection", file: file, line: line)
    let expected = String(identifier.dropFirst("highlightsSheetFilter".count))
    let committed = app.buttons.matching(identifier: "readrHighlightsFilterMenu")
        .matching(NSPredicate(format: "label ENDSWITH %@", ", " + expected)).firstMatch
    XCTAssertTrue(committed.waitForExistence(timeout: 5),
                  "Filter selection did not commit: \(expected)", file: file, line: line)
}

@MainActor
func readrCloseHighlights(in app: XCUIApplication,
                           file: StaticString = #filePath, line: UInt = #line) {
    let close = app.buttons["sheetCloseButton"]
    if close.exists && close.isHittable {
        close.tap()
    } else {
        let notes = app.buttons["readerNotesButton"]
        XCTAssertTrue(notes.waitForHittable(timeout: 5), file: file, line: line)
        notes.tap()
    }
    XCTAssertTrue(app.descendants(matching: .any)["highlightsSheet"].firstMatch.waitForDisappearance(timeout: 8),
                  "The reader inspector must close", file: file, line: line)
}

// Native toolbar Toggle may expose its action label without a custom
// accessibilityValue (confirmed on iPadOS 27.2). Require a recognizable
// state, then independently verify the mounted strip after each action.
@MainActor
func readrLibraryTitle(in header: XCUIElement) -> XCUIElement {
    header.staticTexts.matching(NSPredicate(format: "label IN %@", ["Library", "ספרייה"])).firstMatch
}

func readrThumbnailControlState(_ button: XCUIElement) -> Bool? {
    let labelState: Bool?
    switch button.label {
    case "Hide page thumbnails", "הסתרת תמונות ממוזערות של עמודים": labelState = true
    case "Show page thumbnails", "הצגת תמונות ממוזערות של עמודים": labelState = false
    default: labelState = nil
    }
    let valueState: Bool?
    switch button.value as? String {
    case "Shown", "מוצגות", "1": valueState = true
    case "Hidden", "מוסתרות", "0": valueState = false
    default: valueState = nil
    }
    if let labelState, let valueState, labelState != valueState { return nil }
    return labelState ?? valueState
}

/// The search panel's close button. While an iPhone's field is active it is the system's own.
@MainActor
func readrSearchCloseButton(in app: XCUIApplication) -> XCUIElement {
    // A focused system search field has a Close of its own, without an identifier.
    let own = app.buttons["searchCancelButton"].firstMatch
    if own.waitForExistence(timeout: 3) { return own }
    return app.buttons.matching(NSPredicate(
        format: "identifier == 'searchCancelButton' OR label IN %@", ["Cancel", "Close", "ביטול", "סגירה"])).firstMatch
}
