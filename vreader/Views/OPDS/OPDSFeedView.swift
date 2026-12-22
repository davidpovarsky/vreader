// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/Bookshelf/
// OPDSImportView.swift (OPDSFeedRoute, OPDSFeedView) and, for its grid, Modules/Features/Explore/
// PublicLibrary/PublicLibraryBooksView.swift (PublicLibraryFeedView).
// Host: the search narrows the entries already loaded, as the host's client has no OpenSearch;
// a failed next page says so beside its button; the grid is a choice in the page's menu.
//
// The app's one feed browser: the Sources page, the catalogs' sheet and the sidebar open it.
//
// @coordinates-with: OPDSClient.swift, OPDSModels.swift, OPDSBookDetailView.swift,
//   CatalogActionModel.swift

import SwiftUI

/// Feed routes freeze the selected location rather than resolving a live list. Credentials are
/// looked up by the catalog's id, never carried.
struct OPDSFeedRoute: Hashable {
    let catalogID: UUID
    let url: URL
    let title: String

    init(catalogID: UUID, url: URL, title: String) {
        self.catalogID = catalogID
        self.url = url
        self.title = title
    }

    /// A saved catalog's root feed; nil when its address is none.
    init?(catalog: OPDSSavedCatalog) {
        guard let url = OPDSCatalogStore.normalizedURL(catalog.url) else { return nil }
        self.init(catalogID: catalog.id, url: url, title: catalog.name)
    }
}

struct OPDSFeedView: View {
    let route: OPDSFeedRoute
    /// The sidebar's catalog, at the root of its tab, carries a tab root's title.
    var isTabRoot = false

    @ObservedObject private var store = OPDSCatalogStore.shared
    @StateObject private var actions = CatalogActionModel()
    @Environment(\.bookImporter) private var bookImporter
    @Environment(\.persistenceActor) private var persistenceActor
    @AppStorage("vreader.yuedu.sources.feedShowsGrid") private var showsGrid = false
    @State private var feedState = OPDSFeedLoadState()
    @State private var searchText = ""
    // Bug #170 / GH #529: flipped synchronously in `.onAppear`, before the request starts, so
    // coming back from a book neither reloads the feed nor races its next page. `.task` was
    // cancelled at once inside a sheet's stack.
    @State private var hasStartedInitialLoad = false

    private let client = OPDSClient()

    private var credentials: OPDSCredentials? { store.credentials(id: route.catalogID) }

