// Readr's flat serif Contents/bookmark rows, retaining VReader's chapter
// ordinals, page/context metadata, match emphasis and current-location state.
// Each row calls only its supplied original navigation closure.

import SwiftUI

// MARK: - TOCContentsRow

/// One Contents row: ordinal, indented serif title and optional page.
/// Current-location bold/tint and filter-match emphasis remain independent.
struct TOCContentsRow: View {
    let theme: ReaderThemeV2
    /// 1-based chapter ordinal shown right-aligned.
    let chapterOrdinal: Int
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
    let onTap: () -> Void

    init(
        theme: ReaderThemeV2,
        chapterOrdinal: Int,
        title: String,
        level: Int = 0,
        matchRanges: [Range<String.Index>] = [],
        page: Int?,
        isCurrent: Bool,
        onTap: @escaping () -> Void
    ) {
        self.theme = theme
        self.chapterOrdinal = chapterOrdinal
        self.title = title
        self.level = max(0, level)
        self.matchRanges = matchRanges
        self.page = page
        self.isCurrent = isCurrent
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
                Text("\(chapterOrdinal)")
                    .readrSans(10.5, relativeTo: .caption)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: 18, alignment: .trailing)

                titleText(style: style)
                    .readrSerif(14.5)
                    .fontWeight(style.titleWeight)
                    .foregroundStyle(Color(style.titleColor))
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let page {
                    Text("p. \(page)")
                        .readrSans(11, relativeTo: .caption)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                }
            }
            .padding(.leading, 12 + CGFloat(level) * 14)
            .padding(.trailing, 12)
            .padding(.vertical, 7)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .background(style.background)
        }
        .buttonStyle(.plain)
    }

    /// The chapter title. Plain `Text` when not filtering (no
    /// `AttributedString` overhead); a match-tinted `AttributedString`
    /// when the filter query matched runs in the title. The accent ink +
    /// bold of the current-chapter row come from the `.foregroundStyle` /
    /// `.fontWeight` modifiers on the returned `Text`, so the match tint
    /// (background + underline) composes UNDER them (Feature #94 design).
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

// MARK: - TOCBookmarkRow

/// Compact context above a serif bookmark preview, with a hairline separator.
struct TOCBookmarkRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let theme: ReaderThemeV2
    /// The existing bookmark preview, including its format-specific fallback.
    let preview: String
    /// `chapter · p. N · date` sub-line, pre-composed by `TOCSheet`.
    let subtitle: String
    /// Whether to draw the 0.5pt bottom hairline (omitted on the last row).
    let showsSeparator: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(subtitle)
                        .readrSans(10, weight: .semibold, relativeTo: .caption)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                    Text(preview)
                        .readrSerif(13)
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .contentShape(Rectangle())

                if showsSeparator {
                    Rectangle()
                        .fill(ReadrPalette(theme: theme).line)
                        .frame(height: 0.5)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// Feature #94 — the pinned "Reading" row shown above the filtered Contents
/// list when the active chapter has been filtered OUT, so the current location
/// stays reachable (the design's `PinnedCurrentRow`). Tapping navigates to it.
struct PinnedCurrentRow: View {
    let theme: ReaderThemeV2
    let title: String
    /// 1-based page, nil for formats without a page concept.
    let page: Int?
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("READING")
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                    Text(title)
                        .readrSerif(14.5, weight: .semibold)
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let page {
                        Text("p.\(page)")
                            .readrSans(11, relativeTo: .caption)
                            .foregroundStyle(ReadrPalette(theme: theme).ink.opacity(0.8))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .background(ReadrPalette(theme: theme).ink.opacity(theme.isDark ? 0.12 : 0.06))
                .padding(.horizontal, 8)
                .padding(.top, 8)
                Rectangle()
                    .fill(ReadrPalette(theme: theme).line)
                    .frame(height: 0.5)
                    .padding(.top, 8)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tocPinnedCurrentRow")
        .accessibilityLabel("Reading: \(title)")
    }
}
