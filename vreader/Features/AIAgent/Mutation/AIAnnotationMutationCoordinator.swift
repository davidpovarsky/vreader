// Purpose: Coordinates annotation mutations (notes, highlights, bookmarks) through existing domain protocols.
// Validates locators and posts readerAnnotationsDidChange on successful completion.

import Foundation

actor AIAnnotationMutationCoordinator {
    private let annotationPersisting: any AnnotationPersisting
    private let highlightPersisting: any HighlightPersisting
    private let bookmarkPersisting: any BookmarkPersisting

    init(
        annotationPersisting: any AnnotationPersisting,
        highlightPersisting: any HighlightPersisting,
        bookmarkPersisting: any BookmarkPersisting
    ) {
        self.annotationPersisting = annotationPersisting
        self.highlightPersisting = highlightPersisting
        self.bookmarkPersisting = bookmarkPersisting
    }

    // MARK: - Notes

    func createNote(
        bookKey: String,
        locator: Locator,
        content: String
    ) async throws -> AnnotationRecord {
        try Task.checkCancellation()
        let record = try await annotationPersisting.addAnnotation(
            locator: locator,
            content: content,
            toBookWithKey: bookKey
        )
        await notifyIfNeeded(annotationPersisting)
        return record
    }

    func editNote(annotationID: UUID, content: String) async throws {
        try Task.checkCancellation()
        try await annotationPersisting.updateAnnotation(annotationId: annotationID, content: content)
        await notifyIfNeeded(annotationPersisting)
    }

    func deleteNote(annotationID: UUID) async throws {
        try Task.checkCancellation()
        try await annotationPersisting.removeAnnotation(annotationId: annotationID)
        await notifyIfNeeded(annotationPersisting)
    }

    func verifyNoteOwnership(annotationID: UUID, bookKey: String) async throws -> Bool {
        try Task.checkCancellation()
        let records = try await annotationPersisting.fetchAnnotations(forBookWithKey: bookKey)
        return records.contains(where: { $0.id == annotationID })
    }

    // MARK: - Highlights

    func addHighlight(
        bookKey: String,
        locator: Locator,
        selectedText: String,
        color: String = "yellow",
        note: String? = nil,
        anchor: AnnotationAnchor? = nil
    ) async throws -> HighlightRecord {
        try Task.checkCancellation()
        let record = try await highlightPersisting.addHighlight(
            locator: locator,
            anchor: anchor,
            selectedText: selectedText,
            color: color,
            note: note,
            toBookWithKey: bookKey
        )
        await notifyIfNeeded(highlightPersisting)
        return record
    }

    func updateHighlight(
        highlightID: UUID,
        note: String? = nil,
        color: String? = nil
    ) async throws {
        try Task.checkCancellation()
        guard note != nil || color != nil else { return }
        if let note {
            try await highlightPersisting.updateHighlightNote(highlightId: highlightID, note: note)
        }
        if let color {
            try await highlightPersisting.updateHighlightColor(highlightId: highlightID, color: color)
        }
        await notifyIfNeeded(highlightPersisting)
    }

    func removeHighlight(highlightID: UUID) async throws {
        try Task.checkCancellation()
        try await highlightPersisting.removeHighlight(highlightId: highlightID)
        await notifyIfNeeded(highlightPersisting)
    }

    func verifyHighlightOwnership(highlightID: UUID, bookKey: String) async throws -> Bool {
        try Task.checkCancellation()
        let records = try await highlightPersisting.fetchHighlights(forBookWithKey: bookKey)
        return records.contains(where: { $0.id == highlightID })
    }

    // MARK: - Bookmarks

    func addBookmark(
        bookKey: String,
        locator: Locator,
        title: String? = nil
    ) async throws -> BookmarkRecord {
        try Task.checkCancellation()
        let record = try await bookmarkPersisting.addBookmark(
            locator: locator,
            title: title,
            toBookWithKey: bookKey
        )
        await notifyIfNeeded(bookmarkPersisting)
        return record
    }

    func updateBookmark(bookmarkID: UUID, title: String?) async throws {
        try Task.checkCancellation()
        try await bookmarkPersisting.updateBookmarkTitle(bookmarkId: bookmarkID, title: title)
        await notifyIfNeeded(bookmarkPersisting)
    }

    func removeBookmark(bookmarkID: UUID) async throws {
        try Task.checkCancellation()
        try await bookmarkPersisting.removeBookmark(bookmarkId: bookmarkID)
        await notifyIfNeeded(bookmarkPersisting)
    }

    func verifyBookmarkOwnership(bookmarkID: UUID, bookKey: String) async throws -> Bool {
        try Task.checkCancellation()
        let records = try await bookmarkPersisting.fetchBookmarks(forBookWithKey: bookKey)
        return records.contains(where: { $0.id == bookmarkID })
    }

    private func notifyIfNeeded<Store>(_ store: Store) async {
        // PersistenceActor already posts after each save and stays silent on
        // duplicate inserts or missing deletes. Other providers need a relay.
        guard !(store is PersistenceActor) else { return }
        await PersistenceActor.postAnnotationsDidChange()
    }
}
