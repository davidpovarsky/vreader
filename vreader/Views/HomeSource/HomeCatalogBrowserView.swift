// Purpose: OPDS browsing inside the Library visual system.
//
// This feature reuses the original Library shell instead of inventing a second
// interface: warm-paper background, Source Serif titles, the same 3-column grid,
// the same list-card proportions, the same spacing/tokens, and the same accent.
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var contentInset: CGFloat { horizontalSizeClass == .compact ? 20 : 36 }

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
            LibraryCardTokens.shellBackground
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
            VStack(alignment: .leading, spacing: 14) {
                pathHeaderIfNeeded
                sectionTitle(String(localized: "Browse"))

                VStack(spacing: 0) {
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
                            Divider()
                                .overlay(LibraryCardTokens.listRowDivider)
                                .padding(.leading, LibraryCardTokens.rowCoverWidth + 12)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .background(LibraryCardTokens.listCardBackground)
                .clipShape(RoundedRectangle(
                    cornerRadius: LibraryCardTokens.listCardCornerRadius,
                    style: .continuous
                ))

                loadMoreIfNeeded(feed)
            }
            .padding(.horizontal, contentInset)
            .padding(.bottom, 24)
        }
        .refreshable {
            await loadFeed(url: currentURL)
        }
    }

    @ViewBuilder
    private func acquisitionFeed(
        entries: [OPDSEntry],
        feed: OPDSFeed
    ) -> some View {
        switch viewMode {
        case .grid:
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    pathHeaderIfNeeded
                    sectionTitle(String(localized: "Books"))

                    LazyVGrid(
                        columns: [GridItem(.adaptive(
                            minimum: dynamicTypeSize.isAccessibilitySize ? 220 : (horizontalSizeClass == .compact ? 140 : 158),
                            maximum: dynamicTypeSize.isAccessibilitySize ? 320 : (horizontalSizeClass == .compact ? 200 : 220)
                        ), spacing: horizontalSizeClass == .compact ? 20 : 26, alignment: .top)],
                        alignment: .leading,
                        spacing: 30
                    ) {
                        ForEach(entries, id: \.id) { entry in
                            catalogGridButton(entry: entry, feed: feed)
                        }
                    }

                    loadMoreIfNeeded(feed)
                }
                .padding(.horizontal, contentInset)
                .padding(.bottom, 24)
            }
            .refreshable {
                await loadFeed(url: currentURL)
            }

        case .list:
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    pathHeaderIfNeeded
                    sectionTitle(String(localized: "Books"))

                    VStack(spacing: 0) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            catalogListButton(entry: entry, feed: feed)

                            if index < entries.count - 1 {
                                Divider()
                                    .overlay(LibraryCardTokens.listRowDivider)
                                    .padding(.leading, LibraryCardTokens.rowCoverWidth + 12)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .background(LibraryCardTokens.listCardBackground)
                    .clipShape(RoundedRectangle(
                        cornerRadius: LibraryCardTokens.listCardCornerRadius,
                        style: .continuous
                    ))

                    loadMoreIfNeeded(feed)
                }
                .padding(.horizontal, contentInset)
                .padding(.bottom, 24)
            }
            .refreshable {
                await loadFeed(url: currentURL)
            }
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
            HStack(spacing: 10) {
                LibraryPillButton(
                    systemImage: "chevron.left",
                    accessibilityLabel: String(localized: "Back"),
                    accessibilityIdentifier: "catalogBackButton",
                    action: goBack
                )

                Text(currentName)
                    .readrLibraryTitle(LibraryCardTokens.sectionHeaderFontSize)
                    .fontWeight(.semibold)
                    .foregroundStyle(LibraryCardTokens.ink)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .readrLibraryTitle(LibraryCardTokens.sectionHeaderFontSize)
            .fontWeight(.semibold)
            .foregroundStyle(LibraryCardTokens.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private func catalogNavigationRow(_ entry: OPDSEntry) -> some View {
        HStack(spacing: LibraryCardTokens.rowContentSpacing) {
            Image(systemName: "books.vertical")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(LibraryCardTokens.navIconTint)
                .frame(
                    width: LibraryCardTokens.rowCoverWidth,
                    height: LibraryCardTokens.rowCoverHeight
                )
                .background(
                    RoundedRectangle(cornerRadius: LibraryCardTokens.rowCoverCornerRadius)
                        .fill(LibraryCardTokens.navPillBackground)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .readrLibraryTitle(LibraryCardTokens.rowTitleFontSize)
                    .fontWeight(.semibold)
                    .foregroundStyle(LibraryCardTokens.ink)
                    .lineLimit(2)

                if let summary = entry.summary {
                    Text(summary)
                        .font(.system(size: LibraryCardTokens.rowAuthorFontSize))
                        .foregroundStyle(LibraryCardTokens.subText)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(LibraryCardTokens.subText)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func loadMoreIfNeeded(_ feed: OPDSFeed) -> some View {
        if let nextURL = feed.nextPageURL {
            VStack(spacing: 8) {
                if let error = feedState.nextPageError {
                    Text("Couldn’t load the next page")
                        .font(.headline)
                        .accessibilityIdentifier("opdsPaginationError")
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(LibraryCardTokens.subText)
                }
                Button {
                    Task { await loadFeed(url: nextURL, append: true) }
                } label: {
                    HStack(spacing: 8) {
                        if feedState.isLoading {
                            ProgressView()
                                .controlSize(.small)
                            Text("Loading…")
                        } else if feedState.nextPageError != nil {
                            Text("Retry")
                        } else {
                            Text("Load More")
                        }
                    }
                    .font(.system(size: LibraryCardTokens.subtitleFontSize, weight: .medium))
                    .foregroundStyle(LibraryCardTokens.seeAllAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .disabled(feedState.isLoading)
                .accessibilityIdentifier("opdsLoadMore")
            }
        }
    }

    private var loadingState: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
                .tint(LibraryCardTokens.accent)

            Text("Loading catalog…")
                .font(.system(size: LibraryCardTokens.subtitleFontSize))
                .foregroundStyle(LibraryCardTokens.subText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 56))
                .foregroundStyle(LibraryCardTokens.subText)

            Text("Catalog Error")
                .readrLibraryTitle(22)
                .fontWeight(.semibold)
                .foregroundStyle(LibraryCardTokens.ink)

            Text(message)
                .font(.body)
                .foregroundStyle(LibraryCardTokens.subText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Button("Retry") {
                Task { await loadFeed(url: currentURL) }
            }
            .buttonStyle(.borderedProminent)
            .tint(LibraryCardTokens.accent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptySearchState: some View {
        VStack(spacing: 18) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundStyle(LibraryCardTokens.subText)

            Text("No Matching Books")
                .readrLibraryTitle(22)
                .fontWeight(.semibold)
                .foregroundStyle(LibraryCardTokens.ink)

        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
