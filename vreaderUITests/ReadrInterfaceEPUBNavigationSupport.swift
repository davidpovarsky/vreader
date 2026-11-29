import XCTest

/// Spatial witnesses for the existing viewport-tall synthetic EPUB. These
/// helpers only inspect the rendered document; they never scroll or seek it.
@MainActor
extension XCTestCase {
    func readrAssertEPUBHeadingOffscreen(
        _ title: String, reader: XCUIElement, app: XCUIApplication, label: String,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let readerReady = reader.waitForHittable(timeout: 8)
        let matches = reader.staticTexts.matching(NSPredicate(format: "label == %@", title))
        let viewport = reader.frame.intersection(app.windows.firstMatch.frame)
        let frames = matches.allElementsBoundByIndex.map(\.frame)
        let outside = frames.allSatisfy { !viewport.intersects($0) }
        let observation = XCTAttachment(string:
            "title=\(title)\nreaderHittable=\(readerReady)\nviewport=\(viewport)\n"
                + "headingCount=\(frames.count)\nheadingFrames=\(frames)\n"
        )
        observation.name = label + "-geometry"
        observation.lifetime = .keepAlways
        add(observation)
        readrCapture(app, label)
        XCTAssertTrue(readerReady, "Measure the uncovered, mounted reader", file: file, line: line)
        XCTAssertFalse(viewport.isEmpty, file: file, line: line)
        XCTAssertLessThanOrEqual(frames.count, 1, "The fixture heading must be unique", file: file, line: line)
        XCTAssertTrue(frames.allSatisfy { !$0.isEmpty }, file: file, line: line)
        XCTAssertTrue(outside,
                      "The target must be absent or physically outside the reader before navigation",
                      file: file, line: line)
    }

    func readrAssertEPUBHeadingNearTop(
        _ title: String, reader: XCUIElement, app: XCUIApplication, label: String,
        file: StaticString = #filePath, line: UInt = #line
    ) async {
        let matches = reader.staticTexts.matching(NSPredicate(format: "label == %@", title))
        let started = Date()
        let ready = await readrWaitUntil(timeout: 25) {
            guard reader.exists && reader.isHittable, matches.count == 1 else { return false }
            let heading = matches.firstMatch
            guard heading.exists && heading.isHittable else { return false }
            let viewport = reader.frame.intersection(app.windows.firstMatch.frame)
            let frame = heading.frame
            return !viewport.isEmpty && !frame.isEmpty
                && viewport.insetBy(dx: -1, dy: -1).contains(frame)
                && frame.midY <= viewport.minY + viewport.height / 3
        }
        let viewport = reader.frame.intersection(app.windows.firstMatch.frame)
        let heading = matches.firstMatch
        let frameDescription = heading.exists ? String(describing: heading.frame) : "<absent>"
        let observation = XCTAttachment(string:
            "title=\(title)\nelapsedSeconds=\(Date().timeIntervalSince(started))\n"
                + "readerHittable=\(reader.isHittable)\nviewport=\(viewport)\n"
                + "headingCount=\(matches.count)\nheadingFrame=\(frameDescription)\n"
                + "headingHittable=\(heading.exists && heading.isHittable)\n"
        )
        observation.name = label + "-geometry"
        observation.lifetime = .keepAlways
        add(observation)
        readrCapture(app, label)
        XCTAssertTrue(ready,
                      "Native navigation must place the unique real heading inside the viewport's top third",
                      file: file, line: line)
        XCTAssertEqual(matches.count, 1, file: file, line: line)
        XCTAssertTrue(heading.exists && heading.isHittable, file: file, line: line)
        XCTAssertFalse(heading.frame.isEmpty, file: file, line: line)
        XCTAssertTrue(viewport.insetBy(dx: -1, dy: -1).contains(heading.frame), file: file, line: line)
        XCTAssertLessThanOrEqual(heading.frame.midY, viewport.minY + viewport.height / 3,
                                file: file, line: line)
    }
}
