// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Purpose: OPDS browsing inside the Library page.
// Presentation adapted from CHANG-JUI-LIN/Yuedu-reader cba03375: OPDSImportView.swift and
// PublicLibraryBooksView.swift. Loading, credentials and opening are the host's.
//
// Tapping a book downloads and opens it immediately. EPUB is preferred when an
// entry exposes both EPUB and PDF.

import SwiftUI

private struct CatalogOpenRoute: Identifiable {
    let book: LibraryBookItem
    let isTransient: Bool

    var id: String { book.fingerprintKey }
}

private struct CatalogLocation {
    let url: URL
    let name: String
}

struct HomeCatalogBrowserView: View {
    let catalogURL: URL
    let catalogName: String
    let credentials: OPDSCredentials?
    let viewMode: LibraryViewMode
    let searchQuery: String
    /// Optional stable-shell route; nil keeps the original standalone push.
    let onOpenReader: ((LibraryBookItem, Bool) -> Void)?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private var contentInset: CGFloat { horizontalSizeClass == .compact ? 20 : 32 }

    @Environment(\.bookImporter) private var bookImporter
    @Environment(\.persistenceActor) private var persistenceActor

    @State private var feedState = OPDSFeedLoadState()
    @State private var acquisitionError: String?
    @State private var openingEntryID: String?
    @State private var openedRoute: CatalogOpenRoute?
    @State private var hasStartedInitialLoad = false
    @State private var currentURL: URL
    @State private var currentName: String
    @State private var history: [CatalogLocation] = []

    private let client = OPDSClient()

    init(
        catalogURL: URL,
        catalogName: String,
        credentials: OPDSCredentials?,
        viewMode: LibraryViewMode,
        searchQuery: String,
        onOpenReader: ((LibraryBookItem, Bool) -> Void)? = nil
    ) {
        self.catalogURL = catalogURL
        self.catalogName = catalogName
        self.credentials = credentials
        self.viewMode = viewMode
        self.searchQuery = searchQuery
        self.onOpenReader = onOpenReader
        _currentURL = State(initialValue: catalogURL)
        _currentName = State(initialValue: catalogName)
    }

    var body: some View {
        ZStack {
            DSColor.groupedBackground
                .ignoresSafeArea()

            Group {
                if let error = acquisitionError ?? feedState.errorMessage {
                    errorState(error)
                } else if let feed = feedState.feed {
                    feedContent(feed)
                } else {
                    loadingState
                }
            }
            .tint(DSColor.accent)
        }
        .onAppear {
            guard !hasStartedInitialLoad else { return }
            hasStartedInitialLoad = true
            Task { await loadFeed(url: currentURL) }
        }
        .navigationDestination(
            isPresented: Binding(
                get: { openedRoute != nil },
                set: { if !$0 { openedRoute = nil } }
            )
        ) {
            if let route = openedRoute {
                CatalogTransientReaderView(
                    book: route.book,
                    isTransient: route.isTransient
                )
            }
        }
    }

    // MARK: - Feed content

