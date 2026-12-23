// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc.
// Modules/Features/RSS/RSSListView.swift — ReaderStore owns all data and extraction in this host.
import SwiftUI
import NookKit
import UIKit

/// Host: the page behind a comparison that ignores `hideTabs`. SwiftUI cannot compare closures,
/// so each update of the enclosing stack drew the page again; that updated its toolbar, and with
/// it the stack, over 100 times a second without end.
public struct RSSListView: View {
    let hideTabs: @MainActor (AnyView) -> AnyView
    public init(hideTabs: @escaping @MainActor (AnyView) -> AnyView) {
        self.hideTabs = hideTabs
    }

    public var body: some View {
        RSSListPage(hideTabs: hideTabs).equatable()
    }
}

/// Upstream's RSSListView.
struct RSSListPage: View, Equatable {
    private let store = ReaderStore.shared
    /// The same for the page's whole life, so it takes no part in the comparison.
    let hideTabs: @MainActor (AnyView) -> AnyView
    init(hideTabs: @escaping @MainActor (AnyView) -> AnyView) {
        self.hideTabs = hideTabs
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { true }

    @AppStorage("rss_main_feed_hide_read_feeds") private var hideReadFeeds = false
    @AppStorage("rss_main_feed_smart_feeds_expanded") private var smartFeedsExpanded = true
    @AppStorage("rss_main_feed_local_expanded") private var localFeedsExpanded = true

    @State private var expandedFolderIDs: Set<String> = []
    @State private var didSeedExpandedFolders = false
    @State private var showAddSheet = false
    @State private var showAddFolderSheet = false
    @State private var showOPMLImportSheet = false
    @State private var showOPMLExporter = false
    @State private var importMessage = ""
    @State private var showImportResult = false
    @State private var safariURL: InAppWebURL?
    @State private var sourceToEdit: Feed?
    @State private var folderToRename: RSSFolderName?
    @State private var sourceForInfo: Feed?
    @State private var deleteTarget: RSSDeleteTarget?
    @State private var isRefreshingAll = false
    @State private var showSettings = false
    @State private var showOrganize = false
    @State private var pendingOPMLImport: RSSOPMLDeferredImport?
    /// Host: save one web page as an article.
    @State private var showingAddLink = false
    @State private var savedLink: Article?
    @State private var savedArticleID: String?

    private var folders: [String] { store.rssFolders }

    private var visibleFolders: [String] {
        folders.filter { folder in
            !hideReadFeeds || store.unreadCount(inFolder: folder) > 0
        }
    }

    private var rootSources: [Feed] {
        visibleSources(store.rssRootSources)
    }

    /// RSS 訂閱, pushed on the stack of 資源庫 or 探索 (Phase 5 plan, decision 30: no longer a
    /// tab, so no stack of its own).
    var body: some View {
        pageWithSheets
        .sheet(isPresented: $showSettings) {
            RSSSettingsContentView(isPresented: $showSettings)
        }
        .alert(String(localized: "RSS Subscriptions", bundle: .module), isPresented: $showImportResult) {
            Button(String(localized: "OK", bundle: .module), role: .cancel) {}
        } message: {
            Text(importMessage)
        }
        .alert(
            deleteTarget?.title ?? String(localized: "Delete", bundle: .module),
            isPresented: Binding(
                get: { deleteTarget != nil },
                set: { if !$0 { deleteTarget = nil } }
            ),
            presenting: deleteTarget
        ) { target in
            Button(String(localized: "Delete", bundle: .module), role: .destructive) {
                performDelete(target)
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: { target in
            Text(target.message)
        }
        // Host: save one web page, then open it.
        .sheet(isPresented: $showingAddLink, onDismiss: openSavedLink) {
            ArticleSaveLinkSheet(store: store, showingAddLink: $showingAddLink, savedLink: $savedLink)
        }
        .navigationDestination(item: $savedArticleID) { id in
            hideTabs(AnyView(RSSArticleReaderView(articleID: id)))
        }
        .task {
            seedExpandedFoldersIfNeeded()
            await store.bootstrap()
            await store.configureLocalStorageIfNeeded()
            seedExpandedFoldersIfNeeded()
            if !store.isStorageConfigured {
                importMessage = store.errorMessage ?? String(localized: "Could not open article storage.", bundle: .module)
                showImportResult = true
            }
        }
        .onChange(of: store.feedFolders) { _, _ in
            seedExpandedFoldersIfNeeded()
        }
    }

    /// Upstream's one chain of modifiers, in three parts the type checker can take.
    private var pageWithSheets: some View {
        page
        .sheet(isPresented: $showAddSheet) {
            AddRSSSourceSheet(
                isPresented: $showAddSheet,
                store: store,
                folders: folders
            )
        }
        .sheet(isPresented: $showAddFolderSheet) {
            AddRSSFolderSheet(isPresented: $showAddFolderSheet, store: store)
        }
        .sheet(
            isPresented: $showOPMLImportSheet,
            onDismiss: presentPendingOPMLImportAfterSheetDismissal
        ) {
            RSSOPMLImportSheet(
                isPresented: $showOPMLImportSheet,
                onFileCompletion: { result in
                    pendingOPMLImport = .file(result)
                    showOPMLImportSheet = false
                },
                onDataImport: { data in
                    pendingOPMLImport = .data(data)
                    showOPMLImportSheet = false
                }
            )
        }
        .sheet(item: $safariURL) { url in
            RSSSafariView(url: url)
                .ignoresSafeArea()
        }
        .sheet(item: $sourceToEdit) { source in
            EditRSSSourceSheet(source: source, store: store)
        }
        .sheet(isPresented: $showOrganize) {
            RSSOrganizeSheet(store: store)
        }
        .sheet(item: $folderToRename) { folder in
            RenameRSSFolderSheet(folder: folder.name, store: store)
        }
        .sheet(item: $sourceForInfo) { source in
            RSSSourceInfoSheet(source: source, store: store)
        }
        .fileExporter(
            isPresented: $showOPMLExporter,
            document: OPMLDocument(feeds: showOPMLExporter ? store.exportableFeeds : []),
            contentType: .opml,
            defaultFilename: "\(NookHostApp.displayName) Subscriptions.opml"
        ) { reportExportResult($0) }
    }

    private var page: some View {
        Group {
            ZStack {
                DSColor.groupedBackground
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        smartFeedsSection
                        localFeedsSection
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 36)
                }
                .softScrollEdges()
                .scrollIndicators(.visible)
                .modifier(RSSHomeSwipeActionsContainer())
            }
            .navigationTitle(String(localized: "RSS Subscriptions", bundle: .module))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                // Two separate glass pills. A ToolbarSpacer (iOS 26+) breaks the
                // auto-merge so the add (+) and options (…) menus sit in their own
                // glass instead of fusing into one.
                ToolbarItem(placement: .topBarTrailing) {
                    rssAddToolbarControl
                }

                #if compiler(>=6.2)
                if #available(iOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }
                #endif

                ToolbarItem(placement: .topBarTrailing) {
                    rssTopToolbarControl
                }
            }
            .refreshable {
                await refreshAllSources()
            }
            .safeAreaInset(edge: .bottom) {
                if let progress = store.importProgress {
                    RSSRefreshProgressBar(progress: RSSRefreshProgress(completed: progress.completed, total: progress.total))
                } else if isRefreshingAll {
                    RSSRefreshProgressBar(progress: nil)
                }
            }
        }
    }

