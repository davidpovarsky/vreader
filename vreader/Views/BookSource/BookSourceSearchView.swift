// Purpose: Search UI for BookSource — allows users to search for books
// using a configured BookSource and view results.
//
// Key decisions:
// - Uses BookSourcePipeline for search operations.
// - Displays results in a list with book name, author, and cover.
// - Navigation to BookSourceChapterListView on book selection.
//
// @coordinates-with: BookSourcePipeline.swift, BookSourceChapterListView.swift

import SwiftUI

/// Search view for discovering books from a BookSource.
struct BookSourceSearchView: View {
    let source: BookSourceSnapshot

    @State private var keyword = ""
    @State private var results: [BookSearchResult] = []
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var currentStage: PipelineStage?

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            if isSearching {
                ProgressView("Searching...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = errorMessage {
                SourcesUnavailableView(
                    title: "Search failed", systemImage: "exclamationmark.triangle", message: error
                )
            } else if results.isEmpty && !keyword.isEmpty {
                SourcesUnavailableView(title: "No results found", systemImage: "magnifyingglass")
            } else {
                resultsList
            }
        }
        .sourcesPageSurface()
        .navigationTitle("Search")
        .toolbarTitleDisplayMode(.inline)
    }

    /// Upstream DSSearchBar (Modules/SharedUI/Components/Components.swift, cba03375, MPL-2.0),
    /// with the host's submit button beside it.
    private var searchBar: some View {
        HStack(spacing: DSSpacing.sm) {
            HStack(spacing: DSSpacing.sm) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(DSColor.textSecondary)
                    .accessibilityHidden(true)
                TextField("Search books...", text: $keyword)
                    .submitLabel(.search)
                    .onSubmit { performSearch() }
                if !keyword.isEmpty {
                    Button {
                        keyword = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(DSColor.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear")
                }
            }
            .padding(10)
            .background(DSColor.textSecondary.opacity(0.15), in: RoundedRectangle(cornerRadius: DSRadius.md))
            Button("Search") { performSearch() }
                .frame(minHeight: DSLayout.minimumTapTarget)
                .disabled(keyword.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty || isSearching)
        }
        .padding(.horizontal, DSSpacing.lg)
        .padding(.vertical, DSSpacing.sm)
    }

    private var resultsList: some View {
        List(results.indices, id: \.self) { index in
            let result = results[index]
            NavigationLink {
                if let bookUrl = result.bookUrl {
                    BookSourceChapterListView(
                        source: source,
                        bookUrl: bookUrl,
                        bookName: result.name ?? String(localized: "Unknown")
                    )
                }
            } label: {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(result.name ?? String(localized: "Unknown Title"))
                        .font(DSFont.headline)
                        .foregroundStyle(DSColor.textPrimary)
                    if let author = result.author {
                        Text(author)
                            .font(DSFont.subheadline)
                            .foregroundStyle(DSColor.textSecondary)
                    }
                }
            }
            .sourcesSectionSurface()
        }
    }

    private func performSearch() {
        let trimmed = keyword.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !trimmed.isEmpty else { return }

        isSearching = true
        errorMessage = nil
        results = []

        Task {
            do {
                let httpClient = BookSourceHTTPClient()
                let pipeline = BookSourcePipeline(
                    fetchHTML: { url, headers in
                        try await httpClient.fetchPage(
                            url: url, headers: headers
                        )
                    }
                )
                let searchResults = try await pipeline.search(
                    source: source,
                    keyword: trimmed
                ) { stage in
                    Task { @MainActor in currentStage = stage }
                }
                await MainActor.run {
                    results = searchResults
                    isSearching = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isSearching = false
                }
            }
        }
    }
}
