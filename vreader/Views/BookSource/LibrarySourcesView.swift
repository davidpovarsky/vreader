// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/Library/LibraryEntries.swift
// (LibrarySourceEntry, LibrarySourcesView) and Modules/Features/BookSource/
// BookSourceQuickActions.swift. The host's sources have no discover page, so a card opens the
// search of its source; login, variables and refreshing are left out.

import SwiftData
import SwiftUI

/// One group's sources, or all of them, as cards.
struct LibrarySourcesView: View {
    let group: String?

    @Query(filter: #Predicate<BookSource> { $0.enabled },
           sort: [SortDescriptor(\BookSource.customOrder), SortDescriptor(\BookSource.sourceName)])
    private var enabledSources: [BookSource]

    private var sources: [BookSource] {
        guard let group else { return enabledSources }
        return enabledSources.filter { BookSourceGroups.names(in: $0.sourceGroup).contains(group) }
    }

    var body: some View {
        let shown = sources
        ScrollView {
            LibraryEntries { layout in
                ForEach(shown) { LibrarySourceEntry(source: $0, layout: layout) }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .overlay {
            if shown.isEmpty { ContentUnavailableView("No Book Sources", systemImage: "square.grid.2x2") }
        }
        .sourcesPageSurface()
        .navigationTitle(group ?? sourcesText("All sources"))
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    LibraryLayoutMenuItems()
                } label: {
                    Image(systemName: "ellipsis")
                        .accessibilityHidden(true)
                }
                .accessibilityLabel("More")
            }
        }
    }
}

/// A source's card: opens its search; a long press offers what can be done with it.
struct LibrarySourceEntry: View {
    let source: BookSource
    let layout: ExploreEntryLabel.Layout

    @Environment(\.modelContext) private var modelContext
    @Query private var allSources: [BookSource]
    @State private var isEditing = false
    @State private var asksDeletion = false
    @State private var failure: String?

    private var manager: BookSourceManager { BookSourceManager(context: modelContext) }

    var body: some View {
        NavigationLink {
            BookSourceSearchView(route: BookSourceSearchRoute(source: source))
        } label: {
            ExploreEntryLabel(title: source.sourceName, artwork: .source, layout: layout,
                              subtitle: BookSourceManager.domain(of: source.sourceURL))
        }
        .buttonStyle(ExploreTileButtonStyle())
        .accessibilityLabel(source.sourceName)
        .accessibilityIdentifier("library.source.\(source.sourceURL)")
        .contextMenu {
            Button { isEditing = true } label: { Label("Edit", systemImage: "square.and.pencil") }
            Button { perform { try manager.move(source, toTop: true, among: allSources) } } label: {
                Label(sourcesText("Move to top"), systemImage: "arrow.up.to.line")
            }
            Divider()
            Button(role: .destructive) { asksDeletion = true } label: { Label("Delete", systemImage: "trash") }
        }
        // On the card, not in the menu: a context menu's content is gone once it closes.
        .confirmationDialog(sourcesText("Delete this source?"), isPresented: $asksDeletion, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { perform { try manager.delete([source]) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(source.sourceName)
        }
        .sheet(isPresented: $isEditing) {
            BookSourceEditView(source: source) { draft in
                let failure = manager.save(draft, editing: source)
                if failure == nil { isEditing = false }
                return failure
            } onCancel: {
                isEditing = false
            }
            .sourcesReadableWidth(SourcesLayout.readableExpandedWidth)
        }
        .alert(sourcesText("Couldn’t complete the action"), isPresented: Binding(
            get: { failure != nil }, set: { if !$0 { failure = nil } }
        )) {
            Button("OK") {}
        } message: {
            Text(failure ?? "")
        }
    }

    private func perform(_ work: () throws -> Void) {
        do { try work() } catch { failure = error.localizedDescription }
    }
}
