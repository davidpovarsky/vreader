// The adapter between the library's records and Yuedu's shelf, search and covers.
import Foundation
import Testing
@testable import vreader

@Suite("Yuedu shelf adapter")
@MainActor
struct YueduShelfTests {
    private func book(
        _ key: String, title: String? = nil, author: String? = nil, format: String = "epub",
        collections: [String] = [], lastReadAt: Date? = nil, tags: [String] = [], series: String? = nil
    ) -> LibraryBookItem {
        LibraryBookItem(
            fingerprintKey: key, title: title ?? key, author: author, coverImagePath: nil, format: format,
            fileByteCount: 1, addedAt: .distantPast, lastOpenedAt: nil, isFavorite: false,
            totalReadingSeconds: 0, lastReadAt: lastReadAt, averagePagesPerHour: nil,
            averageWordsPerMinute: nil, collectionNames: collections, tags: tags, seriesName: series)
    }

    private func all(_ books: [LibraryBookItem], _ collections: [String] = [], by order: LibrarySortOrder = .addedAt) -> [ShelfEntry] {
        let records = collections.map { CollectionRecord(name: $0, createdAt: .distantPast, bookCount: 0) }
        return ShelfContents.entries(
            on: .pager(.allBooks), books: books,
            groups: ShelfContents.groupNames(books: books, collections: records), sortOrder: order)
    }

    @Test("A book in two collections is in both folders and loses neither")
    func manyMemberships() {
        let shared = book("shared", collections: ["A", "B"])
        let entries = all([book("loose"), shared, book("b", collections: ["B"])], ["A", "B"])
        #expect(entries == [
            .book(book("loose")), .folder(name: "A", books: [shared]),
            .folder(name: "B", books: [shared, book("b", collections: ["B"])])
        ])
    }

    @Test("Every book is on All, in a folder or by itself")
    func nothingIsHidden() {
        // The record of the collection has not been read yet.
        let entries = all([book("x", collections: ["Late"]), book("y")])
        #expect(entries.map(\.id) == ["group:Late", "book:y"])
    }

    @Test("A collection without books keeps its folder")
    func emptyCollection() {
        #expect(all([book("x")], ["Empty"]) == [.book(book("x")), .folder(name: "Empty", books: [])])
    }

    @Test("Title sorts a folder by its name among the titles")
    func titleOrder() {
        let books = [book("1", title: "Alpha"), book("2", title: "Beta", collections: ["Zeta"]), book("3", title: "Gamma")]
        #expect(all(books, ["Zeta"], by: .title).map(\.sortTitle) == ["Alpha", "Gamma", "Zeta"])
    }

    @Test("Format, tag and series pages list what carries them")
    func scopes() {
        let books = [book("p", format: "pdf"), book("t", tags: ["halacha"]), book("s", series: "Shas")]
        func keys(_ destination: ReadrLibraryDestination) -> [String] {
            ShelfContents.entries(on: .pager(destination), books: books, groups: [], sortOrder: .title)
                .compactMap { $0.book?.fingerprintKey }
        }
        #expect(keys(.pdfs) == ["p"])
        #expect(keys(.books) == ["t", "s"])
        #expect(keys(.filter(.tag("halacha"))) == ["t"])
        #expect(keys(.filter(.series("Shas"))) == ["s"])
    }

    @Test("Recent searches lift a repeat, keep five and survive storage")
    func recentQueries() throws {
        var recent = RecentSearchQueries()
        for query in ["a", "b", "c", "d", "e", "f", "  ", "C"] { recent = recent.recording(query) }
        #expect(recent.queries == ["C", "f", "e", "d", "b"])
        #expect(RecentSearchQueries(rawValue: recent.rawValue) == recent)
    }

    @Test("Clearing recently read hides what was read before it only")
    func recentReading() {
        let old = book("old", lastReadAt: Date(timeIntervalSinceReferenceDate: 10))
        let new = book("new", lastReadAt: Date(timeIntervalSinceReferenceDate: 30))
        #expect(RecentReadingSelection.books([old, new, book("never")], clearedAt: 0).map(\.id) == ["new", "old"])
        #expect(RecentReadingSelection.books([old, new], clearedAt: 20).map(\.id) == ["new"])
    }

    @Test("The scope asks every place unless some are chosen")
    func scope() {
        let id = UUID()
        let places: [LibrarySearchPlace] = [.bookText, .hebrewBooks, .catalog(id)]
        #expect(LibrarySearchScope.all.resolved(from: places) == places)
        let chosen = LibrarySearchScope(chosen: [LibrarySearchPlace.catalog(id).key])
        #expect(LibrarySearchScope(rawValue: chosen.rawValue) == chosen)
        #expect(LibrarySearchScope(rawValue: LibrarySearchScope.all.rawValue) == .all)
        #expect(chosen.resolved(from: places) == [.catalog(id)])
    }

    @Test("A catalog's template takes Hebrew words, and its password stays on its host")
    func openSearch() throws {
        let base = try #require(URL(string: "https://books.example/opds/"))
        let url = OPDSCatalogSearch.url(from: "search?q={searchTerms}&page={startPage?}&x={other?}", query: "שו״ת & a", base: base)
        #expect(url?.absoluteString == "https://books.example/opds/search?q=%D7%A9%D7%95%D7%B4%D7%AA%20%26%20a&page=1&x=")
        #expect(OPDSCatalogSearch.url(from: "file:///{searchTerms}", query: "a", base: base) == nil)
        #expect(!OPDSCatalogSearch.sameHost(try #require(URL(string: "http://books.example/a")), base))
        #expect(!OPDSCatalogSearch.sameHost(try #require(URL(string: "https://evil.example/a")), base))
        let xml = "<OpenSearchDescription><Url type=\"text/html\" template=\"h{searchTerms}\"/><Url type=\"application/atom+xml\" template=\"s?q={searchTerms}\"/></OpenSearchDescription>"
        #expect(OpenSearchTemplateParser.template(in: Data(xml.utf8)) == "s?q={searchTerms}")
    }

    @Test("A cover follows its title's direction, not the app's")
    func coverDirection() {
        #expect(GeneratedCoverTextLayout.isRightToLeft("12. שולחן ערוך (English)"))
        #expect(!GeneratedCoverTextLayout.isRightToLeft("The Talmud תלמוד"))
        #expect(!GeneratedCoverTextLayout.isRightToLeft("123"))
        #expect(!GeneratedCoverTextLayout.prefersVerticalLayout("שולחן ערוך"))
    }
}
