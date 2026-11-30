#if canImport(UIKit)
import Testing
import Foundation
import CoreGraphics
@testable import vreader

@Suite("Readr annotation share isolation")
@MainActor
struct ReadrAnnotationShareIsolationTests {
    @Test func newerHighlightCancelsPendingShareHandoff() async {
        let router = HighlightPopoverActionRouter(mutating: NoShareMutation())
        router.present(makeContent(text: "First excerpt"))
        await router.route(.share)
        #expect(router.pendingShareText == "First excerpt")

        let second = makeContent(text: "Second excerpt")
        router.present(second)

        #expect(router.pendingShareText == nil)
        #expect(router.content == second)
    }

    @Test func explicitDismissCancelsPendingShareHandoff() async {
        let router = HighlightPopoverActionRouter(mutating: NoShareMutation())
        router.present(makeContent(text: "First excerpt"))
        await router.route(.share)
        #expect(router.pendingShareText == "First excerpt")

        router.dismiss()

        #expect(router.pendingShareText == nil)
        #expect(router.content == nil)
    }

    @Test func shareHandoffRetainsExactTextAndIsConsumedOnce() async {
        let router = HighlightPopoverActionRouter(mutating: NoShareMutation())
        let text = "שָׁלוֹם 🌍\nUntrimmed "
        router.present(makeContent(text: text))
        await router.route(.share)

        #expect(router.takePendingShareText() == text)
        #expect(router.takePendingShareText() == nil)
        #expect(router.pendingShareText == nil)
    }

    private func makeContent(text: String) -> HighlightPopoverContent {
        HighlightPopoverContent(id: UUID(), note: nil, highlightedText: text, colorName: "yellow",
            createdAt: .distantPast, chapter: "Chapter", sourceRect: .zero, anchor: nil)
    }
}

@MainActor
private final class NoShareMutation: HighlightMutating {
    func changeColor(highlightID: UUID, to color: String) async -> HighlightMutationOutcome { .failed }
    func updateNote(highlightID: UUID, note: String?) async -> HighlightMutationOutcome { .failed }
    func deleteHighlight(highlightID: UUID) async -> HighlightMutationOutcome { .failed }
}
#endif
