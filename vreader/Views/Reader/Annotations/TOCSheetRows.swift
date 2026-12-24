// Readr's flat serif Contents/bookmark rows, retaining VReader's chapter
// ordinals, page/context metadata, match emphasis and current-location state.
// Each row calls only its supplied original navigation closure.

import SwiftUI

// MARK: - TOCContentsRow

/// One Contents row: ordinal, indented serif title and optional page.
/// Current-location bold/tint and filter-match emphasis remain independent.
struct TOCContentsRow: View {
    let theme: ReaderThemeV2
    let title: String
    /// Presentation indentation from the existing parsed TOC hierarchy.
    let level: Int
    /// Feature #94 — the non-overlapping ranges of the active filter query
    /// inside `title` (empty when not filtering). Every matched run is
    /// tinted; the plain-`Text` fast path is taken when this is empty so
    /// the unfiltered list pays no `AttributedString` cost.
    let matchRanges: [Range<String.Index>]
    /// Page number — nil for formats without a page concept (TXT/MD/EPUB).
    let page: Int?
    /// True when this row is the reader's current chapter.
    let isCurrent: Bool
    let bookmarked: Bool
    let onTap: () -> Void

    init(
        theme: ReaderThemeV2,
        title: String,
        level: Int = 0,
        matchRanges: [Range<String.Index>] = [],
        page: Int?,
        isCurrent: Bool,
        bookmarked: Bool = false,
        onTap: @escaping () -> Void
    ) {
        self.theme = theme
        self.title = title
        self.level = max(0, level)
        self.matchRanges = matchRanges
        self.page = page
        self.isCurrent = isCurrent
        self.bookmarked = bookmarked
        self.onTap = onTap
    }

    /// The current-chapter visual treatment, derived once from `theme` +
    /// `isCurrent` so the highlight decision is a single named value the
    /// body reads and the tests pin (Bug #248: the user reported the
    /// current-chapter title "isn't highlighted"). Mirrors the design
    /// `vreader-panels.jsx` TOCSheet: the current row's title is the accent
    /// colour at weight 600 with an accent-tinted background; every other
    /// row is the ink colour at weight 400 with a clear background.
    struct Style: Equatable {
        /// Title foreground colour — `accentColor` when current, else `inkColor`.
        let titleColor: UIColor
        /// Title weight — `.semibold` (the design's 600) when current, else `.regular`.
        let titleWeight: Font.Weight
        /// Row background fill — an accent tint when current, else clear.
        let background: Color

        static func make(theme: ReaderThemeV2, isCurrent: Bool) -> Style {
            Style(
                titleColor: UIColor(ReadrPalette(theme: theme).ink),
                titleWeight: isCurrent ? .semibold : .regular,
                background: isCurrent
                    ? ReadrPalette(theme: theme).ink.opacity(theme.isDark ? 0.12 : 0.06)
                    : Color.clear
            )
        }
    }

    var body: some View {
        let style = Style.make(theme: theme, isCurrent: isCurrent)
        Button(action: onTap) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                titleText(style: style)
                    .font(.body)
                    .fontWeight(style.titleWeight)
                    .foregroundStyle(Color(style.titleColor))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if bookmarked {
                    Image(systemName: "bookmark.fill")
                        .font(.caption)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                        .accessibilityHidden(true)
                }
                if let page {
                    Text(page, format: .number)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                }
            }
            .padding(.leading, CGFloat(level) * 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(style.background)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    @ViewBuilder
    private func titleText(style: Style) -> some View {
        if matchRanges.isEmpty {
            Text(title)
        } else {
            Text(Self.highlightedTitle(title, matchRanges: matchRanges, accent: UIColor(ReadrPalette(theme: theme).ink)))
        }
    }

    /// Builds the match-tinted attributed title — every matched run gets a
    /// 15%-opacity accent background and a 40%-opacity accent underline
    /// (the in-text-highlight vocabulary, scaled to inline type). Marks
    /// ALL occurrences, not just the first.
    static func highlightedTitle(
        _ title: String,
        matchRanges: [Range<String.Index>],
        accent: UIColor
    ) -> AttributedString {
        var attributed = AttributedString(title)
        let tint = Color(accent).opacity(0.15)
        let underlineUIColor = accent.withAlphaComponent(0.40)
        for range in matchRanges {
            // Map the `String.Index` range onto the `AttributedString`.
            guard let lower = AttributedString.Index(range.lowerBound, within: attributed),
                  let upper = AttributedString.Index(range.upperBound, within: attributed)
            else { continue }
            // Background tint resolves through the SwiftUI attribute scope.
            attributed[lower..<upper].backgroundColor = tint
            // The colored underline lives in the UIKit attribute scope —
            // `Text(AttributedString)` honours it and it carries its own
            // colour independent of the run's foreground (the design's
            // 40%-accent underline composes under the current-row accent
            // ink + bold).
            attributed[lower..<upper].uiKit.underlineStyle = .single
            attributed[lower..<upper].uiKit.underlineColor = underlineUIColor
        }
        return attributed
    }
}

#if DEBUG
extension TOCContentsRow {
    /// Inspectable snapshot of the current-chapter row styling — pins the
    /// Bug #248 highlight decision (accent + bold + tint vs ink + regular +
    /// clear) without rendering a view.
    struct StyleProbe {
        let foregroundUIColor: UIColor
        let isBold: Bool
        let hasBackgroundTint: Bool
    }

    static func styleForTesting(theme: ReaderThemeV2, isCurrent: Bool) -> StyleProbe {
        let style = Style.make(theme: theme, isCurrent: isCurrent)
        return StyleProbe(
            foregroundUIColor: style.titleColor,
            isBold: style.titleWeight == .semibold,
            hasBackgroundTint: style.background != Color.clear
        )
    }
}
#endif

/// How many chapters the filter leaves.
struct TOCFilterCountRow: View {
    let theme: ReaderThemeV2
    let visibleCount: Int
    let totalCount: Int
    let query: String

    var body: some View {
        if let text = TOCFilterCountLabel.text(
            visibleCount: visibleCount, totalCount: totalCount, trimmedQuery: query) {
            Text(text)
                .font(.footnote)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("tocFilterCount")
                .accessibilityValue(text)
        }
    }
}

/// The chapter being read, kept in sight when the filter hides it.
struct PinnedCurrentRow: View {
    let theme: ReaderThemeV2
    let title: String
    let page: Int?
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "book").accessibilityHidden(true)
                Text(title).fontWeight(.semibold).frame(maxWidth: .infinity, alignment: .leading)
                if let page { Text(page, format: .number).font(.subheadline.monospacedDigit()) }
            }
            .foregroundStyle(ReadrPalette(theme: theme).ink)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(ReadrPalette(theme: theme).ink.opacity(theme.isDark ? 0.12 : 0.06))
        .accessibilityIdentifier("tocPinnedCurrentRow")
        .accessibilityLabel("Reading: \(title)")
    }
}
