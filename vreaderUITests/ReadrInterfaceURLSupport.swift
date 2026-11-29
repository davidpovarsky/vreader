import XCTest

struct ReadrURLDispatchWitness {
    let requestedAt: TimeInterval
    let processIDBefore: Int
    let processIDAfter: Int
}

@MainActor
extension XCTestCase {
    /// Use the OS's URL handler, not XCUIApplication.open's application launch.
    /// No app activation/relaunch, reader navigation, or host command is hidden here.
    @discardableResult
    func readrOpenDebugURLInCurrentProcess(
        _ url: URL, app: XCUIApplication, label: String,
        file: StaticString = #filePath, line: UInt = #line
    ) throws -> ReadrURLDispatchWitness {
        let foregroundBefore = app.state == .runningForeground
        let beforeDescription = app.debugDescription
        readrAttachURLState(beforeDescription, label: label + "-before-system-url")
        XCTAssertTrue(foregroundBefore, "Dispatch only to the existing foreground session",
                      file: file, line: line)
        let beforePID = try readrApplicationPID(beforeDescription, file: file, line: line)
        let requestedAt = Date().timeIntervalSince1970
        XCUIDevice.shared.system.open(url)
        let foregroundAfter = app.wait(for: .runningForeground, timeout: 8)
        let afterDescription = app.debugDescription
        readrAttachURLState(afterDescription, label: label + "-after-system-url")
        XCTAssertTrue(foregroundAfter, "The same app must return to the foreground",
                      file: file, line: line)
        let afterPID = try readrApplicationPID(afterDescription, file: file, line: line)
        let evidence = XCTAttachment(string:
            "url=\(url.absoluteString)\nrequestedAt=\(requestedAt)\n"
                + "processIDBefore=\(beforePID)\nprocessIDAfter=\(afterPID)\n"
                + "foregroundBefore=\(foregroundBefore)\nforegroundAfter=\(foregroundAfter)\n"
        )
        evidence.name = label + "-process-identity"
        evidence.lifetime = .keepAlways
        add(evidence)
        XCTAssertEqual(afterPID, beforePID,
                       "URL delivery must not terminate/reseed the running reader",
                       file: file, line: line)
        return ReadrURLDispatchWitness(requestedAt: requestedAt,
                                       processIDBefore: beforePID, processIDAfter: afterPID)
    }

    private func readrAttachURLState(_ description: String, label: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = label
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let hierarchy = XCTAttachment(string: description)
        hierarchy.name = label + "-accessibility"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    private func readrApplicationPID(
        _ description: String, file: StaticString, line: UInt
    ) throws -> Int {
        // This is the exported Xcode27 Application-header shape, not a stable
        // machine API. Fail closed if it changes; never take a descendant's PID.
        let header = String(description.split(separator: "\n", omittingEmptySubsequences: false).first ?? "")
        let expression = try NSRegularExpression(
            pattern: #"^Attributes: Application, 0x[0-9A-Fa-f]+, pid: ([1-9][0-9]*), label: .*$"#
        )
        let match = try XCTUnwrap(expression.firstMatch(
            in: header, range: NSRange(location: 0, length: header.utf16.count)
        ), "Require the actual root Application PID in the retained AX header: " + header,
        file: file, line: line)
        return try XCTUnwrap(Int((header as NSString).substring(with: match.range(at: 1))),
                             "Application PID must be a positive integer", file: file, line: line)
    }
}
