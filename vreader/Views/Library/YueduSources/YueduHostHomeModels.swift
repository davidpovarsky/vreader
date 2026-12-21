// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// The host's side of Yuedu-reader cba03375's home: the values its cards, rows and lists draw,
// made from the library, HebrewBooks, a saved OPDS feed or the article store. No second book
// store: a card holds what its source gave.
import NookKit
import SwiftUI

// MARK: - The library, as the home reads it

struct HomeLibrary {
    struct Collection: Equatable {
        let name: String
        let bookCount: Int
    }

    var books: [LibraryBookItem] = []
    var collections: [Collection] = []

    /// The books of a section of the library, in its order; nil for a binding of another source.
    func books(for binding: HomeSectionBinding) -> [LibraryBookItem]? {
        switch binding {
        case .continueReading:
            return books
                .filter { ($0.lastOpenedAt != nil || $0.lastReadAt != nil) && $0.readingProgressState != .finished }
                .sorted { ($0.lastReadAt ?? $0.lastOpenedAt ?? .distantPast) > ($1.lastReadAt ?? $1.lastOpenedAt ?? .distantPast) }
        // Upstream's "read before": here the books read to the end, the last read first.
        case .readBefore:
            return books
                .filter { $0.readingProgressState == .finished }
                .sorted { ($0.lastReadAt ?? $0.lastOpenedAt ?? .distantPast) > ($1.lastReadAt ?? $1.lastOpenedAt ?? .distantPast) }
        case .latest: return books.sorted { $0.addedAt > $1.addedAt }
        case .bookshelf: return books
        case .pdfs: return books.filter { $0.format.lowercased() == "pdf" }
        case .collection(let name): return books.filter { $0.collectionNames.contains(name) }
        default: return nil
        }
    }
}

extension EnvironmentValues {
    /// Grows when the reader sets or removes a cover, so the cards read it again.
    @Entry var homeCoverVersion = 0
}

// MARK: - A card

/// A book of a saved OPDS feed.
struct HomeOPDSBook {
    let catalogID: UUID
    let entry: OPDSEntry
    let baseURL: URL?
}

struct HomeCardContent: Identifiable {
    enum Cover {
        case shelf(LibraryBookItem)
        case hebrewBooks(HebrewBooksCatalogBook)
        case opds(HomeOPDSBook)
        case article(URL?)
        case placeholder
    }
    struct Key: Hashable {
        struct Instance: Hashable {
            enum Kind: String { case library, hebrewBooks, opds }
            let type: Kind
        }
        let instance: Instance
        let item: String

        init(_ type: Instance.Kind, item: String) {
            instance = Instance(type: type)
            self.item = item
        }
    }
    let id: Key
    let title: String
    let author: String
    let cover: Cover
    var progress: Double?
    var detail: String?
    let series: String? = nil
    let category: String? = nil
    var blurb: String?
    /// The file it opens as, for a book that is not in the library.
    private var kind: String?

    var shelfBook: LibraryBookItem? {
        if case .shelf(let book) = cover { return book }
        return nil
    }
    var accessibilityLabel: String { [title, author].filter { !$0.isEmpty }.joined(separator: ", ") }
    var accessibilityValue: String { detail ?? "" }
    var featuredAccessibilityValue: String { accessibilityValue }
    var kindAndDetail: String { [shelfBook?.format.uppercased() ?? kind, detail].compactMap { $0 }.joined(separator: " · ") }
    var seriesAndDetail: String? { detail }

    init(book: LibraryBookItem) {
        id = Key(.library, item: book.fingerprintKey)
        title = book.title
        author = book.author ?? ""
        cover = .shelf(book)
        let read = book.progressFraction ?? 0
        progress = read.isFinite && read > 0 && read < 0.99 ? read : nil
        detail = read.isFinite && read > 0 ? min(1, max(0, read)).formatted(.percent.precision(.fractionLength(0))) : nil
    }

    init(hebrewBook book: HebrewBooksCatalogBook) {
        id = Key(.hebrewBooks, item: String(book.id))
        title = book.title
        author = book.author ?? ""
        cover = .hebrewBooks(book)
        detail = book.metadataLine
        kind = "PDF"
    }

