// Adapted from NookiOS/RootView.swift at 29def665f25b265ea896926a4702b9120540e5c8.
// MIT, see Vendor/NookKit/LICENSE.
// Left out: My Nook (publishing), starter picks (sample sources) and the tutorial hint.
import NookKit
import SwiftUI

struct FeedsTab: View {
    @Bindable var store: ReaderStore
    @Binding var path: [FeedTarget]
    let onExitToLibrary: () -> Void
    let onSavedPage: (Article) -> Void

    @Environment(TabBarChrome.self) private var tabChrome
    @State private var isAddingFeed = false
    @State private var isCreatingFolder = false
    @State private var newFolderName = ""
    @State private var folderPendingRename: String?
    @State private var renameFolderName = ""
    @State private var feedPendingRename: Feed.ID?
    @State private var renameFeedName = ""
    @State private var pushed: Article?
    /// Host: save one web page. Upstream does this from its share extension.
    @State private var isSavingLink = false
    @State private var savedLink: Article?

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                List {
                    Section {
                        NavigationLink(value: FeedTarget.all) {
                            Label(SmartSource.all.title, systemImage: SmartSource.all.systemImage)
                        }
                    }
                    .listRowBackground(Rectangle().fill(.ultraThinMaterial))
                    .id("feedsTop")

                    if store.hasCategories {
                        Section(String(localized: "Categories", bundle: .module)) {
                            ForEach(store.categories) { category in
                                NavigationLink(value: FeedTarget.category(category.id)) {
                                    HStack {
                                        Label {
                                            Text(category.name.isEmpty ? String(localized: "Untitled", bundle: .module) : category.name)
                                        } icon: {
                                            Circle().fill(Color(nookHex: category.colorHex)).frame(width: 10, height: 10)
                                        }
                                        Spacer()
                                        let count = store.count(forCategory: category.id)
                                        if count > 0 {
                                            Text(count, format: .number).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                        .listRowBackground(Rectangle().fill(.ultraThinMaterial))
                    }

                    if !store.feedFolders.isEmpty || !store.ungroupedFeeds.isEmpty {
                        Section(String(localized: "Feeds", bundle: .module)) {
                            ForEach(store.ungroupedFeeds) { feed in
                                feedRow(feed)
                            }
                            ForEach(store.feedFolders, id: \.self) { folder in
                                DisclosureGroup {
                                    ForEach(store.feeds(inFolder: folder)) { feed in
                                        feedRow(feed)
                                    }
                                } label: {
                                    NavigationLink(value: FeedTarget.folder(folder)) {
                                        Label(folder, systemImage: "folder")
                                    }
                                    .contextMenu {
                                        Button {
                                            renameFolderName = folder
                                            folderPendingRename = folder
                                        } label: {
                                            Label(String(localized: "Rename Folder", bundle: .module), systemImage: "pencil")
                                        }
                                        Button(role: .destructive) {
                                            store.removeFolder(folder)
                                        } label: {
                                            Label(String(localized: "Delete Folder", bundle: .module), systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                        .listRowBackground(Rectangle().fill(.ultraThinMaterial))
                    }

                    // Tucked at the bottom: saved-offline articles, then filtered.
                    if store.hasOfflineArticles || store.hasFilters {
                        Section {
                            if store.hasOfflineArticles {
                                NavigationLink(value: FeedTarget.offline) {
                                    HStack {
                                        Label(SmartSource.offline.title, systemImage: SmartSource.offline.systemImage)
                                        Spacer()
                                        let count = store.count(for: .offline)
                                        if count > 0 {
                                            Text(count, format: .number).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            if store.hasFilters {
                                NavigationLink(value: FeedTarget.filtered) {
                                    HStack {
                                        Label(SmartSource.filtered.title, systemImage: SmartSource.filtered.systemImage)
                                        Spacer()
                                        let count = store.count(for: .filtered)
                                        if count > 0 {
                                            Text(count, format: .number).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                        .listRowBackground(Rectangle().fill(.ultraThinMaterial))
                    }
                }
                .scrollContentBackground(.hidden)
                .background(Color("ListBackground", bundle: .module).ignoresSafeArea())
                .navigationTitle(Text("Feeds", bundle: .module))
                .navigationDestination(for: FeedTarget.self) { target in
                    // Apply this target's scope as the screen appears, so the shown
                    // articles come from the navigation value itself rather than an
                    // out-of-band side effect.
                    ReaderPushingList(store: store, pushed: $pushed)
                        .task(id: target) { CompactShell.applyScope(target, store: store) }
                }
                .toolbar {
                    LibraryExitItem(action: onExitToLibrary)
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button {
                                isAddingFeed = true
                            } label: {
                                Label(String(localized: "Follow a Site", bundle: .module), systemImage: "plus")
                            }
                            .accessibilityIdentifier("nookFollowSiteAction")
                            Button {
                                isCreatingFolder = true
                            } label: {
                                Label(String(localized: "New Folder", bundle: .module), systemImage: "folder.badge.plus")
                            }
                            Button {
                                isSavingLink = true
                            } label: {
                                Label(String(localized: "Save Web Article", bundle: .module), systemImage: "link.badge.plus")
                            }
                            .accessibilityIdentifier("nookSaveArticleAction")
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel(Text("Feeds", bundle: .module))
                        .accessibilityIdentifier("nookManageFeedActions")
                    }
                }
                .refreshable { await store.refreshAllAndWait() }
                // Keep the library list's tail above the floating tab bar.
                .modifier(TabBarInset())
                .overlay {
                    if store.feeds.isEmpty {
                        ContentUnavailableView {
                            Label(String(localized: "Follow your first site", bundle: .module), systemImage: "plus.circle")
                        } description: {
                            Text("Posts from the sites you follow will gather here.", bundle: .module)
                        } actions: {
                            Button(String(localized: "Follow a Site by Address", bundle: .module)) { isAddingFeed = true }
                        }
                        .background(Color("ListBackground", bundle: .module))
                    }
                }
                // Native re-tap semantics: at the Feeds root, re-tapping the tab
                // scrolls the library list back to the top.
                .onChange(of: tabChrome.scrollToTopSignal) { _, _ in
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) {
                        proxy.scrollTo("feedsTop", anchor: .top)
                    }
                }
            }
        }
        .sheet(isPresented: $isAddingFeed) {
            AddFeedView(folders: store.feedFolders) { feedURL, folder in
                try await store.addFeed(urlString: feedURL, toFolder: folder)
                // Adding a feed leaves its first article selected; that belongs to a
                // reader tapping a row.
                store.selectedArticleID = nil
            }
        }
        .sheet(isPresented: $isSavingLink, onDismiss: {
            guard let article = savedLink else { return }
            savedLink = nil
            onSavedPage(article)
        }) {
            ArticleSaveLinkSheet(store: store, showingAddLink: $isSavingLink, savedLink: $savedLink)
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
        .alert(
            String(localized: "Rename Folder", bundle: .module),
            isPresented: Binding(
                get: { folderPendingRename != nil },
                set: { if !$0 { folderPendingRename = nil } }
            ),
            presenting: folderPendingRename
        ) { folder in
            TextField(String(localized: "Folder Name", bundle: .module), text: $renameFolderName)
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
            Button(String(localized: "Rename", bundle: .module)) { store.renameFolder(folder, to: renameFolderName) }
        } message: { _ in
            Text("Enter a new name for the folder.", bundle: .module)
        }
        .alert(
            String(localized: "Rename Feed", bundle: .module),
            isPresented: Binding(
                get: { feedPendingRename != nil },
                set: { if !$0 { feedPendingRename = nil } }
            ),
            presenting: feedPendingRename
        ) { feedID in
            TextField(String(localized: "Feed Name", bundle: .module), text: $renameFeedName)
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
            Button(String(localized: "Rename", bundle: .module)) { store.renameFeed(feedID, to: renameFeedName) }
        } message: { _ in
            Text("Enter a new name, or leave empty to use the feed's own name.", bundle: .module)
        }
    }

    @ViewBuilder
    private func feedRow(_ feed: Feed) -> some View {
        let isRefreshing = store.isRefreshing(feedID: feed.id)
        NavigationLink(value: FeedTarget.feed(feed.id)) {
            HStack {
                ZStack {
                    if isRefreshing {
                        ProgressView()
                            .controlSize(.small)
                            .transition(.opacity.combined(with: .scale(scale: 0.85)))
                    } else if let icon = store.faviconImage(for: feed) {
                        icon.resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 18, height: 18)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    } else {
                        Image(systemName: feed.systemImage)
                            .frame(width: 18, height: 18)
                            .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    }
                }
                .frame(width: 18, height: 18)
                .animation(.easeInOut(duration: 0.18), value: isRefreshing)
                .feedActivityFlash(trigger: store.feedUpdateToken(feedID: feed.id))
                Text(feed.displayTitle).lineLimit(1)
                if feed.healthScore <= 0, !isRefreshing {
                    // Quiet, Mail-style "couldn't sync" mark — no alert.
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .accessibilityLabel(Text("Couldn't refresh this feed", bundle: .module))
                }
                Spacer()
                let count = store.unreadCount(feedID: feed.id)
                if count > 0 {
                    Text(count, format: .number).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .swipeActions(edge: .trailing) {
            // The managed Saved Links feed can't be deleted (its articles can).
            if !ReaderStore.isManagedFeed(feed.id) {
                Button(role: .destructive) {
                    store.removeFeeds(ids: [feed.id])
                } label: {
                    Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
                }
            }
        }
        .swipeActions(edge: .leading) {
            Button {
                store.markFeedsRead(ids: [feed.id])
            } label: {
                Label(String(localized: "Mark Read", bundle: .module), systemImage: "checkmark")
            }
            .tint(.blue)
        }
        .contextMenu {
            Button {
                store.markFeedsRead(ids: [feed.id])
            } label: {
                Label(String(localized: "Mark All as Read", bundle: .module), systemImage: "checkmark.circle")
            }
            if !ReaderStore.isManagedFeed(feed.id) {
                Button {
                    renameFeedName = feed.displayTitle
                    feedPendingRename = feed.id
                } label: {
                    Label(String(localized: "Rename Feed", bundle: .module), systemImage: "pencil")
                }
                if !store.feedFolders.isEmpty {
                    Menu {
                        Button(String(localized: "None", bundle: .module)) { store.moveFeed(feed.id, toFolder: "") }
                        ForEach(store.feedFolders, id: \.self) { folder in
                            Button(folder) { store.moveFeed(feed.id, toFolder: folder) }
                        }
                    } label: {
                        Label(String(localized: "Move to Folder", bundle: .module), systemImage: "folder")
                    }
                }
                Divider()
                Button(role: .destructive) {
                    store.removeFeeds(ids: [feed.id])
                } label: {
                    Label(String(localized: "Delete Feed", bundle: .module), systemImage: "trash")
                }
            }
        }
    }
}
