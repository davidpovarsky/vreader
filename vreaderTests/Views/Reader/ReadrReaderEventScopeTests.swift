#if canImport(UIKit)
import Foundation
import Testing
import UIKit
@testable import vreader

@Suite("Readr reader event session ownership")
@MainActor
struct ReadrReaderEventScopeTests {
    @Test func moreMenuActionsKeepBothBookContextAndOriginatingSession() {
        let token = UUID()
        let popover = ReaderMorePopover(theme: .paper, ttsPlaying: false,
            autoTurnOn: false, autoTurnInterval: 5, formatCapabilities: nil,
            bookFingerprintKey: "pdf:book", bookTitle: "Book", readerToken: token,
            topInset: 0, onClose: {})
        for row in ReaderMoreMenuRow.allCases {
            let event = popover.notification(for: row)
            #expect(event.name == row.notification)
            #expect(event.userInfo?["fingerprintKey"] as? String == "pdf:book")
            #expect(event.userInfo?["bookTitle"] as? String == "Book")
            #expect(ReadrReaderEventTarget.accepts(event, readerToken: token))
            #expect(!ReadrReaderEventTarget.accepts(event, readerToken: UUID()))
            #expect(!ReadrReaderEventTarget.accepts(event, readerToken: nil))
        }
    }

    @Test func legacyMoreMenuDoesNotInventAReaderSession() {
        let popover = ReaderMorePopover(theme: .paper, ttsPlaying: false,
            autoTurnOn: false, autoTurnInterval: 5, formatCapabilities: nil,
            topInset: 0, onClose: {})
        let event = popover.notification(for: .readAloud)
        #expect(event.userInfo == nil)
        #expect(ReadrReaderEventTarget.accepts(event, readerToken: nil))
        #expect(!ReadrReaderEventTarget.accepts(event, readerToken: UUID()))
    }

    @Test(arguments: [SelectionPopoverAction.read, .askAI, .define, .translate, .note, .highlight(.blue)])
    func selectionActionsReachOnlyTheirOriginatingReader(action: SelectionPopoverAction) throws {
        let token = UUID(), otherReader = UUID(), selectionToken = UUID()
        let center = NotificationCenter()
        nonisolated(unsafe) var received: Notification?
        let observer = center.addObserver(forName: nil, object: nil, queue: nil) { received = $0 }
        defer { center.removeObserver(observer) }
        let text = " שָׁלוֹם 🌍 "
        let selection = TextSelectionInfo(selectedText: text, startUTF16: 4,
            endUTF16: 4 + text.utf16.count, documentStartUTF16: 504)
        let payload = SelectionPopoverRequestPayload(selection: selection,
            requestToken: selectionToken, readerToken: token)
        SelectionPopoverActionRouter.route(action: action, payload: payload, notificationCenter: center)
        let note = try #require(received)
        #expect(ReadrReaderEventTarget.accepts(note, readerToken: token))
        #expect(!ReadrReaderEventTarget.accepts(note, readerToken: otherReader))
        #expect(!ReadrReaderEventTarget.accepts(note, readerToken: nil))
        #expect(note.object as? TextSelectionInfo == selection)
        #expect(note.userInfo?["selectionRequestToken"] as? UUID == selectionToken)
    }

    @Test func anUnscopedLegacyEventCannotChooseABoundReader() {
        let note = Notification(name: .readerReadAloudRequested)
        #expect(!ReadrReaderEventTarget.accepts(note, readerToken: UUID()))
        #expect(ReadrReaderEventTarget.accepts(note, readerToken: nil))
    }

