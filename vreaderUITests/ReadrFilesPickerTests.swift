import XCTest

@MainActor
extension ReadrPDFReadingInterfaceTests {
    /// On a dedicated simulator, stage the 40-page PDF in On My iPad.
    /// Exercise the actual Files provider and the multi-select completion path.
    func testFilesPickerImportsExactPDFAndReopensAfterRelaunch() async throws {
        guard ProcessInfo.processInfo.environment["READR_FILES_PICKER_ISOLATED"] == "1" else {
            throw XCTSkip("Requires the isolated On My iPad Files fixture")
        }
        // Persistence across termination requires the disk-backed test store.
        app = launchPDFReadingApp()
        XCTAssertTrue(app.otherElements["libraryView"].waitForExistence(timeout: 15))
        readrShowAllBooks(in: app)
        XCTAssertEqual(pdfBookMatches.count, 0)
        let importButtonID = AccessibilityID.importBooksButton
        XCTAssertTrue(app.buttons[importButtonID].waitForHittable(timeout: 15))
        let cancel = app.buttons["Cancel"].firstMatch
        readrTap(importButtonID, in: app)
        XCTAssertTrue(cancel.waitForHittable(timeout: 12))
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 10))
        XCUIDevice.shared.press(.home)
        app.activate()
        readrTap(importButtonID, in: app)
        let local = app.cells["DOC.sidebar.item.On My iPad"]
        XCTAssertTrue(local.waitForHittable(timeout: 15))
        local.tap()
        let file = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Ariel-40-pages")).firstMatch
        readrCapture(app, "files-local-source")
        XCTAssertTrue(file.waitForHittable(timeout: 15))
        file.tap()
        let confirm = app.buttons["Open"].firstMatch
        XCTAssertTrue(confirm.waitForHittable(timeout: 10))
        confirm.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 12))
        let fingerprint = "pdf:13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3:103793"
        readrShowAllBooks(in: app)
        let imported = await readrWaitUntil(timeout: 30) { self.pdfBookMatches.count == 1 }
        XCTAssertTrue(imported)
        let key = pdfBookMatches.element.identifier
        XCTAssertTrue(["bookCard_" + fingerprint, "bookRow_" + fingerprint].contains(key))
        readrCapture(app, "files-imported-card")
        app.terminate()
        app = launchPDFReadingApp()
        let reopened = try openPDFReadingBook(surface: "pdfPageIndicator")
        XCTAssertEqual(reopened, key)
        await assertOriginalPage(1, total: 40)
        readrCapture(app, "files-reopened-pdf")
    }
}
