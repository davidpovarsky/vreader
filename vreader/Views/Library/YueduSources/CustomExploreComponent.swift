// Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. Original-source compatibility slice.
import Foundation

// Unified library 5d-4: the custom pages, read once to become 首頁配置 (Phase 5 plan,
// decisions 12 and 22). Nothing writes `custom_explore_pages.json` any more; the file stays
// where it is, for a build older than 5d-4. A page such a build adds afterwards does not
// move in.

/// One block of a custom explore page: a layout, the category it shows — several, for
/// 多分類排行榜 — and the title over it.
struct CustomExploreComponent: Codable, Hashable, Identifiable, Sendable {
    /// The layouts a block could take. `HomeSection.migrating` maps each onto the home's.
    enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        /// 推薦卡片: a row of covers, each with its title and intro.
        case featuredCards
        /// 排行榜: the top five as a list, 顯示全部 for the top ten.
        case ranking
        /// 宮格: two rows of five covers.
        case grid
        /// 左右滑動: covers alone, in a row that swipes sideways.
        case carousel
        /// 網絡排行榜: one ranking in columns of four, paged sideways.
        case pagedRanking
        /// 多分類排行榜: rankings of one source behind tabs, each paged sideways.
        case multiCategoryRanking
        /// 錯位瀑布流: cards in staggered columns that kept loading as the page scrolled.
        case waterfall

        var id: String { rawValue }

        /// The fewest categories the block takes.
        var minimumCategoryCount: Int { self == .multiCategoryRanking ? 2 : 1 }

        var takesSeveralCategories: Bool { self == .multiCategoryRanking }
    }

    var id: UUID
    var kind: Kind
    /// The title over the block; empty read the category's own.
    var title: String
    /// The categories the block shows, all from one source.
    var categories: [ExploreCategoryReference]

    init(id: UUID = UUID(), kind: Kind, title: String = "", categories: [ExploreCategoryReference]) {
        self.id = id
        self.kind = kind
        self.title = title
        self.categories = categories
    }

    /// Enough categories for its kind, all of one source.
    var isComplete: Bool {
        categories.count >= kind.minimumCategoryCount
            && Set(categories.map(\.sourceURL)).count == 1
    }
}

