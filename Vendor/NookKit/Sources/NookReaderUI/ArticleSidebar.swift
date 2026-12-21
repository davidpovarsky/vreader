// Nook iOS RootView.swift, 29def665f25b265ea896926a4702b9120540e5c8.
// MIT, see Vendor/NookKit/LICENSE. Publishing and sync setup belong to the standalone app.
import NookKit
import SwiftUI

private enum SidebarItem: Hashable {
    case smart(SmartSource)
    case category(String)
    case feed(Feed.ID)
}

struct ArticleSidebar: View {
    @Bindable var store: ReaderStore
    var importOPML: () -> Void
    @Binding var isAddingFeed: Bool
    @Binding var isExportingOPML: Bool
    @Binding var isCreatingFolder: Bool
    @Binding var isShowingSettings: Bool
    /// Host: save one web page. Upstream does this from its share extension.
    @Binding var isSavingLink: Bool

    @State private var folderPendingRename: String?
    @State private var renameFolderName = ""
    @State private var feedPendingRename: Feed.ID?
    @State private var renameFeedName = ""

    private var selection: Binding<SidebarItem?> {
        Binding {
            if let feed = store.feedSelection.first { return .feed(feed) }
            if let category = store.categorySelection { return .category(category) }
            return store.smartSelection.map(SidebarItem.smart)
        } set: { item in
            switch item {
            case .smart(let source): store.selectSmartSource(source)
            case .category(let id): store.selectCategory(id)
            case .feed(let id): store.selectFeed(id)
            case nil: break
            }
        }
    }

    var body: some View {
        List(selection: selection) {
            Section(String(localized: "Library", bundle: .module)) {
                ForEach(SmartSource.library) { source in
                    HStack {
                        Label(source.title, systemImage: source.systemImage)
                        Spacer()
                        let count = store.count(for: source)
                        if count > 0 {
                            Text(count, format: .number).foregroundStyle(.secondary)
                        }
                    }
                    .tag(SidebarItem.smart(source))
                }
            }
            // Frosted translucent cards (not the solid white/dark grouped fill)
            // so the warm background shows through with a glassy feel.
            .listRowBackground(Rectangle().fill(.ultraThinMaterial))

            if store.hasCategories {
                Section(String(localized: "Categories", bundle: .module)) {
                    ForEach(store.categories) { category in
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
                        .tag(SidebarItem.category(category.id))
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
                        DisclosureGroup(folder) {
                            ForEach(store.feeds(inFolder: folder)) { feed in
                                feedRow(feed)
                            }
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
                .listRowBackground(Rectangle().fill(.ultraThinMaterial))
            }

            // Tucked at the bottom: saved-offline articles, then filtered.
            if store.hasOfflineArticles || store.hasFilters {
                Section {
                    if store.hasOfflineArticles {
                        HStack {
                            Label(SmartSource.offline.title, systemImage: SmartSource.offline.systemImage)
                            Spacer()
                            let count = store.count(for: .offline)
                            if count > 0 {
                                Text(count, format: .number).foregroundStyle(.secondary)
                            }
                        }
                        .tag(SidebarItem.smart(.offline))
                    }
                    if store.hasFilters {
                        HStack {
                            Label(SmartSource.filtered.title, systemImage: SmartSource.filtered.systemImage)
                            Spacer()
                            let count = store.count(for: .filtered)
                            if count > 0 {
                                Text(count, format: .number).foregroundStyle(.secondary)
                            }
                        }
                        .tag(SidebarItem.smart(.filtered))
                    }
                }
                .listRowBackground(Rectangle().fill(.ultraThinMaterial))
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color("ListBackground", bundle: .module).ignoresSafeArea())
        .navigationTitle(Text(verbatim: NookHostApp.displayName))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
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
                    Divider()
                    Button {
                        importOPML()
                    } label: {
                        Label(String(localized: "Import OPML", bundle: .module), systemImage: "square.and.arrow.down")
                    }
                    .accessibilityIdentifier("nookImportOPML")
                    Button {
                        isExportingOPML = true
                    } label: {
                        Label(String(localized: "Export OPML", bundle: .module), systemImage: "square.and.arrow.up")
                    }
                    .disabled(store.feeds.isEmpty)
                    Divider()
                    Button {
                        isShowingSettings = true
                    } label: {
                        Label(String(localized: "Settings", bundle: .module), systemImage: "gearshape")
                    }
                    .accessibilityIdentifier("nookSettingsAction")
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .accessibilityLabel(Text("Article Actions", bundle: .module))
                }
                .accessibilityIdentifier("nookWorkspaceActions")
            }
        }
        .refreshable { await store.refreshAllAndWait() }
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
            Text(String(localized: "Enter a new name for the folder.", bundle: .module))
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
            Text(String(localized: "Enter a new name, or leave empty to use the feed's own name.", bundle: .module))
        }
    }

    private func feedRow(_ feed: Feed) -> some View {
        let isRefreshing = store.isRefreshing(feedID: feed.id)
        return HStack {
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
                    .accessibilityLabel(Text(String(localized: "Couldn't refresh this feed", bundle: .module)))
            }
            Spacer()
            let count = store.unreadCount(feedID: feed.id)
            if count > 0 {
                Text(count, format: .number).font(.caption).foregroundStyle(.secondary)
            }
        }
        .tag(SidebarItem.feed(feed.id))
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
