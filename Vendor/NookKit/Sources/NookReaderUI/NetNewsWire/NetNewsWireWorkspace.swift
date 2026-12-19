import NookKit
import SwiftUI

@MainActor
struct NetNewsWireWorkspace: View {
    @Bindable var store: ReaderStore
    let onExitToLibrary: () -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var column: NavigationSplitViewColumn = .content
    @State private var columns: NavigationSplitViewVisibility = .all
    @State private var showingLicense = false
    @State private var addingFeed = false
    @State private var addingLink = false
    @State private var link = ""
    @State private var saving = false
    @State private var loadFailed = false
    @State private var linkError: String?
    @ScaledMetric private var rowHeight: CGFloat = 46

    init(store: ReaderStore, onExitToLibrary: @escaping () -> Void) {
        self.store = store
        self.onExitToLibrary = onExitToLibrary
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns, preferredCompactColumn: $column) {
            feeds
                .navigationTitle(Text("Feeds", bundle: .module))
                .toolbar { ToolbarItem(placement: .topBarLeading) { exit } }
        } content: {
            timeline
                .navigationTitle(store.selectedSourceTitle)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        if sizeClass == .compact {
                            Button(String(localized: "Feeds", bundle: .module), systemImage: "sidebar.leading") {
                                column = .sidebar
                            }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) { actions }
                }
        } detail: {
            if let article = store.selectedArticle {
                NNWDetail(store: store, article: article)
                    .id(article.id)
            } else {
                ContentUnavailableView(String(localized: "Select an Article", bundle: .module), systemImage: "doc.text")
            }
        }
        .navigationSplitViewStyle(.balanced)
        .accessibilityIdentifier("netNewsWireWorkspace")
        .task {
            if !store.isStorageConfigured {
                await store.bootstrap()
                await store.configureLocalStorageIfNeeded()
            }
            loadFailed = !store.isStorageConfigured
            if store.selectedArticle != nil { column = .detail }
        }
        .onChange(of: column) { old, next in
            if old == .detail, next != .detail, sizeClass == .compact {
                store.selectedArticleID = nil
            }
        }
        .onChange(of: store.selectedArticleID) { _, id in
            if id != nil { column = .detail }
            else if column == .detail { column = .content }
        }
        .sheet(isPresented: $showingLicense) {
            ScrollView {
                Text(verbatim: Self.licenseText).textSelection(.enabled).padding()
            }
        }
        .sheet(isPresented: $addingFeed) {
            AddFeedView(folders: store.feedFolders) { url, folder in
                try await store.addFeed(urlString: url, toFolder: folder)
            }
        }
        .sheet(isPresented: $addingLink) { saveLinkForm }
    }

    private var exit: some View {
        Button(String(localized: "Library", bundle: .module), systemImage: "books.vertical", action: onExitToLibrary)
    }

    private var actions: some View {
        Menu {
            exit
            Button(String(localized: "Add Feed", bundle: .module), systemImage: "plus") { addingFeed = true }
            Button(String(localized: "Save Web Article", bundle: .module), systemImage: "link.badge.plus") {
                linkError = nil
                addingLink = true
            }
            Button(String(localized: "Refresh", bundle: .module), systemImage: "arrow.clockwise") {
                store.refreshAll()
            }.disabled(store.isRefreshing)
            Button("NetNewsWire · MIT", systemImage: "info.circle") { showingLicense = true }
        } label: {
            Label(String(localized: "Article Actions", bundle: .module), systemImage: "ellipsis.circle")
        }
    }

    private var feeds: some View {
        List {
            Section {
                ForEach(SmartSource.allCases) { source in
                    row(source.title, source.systemImage, store.count(for: source), store.smartSelection == source) {
                        store.selectSmartSource(source)
                    }
                }
                ForEach(store.categories) { category in
                    row(category.name, "tag", store.count(forCategory: category.id), store.categorySelection == category.id) {
                        store.selectCategory(category.id)
                    }
                }
            }
            Section {
                ForEach(store.feeds) { feed in
                    row(feed.displayTitle, feed.systemImage, store.unreadCount(feedID: feed.id), store.feedSelection.contains(feed.id)) {
                        store.selectFeed(feed.id)
                    }
                }
            } header: { Text("Feeds", bundle: .module) }
        }
        .listStyle(.sidebar)
        .accessibilityIdentifier("nnwFeeds")
    }

    private func row(_ title: String, _ symbol: String, _ count: Int, _ selected: Bool,
                     action: @escaping () -> Void) -> some View {
        Button {
            store.selectedArticleID = nil
            action()
            column = .content
        } label: {
            NNWFeedRow(title: title, symbol: symbol, count: count, selected: selected)
                .frame(height: rowHeight).allowsHitTesting(false).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(count.formatted())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .listRowInsets(EdgeInsets())
    }

    private var timeline: some View {
        List(store.visibleArticles) { article in
            Button {
                open(article.id)
            } label: {
                NNWTimelineRow(article: article, feedName: store.feed(for: article.feedID)?.displayTitle ?? article.url.host() ?? "",
                               selected: article.id == store.selectedArticleID)
                    .allowsHitTesting(false).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .listRowInsets(EdgeInsets())
            .accessibilityIdentifier("nnwArticle-\(article.id)")
            .swipeActions { NNWStatusActions(store: store, article: article) }
        }
        .listStyle(.plain)
        .accessibilityIdentifier("nnwTimeline")
        .searchable(text: $store.searchText, prompt: Text("Search Articles", bundle: .module))
        .refreshable {
            if !store.isRefreshing { await store.refreshAllAndWait() }
        }
        .overlay {
            if loadFailed {
                ContentUnavailableView(store.errorMessage ?? String(localized: "Could not open article storage.", bundle: .module),
                                       systemImage: "exclamationmark.triangle")
            } else if !store.isStorageConfigured {
                ProgressView(String(localized: "Loading Articles", bundle: .module))
            } else if store.visibleArticles.isEmpty {
                ContentUnavailableView(String(localized: "No Articles", bundle: .module), systemImage: "tray")
            }
        }
    }

    private func open(_ id: Article.ID) {
        store.retainArticle(id: id)
        store.selectedArticleID = id
        column = .detail
    }

    private var saveLinkForm: some View {
        NavigationStack {
            Form {
                TextField("https://example.com", text: $link)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                if let linkError { Text(linkError).foregroundStyle(.red) }
                if saving { ProgressView() }
            }
            .navigationTitle(Text("Save Web Article", bundle: .module))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { addingLink = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Save", bundle: .module)) {
                        saving = true
                        Task {
                            defer { saving = false }
                            do {
                                let id = try await store.saveLink(urlString: link.trimmingCharacters(in: .whitespacesAndNewlines))
                                link = ""
                                addingLink = false
                                store.openArticle(id: id)
                                open(id)
                            } catch { linkError = error.localizedDescription }
                        }
                    }.disabled(link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .disabled(saving)
            .interactiveDismissDisabled(saving)
        }
    }
}

struct NNWStatusActions: View {
    let store: ReaderStore
    let article: Article
    var body: some View {
        Button(article.isStarred ? String(localized: "Unstar", bundle: .module) : String(localized: "Star", bundle: .module),
               systemImage: article.isStarred ? "star.fill" : "star") {
            store.setStarred(articleID: article.id, isStarred: !article.isStarred)
        }.tint(.orange)
        Button(article.isRead ? String(localized: "Mark as Unread", bundle: .module) : String(localized: "Mark as Read", bundle: .module),
               systemImage: article.isRead ? "envelope" : "envelope.open") {
            store.setRead(articleID: article.id, isRead: !article.isRead)
        }
    }
}
