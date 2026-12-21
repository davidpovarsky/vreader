// Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. Original-source compatibility slice.
import Foundation

// Every source in every layout of lists (maintainer, 2026-10-27: 「所有欄目，都是提供給所有的來源
// 選擇的不管是不是官方模組」). 專題集合, 分類卡片, 拼貼卡片 and 大圖卡片 draw a card per list, and a
// list is whatever a section of books shows: a module's list, a 來源配置's category, a library's
// feed, 古騰堡's shelves and lists, 青空文庫's, App 資料's.
// - A section's cards (`HomeSection.listCards`): a `.lists` section's own, as the reader put them
//   together in its form, from any sources, each with its own parameters (趨勢's 地區); a 來源配置's
//   categories a card each, as 分類卡片 drew them since 2026-10-26; any other binding one card of
//   itself, so 呈現方式 offers the layouts of lists to every section without changing what it stores.
// - Each card is a row of its own (`HomeModel.Row.card`), loaded as a section of its binding is,
//   by the provider that serves it and under its policy: a 來源配置's categories one at a time,
//   古騰堡's with the home. 最新 is a card per library, as it is a row per library. A row that gives
//   lists itself gives a card each: 精選書單's bundled lists, the 書架's groups.
// - A card's covers are its list's first books and its name the list's own. It opens what the
//   list's 查看全部 opens, or, for a list with no page of its own (繼續閱讀, a 書架 group…),
//   the books it drew (`HomeListRoute`).
// - The section shows once every card has loaded, as 分類卡片 did: a card that failed or holds
//   nothing is left out (the model logs it), and the section fails only when every card did.
// - A build before `.lists` reads it as `.unknown`, keeps it and draws nothing for it. A section of
//   one list, or of one 來源配置's categories, is written as before (`HomeSection.settingCards`).

/// One card of a section of lists: the list it shows, with its own parameter values.
struct HomeListCard: Codable, Hashable, Sendable {
    var binding: HomeSectionBinding
    /// The list's parameters by name, as a section's (`HomeSection.parameters`): a module list's
    /// values, a 來源配置 category's filters.
    var parameters: [String: String]
    /// The list's name for a binding that cannot name itself (a feed), from 選擇內容來源; empty
    /// follows the list.
    var title: String

    init(binding: HomeSectionBinding, parameters: [String: String] = [:], title: String = "") {
        self.binding = binding
        self.parameters = parameters
        self.title = title
    }

    private enum CodingKeys: String, CodingKey {
        case binding, parameters, title
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        binding = try container.decode(HomeSectionBinding.self, forKey: .binding)
        parameters = try container.decodeIfPresent([String: String].self, forKey: .parameters) ?? [:]
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(binding, forKey: .binding)
        if !parameters.isEmpty { try container.encode(parameters, forKey: .parameters) }
        if !title.isEmpty { try container.encode(title, forKey: .title) }
    }

    /// A list as a card: one that cannot name itself (a feed) keeps the name it was picked by.
    static func picked(_ binding: HomeSectionBinding, parameters: [String: String] = [:], name: String) -> HomeListCard {
        HomeListCard(binding: binding, parameters: parameters, title: binding.namesItsList ? "" : name)
    }

    /// The same list under the same values, whatever either card is named.
    func showsSameList(as other: HomeListCard) -> Bool {
        binding == other.binding && parameters == other.parameters
    }

    /// Whether this build can load it: a list it knows, not a section of lists inside another.
    var isDrawable: Bool {
        switch binding {
        case .lists, .myLibrary, .unknown: false
        default: true
        }
    }
}

extension HomeSectionBinding {
    /// Whether its list has a name of its own: a feed has none but the one it was picked by. A
    /// module's list is named by its module (`ModuleProvider.rowName`), in the app's language.
    var namesItsList: Bool {
        switch self {
        case .opdsFeed, .gutenbergFeed, .lists, .myLibrary, .unknown: false
        default: true
        }
    }

    /// 精選書單, or a section of nothing but its lists: what 精選書單 is written as once one of
    /// its cards is named, moved or taken off, so its header stays what it was.
    var showsBundledLists: Bool {
        switch self {
        case .gutenbergLists: return true
        case .lists(let cards):
            return !cards.isEmpty && cards.allSatisfy {
                if case .gutenbergCollection = $0.binding { true } else { false }
            }
        default: return false
        }
    }

    /// What only a layout of lists can draw: 精選書單, the bundled lists, and a section of lists.
    var drawsOnlyLists: Bool {
        switch self {
        case .gutenbergLists, .lists: true
        default: false
        }
    }
}

extension HomeSection {
    /// The most cards a section keeps: the section shows once they all have loaded.
    static let listCardLimit = 8

    /// Drawn as lists, a card each.
    var drawsLists: Bool { layout.style.drawsLists }

    /// A chart of one ranking: its column has no header of its own (`HomeChartColumns`), so the
    /// section's header names the ranking.
    var headerNamesItsList: Bool { layout.style == .chart && listCards.count == 1 }

    /// The name of an untitled section of lists put together from several: its layout's own, as
    /// Apple Books names the sections it lays out so. Nil in a layout of books.
    var layoutTitle: String? {
        switch layout.style {
        case .collageCards: homeText("Top Picks")
        case .collection, .categoryCards, .bannerCards: homeText("More to Explore")
        case .chart: homeText("Top Charts")
        case .genreList: homeText("Genres")
        case .groupedShelves: homeText("Browse by Category")
        default: nil
        }
    }

    /// The cards the section draws in a layout of lists, at most `listCardLimit`; none in a
    /// layout of books.
    var listCards: [HomeListCard] {
        guard drawsLists else { return [] }
        switch binding {
        case .lists(let cards):
            return Array(cards.filter(\.isDrawable).prefix(Self.listCardLimit))
        case .myLibrary, .unknown:
            return []
        default:
            // A feed is named by the section, which the content picker titled after it.
            return [HomeListCard.picked(binding, parameters: parameters, name: title)]
        }
    }

    /// Whether the section, in a layout of lists, draws exactly `cards`.
    private func draws(_ cards: [HomeListCard]) -> Bool {
        var asLists = self
        asLists.layout = .bannerCards
        return asLists.listCards == Array(cards.filter(\.isDrawable).prefix(Self.listCardLimit))
    }

    /// The section with `cards`, written in the oldest form that says them: one card as its own
    /// binding and parameters. Every card is kept, those this build cannot draw too.
    func settingCards(_ cards: [HomeListCard]) -> HomeSection {
        var section = self
        if cards.count == 1, let card = cards.first, card.isDrawable {
            section.binding = card.binding
            section.parameters = card.parameters
            if section.draws(cards) { return section }
            section = self
        }
        section.binding = .lists(cards)
        section.parameters = [:]
        return section
    }
}
