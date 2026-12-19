// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc.
// Modules/Features/RSS/ — ReaderStore owns all data and extraction in this host.
import SwiftUI
import NookKit

public struct RSSListView: View {
    private let store = ReaderStore.shared
    let hideTabs: @MainActor (AnyView) -> AnyView
    public init(hideTabs: @escaping @MainActor (AnyView) -> AnyView) {
        self.hideTabs = hideTabs
    }
    @State private var tour = TourCoordinator()
    @State private var tabChrome = TabBarChrome()
    @State private var showManage = false
    @State private var showSettings = false
    @State private var importing = false
    @State private var showingAddFeed = false
    @State private var savedArticleID: String?
    @State private var showingAddLink = false
    @State private var errorText: String?
    @State private var savedLink: Article?
    @AppStorage("rss_main_feed_hide_read_feeds") private var hideReadFeeds = false
    @AppStorage("rss_main_feed_smart_feeds_expanded") private var smartFeedsExpanded = true
    @AppStorage("rss_main_feed_local_expanded") private var localFeedsExpanded = true

    @State private var expandedFolderIDs: Set<String> = []

    private var visibleFolders: [String] {
        store.feedFolders.filter { !hideReadFeeds || store.unreadCount(inFolder: $0) > 0 }
    }
    private var rootSources: [Feed] {
        visibleSources(store.feeds.filter { $0.folderName.isEmpty || !store.feedFolders.contains($0.folderName) })
    }
    private func visibleSources(_ feeds: [Feed]) -> [Feed] {
        feeds.filter { !hideReadFeeds || store.unreadCount(feedID: $0.id) > 0 }
    }

    /// RSS 訂閱, pushed on the stack of 資源庫 or 探索 (Phase 5 plan, decision 30: no longer a
    /// tab, so no stack of its own).
    public var body: some View {
        Group {
            ZStack {
                Color(.systemGroupedBackground)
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

            .refreshable { await store.refreshAllAndWait() }
            .task {
                await store.bootstrap()
                await store.configureLocalStorageIfNeeded()
                errorText = store.isStorageConfigured ? nil : store.errorMessage ?? String(localized: "Could not open article storage.", bundle: .module)
            }
            .navigationDestination(isPresented: $showSettings) { hideTabs(AnyView(ArticleReaderSettingsView())) }
            .navigationDestination(isPresented: $showManage) { hideTabs(AnyView(FeedsTab(store: store))) }
            .navigationDestination(item: $savedArticleID) { id in hideTabs(AnyView(RSSArticleReaderView(articleID: id))) }
        }
        .environment(tour)
        .environment(tabChrome)
        .safeAreaInset(edge: .top, spacing: 0) { ImportProgressBanner(store: store) }
        .modifier(OPMLImporter(store: store, importing: $importing))
        .sheet(isPresented: $showingAddFeed) {
            AddFeedView(folders: store.feedFolders) { url, folder in
                try await store.addFeed(urlString: url, toFolder: folder)
            }
        }
        .sheet(isPresented: $showingAddLink, onDismiss: openSavedLink) {
            ArticleSaveLinkSheet(store: store, showingAddLink: $showingAddLink, savedLink: $savedLink)
        }
        .alert(String(localized: "Articles", bundle: .module), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button(String(localized: "OK", bundle: .module), role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }


    private var rssAddToolbarControl: some View {
        Menu {
            Button(String(localized: "Add Feed", bundle: .module), systemImage: "plus") { showingAddFeed = true }
            Button(String(localized: "Import OPML", bundle: .module), systemImage: "square.and.arrow.down") { importing = true }
            Button(String(localized: "Save Web Article", bundle: .module), systemImage: "link") { showingAddLink = true }
            Button(String(localized: "Refresh", bundle: .module), systemImage: "arrow.clockwise") { store.refreshAll() }
        } label: { Label(String(localized: "Add Feed", bundle: .module), systemImage: "plus") }
        .accessibilityIdentifier("yueduRSSAdd")
    }
    private var rssTopToolbarControl: some View {
        Menu {
            Button(String(localized: "Mark All as Read", bundle: .module), systemImage: "checkmark.circle") { store.markFeedsRead(ids: store.feeds.map(\.id)) }
            Toggle(String(localized: "Hide Read Feeds", bundle: .module), isOn: $hideReadFeeds)
            Button(String(localized: "Manage Feeds", bundle: .module), systemImage: "folder") { showManage = true }
            Button(String(localized: "Article reading", bundle: .module), systemImage: "gearshape") { showSettings = true }
        } label: { Label(String(localized: "More", bundle: .module), systemImage: "ellipsis") }
        .accessibilityIdentifier("yueduRSSOptions")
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
                    .font(Font.body)
                    .foregroundStyle(Color.secondary)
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
                    ForEach(visibleSources(store.feeds(inFolder: folder))) { source in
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
            if isExpanded { expandedFolderIDs.remove(folder) } else { expandedFolderIDs.insert(folder) }
        } label: {
            RSSMainFeedFolderRow(
                title: folder,
                unreadCount: unreadCount,
                isExpanded: isExpanded
            )
        }
        .buttonStyle(.plain)

    }
    private func sourceRow(_ source: Feed, indent: CGFloat) -> some View {
        NavigationLink(destination: hideTabs(AnyView(RSSSmartFeedView(kind: .source(source), hideTabs: hideTabs)))) {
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
            Button(String(localized: "Mark All as Read", bundle: .module), systemImage: "checkmark.circle") { store.markFeedsRead(ids: [source.id]) }
            Button(String(localized: "Manage Feeds", bundle: .module), systemImage: "folder") { showManage = true }
        }
    }
    private func openSavedLink() {
        guard let article = savedLink else { return }
        savedLink = nil

        savedArticleID = article.id
    }
}
private struct RSSHomeCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            // Keeps its own systemBackground fill rather than DSColor.surface — that is
            // the card color this screen shipped with, and 分組卡片 off has to reproduce it.
            .background(Color(.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

private struct RSSHomeSection<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let unreadCount: Int
    @Binding var isExpanded: Bool
    let content: Content

    init(
        title: String,
        unreadCount: Int,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.unreadCount = unreadCount
        self._isExpanded = isExpanded
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack {
                    Text(title)
                        .font(Font.title3.weight(.bold))
                        .foregroundStyle(Color.primary)

                    Spacer()

                    if !isExpanded && unreadCount > 0 {
                        Text(unreadCount.formatted())
                            .font(Font.subheadline.weight(.semibold))
                            .foregroundStyle(Color.secondary)
                    }

                    Image(systemName: "chevron.down")
                        .font(Font.system(size: 17, weight: .bold))
                        .foregroundStyle(Color.primary)
                        .rotationEffect(.degrees(isExpanded ? 0 : -90))
                }
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                RSSHomeCard {
                    VStack(spacing: 0) {
                        content
                    }
                }
            }
        }
    }
}

/// The page is a ScrollView, not a List, and a row's `swipeActions` open outside a List only
/// in a container marked `swipeActionsContainer()` (iOS 27). The `#if compiler` guard keeps
/// the iOS 27 API out of older toolchains: Swift 6.4 is the iOS 27 SDK's. `RSSHomeRowSwipe`
/// says the same of a row and must agree with it.
private struct RSSHomeSwipeActionsContainer: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            content.swipeActionsContainer()
        } else {
            content
        }
        #else
        content
        #endif
    }
}

