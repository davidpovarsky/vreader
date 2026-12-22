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
        var settled = await readrWaitUntil {
            let frame = self.app.windows.element(boundBy: 0).frame
            return frame.width >= 900 && frame.width > frame.height
        }
        // Rotation does not expand a window retained by a prior failed case.
        // Preserve the normal wide entry; recover a retained narrow window
        // only through this app's actual system resize handle.
        if !settled {
            let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let displayReady = await readrWaitUntil {
                let frame = system.frame
                return frame.width >= 900 && frame.width > frame.height
            }
            XCTAssertTrue(displayReady, "The actual iPad display must settle in landscape")
            if displayReady {
                await pdfGapRestoreWide(system.frame)
                settled = await readrWaitUntil {
                    let frame = self.app.windows.element(boundBy: 0).frame
                    return frame.width >= 900 && frame.width > frame.height
                }
            }
        }
        XCTAssertTrue(settled, "This gate requires a real landscape iPad window")
        return app.windows.element(boundBy: 0).frame
    }

    func pdfGapResizeNarrow(from wide: CGRect) async {
        let window = app.windows.element(boundBy: 0)
        for _ in 0..<4 {
            guard let frame = await pdfGapSettledWindowFrame(window) else { return }
            if (500..<700).contains(frame.width) { return }
            let targetWidth: CGFloat = frame.width >= 700 ? 610 : 620
            guard await pdfGapDragResizeHandle(window, from: frame, towardWidth: targetWidth) else { return }
        }
        XCTAssertTrue((500..<700).contains(window.frame.width),
                      "Actual native window must cross the 700pt boundary: \(window.frame)")
    }

    func pdfGapRestoreWide(_ wide: CGRect) async {
        let window = app.windows.element(boundBy: 0)
        XCTAssertGreaterThanOrEqual(wide.width, 900, "The observed wide target must be real")
        for _ in 0..<3 {
            guard let frame = await pdfGapSettledWindowFrame(window) else { return }
            if frame.width >= 900 { return }
            guard await pdfGapDragResizeHandle(window, from: frame, towardWidth: wide.width) else { return }
        }
        XCTAssertGreaterThanOrEqual(window.frame.width, 900,
                                    "Restore the actual wide native window")
    }

    private func pdfGapSettledWindowFrame(_ window: XCUIElement) async -> CGRect? {
        var last: CGRect?
        var stable = 0
        let settled = await readrWaitUntil(timeout: 8) {
            let frame = window.frame
            guard !frame.isNull, !frame.isInfinite, frame.width > 0, frame.height > 0 else {
                return false
            }
            stable = frame == last ? stable + 1 : 0
            last = frame
            return stable >= 3
        }
        XCTAssertTrue(settled, "The actual native window frame must settle before the next drag")
        guard settled else { return nil }
        return window.frame
    }

    private func pdfGapDragResizeHandle(
        _ window: XCUIElement, from frame: CGRect, towardWidth targetWidth: CGFloat
    ) async -> Bool {
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let handles = system.otherElements.matching(identifier: "resize-grabber")
        let uniqueAndHittable = await readrWaitUntil(timeout: 8) {
            handles.count == 1 && handles.element.isHittable
        }
        XCTAssertTrue(uniqueAndHittable, "The actual unique system resize handle must be hittable")
        XCTAssertEqual(handles.count, 1)
        guard uniqueAndHittable, handles.count == 1 else { return false }
        let handle = handles.element
        let label = handle.label
        // The system names the handle after the app, in the system language.
        let isOurs = ["Asufot", "אסופות"].contains { label.contains($0) }
        XCTAssertTrue(isOurs, label)
        guard isOurs else { return false }
        let rawHandle = handle.frame
        let rawScreen = system.frame
        // SpringBoard can keep reporting portrait coordinates after the
        // reader rotates left. Project both bounds into the app display.
        let rotated = XCUIDevice.shared.orientation == .landscapeLeft &&
            rawScreen.height > rawScreen.width
        let screen = rotated
            ? CGRect(x: 0, y: 0, width: rawScreen.height, height: rawScreen.width)
            : rawScreen
        let projected = rotated
            ? CGRect(x: rawHandle.minY - rawScreen.minY, y: rawScreen.maxX - rawHandle.maxX,
                     width: rawHandle.height, height: rawHandle.width)
            : rawHandle
        // The system centers the grip on the corner, partly off screen.
        // Drag from the center of its visible portion inside this window.
        let handleFrame = projected.intersection(screen).intersection(frame)
        XCTAssertFalse(handleFrame.isEmpty, "Measured grip must overlap the actual app window")
        guard !handleFrame.isEmpty else { return false }
        let start = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: handleFrame.midX - frame.minX, dy: handleFrame.midY - frame.minY))
        // XCUICoordinate.screenPoint, like the system handle, is reported in
        // physical portrait coordinates even for a landscape app window.
        func displayPoint(_ point: CGPoint) -> CGPoint {
            rotated ? CGPoint(x: point.y, y: rawScreen.width - point.x) : point
        }
        let startPoint = displayPoint(start.screenPoint)
        XCTAssertTrue(rawHandle.contains(start.screenPoint), "Physical pointer must be inside the system grip")
        let measurement = XCTAttachment(string: """
            settledWindowFrame=\(frame) currentWindowFrame=\(window.frame)
            rawScreen=\(rawScreen) rawHandle=\(rawHandle) projected=\(projected)
            systemFrame=\(screen) handleFrame=\(handleFrame)
            startScreenPoint=\(startPoint) handleLabel=\(label)
            orientationRawValue=\(XCUIDevice.shared.orientation.rawValue)
            requestedWidth=\(targetWidth)
            """)
        measurement.name = "pdf-native-resize-handle-measurement-before-assertions"
        measurement.lifetime = .keepAlways
        add(measurement)
        let onHorizontalEdge = abs(handleFrame.midX - frame.midX) > frame.width * 0.25
        XCTAssertTrue(onHorizontalEdge, "The actual handle must be on a horizontal window edge")
        XCTAssertTrue(handleFrame.contains(startPoint), "Start at the actual system handle")
        XCTAssertEqual(startPoint.x, handleFrame.midX, accuracy: 1)
        XCTAssertEqual(startPoint.y, handleFrame.midY, accuracy: 1)
        guard onHorizontalEdge, handleFrame.contains(startPoint) else { return false }

        // Closed native pointer events include the window origin correctly.
        // These centered iPad windows change width by about twice the edge drag;
        // use half the remaining width error, then measure the actual result.
        let direction: CGFloat = handleFrame.midX > frame.midX ? 1 : -1
        let delta = direction * (targetWidth - frame.width) / 2
        let end = start.withOffset(CGVector(dx: delta, dy: 0))
        let endPoint = displayPoint(end.screenPoint)
        XCTAssertEqual(endPoint.x, startPoint.x + delta, accuracy: 1)
        XCTAssertEqual(endPoint.y, startPoint.y, accuracy: 1)
        XCTAssertTrue(screen.contains(startPoint) && screen.contains(endPoint),
                      "Both actual resize coordinates must remain on the display")
        XCTAssertEqual(window.frame, frame, "The window must retain the measured pre-drag frame")
        guard screen.contains(startPoint), screen.contains(endPoint), window.frame == frame else { return false }
        let before = XCTAttachment(string: """
            before=\(frame) handle=\(handleFrame) label=\(label) display=\(screen)
            startScreenPoint=\(startPoint) endScreenPoint=\(endPoint)
            requestedWidth=\(targetWidth) halfWidthError=\(delta)
            """)
        before.name = "pdf-native-resize-handle-before"
        before.lifetime = .keepAlways
        add(before)
        start.press(forDuration: 0.2, thenDragTo: end)
        let changed = await readrWaitUntil(timeout: 5) {
            abs(window.frame.width - frame.width) > 5
        }
        guard let after = await pdfGapSettledWindowFrame(window) else { return false }
        let witness = XCTAttachment(string: """
            before=\(frame) after=\(after) requestedWidth=\(targetWidth) changed=\(changed)
            startScreenPoint=\(startPoint) endScreenPoint=\(endPoint) handle=\(handleFrame)
            """)
        witness.name = "pdf-native-resize-attempt"
        witness.lifetime = .keepAlways
        add(witness)
        return true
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