    @ViewBuilder
    private func feedContent(_ feed: OPDSFeed) -> some View {
        let entries = filteredEntries(feed.entries)

        if entries.isEmpty && !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            emptySearchState
        } else if feed.kind == .navigation {
            navigationFeed(entries: entries, feed: feed)
        } else {
            acquisitionFeed(entries: entries, feed: feed)
        }
    }

    private func navigationFeed(
        entries: [OPDSEntry],
        feed: OPDSFeed
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                pathHeaderIfNeeded

                if !entries.isEmpty {
                    SourcesSectionTitle(title: "Browse")

                    SourcesRowsCard {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            if let navURL = entry.navigationURL(against: feed.baseURL) {
                                Button {
                                    navigate(to: navURL, title: entry.title)
                                } label: {
                                    catalogNavigationRow(entry)
                                }
                                .buttonStyle(.plain)
                            } else {
                                catalogNavigationRow(entry)
                                    .opacity(0.55)
                            }

                            if index < entries.count - 1 {
                                Divider().padding(.leading, SourcesLayout.folderSymbolWidth + DSSpacing.md)
                            }
                        }
                    }
                } else if feed.nextPageURL == nil {
                    SourcesUnavailableView(title: "This catalog is empty", systemImage: "books.vertical")
                }

                loadMoreIfNeeded(feed)
            }
            .padding(.horizontal, contentInset)
            .padding(.bottom, DSSpacing.xl)
        }
        .refreshable {
            await loadFeed(url: currentURL)
        }
    }

    private func acquisitionFeed(
        entries: [OPDSEntry],
        feed: OPDSFeed
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                pathHeaderIfNeeded
                SourcesSectionTitle(title: "Books")

                switch viewMode {
                case .grid:
                    SourcesBooksGrid {
                        ForEach(entries, id: \.id) { entry in
                            catalogGridButton(entry: entry, feed: feed)
                        }
                    }
                case .list:
                    SourcesRowsCard {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            catalogListButton(entry: entry, feed: feed)

                            if index < entries.count - 1 {
                                Divider().padding(.leading, SourcesLayout.listCoverWidth + DSSpacing.md)
                            }
                        }
                    }
                }

                loadMoreIfNeeded(feed)
            }
            .padding(.horizontal, contentInset)
            .padding(.bottom, DSSpacing.xl)
        }
        .refreshable {
            await loadFeed(url: currentURL)
        }
    }

    private func catalogGridButton(
        entry: OPDSEntry,
        feed: OPDSFeed
    ) -> some View {
        Button {
            guard openingEntryID == nil else { return }
            Task { await open(entry: entry, baseURL: feed.baseURL) }
        } label: {
            CatalogBookCard(
                entry: entry,
                baseURL: feed.baseURL,
                isOpening: openingEntryID == entry.id
            )
        }
        .buttonStyle(ExploreTileButtonStyle())
        .disabled(openingEntryID != nil)
        .contextMenu {
            Button {
                Task { await saveWithoutOpening(entry: entry, baseURL: feed.baseURL) }
            } label: {
                Label("Save to Library", systemImage: "square.and.arrow.down")
            }
        }
        .accessibilityLabel("Open \(entry.title)")
    }

    private func catalogListButton(
        entry: OPDSEntry,
        feed: OPDSFeed
    ) -> some View {
        Button {
            guard openingEntryID == nil else { return }
            Task { await open(entry: entry, baseURL: feed.baseURL) }
        } label: {
            CatalogBookRow(
                entry: entry,
                baseURL: feed.baseURL,
                isOpening: openingEntryID == entry.id
            )
        }
        .buttonStyle(.plain)
        .disabled(openingEntryID != nil)
        .contextMenu {
            Button {
                Task { await saveWithoutOpening(entry: entry, baseURL: feed.baseURL) }
            } label: {
                Label("Save to Library", systemImage: "square.and.arrow.down")
            }
        }
        .accessibilityLabel("Open \(entry.title)")
    }

    // MARK: - Shared Library-language chrome

    @ViewBuilder
    private var pathHeaderIfNeeded: some View {
        if !history.isEmpty {
            HStack(spacing: DSSpacing.xs) {
                Button(action: goBack) {
                    Image(systemName: "chevron.backward")
                        .font(DSFont.headline)
                        .foregroundStyle(DSColor.accent)
                        .frame(width: DSLayout.minimumTapTarget, height: DSLayout.minimumTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("Back")
                .accessibilityIdentifier("catalogBackButton")

                Text(currentName)
                    .font(DSFont.headline)
                    .foregroundStyle(DSColor.textPrimary)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
        }
    }

    private func catalogNavigationRow(_ entry: OPDSEntry) -> some View {
        HStack(spacing: DSSpacing.sm) {
            SourcesFolderRow(title: entry.title, summary: entry.summary)
            SourcesDisclosureMark()
        }
        .padding(.vertical, DSSpacing.md)
        .frame(minHeight: DSLayout.minimumTapTarget)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func loadMoreIfNeeded(_ feed: OPDSFeed) -> some View {
        if let nextURL = feed.nextPageURL {
            SourcesLoadMore(isLoading: feedState.isLoading, error: feedState.nextPageError,
                            identifier: "opdsLoadMore") {
                Task { await loadFeed(url: nextURL, append: true) }
            }
        }
    }

    private var loadingState: some View {
        ProgressView("Loading catalog…")
            .foregroundStyle(DSColor.textSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorState(_ message: String) -> some View {
        SourcesUnavailableView(
            title: "Catalog Error", systemImage: "exclamationmark.triangle", message: message,
            retry: { Task { await loadFeed(url: currentURL) } }
        )
    }

    private var emptySearchState: some View {
        SourcesUnavailableView(title: "No Matching Books", systemImage: "magnifyingglass")
    }

    // MARK: - Navigation

    private func navigate(to url: URL, title: String) {
        history.append(CatalogLocation(url: currentURL, name: currentName))
        currentURL = url
        currentName = title
        feedState = OPDSFeedLoadState()
        acquisitionError = nil
        Task { await loadFeed(url: url) }
    }

    private func goBack() {
        guard let previous = history.popLast() else { return }
        currentURL = previous.url
        currentName = previous.name
        feedState = OPDSFeedLoadState()
        acquisitionError = nil
        Task { await loadFeed(url: previous.url) }
    }

    // MARK: - Loading

    private func loadFeed(url: URL, append: Bool = false) async {
        guard let request = feedState.start(url: url, append: append) else { return }
        acquisitionError = nil

        do {
            let loaded = try await client.fetchFeed(url: request.url, credentials: credentials)
            feedState.finish(request, result: .success(loaded))
        } catch {
            feedState.finish(request, result: .failure(error))
        }
    }

    private func filteredEntries(_ entries: [OPDSEntry]) -> [OPDSEntry] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return entries }

        return entries.filter { entry in
            entry.title.localizedCaseInsensitiveContains(query)
                || (entry.author?.localizedCaseInsensitiveContains(query) == true)
                || (entry.summary?.localizedCaseInsensitiveContains(query) == true)
        }
    }

    // MARK: - Open / save

    private func open(entry: OPDSEntry, baseURL: URL?) async {
        await acquire(entry: entry, baseURL: baseURL, openAfterImport: true)
    }

    private func saveWithoutOpening(entry: OPDSEntry, baseURL: URL?) async {
        await acquire(entry: entry, baseURL: baseURL, openAfterImport: false)
    }

    private func acquire(
        entry: OPDSEntry,
        baseURL: URL?,
        openAfterImport: Bool
    ) async {
        guard let link = Self.preferredAcquisitionLink(for: entry) else {
            acquisitionError = String(localized: "This entry has no supported EPUB or PDF download.")
            return
        }
        guard let downloadURL = link.resolvedHref(against: baseURL) else {
            acquisitionError = String(localized: "The catalog returned an invalid download URL.")
            return
        }
        guard let bookImporter, let persistenceActor else {
            acquisitionError = String(localized: "The book importer is unavailable.")
            return
        }

        openingEntryID = entry.id
        defer { openingEntryID = nil }

        var namedTempURL: URL?

        do {
            let downloadedURL = try await client.downloadBook(
                url: downloadURL,
                credentials: credentials
            )

            let ext = Self.fileExtension(for: link)
            let target = FileManager.default.temporaryDirectory
                .appendingPathComponent("vreader-catalog-\(UUID().uuidString)")
                .appendingPathExtension(ext)
            namedTempURL = target

            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: downloadedURL, to: target)

            let result = try await bookImporter.importFile(
                at: target,
                source: .localCopy,
                titleOverride: entry.title
            )

            let books = try await persistenceActor.fetchAllLibraryBooks()
            guard let book = books.first(where: { $0.fingerprintKey == result.fingerprintKey }) else {
                throw CatalogOpenError.importedBookNotFound
            }

            if openAfterImport {
                let isTransient = !result.isDuplicate
                if isTransient {
                    CatalogTransientStore.mark(book.fingerprintKey)
                }
                if let onOpenReader {
                    onOpenReader(book, isTransient)
                } else {
                    openedRoute = CatalogOpenRoute(
                        book: book,
                        isTransient: isTransient
                    )
                }
            } else {
                CatalogTransientStore.unmark(book.fingerprintKey)
                NotificationCenter.default.post(
                    name: .bookDidImport,
                    object: nil,
                    userInfo: ["fingerprintKey": book.fingerprintKey]
                )
            }
        } catch {
            acquisitionError = error.localizedDescription
        }

        if let namedTempURL {
            try? FileManager.default.removeItem(at: namedTempURL)
        }
    }

    /// EPUB wins when a catalog happens to advertise more than one supported
    /// acquisition. Most catalogs are single-format, so this is usually a no-op.
    static func preferredAcquisitionLink(for entry: OPDSEntry) -> OPDSLink? {
        let links = entry.acquisitionLinks

        if let epub = links.first(where: { link in
            link.type?.localizedCaseInsensitiveContains("epub") == true
                || URL(string: link.href)?.pathExtension.lowercased() == "epub"
        }) {
            return epub
        }

        if let pdf = links.first(where: { link in
            link.type?.localizedCaseInsensitiveContains("pdf") == true
                || URL(string: link.href)?.pathExtension.lowercased() == "pdf"
        }) {
            return pdf
        }

        return links.first
    }

    static func fileExtension(for link: OPDSLink) -> String {
        if let type = link.type {
            if type.localizedCaseInsensitiveContains("epub") { return "epub" }
            if type.localizedCaseInsensitiveContains("pdf") { return "pdf" }
            if type.localizedCaseInsensitiveContains("mobi") { return "mobi" }
        }

        let ext = URL(string: link.href)?.pathExtension.lowercased() ?? ""
        return ext.isEmpty ? "epub" : ext
    }
}

private enum CatalogOpenError: LocalizedError {
    case importedBookNotFound

    var errorDescription: String? {
        switch self {
        case .importedBookNotFound:
            return String(localized: "The book downloaded successfully but could not be opened.")
        }
    }
}