    @MainActor init(opdsBook book: HomeOPDSBook) {
        id = Key(.opds, item: "\(book.catalogID.uuidString)/\(book.entry.id)")
        title = book.entry.title
        author = book.entry.author ?? ""
        cover = .opds(book)
        kind = HomeCatalogBrowserView.preferredAcquisitionLink(for: book.entry)?.formatLabel
        // A feed's summary may be HTML; the card has room for its words alone.
        let words = book.entry.summary?.replacing(/<[^>]+>/, with: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        blurb = words.flatMap { $0.isEmpty ? nil : $0 }
    }

    private init(placeholder: Int) {
        id = Key(.library, item: "preview-\(placeholder)")
        title = "Book title"
        author = "Author"
        cover = .placeholder
    }
    static func placeholder(_ index: Int) -> Self { .init(placeholder: index) }
}

struct HomeCoverArtwork: View {
    let cover: HomeCardContent.Cover
    let title: String
    let author: String
    let size: CGSize
    @Environment(\.homeCoverVersion) private var coverVersion

    var body: some View {
        switch cover {
        case .shelf(let book):
            // Read again when `coverVersion` changes.
            let _ = coverVersion
            BookCoverArtView(image: CustomCoverStore.loadCover(for: book.fingerprintKey),
                             fingerprintKey: book.fingerprintKey, title: book.title, author: book.author,
                             previewSource: book.isReadable ? .local(format: book.format) : nil)
        case .hebrewBooks(let book):
            BookCoverArtView(image: nil, fingerprintKey: book.stableCoverKey, title: book.title, author: book.author,
                             previewSource: .hebrewBooks(bookID: book.id))
        case .opds(let book):
            HomeRemoteCover(url: book.entry.coverURL(against: book.baseURL), key: book.entry.id, title: title, author: author)
        case .article(let url):
            HomeRemoteCover(url: url, key: title, title: title, author: author)
        case .placeholder: DSColor.neutralControlFill
        }
    }
}

/// A cover from the web in the library's own jacket, so its colour reaches the cards tinted by it.
private struct HomeRemoteCover: View {
    let url: URL?
    let key: String
    let title: String
    let author: String
    @State private var image: UIImage?

    var body: some View {
        BookCoverArtView(image: image, fingerprintKey: key, title: title, author: author.isEmpty ? nil : author)
            .task(id: url) {
                image = nil
                guard let url, ["http", "https"].contains(url.scheme?.lowercased()),
                      let (data, _) = try? await URLSession.shared.data(from: url), !Task.isCancelled else { return }
                // Large enough for the widest card; the feed's file can be a full scan.
                image = await UIImage(data: data)?.byPreparingThumbnail(ofSize: CGSize(width: 480, height: 720)) ?? UIImage(data: data)
            }
    }
}

// MARK: - A section

/// How far a section has loaded, as upstream's `HomeModel.Row.State`.
enum HomeRowState: Equatable {
    case idle, loading, loaded
    case failed(String)
}

/// A section as the home draws it: how far it has loaded, and what it shows.
struct HomeSectionGroup {
    let section: HomeSection
    var state = HomeRowState.loaded
    var content = HomeRowContent()

    var id: String { section.id.uuidString }
    var title: String { section.editorTitle() }
    var subtitle: String? { section.displaySubtitle }
    /// Off, or loaded with nothing in it: it takes no room on the home.
    var isSettledEmpty: Bool { !section.isEnabled || (state == .loaded && content.isEmpty) }
    var drawsColorBand: Bool { section.layout.style == .colorBand }
    /// A layout of lists while it loads: its cards' names over blank covers.
    var loadingCards: [CollectionSummary] {
        section.listCards.enumerated().map { index, card in
            CollectionSummary(id: "loading-\(index)", title: card.name, cards: (0..<3).map(HomeCardContent.placeholder))
        }
    }
}

/// What a section shows once loaded.
struct HomeRowContent {
    var cards: [HomeCardContent] = []
    /// Feeds inside an OPDS feed, as chips.
    var locations: [CollectionLocation] = []
    var articles: [SubscriptionArticle] = []
    var collections: [CollectionSummary] = []
    /// Each list's own books or articles, by the list's id.
    var lists: [String: HomeRowContent] = [:]

