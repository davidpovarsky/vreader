// Purpose: the persisted full-text index, opened for the Hanlin conversation's search tools.
// It is the same index the reader writes; a book with a missing or stale index is not searched.

import Foundation

enum BookSearchIndex {
    /// The strict persistent index, opened off the main actor.
    static func open() async throws -> SearchIndexStore {
        try await Task.detached { try PersistentSearchIndex.makeStoreStrict() }.value
    }

    /// Full-text search over one book, or nil while its persisted index is missing or stale.
    static func search(in fingerprint: DocumentFingerprint) async throws -> (any SearchProviding)? {
        let store = try await open()
        return searchable(SearchService(store: store), over: store, for: fingerprint)
    }

    private static func searchable(
        _ service: SearchService, over store: SearchIndexStore, for fingerprint: DocumentFingerprint
    ) -> (any SearchProviding)? {
        let key = fingerprint.canonicalKey
        let state = LibraryIndexState(
            isIndexed: store.isBookIndexed(fingerprintKey: key),
            requiresReindex: store.requiresReindex(fingerprintKey: key),
            segmentOffsets: store.getSegmentBaseOffsets(fingerprintKey: key),
            requiresNormalizationReindex: store.requiresNormalizationReindex(fingerprintKey: key))
        guard case .searchable(let restore) = LibraryBookSearchGate.evaluate(
            format: fingerprint.format.rawValue, state: state) else { return nil }
        if let restore { service.restoreSegmentOffsets(fingerprint: fingerprint, offsets: restore) }
        return service
    }
}
