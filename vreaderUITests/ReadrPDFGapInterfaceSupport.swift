import XCTest

struct ReadrPDFObservedState: Decodable, Equatable {
    struct Link: Decodable, Equatable { let destinationPageIndex: Int; let frameInWindow: CGRect }
    let viewIdentity: String
    let documentIdentity: String
    let pageIndex: Int
    let pageCount: Int
    let nativeCharacterCount: Int?
    let scaleFactor: Double
    let autoScales: Bool
    let bounds: CGRect
    let frameInWindow: CGRect
    let links: [Link]
}

@MainActor
extension ReadrPDFReadingInterfaceTests {
    func pdfGapState(_ label: String) async throws -> ReadrPDFObservedState {
        let witness = pdfUnique("readrPDFNativeStateWitness", timeout: 20)
        var last: ReadrPDFObservedState?
        var stable = 0
        let ready = await readrWaitUntil(timeout: 10) {
            guard let raw = witness.value as? String,
                  let value = try? JSONDecoder().decode(ReadrPDFObservedState.self, from: Data(raw.utf8)) else { return false }
            stable = value == last ? stable + 1 : 0
            last = value
            return stable >= 2
        }
        XCTAssertTrue(ready, "The actual native page/zoom must settle before comparison")
        let result = try XCTUnwrap(last)
        let attachment = XCTAttachment(string: witness.value as? String ?? "<missing>")
        attachment.name = label + "-actual-pdfkit-state"
        attachment.lifetime = .keepAlways
        add(attachment)
        return result
    }

    func pdfGapAssertSameNativePlace(_ expected: ReadrPDFObservedState, label: String) async throws {
        let actual = try await pdfGapState(label)
        XCTAssertEqual(actual.viewIdentity, expected.viewIdentity, "The live PDFView must survive")
        XCTAssertEqual(actual.documentIdentity, expected.documentIdentity, "The source PDFDocument must survive")
        XCTAssertEqual(actual.pageIndex, expected.pageIndex)
        XCTAssertEqual(actual.scaleFactor, expected.scaleFactor, accuracy: 0.001,
                       "The observed manual zoom must survive this presentation change")
    }

    func pdfGapOpenContents() -> XCUIElement {
        readrRevealChrome(in: app)
        pdfButton("readerContentsButton").tap()
        return pdfUnique("tocSheet")
    }

    func pdfGapChooseLayout(_ name: String) async {
        readrRevealChrome(in: app)
        pdfButton("readerDisplayButton").tap()
        let panel = pdfUnique("readerSettingsPanel")
        let choices = app.buttons.matching(identifier: "readrLayout_\(name)")
        for _ in 0..<8 {
            if choices.element.exists && choices.element.isHittable { break }
            panel.swipeUp()
        }
        XCTAssertTrue(choices.element.waitForHittable(timeout: 5))
        XCTAssertEqual(choices.count, 1)
        if choices.element.isSelected { pdfButton("sheetCloseButton").tap() }
        else { choices.element.tap() }
        XCTAssertTrue(panel.waitForDisappearance(timeout: 8))
    }

    func pdfGapSetThumbnails(_ visible: Bool) async {
        readrRevealChrome(in: app)
        let button = pdfButton("readerPDFThumbnailsButton")
        XCTAssertNotNil(readrThumbnailControlState(button),
                        "The actual toolbar toggle must expose its state or action")
        if readrThumbnailControlState(button) != visible { button.tap() }
        let settled = await readrWaitUntil {
            readrThumbnailControlState(button) == visible
                && self.app.descendants(matching: .any).matching(identifier: "pdfThumbnailStrip").count == (visible ? 1 : 0)
        }
        XCTAssertTrue(settled)
    }

    func pdfGapEnterWideTablet() async -> CGRect {
        XCUIDevice.shared.orientation = .landscapeLeft
        let settled = await readrWaitUntil {
            let frame = self.app.windows.element(boundBy: 0).frame
            return frame.width >= 900 && frame.width > frame.height
        }
        XCTAssertTrue(settled, "This gate requires a real landscape iPad window")
        return app.windows.element(boundBy: 0).frame
    }

    func pdfGapResizeNarrow(from wide: CGRect) async {
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let window = app.windows.element(boundBy: 0)
        for _ in 0..<4 {
            let frame = window.frame
            if (500..<700).contains(frame.width) { return }
            let handles = system.otherElements.matching(identifier: "resize-grabber")
            XCTAssertTrue(handles.element.waitForHittable(timeout: 8))
            XCTAssertEqual(handles.count, 1)
            XCTAssertTrue(handles.element.label.contains("vreader"))
            let origin = window.coordinate(withNormalizedOffset: .zero)
            // Use the actual current frame, not the landscape size recorded
            // before a rotation. Request 610pt (the prior 885pt target
            // produced a real 799pt window, above the required boundary).
            let targetWidth: CGFloat = frame.width >= 700 ? 610 : 620
            let start = origin.withOffset(CGVector(dx: frame.width - 10, dy: frame.height - 10))
            let end = origin.withOffset(CGVector(dx: targetWidth - 10, dy: frame.height - 10))
            start.press(forDuration: 0.2, thenDragTo: end)
            let changed = await readrWaitUntil(timeout: 5) {
                abs(window.frame.width - frame.width) > 5
            }
            let a = XCTAttachment(string: "before=\(frame) after=\(window.frame) requestedWidth=\(targetWidth) changed=\(changed)")
            a.name = "pdf-native-resize-attempt"
            a.lifetime = .keepAlways
            add(a)
        }
        XCTAssertTrue((500..<700).contains(window.frame.width),
                      "Actual native window must cross the 700pt boundary: \(window.frame)")
    }

    func pdfGapRestoreWide(_ wide: CGRect) async {
        let window = app.windows.element(boundBy: 0)
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<3 {
            let frame = window.frame
            if frame.width >= 900 { return }
            let handles = system.otherElements.matching(identifier: "resize-grabber")
            XCTAssertTrue(handles.element.waitForHittable(timeout: 8))
            XCTAssertEqual(handles.count, 1)
            let origin = window.coordinate(withNormalizedOffset: .zero)
            origin.withOffset(CGVector(dx: frame.width - 10, dy: frame.height - 10))
                .press(forDuration: 0.2, thenDragTo: origin.withOffset(CGVector(
                    dx: wide.maxX - 10 - frame.minX, dy: wide.maxY - 10 - frame.minY)))
            _ = await readrWaitUntil(timeout: 5) { abs(window.frame.width - frame.width) > 5 }
        }
        XCTAssertGreaterThanOrEqual(window.frame.width, 900,
                                    "Restore the actual wide native window")
    }

    func pdfGapVisiblePagedText() -> String {
        ["nativeTextPagedColumn0", "nativeTextPagedColumn1"].compactMap { id in
            let view = app.textViews.matching(identifier: id).element
            guard view.exists, view.isHittable else { return nil }
            return view.value as? String ?? view.label
        }.joined()
    }

    func pdfGapAssertColumns(_ count: Int) async {
        let first = app.textViews.matching(identifier: "nativeTextPagedColumn0")
        let second = app.textViews.matching(identifier: "nativeTextPagedColumn1")
        let ready = await readrWaitUntil(timeout: 15) {
            first.count == 1 && first.element.isHittable
                && ((first.element.value as? String)?.count ?? 0) > 40
                && (count == 2 ? second.count == 1 && second.element.isHittable
                    : second.count == 0 || !second.element.isHittable)
        }
        XCTAssertTrue(ready)
        if count == 2 { XCTAssertLessThanOrEqual(first.element.frame.maxX, second.element.frame.minX + 1) }
    }
}
