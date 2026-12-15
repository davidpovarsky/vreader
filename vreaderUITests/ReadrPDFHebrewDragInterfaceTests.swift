import PDFKit
import XCTest

@MainActor
extension ReadrPDFReadingInterfaceTests {
    /// Run this case with the file created by make-readr-hebrew-selection-fixture.py.
    @objc func testPDFOriginalPagesCopiesMultilineHebrewDragExactly() async throws {
        try await copyHebrewDrag(layout: .single)
    }

    @objc func testPDFOriginalPagesCopiesTwoColumnHebrewDragExactly() async throws {
        try await copyHebrewDrag(layout: .columns)
    }

    @objc func testPDFOriginalPagesCopiesCrossPageHebrewDragExactly() async throws {
        try await copyHebrewDrag(layout: .pages)
    }

    private func copyHebrewDrag(layout: HebrewDragLayout) async throws {
        let filename = "readr-hebrew-\(layout.rawValue).pdf"
        guard let path = ProcessInfo.processInfo.environment["READR_PDF_FIXTURE_PATH"],
              URL(fileURLWithPath: path).lastPathComponent == filename else {
            throw XCTSkip("This case needs READR_PDF_FIXTURE_PATH pointing to \(filename)")
        }
        let fixture = try HebrewDragPDFFixture(url: URL(fileURLWithPath: path), layout: layout)

        var launchArguments = ["--disable-kindle-convert", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if layout == .pages { launchArguments.append("--readr-pdf-visible-page-frames") }
        app = launchApp(seed: .empty, colorScheme: .light, resetPreferences: true, extraLaunchArguments: launchArguments)
        try await importPDFReadingFixture(named: filename)
        _ = try openPDFReadingBook(surface: "pdfPageIndicator")
        await choosePDFMode("Original pages", normalizeScroll: true)
        // PDFKit reports the midpoint page in continuous mode. Page 2 can
        // be current while the entire page 1 selection start remains visible.
        if layout != .pages { await assertOriginalPage(1, total: 3) }

        let window = app.windows.firstMatch
        let before = try await hebrewDragViewport(layout: layout, label: "pdf-hebrew-drag-before", window: window,
                                                  reveal: [fixture.firstWord, fixture.trailingHandle, fixture.end])
        let firstWord = try fixture.coordinate(fixture.firstWord, in: before, window: window)
        firstWord.press(forDuration: 0.9)
        _ = pdfUnique("selectionPopover")
        readrCapture(app, "pdf-hebrew-drag-initial-word")

        let anchored = try await hebrewDragViewport(layout: layout, label: "pdf-hebrew-drag-anchored", window: window)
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
        let after = try await hebrewDragViewport(layout: layout, label: "pdf-hebrew-drag-after-copy", window: window,
                                                 reveal: [fixture.note])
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

    private func hebrewDragViewport(layout: HebrewDragLayout, label: String, window: XCUIElement,
                                    reveal targets: [HebrewDragTarget] = []) async throws -> HebrewDragViewport {
        guard layout == .pages else { return .calibrated(try await pdfGapState(label)) }
        let witness = pdfUnique("readrPDFNativeStateWitness", timeout: 20)

        func settledViewport() async throws -> HebrewDragPageViewport {
            var observed: HebrewDragPageViewport?
            var repeats = 0
            let settled = await readrWaitUntil(timeout: 10) {
                guard let raw = witness.value as? String,
                      let current = try? JSONDecoder().decode(HebrewDragPageViewport.self, from: Data(raw.utf8))
                else { return false }
                repeats = current == observed ? repeats + 1 : 0
                observed = current
                return repeats >= 2
            }
            XCTAssertTrue(settled, "The visible PDF page frames must settle")
            return try XCTUnwrap(observed)
        }

        var viewport = try await settledViewport()
        for _ in 0..<3 {
            guard !viewport.shows(targets, in: window) else { break }
            let visible = viewport.visibleArea(in: window)
            guard !visible.isEmpty else { break }

            let delta: CGFloat
            if let missing = targets.first(where: { viewport.windowPoint(for: $0) == nil }) {
                delta = missing.pageIndex < viewport.pageIndex ? visible.height / 2 : -visible.height / 2
            } else if let tooHigh = targets.compactMap(viewport.windowPoint).first(where: { $0.y < visible.minY }) {
                delta = visible.minY - tooHigh.y + 24
            } else if let tooLow = targets.compactMap(viewport.windowPoint).first(where: { $0.y > visible.maxY }) {
                delta = visible.maxY - tooLow.y - 24
            } else {
                break
            }
            let distance = max(-visible.height / 2, min(delta, visible.height / 2))
            let origin = window.coordinate(withNormalizedOffset: .zero)
            let x = visible.minX + visible.width * 0.85
            let start = origin.withOffset(CGVector(dx: x, dy: visible.midY - distance / 2))
            let end = origin.withOffset(CGVector(dx: x, dy: visible.midY + distance / 2))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            viewport = try await settledViewport()
        }

        let attachment = XCTAttachment(data: try JSONEncoder().encode(viewport), uniformTypeIdentifier: "public.json")
        attachment.name = label + "-actual-pdfkit-visible-pages"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertEqual(viewport.pageCount, 3)
        XCTAssertTrue(viewport.shows(targets, in: window),
                      "The continuous PDF viewport must show the required gesture points")
        return .pages(viewport)
    }
}

private enum HebrewDragLayout: String {
    case single = "selection", columns, pages
}

private struct HebrewDragTarget {
    let point: CGPoint
    let pageIndex: Int
}

private enum HebrewDragViewport {
    case calibrated(ReadrPDFObservedState)
    case pages(HebrewDragPageViewport)

    var documentIdentity: String {
        switch self {
        case .calibrated(let state): state.documentIdentity
        case .pages(let state): state.documentIdentity
        }
    }
}

private struct HebrewDragPageViewport: Codable, Equatable {
    struct PageFrame: Codable, Equatable {
        let pageIndex: Int
        let boundsInPage: CGRect
        let frameInWindow: CGRect
    }

    let documentIdentity: String
    let pageIndex: Int
    let pageCount: Int
    let frameInWindow: CGRect
    let visiblePageFrames: [PageFrame]

    @MainActor
    func visibleArea(in window: XCUIElement) -> CGRect {
        frameInWindow.intersection(CGRect(origin: .zero, size: window.frame.size)).insetBy(dx: 12, dy: 12)
    }

    @MainActor
    func shows(_ targets: [HebrewDragTarget], in window: XCUIElement) -> Bool {
        let visible = visibleArea(in: window)
        return targets.allSatisfy { windowPoint(for: $0).map(visible.contains) ?? false }
    }

    func windowPoint(for target: HebrewDragTarget) -> CGPoint? {
        guard let page = visiblePageFrames.first(where: { $0.pageIndex == target.pageIndex }),
              page.boundsInPage.contains(target.point), !page.frameInWindow.isEmpty else { return nil }
        let bounds = page.boundsInPage
        let frame = page.frameInWindow
        return CGPoint(x: frame.minX + (target.point.x - bounds.minX) * frame.width / bounds.width,
                       y: frame.minY + (bounds.maxY - target.point.y) * frame.height / bounds.height)
    }
}

@MainActor
private struct HebrewDragPDFFixture {
    let text: String
    let firstWord: HebrewDragTarget
    let trailingHandle: HebrewDragTarget
    let end: HebrewDragTarget
    let note: HebrewDragTarget
    let near: CGPoint
    let far: CGPoint

    init(url: URL, layout: HebrewDragLayout) throws {
        // Build the oracle from an independent read-only instance of the exact
        // fixture. Never ask the reader for its chosen text or range.
        let document = try XCTUnwrap(PDFDocument(url: url), "XCTest must be able to read the staged PDF")
        XCTAssertEqual(document.pageCount, 3)
        let page = try XCTUnwrap(document.page(at: 0))
        let source = try XCTUnwrap(page.string) as NSString
        let first = source.range(of: "DragStart")
        let acrossPages = layout == .pages
        let finalPage = try XCTUnwrap(document.page(at: acrossPages ? 1 : 0))
        if acrossPages {
            XCTAssertEqual(page.rotation, 0)
            XCTAssertEqual(finalPage.rotation, 0)
        }
        let finalText = try XCTUnwrap(finalPage.string) as NSString
        let last = finalText.range(of: "DragEnd")
        let noteRange = finalText.range(of: "NoteAnchor")
        guard first.location != NSNotFound, last.location != NSNotFound, noteRange.location != NSNotFound,
              (acrossPages || first.location < last.location), NSMaxRange(last) <= noteRange.location,
              NSMaxRange(noteRange) <= finalPage.numberOfCharacters else {
            throw HebrewDragFixtureError.invalidBoundaryWords
        }
        let selection = try XCTUnwrap(document.selection(
            from: page, atCharacterIndex: first.location, to: finalPage, atCharacterIndex: NSMaxRange(last) - 1
        ))
        XCTAssertEqual(selection.pages.map { document.index(for: $0) }, acrossPages ? [0, 1] : [0])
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
        let lastWord = try XCTUnwrap(finalPage.selection(for: last)).bounds(for: finalPage)
        let noteWord = try XCTUnwrap(finalPage.selection(for: noteRange)).bounds(for: finalPage)
        XCTAssertTrue(!firstWordBounds.isEmpty && page.bounds(for: .mediaBox).contains(firstWordBounds))
        XCTAssertTrue([lastWord, noteWord].allSatisfy {
            !$0.isEmpty && finalPage.bounds(for: .mediaBox).contains($0)
        })
        if layout == .columns {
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
        firstWord = HebrewDragTarget(point: CGPoint(x: firstWordBounds.midX, y: firstWordBounds.midY), pageIndex: 0)
        // The LTR guard word anchors the native trailing stem at its lower
        // right edge. Drag that stem through the two RTL rows.
        trailingHandle = HebrewDragTarget(point: CGPoint(x: firstWordBounds.maxX, y: firstWordBounds.minY),
                                          pageIndex: 0)
        // The native magnifier offsets the grabber above the finger.
        // Use the empty gap before the note, without crossing its midpoint.
        let gap = lastWord.minY - noteWord.maxY
        XCTAssertGreaterThan(gap, 0)
        let finalPageIndex = acrossPages ? 1 : 0
        end = HebrewDragTarget(point: CGPoint(x: lastWord.maxX + lastWord.height / 4, y: lastWord.minY - gap * 0.45),
                               pageIndex: finalPageIndex)
        note = HebrewDragTarget(point: CGPoint(x: noteWord.midX, y: noteWord.midY), pageIndex: finalPageIndex)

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

    func coordinate(_ target: HebrewDragTarget, in viewport: HebrewDragViewport,
                    window: XCUIElement) throws -> XCUICoordinate {
        switch viewport {
        case .pages(let state):
            let hit = try XCTUnwrap(state.windowPoint(for: target), "The gesture's source page must be visible")
            XCTAssertTrue(state.visibleArea(in: window).contains(hit), "Offscreen PDF hit \(hit)")
            return window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: hit.x, dy: hit.y))
        case .calibrated(let state):
            return try calibratedCoordinate(target.point, in: state, window: window)
        }
    }

    private func calibratedCoordinate(_ point: CGPoint, in state: ReadrPDFObservedState,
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
