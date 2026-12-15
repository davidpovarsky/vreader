// VRendar host boundary. The reader, list, search, coach marks, browser,
// haptic and feed-add surfaces are the upstream Nook components.
import SwiftUI
import NookKit

/// Scene-owned presentation state survives a move between a native sidebar
/// tab and the compact Library tab. Nook still owns the library and articles.
@MainActor @Observable
public final class ArticleWorkspaceNavigation {
    var showsArticleList = true
    var pushedArticle: Article?
    var lastRegular = false
    public init() {}
    public var readingInCompact: Bool { !lastRegular && pushedArticle != nil }
}

@MainActor
public struct ArticleWorkspace: View {
    @State private var store = ReaderStore.shared
    @State private var tour = TourCoordinator()
    @State private var tabChrome = TabBarChrome()
    @State private var initialized = false
    @State private var showingAddFeed = false
    @State private var showingAddLink = false
    @State private var link = ""
    @State private var savingLink = false
    @State private var errorText: String?
    @State private var linkError: String?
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
        Group {
            if !initialized {
                ProgressView("Loading Articles")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if sizeClass == .regular {
                HStack(spacing: 0) {
                    if navigation.showsArticleList {
                        VStack(spacing: 0) {
                            sourceHeader
                            ArticleList(store: store, selection: $store.selectedArticleID,
                                        onShowAllArticles: { store.selectSmartSource(.all) })
                        }
                        .frame(minWidth: 220, idealWidth: 285, maxWidth: 330)
                        Divider()
                    }
                    ReaderDetailView(toggleArticleList: {
                        withAnimation(.snappy) { navigation.showsArticleList.toggle() }
                    }, store: store)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ReaderPushingList(store: store, pushed: $navigation.pushedArticle, onShowAllArticles: {
                    store.selectSmartSource(.all)
                }) { sourceHeader }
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
            if !initialized { errorText = store.errorMessage ?? "Could not open article storage." }
        }
        .sheet(isPresented: $showingAddFeed) {
            AddFeedView(folders: store.feedFolders) { url, folder in
                try await store.addFeed(urlString: url, toFolder: folder)
            }
        }
        .sheet(isPresented: $showingAddLink, onDismiss: openSavedLink) {
            NavigationStack {
                Form {
                    TextField("https://example.com/article", text: $link)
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
                .navigationTitle("Save Web Article")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingAddLink = false }.disabled(savingLink)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: saveLink)
                            .disabled(savingLink || link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("nookSaveArticleSubmit")
                    }
                }
                .interactiveDismissDisabled(savingLink)
                .onChange(of: link) { _, _ in linkError = nil }
            }
        }
        .alert("Articles", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private var sourceHeader: some View {
        HStack(spacing: 12) {
            sourceMenu
            Menu {
                Button("Save Web Article", systemImage: "link.badge.plus") {
                    link = ""
                    linkError = nil
                    showingAddLink = true
                }
                .accessibilityIdentifier("nookSaveArticleAction")
                Button("Follow a Site", systemImage: "plus") {
                    showingAddFeed = true
                }
                .accessibilityIdentifier("nookFollowSiteAction")
                Button("Library", systemImage: "books.vertical", action: onExitToLibrary)
            } label: {
                Label("Article Actions", systemImage: "plus.circle")
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityIdentifier("nookWorkspaceActions")
        }
        .padding(.horizontal, 12)
    }

    private var sourceMenu: some View {
        let titles = Feed.sourceMenuTitles(for: store.feeds)
        let selectedIDs = store.selectedFeedIDs
        let selectedTitle = selectedIDs.count == 1 ? selectedIDs.first.flatMap { titles[$0] } : nil
        return Menu {
            ForEach(SmartSource.allCases) { source in
                Button(source.title) { store.selectSmartSource(source) }
            }
            if !store.feeds.isEmpty {
                Section("Feeds") {
                    ForEach(store.feeds) { feed in
                        Button(titles[feed.id] ?? feed.displayTitle) { store.selectFeed(feed.id) }
                    }
                }
            }
        } label: {
            HStack {
                Text(selectedTitle ?? store.selectedSourceTitle).font(.headline)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }
        }
        .accessibilityIdentifier("nookWorkspaceSourceMenu")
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

    private func openSavedLink() {
        guard let article = savedLink else { return }
        savedLink = nil
        store.openArticle(id: article.id)
        if sizeClass != .regular { navigation.pushedArticle = article }
    }
}
