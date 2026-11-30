#if canImport(UIKit)
import Testing
import Foundation
import CoreGraphics
@testable import vreader

@Suite("Readr highlight dismissal generations")
@MainActor
struct ReadrHighlightDismissalGenerationTests {
    @Test(arguments: [false, true])
    func oldCompletionCannotDismissNewPresentation(sameHighlight: Bool) {
        let router = HighlightPopoverActionRouter(mutating: DismissalMutation())
        let first = content(id: UUID())
        router.present(first)
        let old = router.presentationGeneration
        let next = sameHighlight ? first : content(id: UUID())
        router.present(next)
        #expect(!router.dismiss(ifPresentationGeneration: old))
        #expect(router.content == next)
        #expect(router.dismiss(ifPresentationGeneration: router.presentationGeneration))
        #expect(router.content == nil)
    }

    @Test func staleLookupCleanupCannotClearNewPublishedContent() async {
        let first = record(), second = record()
        let model = HighlightPopoverViewModel(persistence: DismissalLookup(records: [first, second]),
            bookFingerprintKey: "book")
        await model.handleTap(ReaderHighlightTapEvent(highlightID: first.highlightId, sourceRect: .zero), chapter: nil)
        let old = model.currentLookupRevision
        await model.handleTap(ReaderHighlightTapEvent(highlightID: second.highlightId, sourceRect: .zero), chapter: nil)
        #expect(!model.dismiss(ifLookupRevision: old))
        #expect(model.presented?.id == second.highlightId)
    }

    @Test func sameHighlightRetapPublishesNewIdentityEvenWhenContentIsEqual() async {
        let record = record()
        let model = HighlightPopoverViewModel(persistence: DismissalLookup(records: [record]),
            bookFingerprintKey: "book")
        let event = ReaderHighlightTapEvent(highlightID: record.highlightId, sourceRect: .zero)
        await model.handleTap(event, chapter: nil)
        let old = model.presentationSnapshot
        await model.handleTap(event, chapter: nil)
        #expect(model.presentationSnapshot.content == old.content)
        #expect(model.presentationSnapshot != old)
    }

    private func content(id: UUID) -> HighlightPopoverContent {
        HighlightPopoverContent(id: id, note: nil, highlightedText: "Exact", colorName: "yellow",
            createdAt: .distantPast, chapter: nil, sourceRect: .zero, anchor: nil)
    }
    private func record() -> HighlightRecord {
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "a", count: 64),
            fileByteCount: 100, format: .txt)
        let locator = Locator.validated(bookFingerprint: fingerprint, charOffsetUTF16: 12)!
        return HighlightRecord(highlightId: UUID(), locator: locator, anchor: nil, profileKey: "book",
            selectedText: "Exact", color: "yellow", note: nil, createdAt: .distantPast, updatedAt: .distantPast)
    }
}

private actor DismissalLookup: HighlightLookup {
    let records: [HighlightRecord]
    init(records: [HighlightRecord]) { self.records = records }
    func highlight(withID id: UUID, forBookWithKey key: String) async throws -> HighlightRecord? {
        records.first { $0.highlightId == id }
    }
}

@MainActor private final class DismissalMutation: HighlightMutating {
    func changeColor(highlightID: UUID, to color: String) async -> HighlightMutationOutcome { .failed }
    func updateNote(highlightID: UUID, note: String?) async -> HighlightMutationOutcome { .failed }
    func deleteHighlight(highlightID: UUID) async -> HighlightMutationOutcome { .failed }
}
#endif
