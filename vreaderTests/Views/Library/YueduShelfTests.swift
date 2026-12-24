// The adapter between the library's records and Yuedu's shelf, search and covers.
import Foundation
import SwiftUI
import Testing
import UIKit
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

    @Test("A catalog's template takes Hebrew words, and leads to the web only")
    func openSearch() throws {
        let base = try #require(URL(string: "https://books.example/opds/"))
        let url = OPDSCatalogSearch.url(from: "search?q={searchTerms}&page={startPage?}&x={other?}", query: "שו״ת & a", base: base)
        #expect(url?.absoluteString == "https://books.example/opds/search?q=%D7%A9%D7%95%D7%B4%D7%AA%20%26%20a&page=1&x=")
        #expect(OPDSCatalogSearch.url(from: "file:///{searchTerms}", query: "a", base: base) == nil)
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

/// Pages read the importer from the environment. One that SwiftUI cannot compare redraws them all
/// with every other change of the environment.
@Suite("Book importer in the environment")
@MainActor
struct BookImporterEnvironmentTests {
    @Observable final class Clock { var tick = 0 }
    /// Not a closure stored in the page: SwiftUI cannot compare one, and it redrew the page itself.
    private static var draws = 0

    private struct Page: View {
        @Environment(\.bookImporter) private var importer
        var body: some View {
            BookImporterEnvironmentTests.draws += 1
            return Text(verbatim: importer == nil ? "none" : "ready")
        }
    }

    private struct Host: View {
        let clock: Clock
        let importer: any BookImporting
        var body: some View {
            Page().environment(\.bookImporter, importer).environment(\.homeCoverVersion, clock.tick)
        }
    }

    @Test func anotherValueDoesNotRedrawItsReaders() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        Self.draws = 0
        let clock = Clock()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Host(clock: clock, importer: MockBookImporter()))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(300))
        #expect(Self.draws > 0, "The page must have been drawn")
        // Run with all the other tests, SwiftUI redraws with every change at first and then stops, whatever
        // form the importer is kept in; alone it does not. A value it cannot compare never stops.
        var redrawn: [Int] = [], tick = 0
        repeat {
            let before = Self.draws
            for _ in 1...10 {
                tick += 1
                clock.tick = tick
                try await Task.sleep(for: .milliseconds(50))
            }
            redrawn.append(Self.draws - before)
        } while redrawn.last! >= 5 && redrawn.count < 12
        print("Importer readers redrawn, in tens of changes: \(redrawn)")
        #expect(redrawn.last! < 5, "Still redrawn with changes of another value: \(redrawn)")
    }
}
