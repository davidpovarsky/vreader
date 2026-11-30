#if canImport(UIKit)
import Testing
import Foundation
import CoreGraphics
@testable import vreader

/// Regression: an awaited mutation for A must never replace/dismiss B after
/// the user has tapped another highlight. Synchronization is deterministic.
@Suite("Readr annotation mutation isolation")
@MainActor
struct ReadrAnnotationMutationIsolationTests {
    @Test(arguments: [false, true])
    func lateRecolorCannotReplaceNewHighlight(dismissFirst: Bool) async {
        let mutator = DelayedAnnotationMutation()
        let router = HighlightPopoverActionRouter(mutating: mutator)
        let first = content(text: "First")
        let second = content(text: "שָׁלוֹם 🌍", color: "blue")
        router.present(first)
        var task: Task<Void, Never>?
        await withCheckedContinuation { started in
            mutator.onStart = { started.resume() }
            task = Task { await router.route(.changeColor(.pink)) }
        }
        if dismissFirst { router.dismiss() }
        router.present(second, initialMode: .editing)
        router.updateDraft("Keep this draft")
        mutator.finish(.success(record(for: first, color: "pink")))
        await task?.value
        #expect(router.content == second)
        #expect(router.mode == .editing)
        #expect(router.noteDraft == "Keep this draft")
        #expect(router.pressedColor == nil)
    }

    @Test func lateNotFoundCannotDismissNewHighlight() async {
        let mutator = DelayedAnnotationMutation()
        let router = HighlightPopoverActionRouter(mutating: mutator)
        router.present(content(text: "First"))
        var task: Task<Void, Never>?
        await withCheckedContinuation { started in
            mutator.onStart = { started.resume() }
            task = Task { await router.route(.changeColor(.green)) }
        }
        let second = content(text: "Second")
        router.present(second)
        mutator.finish(.notFound)
        await task?.value
        #expect(router.content == second)
        #expect(router.isPresented)
    }

    private func content(text: String, color: String = "yellow") -> HighlightPopoverContent {
        HighlightPopoverContent(id: UUID(), note: nil, highlightedText: text,
            colorName: color, createdAt: .distantPast, chapter: nil,
            sourceRect: .zero, anchor: nil)
    }

    private func record(for content: HighlightPopoverContent, color: String) -> HighlightRecord {
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "a", count: 64),
            fileByteCount: 42, format: .txt)
        let locator = Locator.validated(bookFingerprint: fingerprint, charOffsetUTF16: 0)!
        return HighlightRecord(highlightId: content.id, locator: locator, anchor: nil,
            profileKey: "test", selectedText: content.highlightedText, color: color,
            note: content.note, createdAt: .distantPast, updatedAt: .now)
    }
}

@MainActor
private final class DelayedAnnotationMutation: HighlightMutating {
    var onStart: (() -> Void)?
    private var continuation: CheckedContinuation<HighlightMutationOutcome, Never>?
    func changeColor(highlightID: UUID, to color: String) async -> HighlightMutationOutcome {
        await withCheckedContinuation {
            continuation = $0
            onStart?()
        }
    }
    func updateNote(highlightID: UUID, note: String?) async -> HighlightMutationOutcome { .failed }
    func deleteHighlight(highlightID: UUID) async -> HighlightMutationOutcome { .failed }
    func finish(_ outcome: HighlightMutationOutcome) {
        let pending = continuation
        continuation = nil
        pending?.resume(returning: outcome)
    }
}
#endif
