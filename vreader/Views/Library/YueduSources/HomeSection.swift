// Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. Original-source compatibility slice.
import Foundation

// Unified library 5a: the Explore home's sections. Design
// `Technotes/UnifiedLibrary-2026-10-08-design.md` §13.3–§13.4; Phase 5 plan, decisions 6–11.
//
// The file is read by builds older and newer than this one, so decoding is tolerant: a binding
// or layout this build does not know is kept as it was and written back unchanged. Anything
// else a later build changes — a new field on a section, a new field on a known binding —
// must raise `HomePage.currentSchemaVersion`, because this build drops what it cannot name.

/// How a section is drawn: today's seven custom-page layouts, plus 磚塊 (我的書庫) and a
/// single row. A string, so a layout a later build adds survives this one.
struct HomeSectionLayout: RawRepresentable, Codable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) { self.rawValue = rawValue }
    init(_ kind: CustomExploreComponent.Kind) { rawValue = kind.rawValue }

    /// One tile per place (我的書庫, no longer drawn: see `HomeSectionBinding.myLibrary`).
    static let tiles = Self(rawValue: "tiles")
    /// 橫向單排書架: one row of covers that swipes sideways.
    static let row = Self(rawValue: "row")
    /// 大型閱讀卡片 (5d-3).
    static let readingCard = Self(rawValue: "readingCard")
    /// 精簡閱讀卡片 (5d-3c): a small cover and the title, author, kind and progress on the
    /// cover's colour, as Apple Books' Continue.
    static let compactReadingCard = Self(rawValue: "compactReadingCard")
    /// 多行橫向輪播 (5d-3).
    static let multiRow = Self(rawValue: "multiRow")
    /// 固定封面網格 (5d-3).
    static let coverGrid = Self(rawValue: "coverGrid")
    /// 圖文資訊清單 (5d-3), and the same with ranks: two values, so a rank needed no field of
    /// its own, which would have raised `HomePage.currentSchemaVersion`. Since 2026-10-27 the
    /// ranked one is read as 排行榜 (`HomeLayoutStyle.chart`), and no longer written.
    static let list = Self(rawValue: "list")
    static let rankedList = Self(rawValue: "rankedList")
    /// 精選 (decisions 30 and 37): one book to a page, a large cover beside its title, author,
    /// category and blurb, paged sideways. A build before it draws a row and keeps the value.
    static let featured = Self(rawValue: "featured")
    /// 專題集合 (decisions 30 and 37): a card per list, its name over artwork made of its first
    /// covers. A section of lists only; a build before it keeps the value.
    static let collection = Self(rawValue: "collection")
    /// The layouts after Apple Books' store and home (maintainer, 2026-10-25;
    /// `Technotes/AppleBooksHomeLayouts-2026-10-25.md`). A build before them draws a row, or
    /// 專題集合 for a section of lists, and keeps the value.
    /// 色帶書架: large covers under the header, all on the first cover's colour, as Apple Books
    /// Japan's manga band. From 2026-10-27 the home's 頂部輪播圖, which a build until 2026-11-12
    /// draws at the top of the page; no longer a layout 呈現方式 offers, and drawn as 大型封面書架.
    /// The defaults still write it, so every page's first list of covers is drawn alike.
    static let band = Self(rawValue: "band")
    /// 大型封面書架: about two large covers to a phone, as Apple Books' 新刊&話題作.
    static let largeRow = Self(rawValue: "largeRow")
    /// 一大四小: one large cover and four small ones beside it, a group at a time, as Apple
    /// Books' Special Offers.
    static let heroGrid = Self(rawValue: "heroGrid")
    /// 橫向單排書架 with its ranks under the covers, as Apple Books' charts. Since 2026-10-27
    /// 排行榜 (`HomeLayoutStyle.chart`), written so that a build before it draws its ranking ranked.
    static let rankedRow = Self(rawValue: "rankedRow")
    /// 色帶書架 (maintainer, 2026-10-27, after Apple Books' Audiobooks We Love): the section on its
    /// first cover's colour from edge to edge, its first covers stacked and cut by the band's
    /// foot. Not `band`, the 頂部輪播圖 that was. A build before it draws a row.
    static let colorBand = Self(rawValue: "colorBand")
    /// 分類卡片: a wide card per list, its name beside its covers, as Apple Books' More to Explore.
    static let categoryCards = Self(rawValue: "categoryCards")
    /// 拼貼卡片: a card per list, its covers in a collage over its name, as Apple Books' Top Picks.
    static let collageCards = Self(rawValue: "collageCards")
    /// 大圖卡片 (maintainer, 2026-10-27): a wide card per list, a category card as Apple Books'
    /// More to Explore: its name on a face designed from it, or on the reader's photo; no covers.
    static let bannerCards = Self(rawValue: "bannerCards")
    /// 類型清單 (maintainer, 2026-11-14, after the 類型 at the foot of Apple Books' store): a row per
    /// list down the page, a symbol for the kind of book its name says, its name and a chevron;
    /// no covers. A build before it draws 專題集合 and keeps the value.
    static let genreList = Self(rawValue: "genreList")
    /// 分組書架 (maintainer, 2026-11-14, after Apple Books' Recent Bestsellers by Genre): a shelf
    /// per list down the page, the list's name over a row of its covers. A build before it draws
    /// 專題集合 and keeps the value.
    static let groupedShelves = Self(rawValue: "groupedShelves")
    /// 主打卡片 (maintainer, 2026-11-14, after the carousel at the head of Apple Books' store): a
    /// book a page, its author and title over a wide card of its cover's colour, the cover
    /// standing in it. A build before it draws a row and keeps the value.
    static let heroCards = Self(rawValue: "heroCards")

    /// The custom-page layout this is, if it is one.
    var componentKind: CustomExploreComponent.Kind? { .init(rawValue: rawValue) }

    var isKnown: Bool {
        componentKind != nil || [.tiles, .row, .readingCard, .compactReadingCard, .multiRow, .coverGrid, .list, .rankedList,
                                 .featured, .collection, .band, .largeRow, .heroGrid, .rankedRow, .categoryCards,
                                 .collageCards, .bannerCards, .colorBand, .genreList, .groupedShelves,
                                 .heroCards].contains(self)
    }
}

