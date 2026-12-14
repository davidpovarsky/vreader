// VRendar host boundary. The reader, list, search, coach marks, browser,
// haptic and feed-add surfaces are the upstream Nook components.
import SwiftUI
import NookKit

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
    @State private var selectedLink: Article?
    @State private var showsArticleList = true
    @Environment(\.horizontalSizeClass) private var sizeClass
    private let onExitToLibrary: () -> Void

    public init(onExitToLibrary: @escaping () -> Void) {
        self.onExitToLibrary = onExitToLibrary
    }

    public var body: some View {
        Group {
            if !initialized {
                ProgressView("Loading Articles")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if sizeClass == .regular {
                HStack(spacing: 0) {
                    if showsArticleList {
                        VStack(spacing: 0) {
                            sourceMenu.padding(.horizontal, 12).padding(.vertical, 8)
                            ArticleList(store: store, selection: $store.selectedArticleID,
                                        onShowAllArticles: { store.selectSmartSource(.all) })
                        }
                        .frame(minWidth: 220, idealWidth: 285, maxWidth: 330)
                        Divider()
                    }
                    ReaderDetailView(store: store)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            withAnimation(.snappy) { showsArticleList.toggle() }
                        } label: {
                            Label("Article List", systemImage: "sidebar.left")
                        }
                        .accessibilityIdentifier("nookToggleArticleList")
                    }
                }
            } else {
                ReaderPushingList(store: store, onShowAllArticles: {
                    store.selectSmartSource(.all)
                }) { sourceMenu.padding(.horizontal, 12).padding(.vertical, 8) }
                // A manually saved URL follows the same original reader path.
                .navigationDestination(item: $selectedLink) { _ in
                    ReaderDetailView(store: store, articleOverride: $selectedLink)
                }
            }
        }
        .environment(tour)
        .environment(tabChrome)
        .tint(Color("AccentColor", bundle: .module))
        .accessibilityIdentifier("nookOriginalArticleWorkspace")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Save Web Article", systemImage: "link.badge.plus") {
                        link = ""; showingAddLink = true
                    }
                    Button("Follow a Site", systemImage: "plus") {
                        showingAddFeed = true
                    }
                    if let article = store.selectedArticle {
                        Button("Save Offline", systemImage: "arrow.down.circle") {
                            store.saveOffline(article)
                        }
                    }
                    Button("Library", systemImage: "books.vertical", action: onExitToLibrary)
                } label: { Label("Articles", systemImage: "ellipsis.circle") }
                .accessibilityIdentifier("nookWorkspaceActions")
                .disabled(!initialized)
            }
        }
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
        .sheet(isPresented: $showingAddLink) {
            NavigationStack {
                Form {
                    TextField("https://example.com/article", text: $link)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .disabled(savingLink)
                        .accessibilityIdentifier("nookSaveArticleURL")
                    if savingLink { ProgressView() }
                }
                .navigationTitle("Save Web Article")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingAddLink = false }.disabled(savingLink)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { saveLink() }
                            .disabled(savingLink || link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .interactiveDismissDisabled(savingLink)
            }
        }
        .alert("Articles", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private var sourceMenu: some View {
        Menu {
            ForEach(SmartSource.allCases) { source in
                Button(source.title) { store.selectSmartSource(source) }
            }
            if !store.feeds.isEmpty {
                Section("Feeds") {
                    ForEach(store.feeds) { feed in
                        Button(feed.displayTitle) { store.selectFeed(feed.id) }
                    }
                }
            }
        } label: {
            HStack {
                Text(store.selectedSourceTitle).font(.headline)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }
        }
        .accessibilityIdentifier("nookWorkspaceSourceMenu")
    }

    private func saveLink() {
        guard !savingLink else { return }
        let value = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: value),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host != nil, url.user == nil, url.password == nil else {
            showingAddLink = false
            errorText = "Enter a valid HTTP or HTTPS address."
            return
        }
        savingLink = true
        Task { @MainActor in
            defer { savingLink = false }
            do {
                let id = try await store.saveLink(urlString: value)
                store.selectSmartSource(.all)
                store.selectedArticleID = id
                let article = store.article(withID: id)
                showingAddLink = false
                if sizeClass != .regular { selectedLink = article }
            } catch {
                showingAddLink = false
                errorText = error.localizedDescription
            }
        }
    }
}
