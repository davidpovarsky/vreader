import PDFKit
import XCTest

@MainActor
extension ReadrPDFReadingInterfaceTests {
    /// Run this case with the file created by make-readr-hebrew-selection-fixture.py.
    @objc func testPDFOriginalPagesCopiesMultilineHebrewDragExactly() async throws {
        try await copyHebrewDrag(columns: false)
    }

    @objc func testPDFOriginalPagesCopiesTwoColumnHebrewDragExactly() async throws {
        try await copyHebrewDrag(columns: true)
    }

    private func copyHebrewDrag(columns: Bool) async throws {
        let filename = columns ? "readr-hebrew-columns.pdf" : "readr-hebrew-selection.pdf"
        guard let path = ProcessInfo.processInfo.environment["READR_PDF_FIXTURE_PATH"],
              URL(fileURLWithPath: path).lastPathComponent == filename else {
            throw XCTSkip("This case needs READR_PDF_FIXTURE_PATH pointing to \(filename)")
        }
        let fixture = try HebrewDragPDFFixture(url: URL(fileURLWithPath: path), columns: columns)

        app = launchApp(seed: .empty, colorScheme: .light, resetPreferences: true, extraLaunchArguments: [
            "--disable-kindle-convert", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ])
        try await importPDFReadingFixture(named: filename)
        _ = try openPDFReadingBook(surface: "pdfPageIndicator")
        await choosePDFMode("Original pages", normalizeScroll: true)
        await assertOriginalPage(1, total: 3)

        let window = app.windows.firstMatch
        let before = try await pdfGapState("pdf-hebrew-drag-before")
        let firstWord = try fixture.coordinate(fixture.firstWord, in: before, window: window)
        firstWord.press(forDuration: 0.9)
        _ = pdfUnique("selectionPopover")
        readrCapture(app, "pdf-hebrew-drag-initial-word")

        let anchored = try await pdfGapState("pdf-hebrew-drag-anchored")
        let handle = try fixture.coordinate(fixture.trailingHandle, in: anchored, window: window)
        let end = try fixture.coordinate(fixture.end, in: anchored, window: window)
        XCTAssertGreaterThan(end.screenPoint.y - handle.screenPoint.y, 40)

        handle.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        pdfButton("selectionPopoverMore").tap()
        pdfButton("selectionPopoverShowText").tap()
        let preview = pdfUnique("selectionPopoverPreview").label
        readrCapture(app, "pdf-hebrew-drag-selection")
        XCTAssertTrue(preview.contains("DragStart") && preview.contains("DragEnd"),
                      "Dragging the native handle must extend the selection across both Hebrew lines: \(preview)")
        pdfButton("selectionPopoverCopy").tap()
        XCTAssertTrue(app.descendants(matching: .any)["selectionPopover"].firstMatch.waitForDisappearance(timeout: 8))

        // Use a separate source word to open an empty multiline editor. Paste
        // into the editor via UIKit so the test observes the app's clipboard.
        let after = try await pdfGapState("pdf-hebrew-drag-after-copy")
        XCTAssertEqual(after.documentIdentity, before.documentIdentity)
        let note = try fixture.coordinate(fixture.note, in: after, window: window)
        note.press(forDuration: 0.9)
        pdfButton("selectionPopoverNote").tap()
        let editor = app.textViews["pdfNoteTextEditor"]
        XCTAssertTrue(editor.waitForHittable(timeout: 8))
        XCTAssertTrue((editor.value as? String ?? "").isEmpty, "Paste needs a fresh note draft")
        editor.tap()
        editor.press(forDuration: 1)
        let menuPaste = app.menuItems["Paste"]
        let buttonPaste = app.buttons["Paste"]
        let pasteReady = await readrWaitUntil { menuPaste.isHittable || buttonPaste.isHittable }
        XCTAssertTrue(pasteReady, "Copy must expose the payload through native Paste")
        let paste = menuPaste.isHittable ? menuPaste : buttonPaste
        paste.tap()

        let pasted = await readrWaitUntil { !(editor.value as? String ?? "").isEmpty }
        XCTAssertTrue(pasted, "The multiline editor must receive text from the clipboard")
        let actual = try XCTUnwrap(editor.value as? String)
        let payload = XCTAttachment(string: """
            Expected PDF text: \(fixture.text.debugDescription)
            Actual pasted text: \(actual.debugDescription)
            Expected UTF-16: \(Array(fixture.text.utf16))
            Actual UTF-16: \(Array(actual.utf16))
            """)
        payload.name = "pdf-hebrew-drag-literal-paste"
        payload.lifetime = .keepAlways
        add(payload)
        readrCapture(app, "pdf-hebrew-drag-native-paste")
        XCTAssertEqual(Array(actual.utf16), Array(fixture.text.utf16),
                       "Drag then Copy must preserve the entire source payload, including line separators and niqqud")
        pdfButton("pdfNoteCancelButton").tap()
        XCTAssertTrue(editor.waitForDisappearance(timeout: 8))
    }
}

@MainActor
private struct HebrewDragPDFFixture {
    let text: String
    let firstWord: CGPoint
    let trailingHandle: CGPoint
    let end: CGPoint
    let note: CGPoint
    let near: CGPoint
    let far: CGPoint