    var isEmpty: Bool { cards.isEmpty && locations.isEmpty && articles.isEmpty && collections.isEmpty }
}

/// A place inside a source: a feed an OPDS feed links to.
struct CollectionLocation: Hashable {
    /// Its address.
    let id: String
    let title: String
}

struct WorkSummary {
    let title: String
    let authors: [String]
    let cover: HomeCardContent.Cover
}

/// A list, a card of its own in the layouts of lists.
struct CollectionSummary: Identifiable {
    let id: String
    let title: String
    var cards: [HomeCardContent] = []
    var articles: [SubscriptionArticle] = []
    /// How many books it holds; nil when its source does not say.
    var bookCount: Int?
    var sourceName: String?
    var blurb: String?
    /// What a tap opens.
    var opening: HomeSectionBinding = .bookshelf
    var parameters: [String: String] = [:]
    /// Its card's place among `HomeSection.listCards`: a card of All Books gives several lists.
    var cardIndex = 0
    var photoID: HomeListCardPhotoID?

    var books: [WorkSummary] {
        cards.isEmpty
            ? articles.map { WorkSummary(title: $0.title, authors: [$0.feedName].filter { !$0.isEmpty }, cover: .article($0.imageURL)) }
            : cards.map { WorkSummary(title: $0.title, authors: [$0.author].filter { !$0.isEmpty }, cover: $0.cover) }
    }
    var artworkBooks: [WorkSummary] { Array(books.prefix(3)) }
    var homeIdentifier: String { "home.collection.local.\(id)" }
}

/// An article of the shared store, as the home's cards draw it.
struct SubscriptionArticle: Identifiable {
    let id: String
    let title: String
    let feedName: String
    let date: Date
    let isRead: Bool
    let imageURL: URL?
}

extension SubscriptionArticle {
    /// The newest articles the subscriptions hold, whatever list the Articles page last showed.
    @MainActor
    static func newest(_ limit: Int, in store: ReaderStore = .shared) -> [SubscriptionArticle] {
        store.widgetArticles.sorted { $0.publishedAt > $1.publishedAt }.prefix(limit).map { article in
            SubscriptionArticle(id: article.id, title: article.title,
                                feedName: store.feed(for: article.feedID)?.displayTitle ?? "",
                                date: article.publishedAt, isRead: article.isRead, imageURL: image(of: article))
        }
    }

    /// The first picture in what the feed sent. Only one found is kept: an article's body can
    /// arrive after its title.
    @MainActor private static var images: [String: URL] = [:]
    @MainActor
    private static func image(of article: Article) -> URL? {
        if let known = images[article.id] { return known }
        guard let html = article.contentHTML,
              let match = html.firstMatch(of: /<img[^>]+?src\s*=\s*["']([^"']+)["']/.ignoresCase()) else { return nil }
        let source = String(match.1).replacing("&amp;", with: "&")
        guard let url = URL(string: source, relativeTo: article.url)?.absoluteURL,
              ["http", "https"].contains(url.scheme?.lowercased()) else { return nil }
        images[article.id] = url
        return url
    }
}

/// The books the layouts' previews are drawn with: the reader's own. Upstream ships fifty covers
/// for them, which the app does not carry; with no book, blank ones are drawn.
struct HomeLayoutSample {
    var liveCards: [HomeCardContent] = []
    var liveCollections: [CollectionSummary] = []

    init(library: HomeLibrary) {
        liveCards = library.books.prefix(10).map(HomeCardContent.init(book:))
        liveCollections = library.collections.prefix(4).map { collection in
            CollectionSummary(id: collection.name, title: collection.name,
                              cards: (library.books(for: .collection(name: collection.name)) ?? []).prefix(10).map(HomeCardContent.init(book:)),
                              bookCount: collection.bookCount)
        }.filter { !$0.cards.isEmpty }
        if liveCollections.isEmpty, !liveCards.isEmpty {
            liveCollections = [CollectionSummary(id: "sample", title: homeText("All Books"), cards: liveCards,
                                                 bookCount: library.books.count)]
        }
    }

    func cards(for style: HomeLayoutStyle) -> [HomeCardContent] { liveCards }
    func collections(for style: HomeLayoutStyle) -> [CollectionSummary] { liveCollections }
    var listContents: [String: HomeRowContent] {
        Dictionary(liveCollections.map { ($0.id, HomeRowContent(cards: $0.cards)) }, uniquingKeysWith: { first, _ in first })
    }
}
