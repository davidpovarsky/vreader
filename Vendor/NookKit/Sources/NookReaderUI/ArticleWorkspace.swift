// VRendar host boundary. The reader, list, search, coach marks, browser,
// haptic and feed-add surfaces are the upstream Nook components.
import SwiftUI
import NookKit

/// Scene-owned presentation state survives a move between a native sidebar
/// tab and the compact Library tab. Nook still owns the library and articles.
@MainActor @Observable
public final class ArticleWorkspaceNavigation {
    var columns: NavigationSplitViewVisibility = .doubleColumn
    var pushedArticle: Article?
    var lastRegular = false
    public init() {}
    public var readingInCompact: Bool { !lastRegular && pushedArticle != nil }
}

@MainActor
public struct ArticleWorkspace: View {
    @AppStorage(ArticleInterface.storageKey) private var interface: ArticleInterface = .yuedu
    @State private var store = ReaderStore.shared
    @State private var tour = TourCoordinator()
    @State private var tabChrome = TabBarChrome()
    @State private var initialized = false
    private enum CompactRoute: Hashable { case feeds }
    @State private var compactPath = NavigationPath()
    @State private var importing = false
    @State private var showingAddFeed = false
    @State private var showingAddLink = false
    @State private var errorText: String?
    @State private var savedLink: Article?
    @Bindable private var navigation: ArticleWorkspaceNavigation
    @Environment(\.horizontalSizeClass) private var sizeClass
    private let onExitToLibrary: () -> Void

    public init(navigation: ArticleWorkspaceNavigation = ArticleWorkspaceNavigation(),
                onExitToLibrary: @escaping () -> Void) {
        self.navigation = navigation
        self.onExitToLibrary = onExitToLibrary
    }

    public var body: some View {
        if interface == .netNewsWire {
            NetNewsWireWorkspace(store: store, onExitToLibrary: onExitToLibrary)
        } else {
            nookWorkspace
        }
    }

