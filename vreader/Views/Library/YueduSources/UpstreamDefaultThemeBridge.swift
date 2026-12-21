// Derived from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
import SwiftUI
import UIKit
// Compatibility bridge for the original default opaque card branch. Custom Yuedu
// artwork/frosted-glass theme settings are not implemented by this probe.
enum DSColor {
    static var textPrimary: Color { Color(uiColor: .label) }
    static var textSecondary: Color { Color(uiColor: .secondaryLabel) }
    static var textTertiary: Color { Color(uiColor: .tertiaryLabel) }
    // DSColor classic (no theme) fallbacks from DesignTokens.swift at the pinned revision.
    static var background: Color { Color(uiColor: .systemBackground) }
    static var groupedBackground: Color { Color(uiColor: .systemGroupedBackground) }
    static var separator: Color { Color(uiColor: .separator) }
    static let destructive = Color.red
    static var surface: Color { Color(uiColor: .secondarySystemGroupedBackground) }
    static let neutralControlFill = Color(uiColor: .systemGray5)
    static let accentLight = Color.accentColor.opacity(0.08)
    static let shadow = Color.black.opacity(0.05)
}
enum DSFont {
    static var headline: Font { .headline }
    static var subheadline: Font { .subheadline }
    static var title3: Font { .title3 }
    static var caption: Font { .caption }
    static func fixed(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        .system(size: size, weight: weight, design: design)
    }
}
extension View {
    func interfaceCardSurface<SurfaceShape: Shape>(in shape: SurfaceShape, fill: Color = DSColor.surface) -> some View {
        background(fill, in: shape)
    }
}
enum ExploreSettings {
    static let showsGridKey = "vreader.yuedu.sources.showsGrid"
    static let gridColumnCountKey = "vreader.yuedu.sources.gridColumnCount"
}
func yueduSourceLocalized(_ key: String) -> String {
    switch key {
    case "格狀": return String(localized: "Grid", table: "YueduSources")
    case "每列欄數": return String(localized: "Columns", table: "YueduSources")
    case "大型閱讀卡片": return String(localized: "Large reading cards", table: "YueduSources")
    case "精簡閱讀卡片": return String(localized: "Compact reading cards", table: "YueduSources")
    case "橫向單排書架": return String(localized: "Horizontal shelf", table: "YueduSources")
    case "多行橫向輪播": return String(localized: "Multi-row shelf", table: "YueduSources")
    case "固定封面網格": return String(localized: "Cover grid", table: "YueduSources")
    case "圖文資訊清單": return String(localized: "Detailed list", table: "YueduSources")
    case "精選": return String(localized: "Featured", table: "YueduSources")
    case "大型封面書架": return String(localized: "Large covers", table: "YueduSources")
    case "色帶書架": return String(localized: "Color band", table: "YueduSources")
    case "一大四小": return String(localized: "One large, four small", table: "YueduSources")
    case "主打卡片": return String(localized: "Hero cards", table: "YueduSources")
    case "專題集合": return String(localized: "Collections", table: "YueduSources")
    case "分類卡片": return String(localized: "Category cards", table: "YueduSources")
    case "拼貼卡片": return String(localized: "Collage cards", table: "YueduSources")
    case "大圖卡片": return String(localized: "Banner cards", table: "YueduSources")
    case "排行榜": return String(localized: "Charts", table: "YueduSources")
    case "分組書架": return String(localized: "Grouped shelves", table: "YueduSources")
    case "類型清單": return String(localized: "Genres", table: "YueduSources")
    case "狀態：顯示": return String(localized: "Visible", table: "YueduSources")
    case "已隱藏": return String(localized: "Hidden", table: "YueduSources")
    case "設定": return String(localized: "Settings", table: "YueduSources")
    case "上移": return String(localized: "Move up", table: "YueduSources")
    case "下移": return String(localized: "Move down", table: "YueduSources")
    case "刪除「%@」？": return String(localized: "Delete “%@”?", table: "YueduSources")
    case "刪除": return String(localized: "Delete", table: "YueduSources")
    case "取消": return String(localized: "Cancel", table: "YueduSources")
    case "查看作品": return String(localized: "Open book", table: "YueduSources")
    case "從繼續閱讀移除": return String(localized: "Remove from Continue Reading", table: "YueduSources")
    case "標記為已讀完": return String(localized: "Mark as finished", table: "YueduSources")
    case "更多": return String(localized: "More", table: "YueduSources")
    case "加入清單": return String(localized: "Add list", table: "YueduSources")
    case "查看全部": return String(localized: "See all", table: "YueduSources")
    case "未讀": return String(localized: "Unread", table: "YueduSources")
    case "呈現方式": return String(localized: "Layout", table: "YueduSources")
    default: return key
    }
}
enum DSSpacing {
    /// Compact ambient reader information.
    static let readerBarComponentGap: CGFloat = 2
    /// 2pt — between the stacked text lines of a dense row (a ranking's title, author
    /// and intro beside a cover)
    static let xxs: CGFloat = 2
    /// 4pt — extra-small (between compact elements)
    static let xs: CGFloat = 4
    /// 8pt — small (within elements)
    static let sm: CGFloat = 8
    /// 12pt — medium (between elements)
    static let md: CGFloat = 12
    /// 16pt — large (between groups / blocks)
    static let lg: CGFloat = 16
    /// 24pt — extra-large (page padding)
    static let xl: CGFloat = 24
    /// 32pt — maximum (region separation)
    static let xxl: CGFloat = 32
}