private struct RSSHomeDivider: View {
    var body: some View {
        Divider()
            .padding(.leading, 58)
    }
}

private enum RSSMainFeedIcon {
    case source(Feed)
    case system(String, tint: Color)
}

private struct RSSMainFeedFolderRow: View {
    let title: String
    let unreadCount: Int
    let isExpanded: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "folder")
                .font(Font.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 32, height: 32)

            Text(title)
                .font(Font.body)
                .foregroundStyle(Color.primary)
                .lineLimit(1)

            Spacer()

            if !isExpanded && unreadCount > 0 {
                Text(unreadCount.formatted())
                    .font(Font.body)
                    .foregroundStyle(Color.secondary)
            }

            Image(systemName: "chevron.down")
                .font(Font.system(size: 13, weight: .bold))
                .foregroundStyle(Color.secondary)
                .rotationEffect(.degrees(isExpanded ? 0 : -90))
                .frame(width: 16)
        }
        .padding(.horizontal, 24)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct RSSMainFeedRow: View {
    let title: String
    let unreadCount: Int
    let icon: RSSMainFeedIcon
    var indent: CGFloat = 0

    var body: some View {
        HStack(spacing: 10) {
            iconView

            Text(title)
                .font(Font.body)
                .foregroundStyle(Color.primary)
                .lineLimit(1)

            Spacer()

            if unreadCount > 0 {
                Text(unreadCount.formatted())
                    .font(Font.body)
                    .foregroundStyle(Color.secondary)
            }
        }
        .padding(.leading, 24 + indent)
        .padding(.trailing, 24)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var iconView: some View {
        switch icon {
        case .source(let source):
            RSSFaviconView(source: source, size: 26)
                .frame(width: 32, height: 32)
        case .system(let imageName, let tint):
            Image(systemName: imageName)
                .font(Font.system(size: 24, weight: .regular))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
        }
    }
}
