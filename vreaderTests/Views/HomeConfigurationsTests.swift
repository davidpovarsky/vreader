import Foundation
import Testing
@testable import vreader

/// Yuedu's home over the host's sources: what a saved home keeps, and what its sections show.
@Suite("Original Yuedu home configurations")
@MainActor
struct HomeConfigurationsTests {
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "HomeConfigurationsTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    private func book(_ key: String, format: String = "epub", collections: [String] = [], progress: Double? = nil,
                      opened: Date? = nil) -> LibraryBookItem {
        LibraryBookItem(fingerprintKey: key, title: key, author: nil, coverImagePath: nil, format: format, fileByteCount: 1,
                        addedAt: Date(timeIntervalSince1970: 0), lastOpenedAt: opened, isFavorite: false, totalReadingSeconds: 0,
                        averagePagesPerHour: nil, averageWordsPerMinute: nil, collectionNames: collections, progressFraction: progress)
    }

    // MARK: Saved homes

    @Test func aHomeSavedBeforeConfigurationsIsTheDefaultOne() throws {
        try withDefaults { defaults in
            let mine = HomeSection(layout: .init(style: .list), title: "Mine", binding: .bookshelf)
            defaults.set(try JSONEncoder().encode(HomePage(sections: [mine])), forKey: HomePageStore.pageKey)
            let store = HomePageStore(defaults: defaults)
            #expect(store.page?.sections == [mine])
            #expect(store.selectedConfiguration == .defaults)
            #expect(store.configurations.count == 1)
            #expect(defaults.data(forKey: HomePageStore.extrasKey) == nil)
        }
    }

    @Test func configurationsPersistApartFromTheDefaultPage() throws {
        try withDefaults { defaults in
            let store = HomePageStore(defaults: defaults)
            store.edit { $0.setLayout(.init(style: .heroGrid), section: $0.sections[1].id) }
            let page = try #require(defaults.data(forKey: HomePageStore.pageKey))
            store.createConfiguration(named: "  Study ", from: .blank)
            #expect(store.page?.sections.isEmpty == true)
            store.edit { $0.appendSection(HomeSection(layout: .row, binding: .pdfs)) }
            // An older build reads only this key: the default home, untouched.
            #expect(defaults.data(forKey: HomePageStore.pageKey) == page)

            let restored = HomePageStore(defaults: defaults)
            #expect(restored.configurations.map(\.name).last == "Study")
            #expect(restored.page?.sections.map(\.binding) == [.pdfs])
            restored.select(.defaults)
            #expect(restored.page?.sections[1].layout.style == .heroGrid)
        }
    }

    @Test func theLastConfigurationIsNeverDeleted() throws {
        try withDefaults { defaults in
            let store = HomePageStore(defaults: defaults)
            store.deleteConfiguration(.defaults)
            #expect(store.configurations.map(\.id) == [.defaults])
            store.createConfiguration(named: "Second", from: .defaults)
            let second = store.selectedConfiguration
            store.deleteConfiguration(.defaults)
            #expect(store.configurations.map(\.id) == [second])
            #expect(HomePageStore(defaults: defaults).configurations.map(\.id) == [second])
        }
    }

    @Test func aSectionThatDrewCollectionsStillDoes() throws {
        try withDefaults { defaults in
            let lists = HomeSection(layout: .init(style: .collageCards), binding: .latest)
            let books = HomeSection(layout: .row, binding: .latest)
            defaults.set(try JSONEncoder().encode(HomePage(sections: [lists, books])), forKey: HomePageStore.pageKey)
            let store = HomePageStore(defaults: defaults)
            #expect(store.page?.sections.map(\.binding) == [.bookshelf, .latest])
            #expect(store.page?.sections.map(\.id) == [lists.id, books.id])

            // Once only: a section the reader makes afterwards keeps what they chose.
            store.edit { $0.replaceSection(lists) }
            #expect(HomePageStore(defaults: defaults).page?.sections.first?.binding == .latest)
        }
    }

    @Test func unreadableConfigurationsAreKeptAside() throws {
        try withDefaults { defaults in
            let bytes = Data("{".utf8)
            defaults.set(bytes, forKey: HomePageStore.extrasKey)
            let store = HomePageStore(defaults: defaults)
            store.createConfiguration(named: "New", from: .blank)
            #expect(defaults.data(forKey: HomePageStore.extrasKey + ".unreadable") == bytes)
        }
    }

    @Test func hostBindingsRoundTrip() throws {
        for binding: HomeSectionBinding in [.pdfs, .hebrewBooks, .collection(name: "עיון"),
                                            .lists([HomeListCard(binding: .collection(name: "A"), title: "B")])] {
            let section = HomeSection(layout: .row, binding: binding, parameters: ["query": "x"])
            #expect(try JSONDecoder().decode(HomeSection.self, from: JSONEncoder().encode(section)) == section)
        }
    }

    // MARK: What a section shows

    @Test func librarySectionsShowTheirBooks() {
        let library = HomeLibrary(books: [
            book("new", format: "pdf"), book("reading", collections: ["A"], progress: 0.4, opened: Date()),
            book("read", progress: 1, opened: Date()),
        ])
        #expect(library.books(for: .continueReading)?.map(\.title) == ["reading"])
        #expect(library.books(for: .readBefore)?.map(\.title) == ["read"])
        #expect(library.books(for: .pdfs)?.map(\.title) == ["new"])
        #expect(library.books(for: .collection(name: "A"))?.map(\.title) == ["reading"])
        #expect(library.books(for: .hebrewBooks) == nil)
    }

    @Test func allBooksGivesItsCollectionsAsLists() {
        let library = HomeLibrary(books: [book("one", collections: ["A"]), book("two")],
                                  collections: [.init(name: "A", bookCount: 1), .init(name: "Empty", bookCount: 0)])
        let model = HomeModel()
        let lists = model.group(HomeSection(layout: .collageCards, binding: .bookshelf), library: library)
        #expect(lists.content.collections.map(\.title) == ["A"])
        #expect(lists.content.lists["A"]?.cards.map(\.title) == ["one"])
        #expect(lists.content.collections.first?.homeIdentifier == "home.collection.local.A")
        let recent = model.group(HomeSection(layout: .collageCards, binding: .latest), library: library)
        #expect(recent.content.collections.count == 1)
        #expect(recent.content.collections.first?.bookCount == 2)
    }

    @Test func aRemoteSectionWaitsToBeSeen() {
        let group = HomeModel().group(HomeSection(layout: .row, binding: .hebrewBooks), library: HomeLibrary())
        #expect(group.state == .idle)
        #expect(!group.isSettledEmpty)
    }

    @Test func aFeedGivesBooksAndPlaces() throws {
        let base = try #require(URL(string: "https://example.org/opds/"))
        let feed = OPDSFeed(title: "", id: "", links: [], entries: [
            OPDSEntry(title: "Book", id: "1", author: "A", summary: "<p>Two  words</p>", updated: nil,
                      links: [OPDSLink(rel: "http://opds-spec.org/acquisition", href: "b.epub", type: "application/epub+zip", title: nil)]),
            OPDSEntry(title: "Shelf", id: "2", author: nil, summary: nil, updated: nil,
                      links: [OPDSLink(rel: "subsection", href: "shelf", type: "application/atom+xml", title: nil)]),
        ], baseURL: base)
        let content = HomeModel.content(of: feed, catalogID: UUID())
        #expect(content.cards.map(\.title) == ["Book"])
        #expect(content.cards.first?.blurb == "Two words")
        #expect(content.locations == [CollectionLocation(id: "https://example.org/opds/shelf", title: "Shelf")])
    }

    @Test func aCatalogsBookOpensItsPageAndALibraryBookTheReader() {
        let hebrew = HebrewBooksCatalogBook(id: 7, title: "ספר", author: nil, printingPlace: nil, printingYear: nil, topics: "")
        #expect(HomeCardContent(hebrewBook: hebrew).catalogPage == .hebrewBook(hebrew))
        let base = URL(string: "https://example.org/opds/")
        let entry = OPDSEntry(title: "Book", id: "1", author: nil, summary: nil, updated: nil,
                              links: [OPDSLink(rel: "http://opds-spec.org/acquisition", href: "b.epub", type: "application/epub+zip", title: nil)])
        let catalog = UUID()
        #expect(HomeCardContent(opdsBook: HomeOPDSBook(catalogID: catalog, entry: entry, baseURL: base)).catalogPage
            == .opdsBook(OPDSBookItem(entry: entry, baseURL: base), catalogID: catalog))
        let owned = LibraryBookItem(
            fingerprintKey: "epub:a:1", title: "Mine", author: nil, coverImagePath: nil, format: "epub", fileByteCount: 1,
            addedAt: .distantPast, lastOpenedAt: nil, isFavorite: false, totalReadingSeconds: 0,
            averagePagesPerHour: nil, averageWordsPerMinute: nil)
        #expect(HomeCardContent(book: owned).catalogPage == nil)
        #expect(HomeCardContent(book: owned).shelfBook == owned)
    }

    // MARK: The form

    @Test func aNewSectionIsAddedOnlyWithContent() throws {
        try withDefaults { defaults in
            let store = HomePageStore(defaults: defaults)
            let count = try #require(store.page).sections.count
            let editor = HomeSectionEditor(newSectionIn: store, layout: .init(style: .categoryCards))
            #expect(!editor.add())
            #expect(editor.addCards([.picked(.collection(name: "A"), name: "A")]) == 0)
            #expect(editor.addCards([.picked(.pdfs, name: ""), .picked(.collection(name: "A"), name: "A")]) == 1)
            #expect(store.page?.sections.count == count)
            #expect(editor.add())
            #expect(store.page?.sections.last?.binding == .lists([HomeListCard(binding: .collection(name: "A")), HomeListCard(binding: .pdfs)]))
        }
    }

    @Test func aFeedTitlesItsSectionAndAnotherChoiceTakesTheTitleBack() throws {
        try withDefaults { defaults in
            let store = HomePageStore(defaults: defaults)
            let section = try #require(store.page?.sections.first)
            let editor = HomeSectionEditor(section: section, store: store)
            editor.choose(.opdsFeed(connectionID: "c", url: "u"), itemTitle: "New books")
            #expect(store.page?.sections.first?.title == "New books")
            editor.choose(.bookshelf)
            #expect(store.page?.sections.first?.title.isEmpty == true)
            #expect(store.page?.sections.first?.id == section.id)
        }
    }
}
