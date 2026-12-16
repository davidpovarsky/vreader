import SwiftUI

// Bridges existing book identities and cover pipeline; no second book store.
struct HomeCardContent: Identifiable {
    enum Cover { case shelf(LibraryBookItem), placeholder }
    struct Key: Hashable {
        struct Instance: Hashable { enum Kind: String { case library }; let type = Kind.library }
        let instance = Instance()
        let item: String
    }
    let id: Key
    let title: String
    let author: String
    let cover: Cover
    let progress: Double?
    let detail: String?
    let series: String? = nil
    let category: String? = nil
    let blurb: String? = nil
    var shelfBook: LibraryBookItem? {
        if case .shelf(let book) = cover { return book }; return nil
    }
    var accessibilityLabel: String { [title, author].filter { !$0.isEmpty }.joined(separator: ", ") }
    var accessibilityValue: String { detail ?? "" }
    var featuredAccessibilityValue: String { accessibilityValue }
    var kindAndDetail: String { [shelfBook?.format.uppercased(), detail].compactMap { $0 }.joined(separator: " · ") }
    var seriesAndDetail: String? { detail }
    init(book: LibraryBookItem) {
        id = Key(item: book.fingerprintKey)
        title = book.title; author = book.author ?? ""; cover = .shelf(book)
        let read = book.progressFraction ?? 0
        progress = read.isFinite && read > 0 && read < 0.99 ? read : nil
        detail = read.isFinite && read > 0 ? min(1, max(0, read)).formatted(.percent.precision(.fractionLength(0))) : nil
    }
    private init(placeholder: Int) {
        id = Key(item: "preview-\(placeholder)"); title = "Book title"; author = "Author"
        cover = .placeholder; progress = nil; detail = nil
    }
    static func placeholder(_ index: Int) -> Self { .init(placeholder: index) }
}
struct HomeCoverArtwork: View {
    let cover: HomeCardContent.Cover
    let title: String
    let author: String
    let size: CGSize
    var body: some View {
        switch cover {
        case .shelf(let book):
            BookCoverArtView(image: CustomCoverStore.loadCover(for: book.fingerprintKey),
                             fingerprintKey: book.fingerprintKey, title: book.title, author: book.author,
                             previewSource: book.isReadable ? .local(format: book.format) : nil)
        case .placeholder: DSColor.neutralControlFill
        }
    }
}
extension HomeSection {
    var drawsLists: Bool { layout.style.drawsLists }
    func editorTitle() -> String {
        if !title.isEmpty { return title }
        switch binding {
        case .continueReading: return String(localized: "Continue Reading")
        case .latest: return String(localized: "Recently Added")
        case .bookshelf: return String(localized: "All Books")
        default: return String(localized: "Library")
        }
    }
}
struct HomeSectionGroup {
    let section: HomeSection
    let cards: [HomeCardContent]
    var collections: [CollectionSummary] = []
    var isSettledEmpty: Bool { !section.isEnabled || (section.layout.style.drawsLists ? collections.isEmpty : cards.isEmpty) }
    var drawsColorBand: Bool { section.layout.style == .colorBand }
}
// Stores only the home layout, not books or catalog credentials.
@MainActor final class HomePageStore: ObservableObject {
    static let shared = HomePageStore()
    private let defaults: UserDefaults
    private let key = "vreader.yuedu.home.sections.v1"
    @Published private(set) var page: HomePage?
    @Published private(set) var canEdit = true
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key) {
            if let decoded = try? JSONDecoder().decode(HomePage.self, from: data) {
                page = decoded
                canEdit = decoded.schemaVersion <= HomePage.currentSchemaVersion
            } else {
                canEdit = false
                page = Self.initialPage
            }
        } else { page = Self.initialPage }
    }
    static var initialPage: HomePage {
        HomePage(sections: [
            HomeSection(id: UUID(uuidString: "A11B0000-0000-4000-8000-000000000001")!, layout: HomeSectionLayout(style: .compactReadingCard), binding: .continueReading),
            HomeSection(id: UUID(uuidString: "A11B0000-0000-4000-8000-000000000002")!, layout: HomeSectionLayout(style: .row), binding: .latest)
        ])
    }
    func edit(_ apply: (inout HomePage) -> Void) {
        guard canEdit, var next = page else { return }
        apply(&next)
        _ = persist(next)
    }

    func moveEditableSection(_ id: UUID, onto targetID: UUID) -> Bool {
        guard canEdit, var next = page, next.moveEditable(id, onto: targetID) else { return false }
        return persist(next)
    }

    private func persist(_ next: HomePage) -> Bool {
        guard let data = try? JSONEncoder().encode(next) else { return false }
        defaults.set(data, forKey: key)
        page = next
        return true
    }
}


// The original seven list layouts receive the existing local collections.
struct WorkSummary {
    let title: String
    let authors: [String]
    let cover: HomeCardContent.Cover
}
struct CollectionSummary: Identifiable {
    let id: String
    let title: String
    let cards: [HomeCardContent]
    let bookCount: Int
    let sourceName: String?
    var blurb: String? { nil }
    var books: [WorkSummary] { cards.map { WorkSummary(title: $0.title, authors: [$0.author].filter { !$0.isEmpty }, cover: $0.cover) } }
    var artworkBooks: [WorkSummary] { Array(books.prefix(3)) }
    var homeIdentifier: String { "home.collection.local.\(id)" }
}
struct HomeRowContent {
    var cards: [HomeCardContent] = []
    var articles: [SubscriptionArticle] = []
}
// An adapter for article metadata; no persistence or feed service is created here.
struct SubscriptionArticle: Identifiable {
    let id: String
    let title: String
    let feedName: String
    let date: Date
    let isRead: Bool
    let imageURL: URL?
}
struct HomeLayoutSample {
    let liveCards: [HomeCardContent]
    let liveCollections: [CollectionSummary]
    func cards(for style: HomeLayoutStyle) -> [HomeCardContent] { Array(liveCards.prefix(10)) }
    func collections(for style: HomeLayoutStyle) -> [CollectionSummary] { liveCollections }
    var listContents: [String: HomeRowContent] {
        Dictionary(uniqueKeysWithValues: liveCollections.map { ($0.id, HomeRowContent(cards: $0.cards)) })
    }
}
