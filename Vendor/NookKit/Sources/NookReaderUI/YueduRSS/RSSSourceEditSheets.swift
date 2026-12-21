// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc.
// Modules/Features/RSS/RSSSourceEditSheets.swift — ReaderStore owns all data and extraction in this host.
import NookKit
import SwiftUI

// MARK: - Edit Source Sheet

/// Edits an existing RSS source: name and folder.
/// Host: the address is shown but not editable. It is the feed's identity in ReaderStore;
/// changing it would part the feed from its read and star state, downloads and positions.
struct EditRSSSourceSheet: View {
    private static let rootFolderID = "__rss_root_folder__"

    let source: Feed
    let store: ReaderStore
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var selectedFolderID: String

    init(source: Feed, store: ReaderStore) {
        self.source = source
        self.store = store
        _name = State(initialValue: source.displayTitle)
        _selectedFolderID = State(initialValue: source.folderName.isEmpty ? Self.rootFolderID : source.folderName)
    }

    private var folders: [String] { store.rssFolders }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(String(localized: "Name", bundle: .module)).foregroundStyle(DSColor.textSecondary)) {
                    TextField(String(localized: "Name", bundle: .module), text: $name)
                }
                .interfaceSectionSurface()

                Section(header: Text(String(localized: "RSS Address", bundle: .module)).foregroundStyle(DSColor.textSecondary)) {
                    Text(source.feedURL.absoluteString)
                        .foregroundStyle(DSColor.textSecondary)
                        .textSelection(.enabled)
                }
                .interfaceSectionSurface()

                Section(header: Text(String(localized: "Folder", bundle: .module)).foregroundStyle(DSColor.textSecondary)) {
                    Picker(String(localized: "Folder", bundle: .module), selection: $selectedFolderID) {
                        Text(String(localized: "No Folder", bundle: .module)).tag(Self.rootFolderID)
                        ForEach(folders, id: \.self) { folder in
                            Text(folder).tag(folder)
                        }
                    }
                }
                .interfaceSectionSurface()
            }
            .softScrollEdges()
            .navigationTitle(String(localized: "Edit Feed", bundle: .module))
            .toolbarTitleDisplayMode(.inline)
            .themedAppSurface()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Label(String(localized: "Cancel", bundle: .module), systemImage: "xmark")
                            .labelStyle(.iconOnly)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        commit()
                        dismiss()
                    } label: {
                        Label(String(localized: "Save", bundle: .module), systemImage: "checkmark")
                            .labelStyle(.iconOnly)
                    }
                }
            }
        }
    }

    /// An empty name goes back to the name the feed gives itself.
    private func commit() {
        if trimmedName != source.displayTitle {
            store.renameFeed(source.id, to: trimmedName)
        }
        let folder = selectedFolderID == Self.rootFolderID ? "" : selectedFolderID
        if folder != source.folderName {
            store.moveFeed(source.id, toFolder: folder)
        }
    }
}

// MARK: - Organize Sheet (reorder)

/// Drag-to-reorder for RSS folders and sources, plus tap-to-edit each source.
/// Uses a native `List` with `EditButton` + `.onMove`.
struct RSSOrganizeSheet: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let store: ReaderStore
    @Environment(\.dismiss) private var dismiss
    @State private var editMode: EditMode = .inactive

    @State private var sourceToEdit: Feed?

    var body: some View {
        NavigationStack {
            List {
                let folders = store.rssFolders

                if folders.count > 1 {
                    Section(header: Text(String(localized: "Folder", bundle: .module)).foregroundStyle(DSColor.textSecondary)) {
                        ForEach(folders, id: \.self) { folder in
                            Label(folder, systemImage: "folder")
                                .foregroundStyle(DSColor.textPrimary)
                        }
                        .onMove { offsets, destination in
                            RSSFeedOrder.shared.moveFolders(folders, fromOffsets: offsets, toOffset: destination)
                        }
                    }
                    .interfaceSectionSurface()
                }

                ForEach(folders, id: \.self) { folder in
                    let folderSources = store.rssSources(in: folder)
                    if !folderSources.isEmpty {
                        Section(header: Text(folder).foregroundStyle(DSColor.textSecondary)) {
                            ForEach(folderSources) { source in
                                sourceRow(source)
                            }
                            .onMove { offsets, destination in
                                RSSFeedOrder.shared.moveFeeds(folderSources, fromOffsets: offsets, toOffset: destination)
                            }
                        }
                        .interfaceSectionSurface()
                    }
                }

                let rootSources = store.rssRootSources
                if !rootSources.isEmpty {
                    Section(header: Text(folders.isEmpty ? "" : String(localized: "Ungrouped", bundle: .module)).foregroundStyle(DSColor.textSecondary)) {
                        ForEach(rootSources) { source in
                            sourceRow(source)
                        }
                        .onMove { offsets, destination in
                            RSSFeedOrder.shared.moveFeeds(rootSources, fromOffsets: offsets, toOffset: destination)
                        }
                    }
                    .interfaceSectionSurface()
                }
            }
            .softScrollEdges()
            .environment(\.editMode, $editMode)
            .navigationTitle(String(localized: "Organize Feeds", bundle: .module))
            .toolbarTitleDisplayMode(.inline)
            .themedAppSurface()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation(reduceMotion ? nil : DSAnimation.standard) {
                            editMode = (editMode == .active) ? .inactive : .active
                        }
                    } label: {
                        Label(
                            editMode == .active ? String(localized: "Stop Editing", bundle: .module) : String(localized: "Edit", bundle: .module),
                            systemImage: editMode == .active ? "xmark" : "checklist"
                        )
                        .labelStyle(.iconOnly)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Label(String(localized: "Done", bundle: .module), systemImage: "checkmark")
                            .labelStyle(.iconOnly)
                    }
                }
            }
            .sheet(item: $sourceToEdit) { source in
                EditRSSSourceSheet(source: source, store: store)
            }
        }
    }

    private func sourceRow(_ source: Feed) -> some View {
        Button {
            sourceToEdit = source
        } label: {
            HStack(spacing: 12) {
                RSSFaviconView(source: source, size: 24)
                    .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(source.displayTitle)
                        .font(DSFont.body)
                        .foregroundStyle(DSColor.textPrimary)
                        .lineLimit(1)
                    Text(source.feedURL.absoluteString)
                        .font(DSFont.caption)
                        .foregroundStyle(DSColor.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .tint(.primary)
        // Host: Saved Links belongs to the app. It can be placed, not edited.
        .disabled(ReaderStore.isManagedFeed(source.id))
    }
}