/// What a section shows (design §13.4).
enum HomeSectionBinding: Hashable, Sendable {
    /// 我的書庫: a tile for every place. Not drawn since unified library 5d-1 (settled
    /// decision 12: the libraries are reached from 範圍); kept so a saved page round-trips
    /// and an older build still shows it.
    case myLibrary
    /// 繼續閱讀, across every source.
    case continueReading
    /// 書架 (feedback #24; maintainer, 2026-10-20): the shelf's books in the 書架 tab's order,
    /// each opening its reader as the tab's cards do. Not 我的書庫, which drew the places. A
    /// build before it reads it as `.unknown` and writes it back as it came.
    case bookshelf
    /// 最新: one row per source that has a 最新 (plan decision 10), except those 聚合設定's
    /// 顯示在最新 turns off (5d-3f, decision 21). Until 5d-3f the section kept its own
    /// `excluded` list; `HomePageStore.legacyLatestExcluded` reads it for the move.
    case latest
    /// Categories of one book source: 加入首頁配置's, and a custom page's block moved in (5d-4).
    case sourceCategories([ExploreCategoryReference])
    case opdsFeed(connectionID: String, url: String)
    /// A list bundled with the app (`PublicLibraryCollection`); sends no request.
    case gutenbergCollection(id: String)
    /// 精選書單: every bundled list, a card each (專題集合, decision 37); sends no request. A
    /// build before it reads it as `.unknown`, keeps it, and draws nothing for it.
    case gutenbergLists
    /// A Gutenberg feed; loads when the home shows (Phase 5 plan, decision 15).
    case gutenbergFeed(url: String)
    /// One of Gutenberg's shelves (`GutenbergShelf`: 熱門, 最新, a language), by id, resolved on
    /// the endpoint this build reads (5d-6a, decision 24); loads when the home shows.
    case gutenbergShelf(id: String)
    case aozoraNew
    case aozoraIndex(kind: String)
    /// 相關: same author and series from the shelf.
    case related
    /// 系列下一本 (5d-6b, decisions 24 and 25): the next numbered book of each series being
    /// read or read to the end, from the shelf and the WebDAV index (`NextInSeries`).
    case nextInSeries
    /// 之前讀過 (maintainer, 2026-11-15, after Apple Books' store): the shelf's books opened before
    /// and no longer in 繼續閱讀 — read to the end, or taken off it — the last opened first. A
    /// build before it reads it as `.unknown` and writes it back as it came.
    case readBefore
    /// 訂閱的最新文章 (5g, decision 26): the newest articles of the RSS subscriptions, as the RSS
    /// tab stores them. Articles, never books: they open the article, not 作品詳情. A build
    /// before 5g reads it as `.unknown` and writes it back as it came.
    case subscriptionArticles
    /// One list of an installed module (Phase 6d). Its parameters are the section's own
    /// `parameters`, by the module's parameter names. A build before it reads it as `.unknown`
    /// and writes it back as it came.
    case module(moduleID: String, entryID: String)
    /// AI 推薦, the official module (AI 推薦 plan 8c): the works the reader's AI service last
    /// suggested (`AIRecommendationProvider`), generated only when the reader asks. A build
    /// before it reads it as `.unknown` and writes it back as it came.
    case aiRecommendations
    /// A section of lists put together in its form (maintainer, 2026-10-27): a card per list,
    /// from any sources, each with its own parameters (`HomeListCard`). A section of one list, or
    /// of one 來源配置's categories, keeps the binding it had (`HomeSection.listCards`). A build
    /// before it reads it as `.unknown` and writes it back as it came.
    case lists([HomeListCard])
    // The host's own sources. A build before them reads each as `.unknown`, draws nothing for it
    // and writes it back as it came, so none needs a newer schema.
    /// The library's PDFs.
    case pdfs
    /// One of the reader's collections, by its name.
    case collection(name: String)
    /// HebrewBooks' catalog, narrowed by the section's own `parameters`.
    case hebrewBooks
    /// A binding a later build wrote, kept exactly as it was read.
    case unknown(PreservedJSON)

