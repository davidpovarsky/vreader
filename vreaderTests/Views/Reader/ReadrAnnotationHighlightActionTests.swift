#if canImport(UIKit)
import Testing
import Foundation
import CoreGraphics
@testable import vreader

@Suite("Readr annotation highlight actions")
@MainActor
struct ReadrAnnotationHighlightActionTests {
    @Test(arguments: [HighlightPopoverAction.askAI, .read])
    func readerActionWaitsForDismissalAndIsConsumedOnce(action: HighlightPopoverAction) async {
        let router = HighlightPopoverActionRouter(mutating: NoAnnotationMutation())
        let content = makeContent(anchor: .text(sourceUnitId: "chapter", startUTF16: 102, endUTF16: 119))
        router.present(content)
        let center = NotificationCenter()
        nonisolated(unsafe) var received: [Notification] = []
        let observer = center.addObserver(forName: nil, object: nil, queue: nil) { received.append($0) }
        defer { center.removeObserver(observer) }
        await router.route(action)
        #expect(!router.isPresented)
        #expect(router.pendingReaderAction?.highlightID == content.id)
        #expect(received.isEmpty)
        let pending = router.takePendingReaderAction()
        pending?.post(on: center)
        #expect(router.takePendingReaderAction() == nil)
        #expect(received.count == 1)
        #expect(received.first?.name == (action == .askAI ? .readerAskAIRequested : .readerReadAloudRequested))
        #expect((received.first?.object as? TextSelectionInfo)?.selectedText == content.highlightedText)
        #expect((received.first?.object as? TextSelectionInfo)?.startUTF16 == 102)
        #expect((received.first?.object as? TextSelectionInfo)?.endUTF16 == 119)
        #expect(received.first?.userInfo?["highlightID"] as? UUID == content.id)
        #expect(received.first?.userInfo?["highlightAnchor"] as? AnnotationAnchor == content.anchor)
    }

    @Test func pdfAnchorDoesNotInventTextOffsets() async {
        let router = HighlightPopoverActionRouter(mutating: NoAnnotationMutation())
        let anchor = AnnotationAnchor.pdf(page: 7, rects: [CGRect(x: 0.1, y: 0.4, width: 0.7, height: 0.1)])
        router.present(makeContent(anchor: anchor))
        await router.route(.askAI)
        let pending = router.takePendingReaderAction()
        #expect(pending?.selection.startUTF16 == NSNotFound)
        #expect(pending?.selection.endUTF16 == NSNotFound)
        #expect(pending?.anchor == anchor)
    }

    @Test func newerHighlightCancelsPendingReaderHandoff() async {
        let router = HighlightPopoverActionRouter(mutating: NoAnnotationMutation())
        router.present(makeContent())
        await router.route(.read)
        let second = makeContent()
        router.present(second)
        #expect(router.pendingReaderAction == nil)
        #expect(router.takePendingReaderAction() == nil)
        #expect(router.content == second)
    }

    @Test func emptyExcerptNeverQueuesAnAudioOrAIAction() async {
        let router = HighlightPopoverActionRouter(mutating: NoAnnotationMutation())
        router.present(makeContent(text: " \n\t"))
        await router.route(.read)
        #expect(router.isPresented)
        #expect(router.pendingReaderAction == nil)
    }


    @Test func pdfListenPositionWaitsForDismissalAndPreservesTheSavedAnchor() async {
        let router = HighlightPopoverActionRouter(mutating: NoAnnotationMutation())
        let anchor = AnnotationAnchor.pdf(page: 7, rects: [CGRect(x: 0.1, y: 0.4, width: 0.7, height: 0.1)])
        let content = makeContent(anchor: anchor, bookFormat: .pdf)
        let reader = UUID()
        router.present(content, readerToken: reader)
        await router.route(.readFromHere)
        #expect(!router.isPresented)
        let pending = router.takePendingReaderAction()
        #expect(pending?.notificationName == .readerPDFListenFromHereRequested)
        #expect(pending?.highlightID == content.id)
        #expect(pending?.anchor == anchor)
        #expect(pending?.readerToken == reader)
        #expect(pending?.selection.startUTF16 == NSNotFound)
        #expect(pending?.selection.endUTF16 == NSNotFound)
        #expect(router.takePendingReaderAction() == nil)
    }

