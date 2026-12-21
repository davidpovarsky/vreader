// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Bookshelf/HomeView.swift (BookshelfAddToGroupSheet).
// Host changes: choosing a collection adds the books to it and takes them out of none. The
// same sheet also manages the collections, in place of the host's former Filter sheet: a row
// then opens its collection, and carries the folder's own rename and dissolve.
import SwiftUI

struct BookshelfAddToGroupSheet: View {
    /// What the sheet offers beside choosing a collection.
    struct Management {
        let onRename: (String, String) -> Void
        let onDissolve: (String) -> Void
    }

    let groups: [CollectionRecord]
    /// Nil when the sheet adds books to a collection.
    var management: Management?
    let onCreate: (String) -> Void
    let onChoose: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showsNewGroupAlert = false
    @State private var newGroupName = ""
    @State private var showsRenameAlert = false
    @State private var groupToRename = ""
    @State private var renameText = ""
    @State private var showsDissolveQuestion = false
    @State private var groupToDissolve = ""
    /// The list's full height, which the sheet takes: as tall as its buttons, however many
    /// collections there are and however large the text. Nil until the list is laid out.
    @State private var listHeight: CGFloat?

    private var isManaging: Bool { management != nil }

    var body: some View {
        List {
            Section {
                Button {
                    newGroupName = ""
                    showsNewGroupAlert = true
                } label: {
                    Label {
                        Text("New Collection")
                            .foregroundStyle(DSColor.textPrimary)
                    } icon: {
                        Image(systemName: "plus")
                            .foregroundStyle(DSColor.textSecondary)
                    }
                }
                .accessibilityIdentifier("newCollectionButton")
                ForEach(groups, id: \.name) { group in
                    row(group)
                }
            } header: {
                Text(isManaging ? String(localized: "Manage Collections") : String(localized: "Add to Collection"))
                    .font(DSFont.subheadline)
                    .foregroundStyle(DSColor.textSecondary)
                    .textCase(nil)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("collectionsSheetTitle")
            }
            .listRowBackground(DSColor.surface)

            Section {
                Button {
                    dismiss()
                } label: {
                    Text(isManaging ? String(localized: "Done") : String(localized: "Cancel"))
                        .font(DSFont.body.weight(.semibold))
                        .foregroundStyle(DSColor.textSecondary)
                        .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("filterDoneButton")
            }
            .listRowBackground(DSColor.surface)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .all)
        .background(DSColor.groupedBackground.ignoresSafeArea())
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentSize.height.rounded()
        } action: { _, height in
            listHeight = height > 0 ? height : nil
        }
        .presentationDetents(detents)
        .alert("New Collection", isPresented: $showsNewGroupAlert) {
            TextField("Collection name", text: $newGroupName)
            Button(shelfLocalized("Create")) { create() }
            Button("Cancel", role: .cancel) {}
        }
        .alert(shelfLocalized("Rename Collection"), isPresented: $showsRenameAlert) {
            TextField("Collection name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("OK") { management?.onRename(groupToRename, renameText) }
        }
        .confirmsDissolving(group: groupToDissolve, isPresented: $showsDissolveQuestion) {
            management?.onDissolve(groupToDissolve)
        }
    }

    @ViewBuilder
    private func row(_ group: CollectionRecord) -> some View {
        if isManaging {
            choice(group)
                .accessibilityIdentifier("collectionFilterRow_" + group.name)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    // Without the destructive role: it asks first, and the row must wait.
                    Button { askToDissolve(group.name) } label: {
                        Label(shelfLocalized("Dissolve Collection"), systemImage: "folder.badge.minus")
                    }
                    .tint(DSColor.destructive)
                    Button { beginRenaming(group.name) } label: {
                        Label(shelfLocalized("Rename Collection"), systemImage: "pencil")
                    }
                    .tint(DSColor.accent)
                }
                .contextMenu {
                    BookshelfGroupActions(
                        onRename: { beginRenaming(group.name) },
                        onDissolve: { askToDissolve(group.name) }
                    )
                }
        } else {
            choice(group)
                .accessibilityIdentifier("addToCollectionMenuItem_" + group.name)
        }
    }

    private func choice(_ group: CollectionRecord) -> some View {
        Button {
            onChoose(group.name)
            dismiss()
        } label: {
            LabeledContent {
                Text(BookshelfFolderLabel.count(group.bookCount))
            } label: {
                Label {
                    Text(group.name)
                        .foregroundStyle(DSColor.textPrimary)
                } icon: {
                    Image(systemName: "folder")
                        .foregroundStyle(DSColor.textSecondary)
                }
            }
        }
    }

    /// The list's height once it is known; the medium height for the moment before.
    private var detents: Set<PresentationDetent> {
        if let listHeight { [.height(listHeight)] } else { [.medium] }
    }

    private func beginRenaming(_ name: String) {
        groupToRename = name
        renameText = name
        showsRenameAlert = true
    }

    private func askToDissolve(_ name: String) {
        groupToDissolve = name
        showsDissolveQuestion = true
    }

    /// A new collection left unnamed keeps the sheet open, the books where they were. One
    /// made while managing is listed; one made for books takes them and closes the sheet.
    private func create() {
        let name = newGroupName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        onCreate(name)
        if !isManaging { dismiss() }
    }
}
