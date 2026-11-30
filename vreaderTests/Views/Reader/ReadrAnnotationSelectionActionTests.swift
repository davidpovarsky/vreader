#if canImport(UIKit)
import Testing
import Foundation
@testable import vreader

@Suite("Readr annotation selection actions")
@MainActor
struct ReadrAnnotationSelectionActionTests {
    @Test(arguments: ["שָׁלוֹם\u{200F} 🌍\nSecond line", "e\u{301} 👩🏽‍💻", "  untrimmed\n"])
    func copyPreservesExactUnicodeAndCompletesOnce(text: String) {
        let center = NotificationCenter()
        nonisolated(unsafe) var notifications = 0
        let observer = center.addObserver(forName: nil, object: nil, queue: nil) { _ in
            notifications += 1
        }
        defer { center.removeObserver(observer) }
        let payload = SelectionPopoverRequestPayload(
            selection: TextSelectionInfo(selectedText: text, startUTF16: 81, endUTF16: 140),
            requestToken: UUID())
        var copied: [String] = []
        let result = SelectionPopoverActionRouter.route(action: .copy, payload: payload,
            notificationCenter: center, copyText: { copied.append($0) })
        #expect(copied == [text])
        #expect(notifications == 0)
        #expect(result == .completed)
        #expect(SelectionPopoverDismissPolicy.nextPending(after: result, currentPayload: payload) == nil)
    }

    @Test(arguments: [false, true])
    func definePreservesSelectionAndOptionalToken(tokened: Bool) {
        let center = NotificationCenter()
        nonisolated(unsafe) var received: [Notification] = []
        let observer = center.addObserver(forName: nil, object: nil, queue: nil) {
            received.append($0)
        }
        defer { center.removeObserver(observer) }
        let requestToken: UUID? = tokened ? UUID() : nil
        let selection = TextSelectionInfo(selectedText: "שָׁלוֹם", startUTF16: 145, endUTF16: 152)
        let payload = SelectionPopoverRequestPayload(selection: selection, requestToken: requestToken)
        let result = SelectionPopoverActionRouter.route(action: .define, payload: payload,
            notificationCenter: center)
        #expect(received.count == 1)
        #expect(received.first?.name == .readerDefineRequested)
        #expect(received.first?.object as? TextSelectionInfo == selection)
        #expect(received.first?.userInfo?["selectionRequestToken"] as? UUID == requestToken)
        #expect(result == .dispatched(.readerDefineRequested))
        #expect(SelectionPopoverDismissPolicy.nextPending(after: result, currentPayload: payload) == nil)
    }
}
#endif
