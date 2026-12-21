// Adapted from NookiOS/RootView.swift, 342-500 and 615-1201 at 29def665f25b265ea896926a4702b9120540e5c8.
// MIT, see Vendor/NookKit/LICENSE.
// Left out: publishing (composer, My Nook), the sync folder and the welcome tutorial with
// its spotlights. The host adds one way back to the app and saving a web page.
import NookKit
import SwiftUI

/// Host addition: the standalone app has nowhere to go back to.
struct LibraryExitItem: ToolbarContent {
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(action: action) {
                Label(String(localized: "Library", bundle: .module), systemImage: "books.vertical")
                    .labelStyle(.iconOnly)
            }
            .accessibilityIdentifier("nookExitToLibrary")
        }
    }
}

// MARK: - Regular width (iPad) shell

/// The original three-column `NavigationSplitView` shell. Owns the
/// sheet/importer state that the sidebar's ellipsis menu drives.
struct RegularShell: View {
    @Bindable var store: ReaderStore
    @Bindable var navigation: ArticleWorkspaceNavigation
    let onExitToLibrary: () -> Void

    @State private var isImporting = false
    @State private var isAddingFeed = false
    @State private var isExportingOPML = false
    @State private var isCreatingFolder = false
    @State private var newFolderName = ""
    @State private var isShowingSettings = false
    @State private var showingAddLink = false
    @State private var savedLink: Article?

    var body: some View {
        NavigationSplitView(columnVisibility: $navigation.columns) {
            ArticleSidebar(
                store: store,
                importOPML: { isImporting = true },
                isAddingFeed: $isAddingFeed,
                isExportingOPML: $isExportingOPML,
                isCreatingFolder: $isCreatingFolder,
                isShowingSettings: $isShowingSettings,
                isSavingLink: $showingAddLink
            )
            .toolbar { LibraryExitItem(action: onExitToLibrary) }
        } content: {
            ArticleList(store: store, selection: $store.selectedArticleID, onShowAllArticles: { store.selectSmartSource(.all) })
                .toolbar {
                    // Host: still one tap away while the sidebar is closed.
                    if navigation.columns != .all {
                        LibraryExitItem(action: onExitToLibrary)
                    }
                }
        } detail: {
            ReaderDetailView(toggleArticleList: {
                withAnimation {
                    navigation.columns = navigation.columns == .detailOnly ? .doubleColumn : .detailOnly
                }
            }, store: store)
        }
        .navigationSplitViewStyle(.balanced)
        .modifier(OPMLImporter(store: store, importing: $isImporting))
        .modifier(OPMLExporter(store: store, exporting: $isExportingOPML))
        .sheet(isPresented: $isAddingFeed) {
            AddFeedView(folders: store.feedFolders) { feedURL, folder in
                try await store.addFeed(urlString: feedURL, toFolder: folder)
            }
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView(store: store)
        }
        .sheet(isPresented: $showingAddLink, onDismiss: openSavedLink) {
            ArticleSaveLinkSheet(store: store, showingAddLink: $showingAddLink, savedLink: $savedLink)
        }
        .alert(String(localized: "New Folder", bundle: .module), isPresented: $isCreatingFolder) {
            TextField(String(localized: "Folder Name", bundle: .module), text: $newFolderName)
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) { newFolderName = "" }
            Button(String(localized: "Create", bundle: .module)) {
                let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { store.createFolder(name) }
                newFolderName = ""
            }
        }
    }

    private func openSavedLink() {
        guard let article = savedLink else { return }
        savedLink = nil
        store.openArticle(id: article.id)
    }
}

// MARK: - Compact width (iPhone) shell

/// The selected tab. The shared store has one selection scope, so switching tabs
/// re-asserts the newly-active tab's scope (feeds/starred change
/// `feedSelection`/`smartSelection`, so returning to Home must restore its filter).
enum AppTab: Hashable, CaseIterable { case home, feeds, starred, settings }

/// A navigable source in the Feeds tab.
enum FeedTarget: Hashable {
    case all
    case filtered
    case offline
    case category(String)
    case folder(String)
    case feed(Feed.ID)
}

