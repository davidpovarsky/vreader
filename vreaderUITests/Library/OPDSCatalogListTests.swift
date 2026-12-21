// Purpose: UI tests for the OPDS catalog browser surface (feature #36).
// Verifies the catalogs sheet presents from the library toolbar globe
// icon, surfaces the toolbar Add Catalog entry point, and dismisses
// cleanly via Done. Assertions stay state-invariant so the suite is
// robust whether the user has zero catalogs (empty-state shape) or
// any catalogs already saved — OPDS catalogs are persisted in
// UserDefaults under "opds.savedCatalogs" and that store is NOT
// reset by `--uitesting` (which only swaps the SwiftData model store
// for an in-memory container).
//
// @coordinates-with: vreader/Views/OPDS/OPDSCatalogListView.swift,
//   vreader/Views/LibraryView.swift, vreader/Services/OPDS/OPDSClient.swift

import XCTest

@MainActor
final class OPDSCatalogListTests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = launchApp(seed: .books)
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: - Helpers

    private func openOPDSCatalogs() {
        let toolbarButton = app.buttons["opdsCatalogsToolbarButton"]
        XCTAssertTrue(
            toolbarButton.waitForHittable(timeout: 5),
            "OPDS catalogs toolbar button should be hittable"
        )
        toolbarButton.tap()
    }

    // MARK: - Sheet Presentation

    func testOPDSCatalogsSheetOpens() {
        openOPDSCatalogs()

        let title = app.navigationBars["OPDS Catalogs"]
        XCTAssertTrue(
            title.waitForExistence(timeout: 5),
            "OPDS catalogs sheet should present with navigation title 'OPDS Catalogs'"
        )
    }

    // MARK: - Toolbar Add Catalog (state-invariant)

    func testOPDSToolbarAddCatalogButton() {
        openOPDSCatalogs()

        // The row that adds a catalog closes the list, whether or not
        // there are saved catalogs.
        let toolbarAdd = app.buttons["opdsAddCatalog"]
        XCTAssertTrue(
            toolbarAdd.waitForHittable(timeout: 5),
            "The 'Add Catalog' row should be hittable"
        )
    }

    // MARK: - Done Dismisses

    func testOPDSCatalogsSheetDismisses() {
        openOPDSCatalogs()

        let doneButton = app.buttons["opdsCatalogsDoneButton"]
        XCTAssertTrue(
            doneButton.waitForHittable(timeout: 5),
            "Done button should be hittable"
        )
        doneButton.tap()

        let title = app.navigationBars["OPDS Catalogs"]
        XCTAssertTrue(
            title.waitForDisappearance(timeout: 5),
            "OPDS sheet should dismiss after Done"
        )

        let libraryView = app.otherElements[AccessibilityID.libraryView]
        XCTAssertTrue(
            libraryView.waitForExistence(timeout: 5),
            "Library should be visible after dismissing the OPDS sheet"
        )
    }

    // MARK: - Accessibility Audit

    func testOPDSCatalogsAccessibilityAudit() {
        openOPDSCatalogs()

        let title = app.navigationBars["OPDS Catalogs"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))

        auditCurrentScreen(app: app)
    }

    // MARK: - Empty State (with --reset-preferences, bug #152 / GH #426)

    /// Verifies the empty-state shape is reachable in a deterministic
    /// way using the `--reset-preferences` launch arg (bug #152 fix).
    /// Without this flag the test would flake based on residual
    /// UserDefaults state from prior simulator sessions, which is why
    /// the rest of this suite uses state-invariant assertions only.
    func testOPDSEmptyStateWithResetPreferences() {
        // Re-launch with the new opt-in flag so `opds.savedCatalogs`
        // is wiped before the OPDS view ever reads it.
        app = launchApp(seed: .books, resetPreferences: true)

        let toolbarButton = app.buttons["opdsCatalogsToolbarButton"]
        XCTAssertTrue(toolbarButton.waitForHittable(timeout: 5))
        toolbarButton.tap()

        // The page is one list, empty or not: with nothing saved it holds
        // only the row that adds a catalog.
        XCTAssertTrue(app.navigationBars["OPDS Catalogs"].waitForExistence(timeout: 5))
        let saved = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'opdsCatalog_'"))
        XCTAssertEqual(saved.count, 0, "--reset-preferences must leave no saved catalog")

        let addCatalogPredicate = NSPredicate(format: "label == %@", "Add Catalog")
        let addCatalogButton = app.buttons.matching(addCatalogPredicate).firstMatch
        XCTAssertTrue(
            addCatalogButton.waitForExistence(timeout: 3),
            "The Add Catalog row should be reachable when catalogs UserDefaults is wiped"
        )
        XCTAssertTrue(
            addCatalogButton.isHittable,
            "The Add Catalog row should be hittable"
        )
    }
}