enum DSRadius {
    /// Small radius (labels, small buttons)
    static let sm: CGFloat = 6
    /// Medium radius (buttons, input fields)
    static let md: CGFloat = 8
    /// Large radius (cards, dialogs)
    static let lg: CGFloat = 12
    /// Extra-large radius (image containers)
    static let xl: CGFloat = 16
    /// A public-library carousel card's top corners, fitted to Apple Books' store card.
    static let carouselCard: CGFloat = 35
    /// Extra-extra-large radius (large preview tiles, prominent panel buttons)
    static let xxl: CGFloat = 20
    /// A cover in the 搜索 page's lists: nearly square, as Apple Books' search draws them.
    static let searchListCover: CGFloat = 2
    /// The grey tag after a title (有聲書).
    static let titleTag: CGFloat = 3
}


enum DSLayout {
    static let minimumTapTarget: CGFloat = 44
    static let exploreCardArtworkSide: CGFloat = 36
    static let exploreCardArtworkSize: CGFloat = 18
    static let exploreCardShadowRadius: CGFloat = 8
    static let exploreCardShadowY: CGFloat = 2

    static let discoverCoverAspectRatio: CGFloat = 2.0 / 3.0
    static let homeCardCoverMaxWidth: CGFloat = 240
    static let homeCardCoverWidth: CGFloat = 140
    static let homeCardProgressHeight: CGFloat = 3
    static let homeCompactCoverWidth: CGFloat = 100
    static let homeCompactReadingCardCoverWidth: CGFloat = 40
    static let homeContinueCardInset: CGFloat = 10
    static let homeContinueCardWidth: CGFloat = 278
    static let homeContinueTintBrightness: CGFloat = 0.78
    static let homeContinueTintMinimumLuminance = 0.4
    static let homeContinueTintSaturation: CGFloat = 0.55
    static let homeFanCount = 4
    static let homeFanCoverShare: CGFloat = 0.42
    static let homeFanScale: CGFloat = 0.94
    static let homeFanStep: CGFloat = 0.38
    static let homeFanVisibleShare: CGFloat = 0.6
    static let homeFeaturedCoverWidth: CGFloat = 132
    static let homeHeroCardAspect: CGFloat = 376.0 / 256.0
    static let homeHeroCoverShare: CGFloat = 0.8
    static let homeHeroLargeToSmall: CGFloat = 180.0 / 82.0
    static let homeLargeCoverWidth: CGFloat = 170
    static let homeListCoverWidth: CGFloat = 60
    static let homePagePeek: CGFloat = 16
    static let homeReadingCardCoverWidth: CGFloat = 110
    static let homeReadingCardPeek: CGFloat = 40
    static let searchListCoverShadowRadius: CGFloat = 5
    static let searchListCoverShadowY: CGFloat = 4
}
extension DSColor {
    static let accent = Color.accentColor
    static let textOnFixedFill = Color.white
    static let coverTintPlaceholder = CoverTint.placeholder.color
    static let searchListCoverShadow = Color.black.opacity(0.35)
    static let homeEditorFrame = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? .systemFill : .tertiarySystemFill
    })
    static let homeSectionShade = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.07) : UIColor(white: 0, alpha: 0.065)
    })
}
extension DSFont {
    static var body: Font { .body }
    static var footnote: Font { .footnote }
    static var caption2: Font { .caption2 }
    static var title2: Font { .title2 }
    static var serifChartRank: Font { .system(.title, design: .serif) }
}
extension DSFont {
    /// A book's title in the shelf's list and under its cover in the grid.
    static var bookshelfRowTitle: Font { .subheadline.weight(.medium) }
    static var bookshelfGridTitle: Font { .footnote.weight(.semibold) }
    static let toolbarIcon = Font.system(size: 16)
}
extension DSLayout {
    static let bookshelfGridCoverTitleSpacing: CGFloat = 6
    static let readableShelfWidth: CGFloat = 920
    static let rootTabTitleFadeStart: CGFloat = 10
    static let rootTabTitleFadeDistance: CGFloat = 30
    /// Host: the widest a named scope's title gets beside the bar's buttons.
    static let rootTabScopeTitleMaxWidth: CGFloat = 200
}
enum DSAnimation {
    static let standard = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.28)
    static let press = Animation.spring(response: 0.18, dampingFraction: 0.8)
    static let homeEditMorph = Animation.timingCurve(0.77, 0, 0.175, 1, duration: 0.4)
}

