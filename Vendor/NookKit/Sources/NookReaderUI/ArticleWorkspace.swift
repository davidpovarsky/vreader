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
    @State private var linkError: String?
    @State private var savedLink: Article?
    @State private var pushedArticle: Article?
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
                            sourceHeader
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
                ReaderPushingList(store: store, pushed: $pushedArticle, onShowAllArticles: {
                    store.selectSmartSource(.all)
                }) { sourceHeader }
            }
        }
        .environment(tour)
        .environment(tabChrome)
        .tint(Color("AccentColor", bundle: .module))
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
        store.searchText = ""
        store.selectSmartSource(.all)
        store.selectedArticleID = article.id
        if sizeClass != .regular { pushedArticle = article }
    }
}
