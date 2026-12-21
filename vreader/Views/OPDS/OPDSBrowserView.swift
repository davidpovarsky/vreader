// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Presentation adapted from CHANG-JUI-LIN/Yuedu-reader cba03375: OPDSImportView.swift
// (OPDSFeedView). Loading, pagination and retry are the host's.
//
// Purpose: SwiftUI view for browsing OPDS catalog feeds.
// Supports navigation feeds (category browsing), acquisition feeds (book listings),
// search, pagination, and book download.
//
// Key decisions:
// - Uses NavigationStack for drill-down into subcategories.
// - Async loading with ProgressView during fetch.
// - Error state with retry button.
// - Download triggers import through BookImporter.
//
// @coordinates-with: OPDSClient.swift, OPDSModels.swift, OPDSEntryView.swift,
//   BookImporter.swift

import SwiftUI

/// Browsable OPDS catalog feed view.
struct OPDSBrowserView: View {
    let catalogURL: URL
    let catalogName: String
    let credentials: OPDSCredentials?

    @State private var feedState = OPDSFeedLoadState()
    @State private var searchText = ""
    // Bug #170 / GH #529 — Fire-once flag for the initial fetch. Flipped
    // synchronously in `.onAppear` BEFORE the Task launches, so a second
    // `.onAppear` (e.g., the user pushes a sub-feed then backs out, or
    // SwiftUI re-runs onAppear during a layout pass) cannot start a
    // duplicate page-1 fetch that would race the explicit `loadMoreRow`
    // append=true path and overwrite the merged feed (Gate-4 round-1
    // audit finding [1]).
    @State private var hasStartedInitialLoad = false

    private let client = OPDSClient()

    init(
        catalogURL: URL,
        catalogName: String,
        credentials: OPDSCredentials? = nil
    ) {
        self.catalogURL = catalogURL
        self.catalogName = catalogName
        self.credentials = credentials
    }

    var body: some View {
        Group {
            if let error = feedState.errorMessage {
                errorState(error)
            } else if let feed = feedState.feed {
                feedContent(feed)
            } else {
                ProgressView("Loading catalog...")
                    .accessibilityIdentifier("opdsCatalogLoading")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sourcesPageSurface()
        .navigationTitle(feedState.feed?.title ?? catalogName)
        .navigationBarTitleDisplayMode(.inline)
        // Bug #170 / GH #529 — `.onAppear` instead of `.task`. In the nested
        // presentation chain `.sheet → NavigationStack → NavigationLink
        // destination` (LibraryView → OPDSCatalogListView → OPDSBrowserView),
        // `.task` was firing-and-immediately-cancelling on iOS 26, leaving
        // the view in its initial state (no spinner, no entries, no error).
        // `.onAppear` is unaffected; the wrapped `Task` outlives the
        // dispatching frame and runs `loadFeed` to completion. The OPDS
        // catalog fetch is short-lived, so we don't need `.task`'s
        // auto-cancel-on-disappear behaviour.
        //
        // Fire-once via `hasStartedInitialLoad` (flipped synchronously
        // before the Task launches). Retries on error must come from the
        // explicit Retry button in `errorState` — `.onAppear` does NOT
        // auto-retry, which prevents infinite-retry loops on a permanently
        // broken catalog URL and matches what the user would expect after
        // seeing an explicit error UI. (Gate-4 round-1 audit finding [1].)
        .onAppear {
            guard !hasStartedInitialLoad else { return }
            hasStartedInitialLoad = true
            Task { await loadFeed(url: catalogURL) }
        }
    }

    // MARK: - Feed Content

    @ViewBuilder
    private func feedContent(_ feed: OPDSFeed) -> some View {
        List {
            Section {
                ForEach(Array(feed.entries.enumerated()), id: \.element.id) { _, entry in
                    if feed.kind == .navigation {
                        navigationRow(entry: entry, feed: feed)
                    } else {
                        acquisitionRow(entry: entry, feed: feed)
                    }
                }

                if let nextURL = feed.nextPageURL {
                    loadMoreRow(nextURL: nextURL)
                }
            }
            .sourcesSectionSurface()
        }
        .listStyle(.insetGrouped)
        .overlay {
            if feed.entries.isEmpty && feed.nextPageURL == nil {
                SourcesUnavailableView(title: "This catalog is empty", systemImage: "books.vertical")
            }
        }
        .accessibilityIdentifier("opdsFeedList")
    }

    private func navigationRow(entry: OPDSEntry, feed: OPDSFeed) -> some View {
        Group {
            if let navURL = entry.navigationURL(against: feed.baseURL) {
                NavigationLink {
                    OPDSBrowserView(
                        catalogURL: navURL,
                        catalogName: entry.title,
                        credentials: credentials
                    )
                } label: {
                    SourcesFolderRow(title: entry.title, summary: entry.summary)
                }
                .accessibilityIdentifier("opdsNavEntry_\(entry.id)")
            } else {
                Text(entry.title)
                    .foregroundStyle(DSColor.textSecondary)
            }
        }
    }

    private func acquisitionRow(entry: OPDSEntry, feed: OPDSFeed) -> some View {
        NavigationLink {
            OPDSEntryView(
                entry: entry,
                baseURL: feed.baseURL,
                credentials: credentials
            )
        } label: {
            SourcesBookRow(
                title: entry.title,
                author: entry.author,
                details: formats(of: entry)
            ) {
                CatalogRemoteCover(entry: entry, baseURL: feed.baseURL, cornerRadius: DSRadius.sm)
            }
        }
        .accessibilityIdentifier("opdsAcqEntry_\(entry.id)")
    }

    /// Every format the entry offers, on one line.
    private func formats(of entry: OPDSEntry) -> [String] {
        let labels = entry.acquisitionLinks.compactMap { $0.formatLabel }
        return labels.isEmpty ? [] : [labels.joined(separator: " · ")]
    }

    private func loadMoreRow(nextURL: URL) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            if let error = feedState.nextPageError {
                Text("Couldn’t load the next page")
                    .font(DSFont.headline)
                    .foregroundStyle(DSColor.textPrimary)
                    .accessibilityIdentifier("opdsPaginationError")
                Text(error)
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
            }
            Button {
                Task { await loadFeed(url: nextURL, append: true) }
            } label: {
                HStack {
                    if feedState.nextPageError != nil {
                        Text("Retry")
                    } else {
                        Text("Load More")
                    }
                    Spacer()
                    if feedState.isLoading { ProgressView() }
                }
                .contentShape(Rectangle())
            }
            .disabled(feedState.isLoading)
            .accessibilityIdentifier("opdsLoadMore")
        }
    }

    // MARK: - Error State

    private func errorState(_ message: String) -> some View {
        SourcesUnavailableView(
            title: "Failed to Load Catalog",
            systemImage: "exclamationmark.triangle",
            message: message,
            retry: { Task { await loadFeed(url: catalogURL) } }
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("opdsErrorState")
    }

    // MARK: - Loading

    private func loadFeed(url: URL, append: Bool = false) async {
        guard let request = feedState.start(url: url, append: append) else { return }
        do {
            let loaded = try await client.fetchFeed(url: request.url, credentials: credentials)
            feedState.finish(request, result: .success(loaded))
        } catch {
            feedState.finish(request, result: .failure(error))
        }
    }
}