extension DSLayout {
    static let homeArticleCardMaxWidth: CGFloat = 340
    static let homeArticleCardWidth: CGFloat = 240
    static let homeArticleImageAspectRatio: CGFloat = 16.0 / 9.0
    static let homeArticleUnreadDot: CGFloat = 8
    static let homeBannerAspect: CGFloat = 1126.0 / 618.0
    static let homeCategoryArtCenter = UnitPoint(x: 0.71, y: 0.48)
    static let homeCategoryArtGlyphShare: CGFloat = 0.62
    static let homeCategoryArtRotation: Double = -10
    static let homeCategoryCardHeight: CGFloat = 104
    static let homeCategoryCoverOverhang: CGFloat = 0.22
    static let homeCategoryCoverRotation: Double = 6
    static let homeCategoryCoverStep: CGFloat = 34
    static let homeCategoryCoverWidth: CGFloat = 64
    static let homeChartCoverWidth: CGFloat = 52
    static let homeCollageCardAspect: CGFloat = 0.75
    static let homeCollageCardMaxWidth: CGFloat = 340
    static let homeCollageCardWidth: CGFloat = 278
    static let homeCollageLargeShare: CGFloat = 146.0 / 278.0
    static let homeCollageSmallToLarge: CGFloat = 67.0 / 146.0
    static let homeGenreRowHeight: CGFloat = 48
    static let homeGenreSymbolWidth: CGFloat = 28
    static let homeGroupedCoverWidth: CGFloat = 82
    static let homeLayoutPreviewRows = 2
    static let homeSelectionOutlineWidth: CGFloat = 2
    static let publicLibraryFeaturedAspect: CGFloat = 1.46
    static let publicLibraryFeaturedRotation: Double = -16
}
extension DSColor {
    static var surfaceTertiary: Color { Color(uiColor: .tertiarySystemBackground) }
    static let categoryArtPalette: [(ground: Color, art: Color)] = [
        (Color(red: 0xA2 / 255, green: 0x3B / 255, blue: 0x72 / 255), Color(red: 0xF2 / 255, green: 0xA7 / 255, blue: 0xCF / 255)),
        (Color(red: 0xB2 / 255, green: 0x3A / 255, blue: 0x48 / 255), Color(red: 0xF4 / 255, green: 0xA3 / 255, blue: 0xA8 / 255)),
        (Color(red: 0x7B / 255, green: 0x3F / 255, blue: 0x8C / 255), Color(red: 0xD9 / 255, green: 0xB8 / 255, blue: 0xE3 / 255)),
        (Color(red: 0x3F / 255, green: 0x4C / 255, blue: 0x9A / 255), Color(red: 0xA9 / 255, green: 0xB6 / 255, blue: 0xF2 / 255)),
        (Color(red: 0x2E / 255, green: 0x5E / 255, blue: 0x8C / 255), Color(red: 0x9C / 255, green: 0xC7 / 255, blue: 0xEE / 255)),
        (Color(red: 0x1F / 255, green: 0x6F / 255, blue: 0x6B / 255), Color(red: 0x8F / 255, green: 0xD3 / 255, blue: 0xCB / 255)),
        (Color(red: 0x2F / 255, green: 0x6B / 255, blue: 0x3A / 255), Color(red: 0xA6 / 255, green: 0xD9 / 255, blue: 0xA0 / 255)),
        (Color(red: 0x8A / 255, green: 0x4B / 255, blue: 0x12 / 255), Color(red: 0xF2 / 255, green: 0xB8 / 255, blue: 0x72 / 255)),
    ]
}
extension DSFont {
    static var serifCardTitle: Font { .system(.title3, design: .serif, weight: .semibold) }
    static var largeTitle: Font { .largeTitle }
}

// The home's configurations, their photos and its editor's header.
extension DSColor {
    static let homeConfigurationMonogramFill = Color(uiColor: .systemGray2)
    static let homeConfigurationMonogramForeground = Color.white
    /// Under a white name on the reader's photo.
    static let photoNameScrim = Color.black.opacity(0.55)
}
extension DSLayout {
    static let homeConfigurationRowPhotoSize: CGFloat = 44
    static let homeConfigurationFormPhotoSize: CGFloat = 96
    static let homeEditorPhotoSize: CGFloat = 72
    static let homeEditorPhotoBadgeSize: CGFloat = 26
}