    @Test(arguments: [false, true])
    func legacyPDFListenNeverSilentlyFallsBackToExcerpt(malformedAnchor: Bool) async throws {
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "c", count: 64),
            fileByteCount: 100, format: .pdf)
        let locator = try #require(Locator.validated(bookFingerprint: fingerprint, page: 7))
        let anchor: AnnotationAnchor? = malformedAnchor
            ? .text(sourceUnitId: "wrong-domain", startUTF16: 10, endUTF16: 24) : nil
        let record = HighlightRecord(highlightId: UUID(), locator: locator, anchor: anchor,
            profileKey: "saved", selectedText: "Saved passage.", color: "yellow", note: nil,
            createdAt: .distantPast, updatedAt: .distantPast)
        let content = HighlightPopoverPresenter.content(for: record, sourceRect: .zero, chapter: nil)
        #expect(content.bookFormat == .pdf)
        #expect(content.primaryListenAction == .readFromHere)
        let reader = UUID()
        let router = HighlightPopoverActionRouter(mutating: NoAnnotationMutation())
        router.present(content, initialMode: .editing, readerToken: reader)
        await router.route(.cancelEdit)
        await router.route(content.primaryListenAction)
        let pending = try #require(router.takePendingReaderAction())
        #expect(!router.isPresented)
        #expect(pending.highlightID == record.highlightId)
        #expect(pending.anchor == anchor)
        #expect(pending.selection.startUTF16 == NSNotFound)
        #expect(pending.selection.endUTF16 == NSNotFound)
        #expect(pending.selection.documentStartUTF16 == nil)
        let center = NotificationCenter()
        nonisolated(unsafe) var received: [Notification] = []
        let observer = center.addObserver(forName: nil, object: nil, queue: nil) { received.append($0) }
        defer { center.removeObserver(observer) }
        pending.post(on: center)
        #expect(received.count == 1)
        #expect(received.first?.name == .readerPDFListenFromHereRequested)
        #expect(received.first?.userInfo?["readerToken"] as? UUID == reader)

        // The explicit More action still reads this exact stored excerpt.
        router.present(content, readerToken: reader)
        await router.route(.read)
        let excerpt = try #require(router.takePendingReaderAction())
        #expect(excerpt.notificationName == .readerReadAloudRequested)
        #expect(excerpt.selection.selectedText == record.selectedText)
    }

    @Test func nonPDFPrimaryListenKeepsExcerptSemanticsDespiteMalformedGeometry() {
        let content = makeContent(anchor: .pdf(page: 1, rects: []), bookFormat: .txt)
        #expect(content.primaryListenAction == .read)
        #expect(ReadrAnnotationReaderAction(action: .readFromHere, content: content) == nil)
        #expect(ReadrAnnotationReaderAction(action: content.primaryListenAction,
            content: content)?.notificationName == .readerReadAloudRequested)
    }

    private func makeContent(text: String = "שָׁלוֹם 🌍\nUntrimmed ", anchor: AnnotationAnchor? = nil,
                             bookFormat: BookFormat? = nil) -> HighlightPopoverContent {
        HighlightPopoverContent(id: UUID(), note: nil, highlightedText: text, colorName: "yellow",
            createdAt: .distantPast, chapter: "Chapter", sourceRect: .zero, anchor: anchor, bookFormat: bookFormat)
    }
}

@MainActor
private final class NoAnnotationMutation: HighlightMutating {
    func changeColor(highlightID: UUID, to color: String) async -> HighlightMutationOutcome { .failed }
    func updateNote(highlightID: UUID, note: String?) async -> HighlightMutationOutcome { .failed }
    func deleteHighlight(highlightID: UUID) async -> HighlightMutationOutcome { .failed }
}
#endif
