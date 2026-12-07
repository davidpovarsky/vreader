// Readr's flat search list, adapted to VReader's existing source-context
// groups, total/per-group counts and pagination. Compact context labels
// precede plain serif snippets separated by hairlines.
//
// Scope reconciliation:
// - Groups by the existing `sourceContext` string (plan §3) — no
//   `SearchResult` data-model change.
// - The design's `p.{page}` per-result badge is dropped (plan §2.4);
//   the group header carries the location instead.
// - Copy is format-neutral — "sections", not "chapters" (plan risk
//   §1) — because `sourceContext` granularity varies by format.
//
// Key decisions:
// - Grouping is the pure `SearchResultGrouping` namespace (unit-tested
//   in `SearchResultsGroupedListTests`); this view is render-only.
// - The pagination "Load more" affordance + the appending-spinner are
//   passed in as a trailing slot so `SearchView` keeps owning the
//   `SearchViewModel` interaction — behavior preserved.
//
// @coordinates-with: SearchView.swift, SearchResultGrouping.swift,
//   SearchResultRow.swift, ReaderThemeV2.swift, ReaderTypography.swift

import SwiftUI

/// Readr's flat, hairline-divided rows with VReader's existing grouping/counts.
struct SearchResultsGroupedList<Footer: View>: View {
    /// The results to render, in document order.
    let results: [SearchResult]
    /// The current query — forwarded to each row for match emphasis.
    let query: String
    /// Visual-identity-v2 theme tokens.
    let theme: ReaderThemeV2
    /// Invoked with the tapped result (forwards to reader navigation).
    let onSelect: (SearchResult) -> Void
    var compactPDF = false
    var compactCountSummary: String? = nil
    var plainPDFSnippet = false
    /// Trailing slot for the pagination affordance (Load more / spinner).
    @ViewBuilder let footer: () -> Footer

    private var groups: [SearchResultGroup] {
        SearchResultGrouping.group(results)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if compactPDF {
                    if let compactCountSummary, !results.isEmpty {
                        Text(compactCountSummary)
                            .readrSans(11, relativeTo: .caption)
                            .foregroundStyle(ReadrPalette(theme: theme).muted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 6)
                            .accessibilityIdentifier("pdfSearchResultCount")
                    }
                    // Readr PDFSearchView: one page label and a two-line
                    // context snippet per match, not a second group header.
                    ForEach(results) { result in
                        Button { onSelect(result) } label: {
                            SearchResultRow(result: result, query: query, theme: theme,
                                            compactPDF: true, plainSnippet: plainPDFSnippet)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("searchResult_\(result.id)")
                        Divider().overlay(ReadrPalette(theme: theme).line)
                    }
                } else {
                    countLine
                    ForEach(groups) { group in
                        groupSection(group)
                    }
                }
                footer()
            }
            .padding(.horizontal, 12)
            .padding(.top, compactPDF ? 0 : 8)
            .padding(.bottom, compactPDF ? 8 : 24)
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("searchResultsList")
    }

    // MARK: - Count line

    /// "{N} matches in {M} sections" — the design's results summary,
    /// with format-neutral copy (plan risk §1).
    private var countLine: some View {
        Text(countText)
            .readrSans(11, relativeTo: .caption)
            .foregroundStyle(ReadrPalette(theme: theme).muted)
            .padding(.horizontal, 8)
            .padding(.bottom, 10)
    }

    private var countText: String {
        let matchCount = SearchResultGrouping.totalMatchCount(groups)
        let groupCount = groups.count
        let matchWord = matchCount == 1 ? "match" : "matches"
        let groupWord = groupCount == 1 ? "section" : "sections"
        return "\(matchCount) \(matchWord) in \(groupCount) \(groupWord)"
    }

    // MARK: - Group section

    @ViewBuilder
    private func groupSection(_ group: SearchResultGroup) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(ReadrPalette(theme: theme).line)
                .frame(height: 0.5)
            groupHeader(group)
            groupRows(group)
        }
    }

    /// Quiet context label and the existing per-group match count.
    private func groupHeader(_ group: SearchResultGroup) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(group.displayTitle)
                .readrSans(10.5, weight: .semibold, relativeTo: .caption)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            Text(groupMatchText(group))
                .readrSans(10, relativeTo: .caption2)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.top, 12)
    }

    private func groupMatchText(_ group: SearchResultGroup) -> String {
        let count = group.results.count
        return count == 1 ? "1 match" : "\(count) matches"
    }

    /// Flat results retain the original order, actions and pagination owner.
    private func groupRows(_ group: SearchResultGroup) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(group.results.enumerated()), id: \.element.id) { index, result in
                if index > 0 {
                    Rectangle()
                        .fill(ReadrPalette(theme: theme).line)
                        .frame(height: 0.5)
                }
                Button {
                    onSelect(result)
                } label: {
                    SearchResultRow(result: result, query: query, theme: theme)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("searchResult_\(result.id)")
            }
        }
    }
}
