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
        .modifier(ReadrFormStyle())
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
            ForEach(Array(feed.entries.enumerated()), id: \.element.id) { _, entry in
                if feed.kind == .navigation {
                    navigationRow(entry: entry, feed: feed)
                } else {
                    acquisitionRow(entry: entry, feed: feed)
                }
            }
            .listRowBackground(ReadrDesign.paper)

            if let nextURL = feed.nextPageURL {
                loadMoreRow(nextURL: nextURL)
            }
        }
        .listStyle(.plain)
        .modifier(ReadrFormStyle())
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
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.title)
                            .font(.body)
                        if let summary = entry.summary {
                            Text(summary)
                                .font(.caption)
                                .foregroundStyle(ReadrDesign.muted)
                                .lineLimit(2)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .accessibilityIdentifier("opdsNavEntry_\(entry.id)")
            } else {
                Text(entry.title)
                    .foregroundStyle(ReadrDesign.muted)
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
            HStack(spacing: 12) {
                // Cover thumbnail
                if let coverURL = entry.coverURL(against: feed.baseURL) {
                    AsyncImage(url: coverURL) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(.quaternary)
                    }
                    .frame(width: 48, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.title)
                        .font(.body)
                        .lineLimit(2)
                    if let author = entry.author {
                        Text(author)
                            .font(.caption)
                            .foregroundStyle(ReadrDesign.muted)
                    }
                    if !entry.acquisitionLinks.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(
                                Array(entry.acquisitionLinks.enumerated()),
                                id: \.offset
                            ) { _, link in
                                if let label = link.formatLabel {
                                    Text(label)
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(.fill.tertiary)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .accessibilityIdentifier("opdsAcqEntry_\(entry.id)")
    }

    private func loadMoreRow(nextURL: URL) -> some View {
        VStack(spacing: 8) {
            if let error = feedState.nextPageError {
                Text("Couldn’t load the next page")
                    .font(.headline)
                    .accessibilityIdentifier("opdsPaginationError")
                Text(error)
                    .font(.caption)
                    .foregroundStyle(ReadrDesign.muted)
            }
            Button {
                Task { await loadFeed(url: nextURL, append: true) }
            } label: {
                HStack {
                    Spacer()
                    if feedState.isLoading {
                        ProgressView()
                    } else if feedState.nextPageError != nil {
                        Text("Retry")
                    } else {
                        Text("Load More")
                    }
                    Spacer()
                }
            }
            .disabled(feedState.isLoading)
            .accessibilityIdentifier("opdsLoadMore")
        }
    }

    // MARK: - Error State

    private func errorState(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(ReadrDesign.muted)

            Text("Failed to Load Catalog")
                .font(.headline)

            Text(message)
                .font(.body)
                .foregroundStyle(ReadrDesign.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Button("Retry") {
                Task { await loadFeed(url: catalogURL) }
            }
            .buttonStyle(.borderedProminent)
        }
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