    private var entries: [OPDSEntry] {
        let entries = feedState.feed?.entries ?? []
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return entries }
        return entries.filter {
            $0.title.localizedStandardContains(query)
                || $0.author?.localizedStandardContains(query) == true
                || $0.summary?.localizedStandardContains(query) == true
        }
    }

    var body: some View {
        content
            .overlay { placeholder }
            .modifier(OPDSFeedTitle(title: route.title, isTabRoot: isTabRoot))
            .searchable(text: $searchText, prompt: sourcesText("Filter this catalog"))
            .keepsBarWhileSearching()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { menu }
            }
            .refreshable { await load(url: route.url) }
            .onAppear {
                guard !hasStartedInitialLoad else { return }
                hasStartedInitialLoad = true
                Task { await load(url: route.url) }
            }
            .catalogReader(actions)
            .onDisappear { actions.cancelForDisappearance() }
            // Only a row's own long-press actions act on this page, so only they report here.
            .alert(sourcesText("Couldn’t complete the action"), isPresented: Binding(
                get: { actions.failed && actions.message != nil },
                set: { if !$0 { actions.clearMessage() } }
            )) {
                Button("OK") { actions.clearMessage() }
            } message: {
                Text(actions.message ?? "")
            }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        let shown = entries
        if showsGrid && shown.contains(where: { !$0.acquisitionLinks.isEmpty }) {
            grid(shown)
        } else {
            list(shown)
        }
    }

    private func list(_ shown: [OPDSEntry]) -> some View {
        List {
            if let error = feedState.errorMessage {
                Section { errorRows(error) }
                    .sourcesSectionSurface()
            }
            Section {
                ForEach(shown, id: \.id) { entry in row(for: entry) }
                if feedState.feed?.nextPageURL != nil { nextPageRow }
            }
            .sourcesSectionSurface()
        }
        .sourcesPageSurface()
        .accessibilityIdentifier("opdsFeedList")
    }

    private func grid(_ shown: [OPDSEntry]) -> some View {
        ScrollView {
            LazyVStack(spacing: DSSpacing.lg) {
                if let error = feedState.errorMessage {
                    VStack(spacing: DSSpacing.sm) { errorRows(error) }
                        .padding(.horizontal, SourcesLayout.publicLibraryMargin)
                }
                PublicLibraryBooksGrid {
                    ForEach(shown, id: \.id) { entry in
                        if let folder = folderRoute(of: entry) {
                            NavigationLink { OPDSFeedView(route: folder) } label: { folderLabel(entry) }
                                .buttonStyle(ExploreTileButtonStyle())
                                .accessibilityIdentifier("opdsNavEntry_\(entry.id)")
                        } else {
                            bookLink(entry) {
                                PublicLibraryBookCard(title: entry.title, author: entry.author,
                                                      detail: formats(of: entry), isBusy: isBusy(entry)) {
                                    cover(of: entry)
                                }
                            }
                            .buttonStyle(ExploreTileButtonStyle())
                        }
                    }
                }
                if feedState.feed?.nextPageURL != nil {
                    nextPageRow
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .padding(.horizontal, SourcesLayout.publicLibraryMargin)
                }
            }
            .padding(.bottom, DSSpacing.xxl)
        }
        .sourcesPageSurface()
        .accessibilityIdentifier("opdsFeedGrid")
    }

    @ViewBuilder
    private var placeholder: some View {
        if feedState.errorMessage == nil {
            if feedState.isLoading && feedState.feed == nil {
                ProgressView("Loading catalog...")
                    .accessibilityIdentifier("opdsCatalogLoading")
            } else if let feed = feedState.feed, feed.entries.isEmpty, feed.nextPageURL == nil {
                ContentUnavailableView("This catalog is empty", systemImage: "books.vertical")
            } else if feedState.feed != nil, entries.isEmpty, !searchText.isEmpty {
                ContentUnavailableView.search(text: searchText)
            }
        }
    }

    // MARK: Rows

    @ViewBuilder
    private func errorRows(_ error: String) -> some View {
        Label(error, systemImage: "exclamationmark.triangle")
            .foregroundStyle(DSColor.textSecondary)
            .accessibilityIdentifier("opdsErrorState")
        Button("Retry") { Task { await load(url: route.url) } }
            .disabled(feedState.isLoading)
    }

    @ViewBuilder
    private var nextPageRow: some View {
        if let error = feedState.nextPageError {
            Label {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text("Couldn’t load the next page")
                        .foregroundStyle(DSColor.textPrimary)
                        .accessibilityIdentifier("opdsPaginationError")
                    Text(error)
                        .font(DSFont.caption)
                        .foregroundStyle(DSColor.textSecondary)
                }
            } icon: {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(DSColor.textSecondary)
            }
        }
        Button {
            guard let next = feedState.feed?.nextPageURL else { return }
            Task { await load(url: next, append: true) }
        } label: {
            HStack {
                if feedState.nextPageError == nil { Text("Load More") } else { Text("Retry") }
                Spacer()
                if feedState.isLoading { ProgressView() }
            }
        }
        .disabled(feedState.isLoading)
        .accessibilityIdentifier("opdsLoadMore")
    }

    @ViewBuilder
    private func row(for entry: OPDSEntry) -> some View {
        if let folder = folderRoute(of: entry) {
            NavigationLink { OPDSFeedView(route: folder) } label: { folderLabel(entry) }
                .accessibilityIdentifier("opdsNavEntry_\(entry.id)")
        } else if entry.acquisitionLinks.isEmpty {
            // Neither a feed nor a format: nowhere to go, shown as it is.
            bookLabel(entry)
        } else {
            bookLink(entry) { bookLabel(entry) }
        }
    }

    private func folderRoute(of entry: OPDSEntry) -> OPDSFeedRoute? {
        guard entry.acquisitionLinks.isEmpty,
              let url = entry.navigationURL(against: feedState.feed?.baseURL), url.isWebAddress else { return nil }
        return OPDSFeedRoute(catalogID: route.catalogID, url: url, title: entry.title)
    }

    @ViewBuilder
    private func folderLabel(_ entry: OPDSEntry) -> some View {
        if entry.coverURL(against: feedState.feed?.baseURL) != nil {
            HStack(spacing: DSSpacing.md) {
                listCover(of: entry)
                Text(entry.title).foregroundStyle(DSColor.textPrimary)
            }
        } else {
            Label {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(entry.title).foregroundStyle(DSColor.textPrimary)
                    if let summary = entry.summary, !summary.isEmpty {
                        Text(summary).font(DSFont.caption).foregroundStyle(DSColor.textSecondary).lineLimit(2)
                    }
                }
                .multilineTextAlignment(.leading)
            } icon: {
                Image(systemName: "folder.fill")
            }
        }
    }

    private func bookLabel(_ entry: OPDSEntry) -> some View {
        HStack(spacing: DSSpacing.md) {
            listCover(of: entry)
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(entry.title).foregroundStyle(DSColor.textPrimary).lineLimit(2)
                if let author = entry.author {
                    Text(author).font(DSFont.caption).foregroundStyle(DSColor.textSecondary).lineLimit(1)
                }
                Text(formats(of: entry)).font(DSFont.caption).foregroundStyle(DSColor.textSecondary).lineLimit(1)
                if actions.savedItemIDs.contains(entry.id) {
                    Text(sourcesText("In the library")).font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                }
            }
            .multilineTextAlignment(.leading)
            if isBusy(entry) {
                Spacer(minLength: 0)
                ProgressView()
            }
        }
    }

    /// A book opens its page; a long press reads or saves it at once, in its preferred format.
    private func bookLink<Label: View>(_ entry: OPDSEntry, @ViewBuilder label: () -> Label) -> some View {
        let item = OPDSBookItem(entry: entry, baseURL: feedState.feed?.baseURL)
        return NavigationLink {
            OPDSBookDetailView(item: item, catalogID: route.catalogID)
        } label: {
            label()
        }
        .contextMenu {
            if let format = item.preferredFormat, format.isSupported {
                Button { begin(.read, item: item, format: format) } label: {
                    SwiftUI.Label(sourcesText("Start reading"), systemImage: "book")
                }
                Button { begin(.addToLibrary, item: item, format: format) } label: {
                    SwiftUI.Label("Save to Library", systemImage: "square.and.arrow.down")
                }
            }
        }
        .accessibilityIdentifier("opdsAcqEntry_\(entry.id)")
    }

    private func cover(of entry: OPDSEntry) -> some View {
        RemoteBookCover(url: entry.coverURL(against: feedState.feed?.baseURL), title: entry.title, author: entry.author,
                        credentials: credentials)
    }

    private func listCover(of entry: OPDSEntry) -> some View {
        cover(of: entry)
            .frame(width: SourcesLayout.listCoverWidth, height: SourcesLayout.listCoverHeight)
            .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm))
            .accessibilityHidden(true)
    }

    /// Every format the entry offers, on one line, or that none of them can be read here.
    private func formats(of entry: OPDSEntry) -> String {
        let formats = OPDSBookItem(entry: entry, baseURL: feedState.feed?.baseURL).formats
        guard formats.contains(where: \.isSupported) else { return sourcesText("This format can’t be read here") }
        return formats.map(\.name).joined(separator: " · ")
    }

    private func isBusy(_ entry: OPDSEntry) -> Bool { actions.activeItemID == entry.id }

    // MARK: Menu

    private var menu: some View {
        Menu {
            if let catalog = store.catalog(id: route.catalogID) {
                NavigationLink {
                    OPDSCatalogEditor(catalog: catalog)
                } label: {
                    Label("Edit Catalog", systemImage: "slider.horizontal.3")
                }
                Divider()
            }
            Toggle(isOn: $showsGrid) {
                Label(sourcesText("Grid"), systemImage: "square.grid.2x2")
            }
        } label: {
            Label(sourcesText("Catalog actions"), systemImage: "ellipsis").labelStyle(.iconOnly)
        }
        .accessibilityIdentifier("opdsFeedActions")
    }

    // MARK: Work

    private func begin(_ action: CatalogActionModel.Action, item: OPDSBookItem, format: OPDSBookFormat) {
        actions.begin(action, itemID: item.id, title: item.title, importer: bookImporter, persistence: persistenceActor,
                      download: format.download(client: client, credentials: credentials))
    }

    private func load(url: URL, append: Bool = false) async {
        guard let request = feedState.start(url: url, append: append) else { return }
        do {
            let loaded = try await client.fetchFeed(url: request.url, credentials: credentials)
            feedState.finish(request, result: .success(loaded))
        } catch {
            feedState.finish(request, result: .failure(error))
        }
    }
}

private struct OPDSFeedTitle: ViewModifier {
    let title: String
    let isTabRoot: Bool

    func body(content: Content) -> some View {
        if isTabRoot {
            content.rootTabTitle(title, onScroll: .fadesTitle, style: .scope, identifier: "readrLibraryTitle",
                                 containerIdentifier: "readrLibraryHeader")
        } else {
            content
                .navigationTitle(title)
                .toolbarTitleDisplayMode(.inline)
        }
    }
}
