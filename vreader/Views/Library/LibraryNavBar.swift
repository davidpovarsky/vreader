// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu cba03375, Modules/Features/Bookshelf/HomeView.swift
// (shelfToolbar, bookshelfOptionsMenu, addBookMenu).
// The library's native toolbar: the options menu leads and the add button trails, each in
// its own glass. All VReader commands keep their callbacks and action IDs in the menu.
import SwiftUI

struct LibraryNavBar: ToolbarContent {
    let viewMode: LibraryViewMode
    let isAIChatAvailable: Bool
    let isSearchEnabled: Bool
    let onSettings: () -> Void
    let onSearchToggle: () -> Void
    let onViewModeToggle: () -> Void
    let onCollections: () -> Void
    let onOPDSCatalogs: () -> Void
    let onAIChat: () -> Void
    let onImport: () -> Void
    var onOpenArticles: (() -> Void)?
    var beforeOpeningWindow: () -> Void = {}
    var sortOrder: Binding<LibrarySortOrder>?
    var sourceSelection: Binding<HomeSourceSelection>?
    var catalogs: [OPDSSavedCatalog] = []

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            LibraryOptionsMenu(actions: self)
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
            // One way to add a book here, so the button acts at once instead of opening
            // upstream's two-item menu.
            Button(action: onImport) {
                Image(systemName: "plus")
                    .font(DSFont.toolbarIcon)
                    .frame(minWidth: DSLayout.minimumTapTarget, minHeight: DSLayout.minimumTapTarget)
                    .contentShape(Rectangle())
            }
            .keyboardShortcut("i", modifiers: .command)
            .accessibilityLabel("Import books")
            .accessibilityIdentifier("importBooksToolbarButton")
        }
    }
}

/// A view of its own, so the window environment is read by a mounted view.
private struct LibraryOptionsMenu: View {
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @Environment(\.openWindow) private var openWindow
    let actions: LibraryNavBar

    var body: some View {
        Menu {
            if actions.isSearchEnabled {
                Button(action: actions.onSearchToggle) { Label("Search", systemImage: "magnifyingglass") }
                    .accessibilityIdentifier("librarySearchToggleButton")
            }
            Button(action: actions.onViewModeToggle) {
                Label(actions.viewMode == .grid ? "Switch to list view" : "Switch to grid view",
                      systemImage: actions.viewMode == .grid ? "list.bullet" : "square.grid.2x2")
            }
            .accessibilityIdentifier("viewModeToggle")
            if let sortOrder = actions.sortOrder {
                LibrarySortMenu(sortOrder: sortOrder)
            }
            Divider()
            if let sourceSelection = actions.sourceSelection {
                sourceMenu(sourceSelection)
            }
            Button(action: actions.onCollections) { Label("Collections", systemImage: "folder") }
                .accessibilityIdentifier("collectionsToolbarButton")
            Button(action: actions.onOPDSCatalogs) { Label("OPDS Catalogs", systemImage: "globe") }
                .accessibilityIdentifier("opdsCatalogsToolbarButton")
            if let onOpenArticles = actions.onOpenArticles {
                Button(action: onOpenArticles) { Label("Read article", systemImage: "doc.text.magnifyingglass") }
                    .accessibilityIdentifier("homeReadArticleButton")
            }
            Divider()
            if supportsMultipleWindows {
                Button("New Window", systemImage: "plus.rectangle.on.rectangle") {
                    actions.beforeOpeningWindow()
                    openWindow(id: VReaderApp.libraryWindowGroupID)
                }
                .accessibilityIdentifier("libraryNewWindowButton")
            }
            if actions.isAIChatAvailable {
                Button(action: actions.onAIChat) { Label("AI Chat", systemImage: "sparkles") }
                    .accessibilityIdentifier("aiChatToolbarButton")
            }
            Button(action: actions.onSettings) { Label("Settings", systemImage: "gearshape") }
                .accessibilityIdentifier("settingsToolbarButton")
        } label: {
            Image(systemName: "ellipsis")
                .font(DSFont.toolbarIcon)
                .frame(minWidth: DSLayout.minimumTapTarget, minHeight: DSLayout.minimumTapTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Library actions")
        .accessibilityIdentifier("libraryActionsMenu")
    }

    private func sourceMenu(_ selection: Binding<HomeSourceSelection>) -> some View {
        Menu {
            // A native picker publishes the selected trait. A checkmark
            // image alone leaves the active source ambiguous to VoiceOver.
            Picker("Reading source", selection: selection) {
                Label("Library", systemImage: "books.vertical").tag(HomeSourceSelection.library)
                Label("HebrewBooks", systemImage: "book.closed").tag(HomeSourceSelection.hebrewBooks)
                ForEach(actions.catalogs) { catalog in
                    Label(catalog.name, systemImage: "globe").tag(HomeSourceSelection.catalog(catalog.id))
                }
            }
            Divider()
            Button("Manage Catalogs…", systemImage: "slider.horizontal.3", action: actions.onOPDSCatalogs)
        } label: {
            // Nested system menus can omit their accessibility value.
            Label("Reading source · \(sourceTitle(for: selection.wrappedValue))",
                  systemImage: "books.vertical")
        }
        .accessibilityLabel("Reading source · \(sourceTitle(for: selection.wrappedValue))")
        .accessibilityValue(sourceTitle(for: selection.wrappedValue))
        .accessibilityIdentifier("homeSourceMenu")
    }

    private func sourceTitle(for source: HomeSourceSelection) -> String {
        switch source {
        case .library: return String(localized: "Library")
        case .hebrewBooks: return String(localized: "HebrewBooks")
        case .catalog(let id): return actions.catalogs.first { $0.id == id }?.name ?? String(localized: "Catalog")
        }
    }
}

private struct LibrarySortMenu: View {
    @Binding var sortOrder: LibrarySortOrder

    var body: some View {
        Menu {
            Picker("Sort By", selection: $sortOrder) {
                ForEach(LibrarySortOrder.allCases) { order in Text(order.label).tag(order) }
            }
        } label: {
            Label("Sort books", systemImage: "arrow.up.arrow.down")
        }
        .accessibilityLabel("Sort books")
        .accessibilityValue(sortOrder.label)
        .accessibilityIdentifier("sortPicker")
    }
}
