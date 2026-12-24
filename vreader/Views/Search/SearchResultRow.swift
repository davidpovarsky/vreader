// Purpose: One search result: the passage with the found word marked, and its page when it has one.
//
// @coordinates-with SearchResultsGroupedList.swift, HighlightedSnippet.swift, SearchService.swift

import SwiftUI

struct SearchResultRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    let result: SearchResult
    /// The current search query, used to mark matching terms.
    var query: String = ""
    var theme: ReaderThemeV2 = .paper
    var plainSnippet = false

    private var cleanSnippet: String {
        plainSnippet ? result.snippet : result.snippet
            .replacingOccurrences(of: "<b>", with: "")
            .replacingOccurrences(of: "</b>", with: "")
    }

    private var snippetIsRTL: Bool {
        guard let first = cleanSnippet.unicodeScalars.first(where: { CharacterSet.letters.contains($0) })
        else { return layoutDirection == .rightToLeft }
        return (0x0590...0x08FF).contains(first.value)
            || (0xFB1D...0xFDFF).contains(first.value)
            || (0xFE70...0xFEFF).contains(first.value)
    }

    /// A passage starts at its own side, whichever way the app itself runs.
    private var passageIsOpposite: Bool { snippetIsRTL != (layoutDirection == .rightToLeft) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(snippetText)
                .font(.body)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
                .multilineTextAlignment(passageIsOpposite ? .trailing : .leading)
                .frame(maxWidth: .infinity, alignment: passageIsOpposite ? .trailing : .leading)
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("searchResultRow")
    }

    private var detail: String? {
        var parts: [String] = []
        if result.locator.bookFingerprint.format == .pdf, let page = result.locator.page {
            parts.append(String(localized: "Page \(String(page + 1))"))
        }
        if result.isPossiblePDFSpacingMatch { parts.append(String(localized: "Possible match — PDF spacing")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var snippetText: AttributedString {
        plainSnippet
            ? HighlightedSnippet.highlightRawPDF(
                snippet: result.snippet, quote: result.pdfTextTarget?.expectedText ?? query)
            : HighlightedSnippet.highlight(snippet: result.snippet, query: query)
    }

    private var accessibilityText: String {
        guard !result.sourceContext.isEmpty else { return cleanSnippet }
        return "\(cleanSnippet), \(result.sourceContext)"
            + (result.isPossiblePDFSpacingMatch ? ", " + String(localized: "Possible match due to PDF spacing") : "")
    }
}