    var isKnown: Bool {
        if case .unknown = self { return false }
        return true
    }

    /// 為你推薦 (Discovery Phase 7a), deleted 2026-10-27: the maintainer found it only reordered
    /// the books of the home's own rows. Its saved sections read as `.unknown`, and the home
    /// takes them off (`HomePageStore.removeDeletedForYou`).
    var isDeletedForYou: Bool {
        if case .unknown(.object(let fields)) = self { return fields["type"] == .string("forYou") }
        return false
    }
}

extension HomeSectionBinding: Codable {
    private enum CodingKeys: String, CodingKey {
        case type, categories, connectionID, url, id, kind, moduleID, entryID, cards, name
    }

    private enum Kind: String {
        case myLibrary, continueReading, bookshelf, latest, sourceCategories, opdsFeed
        case gutenbergCollection, gutenbergLists, gutenbergFeed, gutenbergShelf, aozoraNew, aozoraIndex, related, nextInSeries
        case subscriptionArticles, module, aiRecommendations, lists, readBefore
        case hostPDFs, hostCollection, hostHebrewBooks
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        guard let kind = Kind(rawValue: type) else {
            self = .unknown(try PreservedJSON(from: decoder))
            return
        }
        switch kind {
        case .myLibrary: self = .myLibrary
        case .continueReading: self = .continueReading
        case .bookshelf: self = .bookshelf
        case .latest: self = .latest
        case .sourceCategories:
            self = .sourceCategories(try container.decode([ExploreCategoryReference].self, forKey: .categories))
        case .opdsFeed:
            self = .opdsFeed(connectionID: try container.decode(String.self, forKey: .connectionID),
                             url: try container.decode(String.self, forKey: .url))
        case .gutenbergCollection: self = .gutenbergCollection(id: try container.decode(String.self, forKey: .id))
        case .gutenbergLists: self = .gutenbergLists
        case .gutenbergFeed: self = .gutenbergFeed(url: try container.decode(String.self, forKey: .url))
        case .gutenbergShelf: self = .gutenbergShelf(id: try container.decode(String.self, forKey: .id))
        case .aozoraNew: self = .aozoraNew
        case .aozoraIndex: self = .aozoraIndex(kind: try container.decode(String.self, forKey: .kind))
        case .related: self = .related
        case .nextInSeries: self = .nextInSeries
        case .readBefore: self = .readBefore
        case .subscriptionArticles: self = .subscriptionArticles
        case .aiRecommendations: self = .aiRecommendations
        case .module:
            self = .module(moduleID: try container.decode(String.self, forKey: .moduleID),
                           entryID: try container.decode(String.self, forKey: .entryID))
        case .lists: self = .lists(try container.decode([HomeListCard].self, forKey: .cards))
        case .hostPDFs: self = .pdfs
        case .hostCollection: self = .collection(name: try container.decode(String.self, forKey: .name))
        case .hostHebrewBooks: self = .hebrewBooks
        }
    }

