// Purpose: One search result: the passage with the found word marked, and its page when it has one.
//
// @coordinates-with SearchResultsGroupedList.swift, HighlightedSnippet.swift, SearchService.swift

import SwiftUI

struct SearchResultRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(snippetText)
                .font(.body)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
                .passageAlignment(cleanSnippet)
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

/// A passage from a book starts at its own side, whichever way the app itself runs.
private struct PassageAlignment: ViewModifier {
    @Environment(\.layoutDirection) private var layoutDirection
    let text: String

    func body(content: Content) -> some View {
        let isOpposite = text.unicodeScalars.contains(where: CharacterSet.letters.contains)
            && GeneratedCoverTextLayout.isRightToLeft(text) != (layoutDirection == .rightToLeft)
        content
            .multilineTextAlignment(isOpposite ? .trailing : .leading)
            .frame(maxWidth: .infinity, alignment: isOpposite ? .trailing : .leading)
    }
}

extension View {
    func passageAlignment(_ text: String) -> some View { modifier(PassageAlignment(text: text)) }
}
