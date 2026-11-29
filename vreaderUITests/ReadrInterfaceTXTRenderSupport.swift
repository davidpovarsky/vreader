import XCTest

/// Records actual TXT render-probe requests. The mandatory host verifier checks
/// their payloads after XCTest stops; accessibility exposes readiness, not text.
struct ReadrTXTRenderCheckpoint: Codable {
    let phase: String
    let destination: String
    let requestedAt: TimeInterval
    let capturedAt: TimeInterval
    let readerIdentifier: String
    let readerValue: String
    let processIDBefore: Int
    let processIDAfter: Int
}

@MainActor
extension XCTestCase {
    func readrRequestTXTRenderProof(
        in app: XCUIApplication, runID: String, phase: String, ordinal: Int,
        timeout: TimeInterval = 8
    ) async throws -> ReadrTXTRenderCheckpoint {
        let documents = app.textViews.matching(identifier: "txtReaderContainer")
        let document = documents.firstMatch
        let loading = app.descendants(matching: .any)["txtReaderLoading"]
        let error = app.descendants(matching: .any)["txtReaderError"]
        let ready = await readrWaitUntil(timeout: timeout) {
            guard documents.count == 1, document.exists,
                  let value = document.value as? String else { return false }
            return value.range(
                of: "^restoredOffset:[0-9]+(?: chapterMode:true chapters:[0-9]+)?$",
                options: .regularExpression
            ) != nil && !loading.exists && !error.exists
        }
        // Retain the real failure state before a strict assertion can stop XCTest.
        readrCapture(app, "txt-\(phase)-reader-before-readiness-assertion")
        XCTAssertTrue(ready, "The exact TXT container must expose a numeric restoredOffset")
        XCTAssertEqual(documents.count, 1)
        XCTAssertFalse(loading.exists)
        XCTAssertFalse(error.exists)
        let value = try XCTUnwrap(document.value as? String)
        let destination = "readr-txt-\(runID)-\(ordinal).json"
        let url = try XCTUnwrap(URL(string: "vreader-debug://txt-content?dest=\(destination)"))
        let dispatch = try readrOpenDebugURLInCurrentProcess(
            url, app: app, label: "txt-\(phase)-render-probe"
        )
        readrCapture(app, "txt-\(phase)-render-probe-requested")
        let capturedAt = Date().timeIntervalSince1970
        XCTAssertTrue(document.exists)
        XCTAssertEqual(documents.count, 1)
        XCTAssertFalse(loading.exists)
        XCTAssertFalse(error.exists)
        XCTAssertEqual(document.value as? String, value,
                       "The render probe must not change the mounted reader's readiness state")
        // System URL delivery does not promise RPC completion. The host requires
        // atomic output within this phase and the same process across all three.
        return ReadrTXTRenderCheckpoint(
            phase: phase, destination: destination,
            requestedAt: dispatch.requestedAt, capturedAt: capturedAt,
            readerIdentifier: document.identifier, readerValue: value,
            processIDBefore: dispatch.processIDBefore, processIDAfter: dispatch.processIDAfter
        )
    }

    func readrAttachTXTRenderProof(
        runID: String, checkpoints: [ReadrTXTRenderCheckpoint]
    ) throws {
        struct Manifest: Encodable {
            let schema = "readr-txt-rendered-checkpoints-v2"
            let testSelector = "vreaderUITests/ReadrInterfacePanelTests/testTXTEmptyContentsHandsOffToRealSearchAndRetainsReader"
            let runID: String
            let checkpoints: [ReadrTXTRenderCheckpoint]
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(Manifest(runID: runID, checkpoints: checkpoints))
        let attachment = XCTAttachment(string: try XCTUnwrap(String(data: data, encoding: .utf8)))
        attachment.name = "readr-txt-rendered-checkpoints"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
