import Foundation
import SwiftData
import Testing
@testable import vreader

@Suite("Books left open by a crash")
struct CatalogTransientStoreTests {
    private static let earlier = "2:an-earlier-process"

    /// A registry of the test's own: the shared one belongs to the running app.
    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "catalog-transient-tests-" + UUID().uuidString))
    }

    private func insert(_ digit: String, into persistence: PersistenceActor,
                        source: ImportSource = .localCopy) async throws -> String {
        let fingerprint = CollectionTestHelper.makeFingerprint(sha: String(repeating: digit, count: 64), format: .pdf)
        return try await persistence.insertBook(BookRecord(
            fingerprintKey: fingerprint.canonicalKey, title: "Book " + digit, author: nil, coverImagePath: nil,
            fingerprint: fingerprint,
            provenance: ImportProvenance(source: source, importedAt: Date(), originalURLBookmarkData: nil),
            detectedEncoding: nil, addedAt: Date()
        )).fingerprintKey
    }

    private func setMarks(_ marks: [String: String], in defaults: UserDefaults) {
        defaults.set(marks, forKey: CatalogTransientStore.defaultsKey)
    }

    private func remaining(_ persistence: PersistenceActor) async throws -> Set<String> {
        Set(try await persistence.fetchAllLibraryBooks().map(\.fingerprintKey))
    }

    @Test func onlyTheLeftoverIsRemoved() async throws {
        let persistence = try CollectionTestHelper.makePersistence()
        let defaults = try makeDefaults()
        let leftover = try await insert("a", into: persistence)
        let saved = try await insert("b", into: persistence)
        let open = try await insert("c", into: persistence)
        setMarks([leftover: Self.earlier, "pdf:gone:1": Self.earlier], in: defaults)
        CatalogTransientStore.mark(open, in: defaults)

        await CatalogTransientStore.cleanupStale(using: persistence, defaults: defaults)

        let books = try await remaining(persistence)
        #expect(books == [saved, open])
        #expect(CatalogTransientStore.isMarked(open, in: defaults), "A book open in this process keeps its mark")
        #expect(Set(CatalogTransientStore.marks(in: defaults).keys) == [open])
    }

    @Test func aBookTheReaderUsesIsKeptAndNoLongerTransient() async throws {
        let persistence = try CollectionTestHelper.makePersistence()
        let defaults = try makeDefaults()
        let tagged = try await insert("a", into: persistence)
        let collected = try await insert("b", into: persistence)
        let bookmarked = try await insert("c", into: persistence)
        let imported = try await insert("d", into: persistence, source: .filesApp)
        try await persistence.addTagToBook(bookFingerprintKey: tagged, tag: "Mine")
        let collection = try await persistence.createCollection(name: "Shelf")
        try await persistence.addBookToCollection(bookFingerprintKey: collected, collectionName: collection)
        let fingerprint = try #require(DocumentFingerprint(canonicalKey: bookmarked))
        let locator = try #require(Locator.validated(bookFingerprint: fingerprint, page: 1))
        _ = try await persistence.addBookmark(locator: locator, title: nil, toBookWithKey: bookmarked)
        let all: Set = [tagged, collected, bookmarked, imported]
        setMarks(Dictionary(uniqueKeysWithValues: all.map { ($0, Self.earlier) }), in: defaults)

        await CatalogTransientStore.cleanupStale(using: persistence, defaults: defaults)

        let books = try await remaining(persistence)
        #expect(books == all)
        #expect(CatalogTransientStore.marks(in: defaults).isEmpty)
    }

    /// Builds before this one never cleaned up, so what they marked may have been read for months.
    @Test func aMarkFromAnOlderBuildNeverDeletes() async throws {
        let persistence = try CollectionTestHelper.makePersistence()
        let defaults = try makeDefaults()
        let book = try await insert("a", into: persistence)
        setMarks([book: UUID().uuidString], in: defaults)

        await CatalogTransientStore.cleanupStale(using: persistence, defaults: defaults)

        let books = try await remaining(persistence)
        #expect(books == [book])
        #expect(CatalogTransientStore.marks(in: defaults).isEmpty)
    }

    @Test func savingRemovesTheMark() async throws {
        let persistence = try CollectionTestHelper.makePersistence()
        let defaults = try makeDefaults()
        let book = try await insert("a", into: persistence)
        setMarks([book: Self.earlier], in: defaults)
        CatalogTransientStore.unmark(book, in: defaults)

        await CatalogTransientStore.cleanupStale(using: persistence, defaults: defaults)

        let books = try await remaining(persistence)
        #expect(books == [book])
    }
}