    init(url: URL, columns: Bool) throws {
        // Build the oracle from an independent read-only instance of the exact
        // fixture. Never ask the reader for its chosen text or range.
        let document = try XCTUnwrap(PDFDocument(url: url), "XCTest must be able to read the staged PDF")
        XCTAssertEqual(document.pageCount, 3)
        let page = try XCTUnwrap(document.page(at: 0))
        let source = try XCTUnwrap(page.string) as NSString
        let first = source.range(of: "DragStart")
        let last = source.range(of: "DragEnd")
        let noteRange = source.range(of: "NoteAnchor")
        guard first.location != NSNotFound, last.location != NSNotFound, noteRange.location != NSNotFound,
              first.location < last.location, NSMaxRange(last) <= noteRange.location,
              NSMaxRange(noteRange) <= page.numberOfCharacters else {
            throw HebrewDragFixtureError.invalidBoundaryWords
        }
        let selection = try XCTUnwrap(document.selection(
            from: page, atCharacterIndex: first.location, to: page, atCharacterIndex: NSMaxRange(last) - 1
        ))
        let literal = try XCTUnwrap(selection.string)
        XCTAssertTrue(literal.hasPrefix("DragStart") && literal.hasSuffix("DragEnd"), literal.debugDescription)
        // Check the two independently authored rows, including every mark,
        // without assuming the renderer's order inside bidi glyph clusters.
        // The clipboard comparison above preserves order and code units.
        let rows = literal.split(whereSeparator: \.isNewline)
        XCTAssertEqual(rows.count, 4, literal.debugDescription)
        XCTAssertEqual(rows.map { hebrewScalars(in: $0) }.filter { !$0.isEmpty },
                       ["שָׁלוֹם עוֹלָם", "בְּרֵאשִׁית אוֹר"].map { hebrewScalars(in: $0[...]) })
        text = literal

        let firstWordBounds = try XCTUnwrap(page.selection(for: first)).bounds(for: page)
        let lastWord = try XCTUnwrap(page.selection(for: last)).bounds(for: page)
        let noteWord = try XCTUnwrap(page.selection(for: noteRange)).bounds(for: page)
        XCTAssertTrue([firstWordBounds, lastWord, noteWord].allSatisfy {
            !$0.isEmpty && page.bounds(for: .mediaBox).contains($0)
        })
        if columns {
            // The native PDF order crosses the gutter once. Require two
            // separate text blocks, each containing a full Hebrew line.
            let boxes = selection.selectionsByLine().map { $0.bounds(for: page) }
            XCTAssertEqual(boxes.count, 4)
            let gutter: CGFloat = page.bounds(for: .mediaBox).midX
            XCTAssertTrue(boxes.prefix(2).allSatisfy { !$0.isEmpty && $0.maxX < gutter })
            XCTAssertTrue(boxes.suffix(2).allSatisfy { !$0.isEmpty && $0.minX > gutter })
        } else {
            XCTAssertEqual(firstWordBounds.minX, lastWord.minX, accuracy: 1)
        }
        firstWord = CGPoint(x: firstWordBounds.midX, y: firstWordBounds.midY)
        // The LTR guard word anchors the native trailing stem at its lower
        // right edge. Drag that stem through the two RTL rows.
        trailingHandle = CGPoint(x: firstWordBounds.maxX, y: firstWordBounds.minY)
        // The native magnifier offsets the grabber above the finger.
        // Use the empty gap before the note, without crossing its midpoint.
        let gap = lastWord.minY - noteWord.maxY
        XCTAssertGreaterThan(gap, 0)
        end = CGPoint(x: lastWord.maxX + lastWord.height / 4,
                      y: lastWord.minY - gap * 0.45)
        note = CGPoint(x: noteWord.midX, y: noteWord.midY)

        func marker(_ target: Int) throws -> CGPoint {
            let annotation = try XCTUnwrap(page.annotations.first { link in
                let destination = (link.action as? PDFActionGoTo)?.destination ?? link.destination
                guard let targetPage = destination?.page else { return false }
                return document.index(for: targetPage) == target
            }, "The fixture needs a geometric link to page \(target + 1)")
            return CGPoint(x: annotation.bounds.midX, y: annotation.bounds.midY)
        }
        near = try marker(1)
        far = try marker(2)
        XCTAssertGreaterThan(far.x, near.x)
        XCTAssertLessThan(far.y, near.y)
    }

    func coordinate(_ point: CGPoint, in state: ReadrPDFObservedState,
                    window: XCUIElement) throws -> XCUICoordinate {
        XCTAssertEqual(state.pageIndex, 0)
        XCTAssertEqual(state.pageCount, 3)
        XCTAssertGreaterThan(state.nativeCharacterCount ?? 0, 0)
        let first = try XCTUnwrap(state.links.first { $0.destinationPageIndex == 1 }?.frameInWindow)
        let last = try XCTUnwrap(state.links.first { $0.destinationPageIndex == 2 }?.frameInWindow)
        let scaleX = (last.midX - first.midX) / (far.x - near.x)
        let scaleY = (last.midY - first.midY) / (near.y - far.y)
        XCTAssertEqual(scaleX, CGFloat(state.scaleFactor), accuracy: 0.02)
        XCTAssertEqual(scaleY, scaleX, accuracy: 0.02)
        let hit = CGPoint(x: first.midX + (point.x - near.x) * scaleX,
                          y: first.midY + (near.y - point.y) * scaleY)
        XCTAssertTrue(state.frameInWindow.insetBy(dx: 4, dy: 4).contains(hit), "Offscreen PDF hit \(hit)")
        XCTAssertTrue(CGRect(origin: .zero, size: window.frame.size).contains(hit), "Offscreen window hit \(hit)")
        return window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: hit.x, dy: hit.y))
    }
}

private func hebrewScalars(in line: Substring) -> [UInt32] {
    line.unicodeScalars.map(\.value).filter { (0x0591...0x05EA).contains($0) }.sorted()
}

private enum HebrewDragFixtureError: LocalizedError {
    case invalidBoundaryWords

    var errorDescription: String? {
        "The authored boundary words must map to ordered PDFKit character ranges"
    }
}