/// The iPhone bottom-tab shell: Home (segmented Unread/Today/All), Feeds
/// (library), Starred, and Settings. The shared `ReaderStore` has a single
/// selection scope, so the shell re-asserts the active tab's scope whenever the
/// selected tab (or the Home filter / Feeds drill-down) changes.
struct CompactShell: View {
    @Bindable var store: ReaderStore
    @Bindable var navigation: ArticleWorkspaceNavigation
    let onExitToLibrary: () -> Void
    @Environment(TabBarChrome.self) private var tabChrome
    @State private var selection: AppTab = .home

    /// The page just saved, shown in the reader. Upstream shows a just-published
    /// post this way.
    @State private var justSaved: SavedPage?

    /// The identity is the presentation, not the article: swiping to the previous or
    /// next post inside the reader changes which article is shown, and if that were
    /// the sheet's identity the sheet would dismiss and re-present itself mid-swipe.
    private struct SavedPage: Identifiable {
        let id = UUID()
        let article: Article
    }

    @State private var homeFilter: SmartSource = .unread
    @State private var feedsPath: [FeedTarget] = []
    /// When the Home tab was last re-tapped, for double-tap segment cycling.
    @State private var lastHomeReselect: ContinuousClock.Instant?

    var body: some View {
        TabView(selection: $selection) {
            HomeTab(store: store, filter: $homeFilter, pushed: $navigation.pushedArticle, onExitToLibrary: onExitToLibrary)
                // Nook's own nest mark (from the icon/splash twig geometry) —
                // on-brand and distinct from a generic house.
                .tabItem {
                    Image(uiImage: TabGlyph.nest)
                        .renderingMode(.template)
                        .accessibilityLabel(Text("Home", bundle: .module))
                }
                .modifier(NativeTabBarHider())
                .tag(AppTab.home)

            FeedsTab(store: store, path: $feedsPath, onExitToLibrary: onExitToLibrary, onSavedPage: reveal)
                // Pre-rendered template rasters so the icon is outline when
                // unselected and filled when selected (the tab bar otherwise
                // force-fills symbol items on iOS 26). `list.bullet` has no filled
                // variant, so use `square.stack`.
                .tabItem {
                    Image(uiImage: TabGlyph.symbol(selection == .feeds ? "square.stack.fill" : "square.stack"))
                        .renderingMode(.template)
                        .accessibilityLabel(Text("Feeds", bundle: .module))
                }
                .modifier(NativeTabBarHider())
                .tag(AppTab.feeds)

            StarredTab(store: store, onExitToLibrary: onExitToLibrary)
                .tabItem {
                    Image(uiImage: TabGlyph.symbol(selection == .starred ? "star.fill" : "star"))
                        .renderingMode(.template)
                        .accessibilityLabel(Text("Starred", bundle: .module))
                }
                .modifier(NativeTabBarHider())
                .tag(AppTab.starred)

            SettingsView(store: store, isTab: true, onNavigationEvent: { event in
                switch event {
                case .depthChanged(let depth):
                    tabChrome.setSettingsDetailDepth(depth)
                }
            }, onExitToLibrary: onExitToLibrary)
                .tabItem {
                    Image(uiImage: TabGlyph.symbol(selection == .settings ? "gearshape.fill" : "gearshape"))
                        .renderingMode(.template)
                        .accessibilityLabel(Text("Settings", bundle: .module))
                }
                .modifier(NativeTabBarHider())
                .tag(AppTab.settings)
        }
        // The custom liquid-glass tab bar (iOS 26): glass capsule background,
        // solid (no-glass) sliding pill under the selected item, shrinking in
        // place while the list scrolls down and popping away when the reader
        // opens. Below iOS 26 the native bar stays.
        .modifier(
            LiquidGlassTabBarHost(
                selection: $selection,
                onReselect: handleTabReselect
            )
        )
        .sheet(item: $justSaved) { session in
            SavedPageReader(store: store, first: session.article) { justSaved = nil }
        }
        .onAppear { applySelection(selection) }
        .onChange(of: selection) { _, tab in
            applySelection(tab)
            // Switching tabs always restores the full bar (matches the native
            // minimize behavior and Instagram's).
            tabChrome.expand()
        }
        .onChange(of: homeFilter) { _, _ in
            if selection == .home {
                clearSearch()
                store.selectSmartSource(homeFilter)
            }
        }
    }

