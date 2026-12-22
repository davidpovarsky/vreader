// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/Search/BookSearchView.swift
// (the page scoped to a source: its scope row, results, notices and hint), SearchBookListRow.swift
// (the row and its cover) and SearchSourceScopeSheet.swift (the scope's capsule).
// Host: one source is asked at a time, so the capsule is a menu of the enabled sources. Left out:
// asking many sources at once with pause and resume, merging their finds, and recent searches.

import SwiftData
import SwiftUI

/// The source a search page opens on.
struct BookSourceSearchRoute: Hashable, Identifiable {
    let sourceURL: String
    var id: String { sourceURL }

    init(source: BookSource) { sourceURL = source.sourceURL }
}

struct BookSourceSearchView: View {
    @Query(filter: #Predicate<BookSource> { $0.enabled },
           sort: [SortDescriptor(\BookSource.customOrder), SortDescriptor(\BookSource.sourceName)])
    private var enabledSources: [BookSource]
    @State private var scopeURL: String

    @State private var query = ""
    /// What the results on screen answer.
    @State private var submittedQuery = ""
    @State private var results: [Result] = []
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var searchTask: Task<Void, Never>?

    /// A find and the source it came from, frozen, with its place as its identity: a site can
    /// answer with the same book twice, or with no address at all.
    private struct Result: Identifiable {
        let id: Int
        let book: BookSearchResult
        let source: BookSourceSnapshot
    }

    init(route: BookSourceSearchRoute) {
        _scopeURL = State(initialValue: route.sourceURL)
    }

    private var scope: BookSource? { enabledSources.first { $0.sourceURL == scopeURL } }
    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            if !enabledSources.isEmpty { scopeBar }
            ZStack {
                if !results.isEmpty {
                    resultList
                } else if isSearching {
                    ProgressView("Searching...")
                } else if let errorMessage {
                    ContentUnavailableView {
                        Label("Search failed", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("Retry") { submit() }
                    }
                } else if !submittedQuery.isEmpty, submittedQuery == trimmedQuery {
                    ContentUnavailableView {
                        Label(sourcesText("Nothing found for “\(submittedQuery)”"), systemImage: "magnifyingglass")
                    } description: {
                        Text(sourcesText("Try other words, or another source"))
                    }
                } else {
                    hint
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sourcesReadableWidth(SourcesLayout.readableExpandedWidth)
        .background(DSColor.groupedBackground.ignoresSafeArea())
        .tint(DSColor.accent)
        .navigationTitle("Search")
        .toolbarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search books...")
        .keepsBarWhileSearching()
        .onSubmit(of: .search, submit)
        .onChange(of: scopeURL) { clear() }
        .onChange(of: query) { if trimmedQuery.isEmpty { clear() } }
    }

    // MARK: Scope

    private var scopeBar: some View {
        HStack(spacing: DSSpacing.sm) {
            Menu {
                Picker(sourcesText("Source"), selection: $scopeURL) {
                    ForEach(enabledSources) { Text($0.sourceName).tag($0.sourceURL) }
                }
            } label: {
                HStack(spacing: DSSpacing.xs) {
                    Text(scope?.sourceName ?? sourcesText("Choose a source"))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(DSFont.caption2.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textPrimary)
                .padding(.horizontal, DSSpacing.md)
                .frame(minHeight: 32)
                .background(DSColor.neutralControlFill, in: Capsule())
                .frame(minHeight: DSLayout.minimumTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(sourcesText("Source"))
            .accessibilityValue(scope?.sourceName ?? "")
            .accessibilityIdentifier("bookSourceSearchScope")
            Spacer(minLength: DSSpacing.sm)
            if isSearching, !results.isEmpty { ProgressView() }
        }
        .padding(.horizontal, DSSpacing.lg)
        .padding(.vertical, DSSpacing.xs)
    }

    private var hint: some View {
        Group {
            if enabledSources.isEmpty {
                ContentUnavailableView {
                    Label("No Book Sources", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(sourcesText("Add a source, or turn one on, to search it."))
                }
            } else {
                ContentUnavailableView(sourcesText("Search by title or author"), systemImage: "text.magnifyingglass")
            }
        }
    }

    // MARK: Results

    private var resultList: some View {
        List(results) { result in
            Group {
                if let address = result.book.bookUrl, !address.isEmpty {
                    NavigationLink {
                        OnlineBookView(source: result.source, bookURL: address, result: result.book)
                    } label: {
                        row(result)
                    }
                } else {
                    // The site gave no page for it: nowhere to go, shown as it is.
                    row(result)
                }
            }
            .listRowInsets(EdgeInsets(top: 0, leading: SourcesLayout.searchHorizontalInset, bottom: 0,
                                      trailing: SourcesLayout.searchHorizontalInset))
            .listRowBackground(Color.clear)
            .listRowSeparator(result.id == 0 ? .hidden : .automatic, edges: .top)
            .accessibilityIdentifier("bookSourceResult_\(result.id)")
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .all)
        // Apple Books' result rows carry no disclosure mark; the whole row opens the book.
        .navigationLinkIndicatorVisibility(.hidden)
    }

    private func row(_ result: Result) -> some View {
        BookSourceResultRow(
            title: result.book.name ?? String(localized: "Unknown Title"), author: result.book.author ?? "",
            detail: result.source.sourceName,
            coverURL: result.book.coverUrl.flatMap { result.source.address($0) }
        )
    }

    // MARK: Search

    private func clear() {
        searchTask?.cancel()
        isSearching = false
        results = []
        errorMessage = nil
        submittedQuery = ""
    }

    private func submit() {
        let asked = trimmedQuery
        guard !asked.isEmpty, let scope else { return }
        clear()
        submittedQuery = asked
        isSearching = true
        let source = BookSourceSnapshot(from: scope)
        searchTask = Task {
            do {
                let found = try await BookSourcePipeline.live().search(source: source, keyword: asked)
                guard !Task.isCancelled else { return }
                results = found.enumerated().map { Result(id: $0.offset, book: $0.element, source: source) }
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = BookSourceErrorText.text(for: error)
            }
            isSearching = false
        }
    }
}

/// One find as Apple Books lists one in its search: a small shadowed cover, and beside it,
/// centred on the cover, the title, the author and a line of detail in grey.
private struct BookSourceResultRow: View {
    let title: String
    let author: String
    let detail: String
    let coverURL: URL?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .center, spacing: SourcesLayout.searchCoverTextSpacing) {
            RemoteBookCover(url: coverURL, title: title, author: author)
                .frame(width: SourcesLayout.searchCoverWidth, height: SourcesLayout.searchCoverHeight)
                .clipShape(RoundedRectangle(cornerRadius: DSRadius.searchListCover, style: .continuous))
                .shadow(color: DSColor.searchListCoverShadow, radius: DSLayout.searchListCoverShadowRadius,
                        y: DSLayout.searchListCoverShadowY)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(DSFont.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.textPrimary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                if !author.isEmpty {
                    Text(author)
                        .font(DSFont.footnote)
                        .foregroundStyle(DSColor.textPrimary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                }
                Text(detail)
                    .font(DSFont.footnote)
                    .foregroundStyle(DSColor.textSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
        .padding(.vertical, DSSpacing.sm)
        .alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, author, detail].filter { !$0.isEmpty }.joined(separator: ", "))
    }
}