    private var smartFeedsSection: some View {
        RSSHomeSection(
            title: String(localized: "Subscriptions", bundle: .module),
            unreadCount: 0,
            isExpanded: $smartFeedsExpanded
        ) {
            ForEach(RSSSmartFeedKind.smartFeeds) { smartFeed in
                NavigationLink(destination: hideTabs(AnyView(RSSSmartFeedView(kind: smartFeed, hideTabs: hideTabs)))) {
                    RSSMainFeedRow(
                        title: smartFeed.title,
                        unreadCount: smartFeed.unread(in: store),
                        icon: .system(smartFeed.systemImage, tint: smartFeed.tintColor)
                    )
                }
                .buttonStyle(.plain)
                .contextMenu {
                    if smartFeed.unread(in: store) > 0 {
                        Button {
                            smartFeed.markRead(in: store)
                        } label: {
                            Label(String(localized: "Mark All as Read", bundle: .module), systemImage: "checkmark.circle")
                        }
                    }
                }
                .overlay(alignment: .bottom) {
                    RSSHomeDivider()
                }
            }
        }
    }

    private var localFeedsSection: some View {
        RSSHomeSection(
            title: String(localized: "Local", bundle: .module),
            unreadCount: store.unreadCount(),
            isExpanded: $localFeedsExpanded
        ) {
            if hideReadFeeds && visibleFolders.isEmpty && rootSources.isEmpty && !store.feeds.isEmpty {
                Text(String(localized: "No unread feeds", bundle: .module))
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 14)
            }

            ForEach(visibleFolders, id: \.self) { folder in
                folderRow(folder)
                    .overlay(alignment: .bottom) {
                        RSSHomeDivider()
                    }

                if expandedFolderIDs.contains(folder) {
                    ForEach(visibleSources(store.rssSources(in: folder))) { source in
                        sourceRow(source, indent: 36)
                            .overlay(alignment: .bottom) {
                                RSSHomeDivider()
                            }
                    }
                }
            }

            ForEach(rootSources) { source in
                sourceRow(source, indent: 0)
                    .overlay(alignment: .bottom) {
                        RSSHomeDivider()
                    }
            }
        }
    }

    private func folderRow(_ folder: String) -> some View {
        let isExpanded = expandedFolderIDs.contains(folder)
        let unreadCount = store.unreadCount(inFolder: folder)

        return Button {
            toggleFolder(folder)
        } label: {
            RSSMainFeedFolderRow(
                title: folder,
                unreadCount: unreadCount,
                isExpanded: isExpanded
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            if unreadCount > 0 {
                Button {
                    store.markFeedsRead(ids: store.feeds(inFolder: folder).map(\.id))
                } label: {
                    Label(String(localized: "Mark All as Read", bundle: .module), systemImage: "checkmark.circle")
                }
            }

            Button {
                folderToRename = RSSFolderName(name: folder)
            } label: {
                Label(String(localized: "Rename", bundle: .module), systemImage: "pencil")
            }

            Button(role: .destructive) {
                deleteTarget = .folder(folder)
            } label: {
                Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            folderSwipeActions(folder)
        }
        .accessibilityActions {
            if !RSSHomeRowSwipe.opens {
                folderSwipeActions(folder)
            }
        }
    }

    @ViewBuilder
    private func folderSwipeActions(_ folder: String) -> some View {
        RSSHomeRowAction(title: String(localized: "Delete", bundle: .module), systemImage: "trash", role: .destructive) {
            deleteTarget = .folder(folder)
        }

        RSSHomeRowAction(title: String(localized: "Rename", bundle: .module), systemImage: "pencil") {
            folderToRename = RSSFolderName(name: folder)
        }
        .tint(.orange)
    }

    private func sourceRow(_ source: Feed, indent: CGFloat) -> some View {
        NavigationLink(destination: hideTabs(AnyView(RSSFeedView(source: source, hideTabs: hideTabs)))) {
            RSSMainFeedRow(
                title: source.displayTitle,
                unreadCount: store.unreadCount(feedID: source.id),
                icon: .source(source),
                indent: indent
            )
        }
        .buttonStyle(.plain)
        .tint(.primary)
        .contextMenu {
            // Host: Saved Links belongs to the app: no address to copy, nothing to edit or delete.
            if !ReaderStore.isManagedFeed(source.id) {
                Button {
                    sourceForInfo = source
                } label: {
                    Label(String(localized: "Get Info", bundle: .module), systemImage: "info.circle")
                }

                if let homeURL = InAppWebURL(source.siteURL) {
                    Button {
                        safariURL = homeURL
                    } label: {
                        Label(String(localized: "Open Home Page", bundle: .module), systemImage: "safari")
                    }
                }

                Button {
                    copyURLString(source.feedURL.absoluteString)
                } label: {
                    Label(String(localized: "Copy Feed URL", bundle: .module), systemImage: "doc.on.doc")
                }

                if let homepageURL = InAppWebURL(source.siteURL)?.url.absoluteString {
                    Button {
                        copyURLString(homepageURL)
                    } label: {
                        Label(String(localized: "Copy Home Page URL", bundle: .module), systemImage: "doc.on.doc")
                    }
                }
            }

            if store.unreadCount(feedID: source.id) > 0 {
                Button {
                    store.markFeedsRead(ids: [source.id])
                } label: {
                    Label(String(localized: "Mark All as Read", bundle: .module), systemImage: "checkmark.circle")
                }
            }

            if !ReaderStore.isManagedFeed(source.id) {
                Button {
                    sourceToEdit = source
                } label: {
                    Label(String(localized: "Edit Feed", bundle: .module), systemImage: "pencil")
                }

                Button(role: .destructive) {
                    deleteTarget = .source(source)
                } label: {
                    Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
                }
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            sourceLeadingSwipeActions(source)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            sourceTrailingSwipeActions(source)
        }
        .accessibilityActions {
            if !RSSHomeRowSwipe.opens {
                sourceLeadingSwipeActions(source)
                sourceTrailingSwipeActions(source)
            }
        }
    }

    @ViewBuilder
    private func sourceLeadingSwipeActions(_ source: Feed) -> some View {
        if store.unreadCount(feedID: source.id) > 0 {
            RSSHomeRowAction(title: String(localized: "Mark All as Read", bundle: .module), systemImage: "checkmark.circle") {
                store.markFeedsRead(ids: [source.id])
            }
            .tint(DSColor.swipeAction)
        }
    }

    @ViewBuilder
    private func sourceTrailingSwipeActions(_ source: Feed) -> some View {
        if !ReaderStore.isManagedFeed(source.id) {
            RSSHomeRowAction(title: String(localized: "Delete", bundle: .module), systemImage: "trash", role: .destructive) {
                deleteTarget = .source(source)
            }

            RSSHomeRowAction(title: String(localized: "Edit Feed", bundle: .module), systemImage: "pencil") {
                sourceToEdit = source
            }
            .tint(.orange)
        }
    }

    private func visibleSources(_ sources: [Feed]) -> [Feed] {
        sources.filter { source in
            !hideReadFeeds || store.unreadCount(feedID: source.id) > 0
        }
    }

    private func toggleFolder(_ folder: String) {
        if expandedFolderIDs.contains(folder) {
            expandedFolderIDs.remove(folder)
        } else {
            expandedFolderIDs.insert(folder)
        }
    }

    private func seedExpandedFoldersIfNeeded() {
        guard !didSeedExpandedFolders else {
            expandedFolderIDs.formUnion(store.feedFolders)
            return
        }
        didSeedExpandedFolders = true
        expandedFolderIDs = Set(store.feedFolders)
    }

    private func performDelete(_ target: RSSDeleteTarget) {
        switch target {
        case .source(let source):
            store.removeFeeds(ids: [source.id])
        case .folder(let folder):
            store.removeFolder(folder)
        }
        deleteTarget = nil
    }

    @MainActor
    private func refreshAllSources() async {
        guard !isRefreshingAll, !store.feeds.isEmpty else { return }
        isRefreshingAll = true
        defer { isRefreshingAll = false }
        await store.refreshAllAndWait()
    }

    private func reportExportResult(_ result: Result<URL, Error>) {
        guard case .failure(let error) = result else { return }
        // Dismissing the panel reports as an error, but it is the user's choice, not a failure.
        if (error as? CocoaError)?.code == .userCancelled { return }
        importMessage = String(format: String(localized: "OPML export failed: %@", bundle: .module), error.localizedDescription)
        showImportResult = true
    }

    private func importOPML(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            importOPML(at: url)
        } catch {
            if (error as? CocoaError)?.code == .userCancelled { return }
            importMessage = String(format: String(localized: "OPML import failed: %@", bundle: .module), error.localizedDescription)
            showImportResult = true
        }
    }

    private func importOPMLData(_ data: Data) {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".opml")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            try data.write(to: url)
            importOPML(at: url)
        } catch {
            importMessage = String(format: String(localized: "OPML import failed: %@", bundle: .module), error.localizedDescription)
            showImportResult = true
        }
    }

    /// ReaderStore parses the file, keeps what is already followed as it is and fetches the rest.
    private func importOPML(at url: URL) {
        let feeds = store.parseOPML(at: url).filter(OPMLImporter.isImportable)
        if feeds.isEmpty {
            let reason = store.errorMessage ?? String(localized: "No feeds found in the OPML file.", bundle: .module)
            store.errorMessage = nil
            importMessage = String(format: String(localized: "OPML import failed: %@", bundle: .module), reason)
        } else {
            let known = Set(store.feeds.flatMap { [$0.feedURL.feedIdentityKey, $0.siteURL.feedIdentityKey] })
            let added = feeds.filter { feed in
                !known.contains(feed.feedURL.feedIdentityKey)
                    && !(feed.siteURL.map { known.contains($0.feedIdentityKey) } ?? false)
            }.count
            store.importFeeds(feeds)
            importMessage = String(format: String(localized: "Feeds imported: %d", bundle: .module), added)
        }
        showImportResult = true
    }

    private func copyURLString(_ urlString: String) {
        UIPasteboard.general.string = urlString
    }

    private var rssAddToolbarControl: some View {
        RSSHomeAddMenu(
            isRefreshingAll: isRefreshingAll,
            hasSources: !store.feeds.isEmpty,
            onAddSource: { showAddSheet = true },
            onAddFolder: { showAddFolderSheet = true },
            onSaveLink: { showingAddLink = true },
            onRefresh: { Task { await refreshAllSources() } },
            onImportOPML: { showOPMLImportSheet = true }
        )
        .accessibilityIdentifier("yueduRSSAdd")
    }

    private var rssTopToolbarControl: some View {
        RSSHomeTopMenu(
            hideReadFeeds: hideReadFeeds,
            hasSources: !store.feeds.isEmpty,
            hasUnreadArticles: store.unreadCount() > 0,
            onToggleHideRead: { hideReadFeeds.toggle() },
            onMarkAllRead: { store.markFeedsRead(ids: store.feeds.map(\.id)) },
            onOrganize: { showOrganize = true },
            onExportOPML: { showOPMLExporter = true },
            onSettings: { showSettings = true }
        )
        .accessibilityIdentifier("yueduRSSOptions")
    }

    private func presentPendingOPMLImportAfterSheetDismissal() {
        guard let pendingOPMLImport else { return }
        self.pendingOPMLImport = nil
        switch pendingOPMLImport {
        case .file(let result):
            importOPML(result)
        case .data(let data):
            importOPMLData(data)
        }
    }

    private func openSavedLink() {
        guard let article = savedLink else { return }
        savedLink = nil
        savedArticleID = article.id
    }
}

/// A folder is its name in ReaderStore; `.sheet(item:)` needs something identifiable.
private struct RSSFolderName: Identifiable {
    let name: String
    var id: String { name }
}

private enum RSSOPMLDeferredImport {
    case file(Result<[URL], Error>)
    case data(Data)
}

struct RSSRefreshProgress: Equatable {
    var completed: Int = 0
    var total: Int = 0
}

private enum RSSDeleteTarget: Identifiable {
    case source(Feed)
    case folder(String)

    var id: String {
        switch self {
        case .source(let source):
            return "source-\(source.id)"
        case .folder(let folder):
            return "folder-\(folder)"
        }
    }

    var title: String {
        switch self {
        case .source:
            return String(localized: "Delete Feed", bundle: .module)
        case .folder:
            return String(localized: "Delete Folder", bundle: .module)
        }
    }

    var message: String {
        switch self {
        case .source(let source):
            return String(format: String(localized: "Delete the feed “%@” and its articles?", bundle: .module), source.displayTitle)
        case .folder(let folder):
            return String(format: String(localized: "Delete the folder “%@” and the feeds in it?", bundle: .module), folder)
        }
    }

}