    /// The reader over a just-saved page.
    ///
    /// Owns which article is showing so previous/next swipes stay inside the sheet
    /// instead of changing its identity. Clearing it is how the reader says it is
    /// done, which here means dismissing.
    private struct SavedPageReader: View {
        var store: ReaderStore
        var onDone: () -> Void

        @State private var current: Article?

        init(store: ReaderStore, first: Article, onDone: @escaping () -> Void) {
            self.store = store
            self.onDone = onDone
            _current = State(initialValue: first)
        }

        var body: some View {
            NavigationStack {
                ReaderDetailView(store: store, articleOverride: $current)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button { onDone() } label: { Text("Done", bundle: .module) }
                        }
                    }
            }
            // A sheet does not inherit the root's tint (see the note at the app
            // root: the asset-catalogue accent alone does not take), so it has to be
            // set again here. Without it the reader's bottom bar drew its controls in
            // the system blue: it tints itself, but then resolves
            // `Color.accentColor` from the ambient environment, which was the default.
            .tint(Color("AccentColor", bundle: .module))
            .onChange(of: current == nil) { _, cleared in
                if cleared { onDone() }
            }
        }
    }

    /// Route to Saved Links underneath before opening the page. The reader's
    /// previous/next swipe walks the visible scope, so without this the reader swipes
    /// into whatever the last tab was showing; and closing the sheet lands them
    /// somewhere that has nothing to do with what they just saved.
    private func reveal(_ article: Article) {
        selection = .feeds
        feedsPath = [.feed(article.feedID)]
        store.selectedArticleID = article.id
        justSaved = SavedPage(article: article)
    }

    /// Native tab-bar re-tap semantics: a drilled-in Feeds tab pops to its
    /// root; everything else scrolls the visible list back to the top. On the
    /// Home tab, a quick second re-tap (double-tap) cycles the segment
    /// (Unread → Today → All) instead — and each further tap inside the window
    /// keeps cycling. Only re-taps count, so arriving from another tab (a
    /// selection change) can never trigger it.
    private func handleTabReselect(_ tab: AppTab) {
        if tab == .home {
            let now = ContinuousClock.now
            if let last = lastHomeReselect, last.duration(to: now) < .milliseconds(400) {
                advanceHomeFilter()
            } else {
                tabChrome.requestScrollToTop()
            }
            lastHomeReselect = now
        } else if tab == .feeds, !feedsPath.isEmpty {
            withAnimation { feedsPath.removeAll() }
        } else {
            tabChrome.requestScrollToTop()
        }
    }

    /// Cycles Home's segmented filter to the next source, wrapping around.
    private func advanceHomeFilter() {
        let order: [SmartSource] = [.unread, .today, .all]
        guard let index = order.firstIndex(of: homeFilter) else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            homeFilter = order[(index + 1) % order.count]
        }
    }

    /// Points the shared store at the scope the given tab shows. Also clears the
    /// shared search text, which would otherwise leak a query from the tab you
    /// left into the newly-shown scope.
    private func applySelection(_ tab: AppTab) {
        clearSearch()
        switch tab {
        case .home:
            store.selectSmartSource(homeFilter)
        case .starred:
            store.selectSmartSource(.starred)
        case .feeds:
            applyFeedTarget(feedsPath.last)
        case .settings:
            break
        }
    }

    private func applyFeedTarget(_ target: FeedTarget?) {
        guard let target else { return }
        CompactShell.applyScope(target, store: store)
    }

    private func clearSearch() {
        store.searchText = ""
        store.debounceSearch()
    }

    /// Points the shared store at a feed target's scope. Static so the Feeds tab's
    /// navigation destination can apply it directly (see `FeedsTab`).
    static func applyScope(_ target: FeedTarget, store: ReaderStore) {
        switch target {
        case .all:
            store.selectSmartSource(.all)
        case .filtered:
            store.selectSmartSource(.filtered)
        case .offline:
            store.selectSmartSource(.offline)
        case .category(let id):
            store.selectCategory(id)
        case .folder(let name):
            store.selectFolder(name)
        case .feed(let id):
            store.selectFeed(id)
        }
    }
}
