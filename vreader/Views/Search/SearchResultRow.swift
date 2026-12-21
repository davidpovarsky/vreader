// Readr's plain serif snippet row. VReader's group header carries the
// source context; VoiceOver retains it in each result's label.
//
// Key decisions:
// - Reuses `HighlightedSnippet.highlight(…)` for FTS5-match emphasis —
//   it already strips `<b>…</b>` tags and handles CJK / multi-word
//   matches and has existing tests. No new snippet renderer is
//   introduced (plan §4, Gate-2 round-1 finding 3).
// - Reader theme tokens supply the ink without changing search semantics.
// - Accessibility label combines the cleaned snippet + source context
//   so VoiceOver still announces the location the visible header shows.
//
// @coordinates-with SearchResultsGroupedList.swift,
//   SearchResult (SearchService.swift), HighlightedSnippet.swift,
//   ReaderThemeV2.swift

import SwiftUI

/// Readr's serif result snippet; FTS markup and navigation stay with VReader.
struct SearchResultRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @ScaledMetric(relativeTo: .body) private var snippetFontSize: CGFloat = 12.5
    let result: SearchResult
    /// The current search query, used to bold matching terms.
    var query: String = ""
    /// Visual-identity-v2 theme tokens. Defaults to `.paper` so
    /// previews / callers that omit it keep working.
    var theme: ReaderThemeV2 = .paper
    var compactPDF = false
    var plainSnippet = false

    private var snippetIsRTL: Bool {
        let clean = plainSnippet ? result.snippet : result.snippet
            .replacingOccurrences(of: "<b>", with: "")
            .replacingOccurrences(of: "</b>", with: "")
        guard let firstLetter = clean.unicodeScalars.first(where: {
            CharacterSet.letters.contains($0)
        }) else { return false }
        return (0x0590...0x08FF).contains(firstLetter.value)
            || (0xFB1D...0xFDFF).contains(firstLetter.value)
            || (0xFE70...0xFEFF).contains(firstLetter.value)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if result.locator.bookFingerprint.format == .pdf, let page = result.locator.page {
                Text("p. \(page + 1)")
                    .readrSans(11, weight: .semibold, relativeTo: .caption)
                    .monospacedDigit()
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .frame(width: 44, alignment: .leading)
                    .accessibilityHidden(true)
            }
            VStack(alignment: compactPDF && snippetIsRTL ? .trailing : .leading, spacing: 3) {
                Text(snippetText)
                .font(.system(size: snippetFontSize + (compactPDF ? 0.5 : 0), design: .serif))
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .multilineTextAlignment(compactPDF && snippetIsRTL ? .trailing : .leading)
                .frame(maxWidth: .infinity,
                       alignment: compactPDF && snippetIsRTL ? .trailing : .leading)
                if result.isPossiblePDFSpacingMatch {
                    Text("Possible match — PDF spacing")
                        .readrSans(10, relativeTo: .caption)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                }
            }
            .frame(maxWidth: .infinity,
                   alignment: compactPDF && snippetIsRTL ? .trailing : .leading)
        }
            .environment(\.layoutDirection, compactPDF ? .leftToRight : layoutDirection)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, compactPDF ? 6 : 8)
            .padding(.vertical, compactPDF ? 6 : 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityText)
            .accessibilityIdentifier("searchResultRow")
    }

    // MARK: - Private

    /// The serif-styled, match-emphasised snippet. `HighlightedSnippet`
    /// strips FTS5 `<b>…</b>` markers and bolds the query terms; the
    /// base font is Readr's 12.5pt system serif, scaled with Dynamic Type.
    private var snippetText: AttributedString {
        if plainSnippet {
            return HighlightedSnippet.highlightRawPDF(
                snippet: result.snippet,
                quote: result.pdfTextTarget?.expectedText ?? query,
                baseFont: .system(size: snippetFontSize + (compactPDF ? 0.5 : 0), design: .serif)
            )
        }
        var attributed = HighlightedSnippet.highlight(
            snippet: result.snippet,
            query: query,
            baseFont: .system(size: snippetFontSize, design: .serif)
        )
        attributed.foregroundColor = ReadrPalette(theme: theme).ink
        return attributed
    }

    private var accessibilityText: String {
        let clean = plainSnippet ? result.snippet : result.snippet
            .replacingOccurrences(of: "<b>", with: "")
            .replacingOccurrences(of: "</b>", with: "")
        if result.sourceContext.isEmpty {
            return clean
        }
        return "\(clean), \(result.sourceContext)"
            + (result.isPossiblePDFSpacingMatch ? ", " + String(localized: "Possible match due to PDF spacing") : "")
    }
}
