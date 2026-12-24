// Purpose: The search results, in a system list with one section per chapter.
//
// @coordinates-with: SearchView.swift, SearchResultRow.swift, SearchResultGrouping.swift

import SwiftUI

struct SearchResultsGroupedList<Footer: View>: View {
    /// The results to render, in document order.
    let results: [SearchResult]
    let query: String
    let theme: ReaderThemeV2
    let onSelect: (SearchResult) -> Void
    var compactPDF = false
    var compactCountSummary: String? = nil
    var plainPDFSnippet = false
    /// The chapter at a place in the book. `nil` when the host has no contents to look in.
    var sectionTitle: ((Locator) -> String?)? = nil
    var scopeNote: String? = nil
    /// Trailing slot for the pagination affordance (Load more / spinner).
    @ViewBuilder let footer: () -> Footer

    private var groups: [SearchResultGroup] {
        // Each PDF row carries its own page number, so its results stay one flat list.
        SearchResultGrouping.group(results) { result in
            compactPDF ? "" : sectionTitle?(result.locator) ?? ""
        }
    }

    var body: some View {
        List {
            ForEach(groups) { group in
                Section {
                    ForEach(group.results) { result in row(result) }
                } header: {
                    VStack(alignment: .leading, spacing: 4) {
                        if group.id == groups.first?.id { summary }
                        if !group.context.isEmpty {
                            Text(group.context).font(.headline)
                                .foregroundStyle(ReadrPalette(theme: theme).ink)
                        }
                    }
                    .textCase(nil)
                }
                .listRowBackground(ReadrPalette(theme: theme).elevated)
            }
            Section { footer() }
                .listRowBackground(Color.clear)
        }
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.immediately)
        .accessibilityIdentifier("searchResultsList")
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(compactCountSummary ?? String(localized: "\(results.count) results"))
                .accessibilityIdentifier(compactPDF ? "pdfSearchResultCount" : "searchResultCount")
            if let scopeNote {
                Text(scopeNote).accessibilityIdentifier("searchScopeNote")
            }
        }
        .font(.subheadline)
        .foregroundStyle(ReadrPalette(theme: theme).muted)
    }

    private func row(_ result: SearchResult) -> some View {
        Button { onSelect(result) } label: {
            SearchResultRow(result: result, query: query, theme: theme, plainSnippet: plainPDFSnippet)
        }
        .accessibilityIdentifier("searchResult_\(result.id)")
    }
}