    @Test func nativePageCapturesSessionAndRebindingRevokesTheOldSelection() throws {
        let center = NotificationCenter(), first = UUID(), second = UUID()
        nonisolated(unsafe) var events: [Notification] = []
        let observer = center.addObserver(forName: .readerSelectionPopoverRequested,
            object: nil, queue: nil) { events.append($0) }
        defer { center.removeObserver(observer) }
        let selection = ReadrNativePageSelection(notificationCenter: center)
        let view = UITextView()
        view.text = "First. Second."
        selection.configure(text: view.text, pageRange: NSRange(location: 0, length: 14),
            map: .identity(sourceLength: 14), documentBaseOffsetUTF16: 500, readerToken: first)
        _ = selection.textView(view, editMenuForTextIn: NSRange(location: 0, length: 5), suggestedActions: [])
        selection.configure(text: view.text, pageRange: NSRange(location: 0, length: 14),
            map: .identity(sourceLength: 14), documentBaseOffsetUTF16: 500, readerToken: second)
        _ = selection.textView(view, editMenuForTextIn: NSRange(location: 0, length: 5), suggestedActions: [])
        #expect(events.count == 2)
        let original = try #require(events.first.flatMap { SelectionPopoverRequest.payload(from: $0) })
        let replacement = try #require(events.last.flatMap { SelectionPopoverRequest.payload(from: $0) })
        #expect(original.readerToken == first && replacement.readerToken == second)
        #expect(original.requestToken != replacement.requestToken)
        #expect(original.selection.documentStartUTF16 == 500)
    }

    @Test(arguments: [HighlightPopoverAction.read, .askAI])
    func retainedHighlightHandoffCarriesThePresentingReader(action: HighlightPopoverAction) async throws {
        let center = NotificationCenter(), token = UUID()
        nonisolated(unsafe) var received: Notification?
        let observer = center.addObserver(forName: nil, object: nil, queue: nil) { received = $0 }
        defer { center.removeObserver(observer) }
        let content = HighlightPopoverContent(id: UUID(), note: nil, highlightedText: "Text",
            colorName: "yellow", createdAt: .distantPast, chapter: nil, sourceRect: .zero,
            anchor: .text(sourceUnitId: "chapter", startUTF16: 10, endUTF16: 14))
        let router = HighlightPopoverActionRouter(mutating: EventScopeNoMutation())
        router.present(content, readerToken: token)
        await router.route(action)
        let pending = try #require(router.takePendingReaderAction())
        #expect(pending.readerToken == token)
        pending.post(on: center)
        #expect(router.takePendingReaderAction() == nil)
        let note = try #require(received)
        #expect(ReadrReaderEventTarget.accepts(note, readerToken: token))
        #expect(!ReadrReaderEventTarget.accepts(note, readerToken: UUID()))
        #expect(note.userInfo?["highlightID"] as? UUID == content.id)
        #expect(note.userInfo?["highlightAnchor"] as? AnnotationAnchor == content.anchor)
    }

    @Test func positionRequiresBothSessionTokenAndBookFingerprint() throws {
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "a", count: 64),
            fileByteCount: 500, format: .pdf)
        let otherBook = DocumentFingerprint(contentSHA256: String(repeating: "b", count: 64),
            fileByteCount: 500, format: .pdf)
        let token = UUID(), center = NotificationCenter()
        let session = AIDocumentSessionID(fingerprintKey: fingerprint.canonicalKey, readerToken: token)
        nonisolated(unsafe) var received: Notification?
        let observer = center.addObserver(forName: .readerPositionDidChange,
            object: nil, queue: nil) { received = $0 }
        defer { center.removeObserver(observer) }
        let locator = Locator(bookFingerprint: fingerprint, page: 7)
        ReadrReaderPositionBroadcast.post(locator, readerToken: token, on: center)
        let note = try #require(received)
        #expect(ReadrReaderEventTarget.acceptsPosition(note, session: session))
        #expect(!ReadrReaderEventTarget.acceptsPosition(note,
            session: .init(fingerprintKey: fingerprint.canonicalKey, readerToken: UUID())))
        #expect(!ReadrReaderEventTarget.acceptsPosition(note,
            session: .init(fingerprintKey: otherBook.canonicalKey, readerToken: token)))
        #expect(!ReadrReaderEventTarget.acceptsPosition(
            Notification(name: .readerPositionDidChange, object: locator), session: session))
    }
}

@MainActor
private final class EventScopeNoMutation: HighlightMutating {
    func changeColor(highlightID: UUID, to color: String) async -> HighlightMutationOutcome { .failed }
    func updateNote(highlightID: UUID, note: String?) async -> HighlightMutationOutcome { .failed }
    func deleteHighlight(highlightID: UUID) async -> HighlightMutationOutcome { .failed }
}
#endif