    func encode(to encoder: Encoder) throws {
        if case .unknown(let raw) = self {
            try raw.encode(to: encoder)
            return
        }
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .myLibrary:
            try container.encode(Kind.myLibrary.rawValue, forKey: .type)
        case .continueReading:
            try container.encode(Kind.continueReading.rawValue, forKey: .type)
        case .bookshelf:
            try container.encode(Kind.bookshelf.rawValue, forKey: .type)
        case .latest:
            try container.encode(Kind.latest.rawValue, forKey: .type)
        case .sourceCategories(let categories):
            try container.encode(Kind.sourceCategories.rawValue, forKey: .type)
            try container.encode(categories, forKey: .categories)
        case .opdsFeed(let connectionID, let url):
            try container.encode(Kind.opdsFeed.rawValue, forKey: .type)
            try container.encode(connectionID, forKey: .connectionID)
            try container.encode(url, forKey: .url)
        case .gutenbergCollection(let id):
            try container.encode(Kind.gutenbergCollection.rawValue, forKey: .type)
            try container.encode(id, forKey: .id)
        case .gutenbergLists:
            try container.encode(Kind.gutenbergLists.rawValue, forKey: .type)
        case .gutenbergFeed(let url):
            try container.encode(Kind.gutenbergFeed.rawValue, forKey: .type)
            try container.encode(url, forKey: .url)
        case .gutenbergShelf(let id):
            try container.encode(Kind.gutenbergShelf.rawValue, forKey: .type)
            try container.encode(id, forKey: .id)
        case .aozoraNew:
            try container.encode(Kind.aozoraNew.rawValue, forKey: .type)
        case .aozoraIndex(let kind):
            try container.encode(Kind.aozoraIndex.rawValue, forKey: .type)
            try container.encode(kind, forKey: .kind)
        case .related:
            try container.encode(Kind.related.rawValue, forKey: .type)
        case .nextInSeries:
            try container.encode(Kind.nextInSeries.rawValue, forKey: .type)
        case .readBefore:
            try container.encode(Kind.readBefore.rawValue, forKey: .type)
        case .subscriptionArticles:
            try container.encode(Kind.subscriptionArticles.rawValue, forKey: .type)
        case .aiRecommendations:
            try container.encode(Kind.aiRecommendations.rawValue, forKey: .type)
        case .module(let moduleID, let entryID):
            try container.encode(Kind.module.rawValue, forKey: .type)
            try container.encode(moduleID, forKey: .moduleID)
            try container.encode(entryID, forKey: .entryID)
        case .lists(let cards):
            try container.encode(Kind.lists.rawValue, forKey: .type)
            try container.encode(cards, forKey: .cards)
        case .pdfs:
            try container.encode(Kind.hostPDFs.rawValue, forKey: .type)
        case .collection(let name):
            try container.encode(Kind.hostCollection.rawValue, forKey: .type)
            try container.encode(name, forKey: .name)
        case .hebrewBooks:
            try container.encode(Kind.hostHebrewBooks.rawValue, forKey: .type)
        case .unknown:
            break
        }
    }
}

