// Purpose: No-op persistence implementations for reader notification handlers.
// Used when modelContainer is nil (e.g., preview, test scenarios).
//
// @coordinates-with ReaderNotificationHandlers.swift

import Foundation

/// No-op highlight store — all operations are silent no-ops.
struct NoOpHighlightStore: HighlightPersisting {
    func addHighlight(locator: Locator, selectedText: String, color: String, note: String?, toBookWithKey key: String) async throws -> HighlightRecord {
        HighlightRecord(highlightId: UUID(), locator: locator, anchor: nil, profileKey: "", selectedText: selectedText, color: color, note: note, createdAt: Date(), updatedAt: Date())
    }
    func addHighlight(locator: Locator, anchor: AnnotationAnchor?, selectedText: String, color: String, note: String?, toBookWithKey key: String) async throws -> HighlightRecord {
        HighlightRecord(highlightId: UUID(), locator: locator, anchor: anchor, profileKey: "", selectedText: selectedText, color: color, note: note, createdAt: Date(), updatedAt: Date())
    }
    func removeHighlight(highlightId: UUID) async throws {}
    func updateHighlightNote(highlightId: UUID, note: String?) async throws {}
    func updateHighlightColor(highlightId: UUID, color: String) async throws {}
    func fetchHighlights(forBookWithKey key: String) async throws -> [HighlightRecord] { [] }
}

/// No-op annotation store — all operations are silent no-ops.
struct NoOpAnnotationStore: AnnotationPersisting {
    func addAnnotation(locator: Locator, content: String, toBookWithKey key: String) async throws -> AnnotationRecord {
        AnnotationRecord(annotationId: UUID(), locator: locator, profileKey: "", content: content, createdAt: Date(), updatedAt: Date())
    }
    func removeAnnotation(annotationId: UUID) async throws {}
    func updateAnnotation(annotationId: UUID, content: String) async throws {}
    func fetchAnnotations(forBookWithKey key: String) async throws -> [AnnotationRecord] { [] }
}
