#if canImport(UIKit)
import Foundation
import Observation

/// One immutable source capture and its retry ledger. A failed second write
/// must never create the annotation again; edits update the committed row first.
@Observable @MainActor
final class ReadrNoteDraftSession: Identifiable {
    let id = UUID()
    let locator: Locator
    let anchor: AnnotationAnchor?
    let selectedText: String
    let readerToken: UUID?
    var draft = ""
    private(set) var isSaving = false
    private(set) var didSave = false
    private(set) var errorMessage: String?
    private(set) var annotationID: UUID?
    private(set) var highlightID: UUID?
    private(set) var isActive = true
    private var committedAnnotationText: String?
    private let annotationPersistence: (any AnnotationPersisting)?
    private let highlightCoordinator: HighlightCoordinator
    private let onClose: (@MainActor () -> Void)?

    init(locator: Locator, anchor: AnnotationAnchor? = nil, selectedText: String,
         readerToken: UUID?, annotationPersistence: (any AnnotationPersisting)? = nil,
         highlightCoordinator: HighlightCoordinator, onClose: (@MainActor () -> Void)? = nil) {
        self.locator = locator
        self.anchor = anchor
        self.selectedText = selectedText
        self.readerToken = readerToken
        self.annotationPersistence = annotationPersistence
        self.highlightCoordinator = highlightCoordinator
        self.onClose = onClose
    }

    /// Authorized persistence may finish after a reader closes. Only this
    /// exact presentation may publish success/error or mutate its renderer.
    @discardableResult
    func save() async -> Bool {
        guard isActive, !isSaving, !didSave else { return false }
        let content = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else {
            errorMessage = String(localized: "Enter a note before saving.")
            return false
        }
        guard highlightCoordinator.bookFingerprintKey == locator.bookFingerprint.canonicalKey else {
            errorMessage = String(localized: "This selection is no longer available. Cancel and select the text again.")
            return false
        }
        isSaving = true
        errorMessage = nil
        let finish = AsufaSignals.begin(.database)
        defer {
            finish(Task.isCancelled || !isActive ? .cancel : didSave ? .success : .failure)
            isSaving = false
        }

        do {
            if let persistence = annotationPersistence {
                if let annotationID {
                    if committedAnnotationText != content {
                        try await persistence.updateAnnotation(annotationId: annotationID, content: content)
                        committedAnnotationText = content
                    }
                } else {
                    let record = try await persistence.addAnnotation(locator: locator, content: content,
                        toBookWithKey: locator.bookFingerprint.canonicalKey)
                    annotationID = record.annotationId
                    committedAnnotationText = record.content
                }
            }
        } catch {
            fail(annotationID == nil
                ? String(localized: "Could not save your note. Your draft is kept. Tap Save to retry.")
                : String(localized: "The earlier note is saved, but your latest edit could not be saved. Your draft is kept. Tap Save to retry."))
            return false
        }

        guard await saveHighlight(content: content) else {
            fail(annotationID == nil
                ? String(localized: "Could not confirm the note on this highlight. Your draft is kept. Tap Save to retry.")
                : String(localized: "Your note was saved, but its highlight could not be confirmed. Tap Save to retry without creating another note."))
            return false
        }
        guard isActive else { return false }
        didSave = true
        return true
    }

    private func saveHighlight(content: String) async -> Bool {
        if highlightID == nil {
            guard let record = await highlightCoordinator.create(locator: locator, anchor: anchor,
                selectedText: selectedText, color: "yellow", note: content,
                shouldRender: { [weak self] in self?.isActive == true }) else { return false }
            highlightID = record.highlightId
            // addHighlight may return a pre-existing highlight at this anchor.
            // Its old note is not evidence that the user's new draft was saved.
            if record.note == content { return true }
        }
        guard let highlightID else { return false }
        switch await highlightCoordinator.updateNote(highlightID: highlightID, note: content,
            shouldRender: { [weak self] in self?.isActive == true }) {
        case .success(let record): return record.note == content
        case .notFound:
            self.highlightID = nil
            return false
        case .failed: return false
        }
    }

    private func fail(_ message: String) {
        guard isActive else { return }
        errorMessage = message
    }

    func invalidate() {
        guard isActive else { return }
        isActive = false
        onClose?()
    }

    static func nativeText(info: TextSelectionInfo, deps: ReaderNotificationDeps,
                           highlightCoordinator: HighlightCoordinator) -> ReadrNoteDraftSession? {
        guard info.startUTF16 >= 0, info.startUTF16 != NSNotFound,
              info.endUTF16 > info.startUTF16,
              let locator = deps.locatorFactory(deps.bookFingerprint, info.startUTF16,
                  info.endUTF16, deps.sourceText()) else { return nil }
        return .init(locator: locator, selectedText: info.selectedText, readerToken: deps.readerToken,
            annotationPersistence: deps.annotationPersistence, highlightCoordinator: highlightCoordinator)
    }

    static func readium(inputs: ReadiumSelectionHighlightBuilder.Inputs, readerToken: UUID?,
                        highlightCoordinator: HighlightCoordinator,
                        onClose: (@MainActor () -> Void)? = nil) -> ReadrNoteDraftSession {
        .init(locator: inputs.locator, anchor: inputs.anchor, selectedText: inputs.selectedText,
              readerToken: readerToken, highlightCoordinator: highlightCoordinator, onClose: onClose)
    }
}
#endif