/// One section of the home.
struct HomeSection: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var layout: HomeSectionLayout
    /// The title over the section; empty reads the binding's own.
    var title: String
    /// The line under the title (maintainer, 2026-10-25, after Apple Books' shelves); empty
    /// reads the binding's own, which most bindings do not have. Since schema 3.
    var subtitle: String
    var binding: HomeSectionBinding
    /// A hidden section keeps its place and settings (編輯首頁).
    var isEnabled: Bool
    /// The section's own parameter values, keyed by `SectionParameter.key` (design §13.4).
    /// Never written into a source's shared variables.
    var parameters: [String: String]

    init(id: UUID = UUID(), layout: HomeSectionLayout, title: String = "", subtitle: String = "",
         binding: HomeSectionBinding, isEnabled: Bool = true, parameters: [String: String] = [:]) {
        self.id = id
        self.layout = layout
        self.title = title
        self.subtitle = subtitle
        self.binding = binding
        self.isEnabled = isEnabled
        self.parameters = parameters
    }

    private enum CodingKeys: String, CodingKey {
        case id, layout, title, subtitle, binding, isEnabled, parameters
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        layout = try container.decode(HomeSectionLayout.self, forKey: .layout)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        subtitle = try container.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        binding = try container.decode(HomeSectionBinding.self, forKey: .binding)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        parameters = try container.decodeIfPresent([String: String].self, forKey: .parameters) ?? [:]
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(layout, forKey: .layout)
        try container.encode(title, forKey: .title)
        // Only one the reader wrote: a section without one is written as before schema 3.
        if !subtitle.isEmpty { try container.encode(subtitle, forKey: .subtitle) }
        try container.encode(binding, forKey: .binding)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(parameters, forKey: .parameters)
    }
}

/// One 首頁配置's sections, in the reader's order. Before 5d-4 this was the whole file; the
/// file is `HomeConfigurations` now, which keeps 預設's sections under the same key.
struct HomePage: Codable, Hashable, Sendable {
    /// `explore_home.json`'s version: 2 since 5d-4's 首頁配置, 3 since a section's `subtitle`
    /// (maintainer, 2026-10-25, knowing a build before it then shows the home without writing).
    /// A build before them reads a newer file as a newer build's: 預設's sections, without writing.
    static let currentSchemaVersion = 3

    var schemaVersion: Int
    var sections: [HomeSection]

    init(sections: [HomeSection]) {
        schemaVersion = Self.currentSchemaVersion
        self.sections = sections
    }
}

/// Any JSON value, kept so a binding this build does not know is written back as it came.
/// Numbers are kept as the decoder gives them: whole numbers as `Int64`, others as `Double`.
indirect enum PreservedJSON: Codable, Hashable, Sendable {
    case null
    case bool(Bool)
    case integer(Int64)
    case number(Double)
    case string(String)
    case array([PreservedJSON])
    case object([String: PreservedJSON])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int64.self) {
            self = .integer(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([PreservedJSON].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: PreservedJSON].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .integer(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}