    private var nookWorkspace: some View {
        Group {
            if !initialized {
                ProgressView(String(localized: "Loading Articles", bundle: .module))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .topLeading) {
                        Button(String(localized: "Library", bundle: .module), action: onExitToLibrary)
                            .padding()
                    }
            } else if sizeClass == .regular {
                // Nook iOS RootView.swift, 29def665. The local adapter owns only
                // presentation and the way back to the originating host route.
                NavigationSplitView(columnVisibility: $navigation.columns) {
                    ArticleSidebar(store: store)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) { workspaceActions }
                        }
                } content: {
                    ArticleList(store: store, selection: $store.selectedArticleID,
                                onShowAllArticles: { store.selectSmartSource(.all) })
                        .toolbar(removing: .sidebarToggle)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button {
                                    withAnimation {
                                        navigation.columns = navigation.columns == .all ? .doubleColumn : .all
                                    }
                                } label: {
                                    Label(String(localized: "Library", bundle: .module), systemImage: "sidebar.leading")
                                }
                                .accessibilityIdentifier("nookWorkspaceSourceMenu")
                            }
                            if navigation.columns != .all {
                                ToolbarItem(placement: .topBarTrailing) { workspaceActions }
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
            } else {
                NavigationStack(path: $compactPath) {
                    ReaderPushingList(store: store, pushed: $navigation.pushedArticle, onShowAllArticles: {
                        store.selectSmartSource(.all)
                    })
                    .navigationDestination(for: CompactRoute.self) { _ in
                        FeedsTab(store: store)
                    }
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { sourceMenu }
                        ToolbarItem(placement: .topBarTrailing) { workspaceActions }
                    }
                }
            }
        }
        .onChange(of: sizeClass, initial: true) { _, next in
            guard let next else { return }
            if next == .compact && navigation.lastRegular {
                navigation.pushedArticle = store.selectedArticle
            } else if next == .regular && !navigation.lastRegular,
                      let article = navigation.pushedArticle, store.article(withID: article.id) != nil {
                store.selectedArticleID = article.id
            }
            navigation.lastRegular = next == .regular
        }
        .environment(tour)
        .environment(tabChrome)
        .tint(Color("AccentColor", bundle: .module))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nookOriginalArticleWorkspace")
        .task {
            await store.bootstrap()
            await store.configureLocalStorageIfNeeded()
            initialized = store.isStorageConfigured
            if !initialized {
                errorText = store.errorMessage ?? String(localized: "Could not open article storage.", bundle: .module)
            }
        }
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

    private var workspaceActions: some View {
        Menu {
            Button(String(localized: "Save Web Article", bundle: .module), systemImage: "link.badge.plus") {
                showingAddLink = true
            }
            .accessibilityIdentifier("nookSaveArticleAction")
            Button(String(localized: "Follow a Site", bundle: .module), systemImage: "plus") {
                showingAddFeed = true
            }
            .accessibilityIdentifier("nookFollowSiteAction")
            if sizeClass == .compact {
                Button(String(localized: "Feeds", bundle: .module), systemImage: "dot.radiowaves.left.and.right") {
                    compactPath.append(CompactRoute.feeds)
                }
                .accessibilityIdentifier("nookManageFeeds")
            } else {
                Button(String(localized: "Import OPML", bundle: .module), systemImage: "square.and.arrow.down") {
                    importing = true
                }
                .accessibilityIdentifier("nookImportOPML")
            }
            Button(String(localized: "Library", bundle: .module), systemImage: "books.vertical", action: onExitToLibrary)
        } label: {
            Label(String(localized: "Article Actions", bundle: .module), systemImage: "plus.circle")
                .labelStyle(.iconOnly)
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityIdentifier("nookWorkspaceActions")
    }

    private var sourceMenu: some View {
        let titles = Feed.sourceMenuTitles(for: store.feeds)
        return Menu {
            ForEach(SmartSource.allCases) { source in
                Button(source.title) { store.selectSmartSource(source) }
            }
            if !store.feeds.isEmpty {
                Section(String(localized: "Feeds", bundle: .module)) {
                    ForEach(store.feeds) { feed in
                        Button(titles[feed.id] ?? feed.displayTitle) { store.selectFeed(feed.id) }
                    }
                }
            }
        } label: {
            Label(String(localized: "Library", bundle: .module), systemImage: "sidebar.leading")
                .labelStyle(.iconOnly)
        }
        .accessibilityIdentifier("nookWorkspaceSourceMenu")
    }

    private func openSavedLink() {
        guard let article = savedLink else { return }
        savedLink = nil
        store.openArticle(id: article.id)
        if sizeClass != .regular { navigation.pushedArticle = article }
    }
}


/// One URL entry sheet for the host's ReaderStore adapters.
struct ArticleSaveLinkSheet: View {
    let store: ReaderStore
    @Binding var showingAddLink: Bool
    @Binding var savedLink: Article?
    @State private var link = ""
    @State private var savingLink = false
    @State private var linkError: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField(text: $link) {
                    Text(verbatim: "https://example.com/article")
                }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .disabled(savingLink)
                    .accessibilityIdentifier("nookSaveArticleURL")
                    .onSubmit(saveLink)
                if savingLink { ProgressView() }
                if let linkError {
                    Text(linkError)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("nookSaveArticleError")
                }
            }
            .navigationTitle(Text("Save Web Article", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { showingAddLink = false }.disabled(savingLink)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Save", bundle: .module), action: saveLink)
                        .disabled(savingLink || link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("nookSaveArticleSubmit")
                }
            }
            .interactiveDismissDisabled(savingLink)
            .onChange(of: link) { _, _ in linkError = nil }
        }
    }

    private func saveLink() {
        let value = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !savingLink, !value.isEmpty else { return }
        savingLink = true
        linkError = nil
        Task { @MainActor in
            defer { savingLink = false }
            do {
                let id = try await store.saveLink(urlString: value)
                savedLink = store.article(withID: id)
                showingAddLink = false
            } catch {
                linkError = error.localizedDescription
            }
        }
    }

}
