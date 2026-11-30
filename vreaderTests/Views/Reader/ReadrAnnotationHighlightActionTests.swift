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

    private func makeContent(text: String = "שָׁלוֹם 🌍\nUntrimmed ", anchor: AnnotationAnchor? = nil) -> HighlightPopoverContent {
        HighlightPopoverContent(id: UUID(), note: nil, highlightedText: text, colorName: "yellow",
            createdAt: .distantPast, chapter: "Chapter", sourceRect: .zero, anchor: anchor)
    }
}

@MainActor
private final class NoAnnotationMutation: HighlightMutating {
    func changeColor(highlightID: UUID, to color: String) async -> HighlightMutationOutcome { .failed }
    func updateNote(highlightID: UUID, note: String?) async -> HighlightMutationOutcome { .failed }
    func deleteHighlight(highlightID: UUID) async -> HighlightMutationOutcome { .failed }
}
#endif
