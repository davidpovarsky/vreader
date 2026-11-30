#if canImport(UIKit)
import Testing
import Foundation
import CoreGraphics
@testable import vreader

/// A persistence failure must leave both the last committed content and the
/// user's draft intact, with feedback belonging only to that presentation.
@Suite("Readr annotation mutation feedback")
@MainActor
struct ReadrAnnotationMutationFeedbackTests {
    @Test func failedNoteRetainsDraftAndSuccessfulRetryClearsFeedback() async {
        let mutator = FeedbackMutation()
        let router = HighlightPopoverActionRouter(mutating: mutator)
        let original = content(note: "Saved note")
        router.present(original, initialMode: .editing)
        router.updateDraft("שָׁלוֹם 🌍 — unsaved draft")
        await router.route(.saveNote(router.noteDraft))
        #expect(router.mode == .editing)
        #expect(router.noteDraft == "שָׁלוֹם 🌍 — unsaved draft")
        #expect(router.content == original)
        #expect(router.mutationErrorMessage?.contains("draft") == true)
        #expect(!router.isMutating)

        mutator.outcome = .success(record(original, note: router.noteDraft))
        await router.route(.saveNote(router.noteDraft))
        #expect(mutator.noteCalls == 2)
        #expect(router.mode == .reading)
        #expect(router.content?.note == "שָׁלוֹם 🌍 — unsaved draft")
        #expect(router.mutationErrorMessage == nil)
        #expect(!router.isMutating)
    }

    @Test func failedRecolorAndDeleteExplainFailureWithoutChangingRecord() async {
        let router = HighlightPopoverActionRouter(mutating: FeedbackMutation())
        let original = content(note: "Keep me")
        router.present(original)
        await router.route(.changeColor(.blue))
        #expect(router.content == original)
        #expect(router.mutationErrorMessage?.contains("color") == true)
        #expect(router.pressedColor == nil)
        await router.route(.requestDelete)
        #expect(router.mutationErrorMessage == nil)
        await router.route(.confirmDelete)
        #expect(router.content == original)
        #expect(router.mode == .reading)
        #expect(router.mutationErrorMessage?.contains("deleted") == true)
        router.dismiss()
        #expect(router.mutationErrorMessage == nil)
        #expect(!router.isMutating)
    }

    @Test(arguments: [false, true])
    func pendingMutationReportsBusyAndCannotAttachFailureToReplacement(sameRecord: Bool) async {
        let mutator = FeedbackMutation()
        mutator.suspends = true
        let router = HighlightPopoverActionRouter(mutating: mutator)
        let first = content(note: "First")
        router.present(first, initialMode: .editing)
        router.updateDraft("First pending draft")
        var task: Task<Void, Never>?
        await withCheckedContinuation { started in
            mutator.onStart = { started.resume() }
            task = Task { await router.route(.saveNote(router.noteDraft)) }
        }
        #expect(router.isMutating)
        #expect(router.mutationErrorMessage == nil)
        router.dismiss()
        let second = sameRecord ? first : content(note: "Second saved note")
        router.present(second, initialMode: .editing)
        router.updateDraft("Second draft")
        #expect(!router.isMutating)
        mutator.finish(.failed)
        await task?.value
        #expect(router.content == second)
        #expect(router.noteDraft == "Second draft")
        #expect(router.mode == .editing)
        #expect(router.mutationErrorMessage == nil)
        #expect(!router.isMutating)
    }

    private func content(note: String?) -> HighlightPopoverContent {
        HighlightPopoverContent(id: UUID(), note: note, highlightedText: "Exact שָׁלוֹם source 🌍",
            colorName: "yellow", createdAt: .distantPast, chapter: nil,
            sourceRect: .zero, anchor: nil)
    }

    private func record(_ content: HighlightPopoverContent, note: String?) -> HighlightRecord {
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "e", count: 64),
            fileByteCount: 42, format: .txt)
        let locator = Locator.validated(bookFingerprint: fingerprint, charOffsetUTF16: 0)!
        return HighlightRecord(highlightId: content.id, locator: locator, anchor: nil,
            profileKey: "test", selectedText: content.highlightedText, color: content.colorName,
            note: note, createdAt: .distantPast, updatedAt: .now)
    }
}

@MainActor
private final class FeedbackMutation: HighlightMutating {
    var outcome: HighlightMutationOutcome = .failed
    var noteCalls = 0
    var suspends = false
    var onStart: (() -> Void)?
    private var continuation: CheckedContinuation<HighlightMutationOutcome, Never>?

    func changeColor(highlightID: UUID, to color: String) async -> HighlightMutationOutcome { outcome }
    func deleteHighlight(highlightID: UUID) async -> HighlightMutationOutcome { outcome }
    func updateNote(highlightID: UUID, note: String?) async -> HighlightMutationOutcome {
        noteCalls += 1
        if !suspends { return outcome }
        return await withCheckedContinuation {
            continuation = $0
            onStart?()
        }
    }
    func finish(_ outcome: HighlightMutationOutcome) {
        let pending = continuation
        continuation = nil
        pending?.resume(returning: outcome)
    }
}
#endif
