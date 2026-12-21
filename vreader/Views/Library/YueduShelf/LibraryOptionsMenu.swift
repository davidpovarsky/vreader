// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Bookshelf/HomeView.swift (bookshelfOptionsMenu, addBookMenu).
// The page's own options come first, as upstream has them. What follows is the host's: the
// commands upstream has no place for, in the one menu instead of buttons of their own.
import SwiftUI

/// The host's commands, the same on every library page.
struct LibraryHostCommands {
    /// The sidebar's destinations. An iPhone has no sidebar, and an iPad's can be closed.
    let destinations: [LibraryDestinationGroup]
    let go: (RootRoute) -> Void
    let source: Binding<HomeSourceSelection>
    let catalogs: [OPDSSavedCatalog]
    let onManageCatalogs: () -> Void
    let onAIChat: (() -> Void)?
    let onSettings: () -> Void
    var beforeOpeningWindow: () -> Void = {}
}

/// A view of its own, so the window environment is read by a mounted view.
struct LibraryOptionsMenu<PageOptions: View>: View {
    let host: LibraryHostCommands
    /// Takes whether the menu must be short: layout and sort are then submenus.
    @ViewBuilder let pageOptions: (_ isShort: Bool) -> PageOptions
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @Environment(\.openWindow) private var openWindow
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Menu {
            // One row of icons, first, so that no screen is too short to show them.
            ControlGroup {
                Button { host.go(.primary(.search)) } label: {
                    Label("Search", systemImage: "magnifyingglass")
                }
                .accessibilityIdentifier("librarySearchToggleButton")
                if let onAIChat = host.onAIChat {
                    Button(action: onAIChat) { Label("AI Chat", systemImage: "sparkles") }
                        .accessibilityIdentifier("aiChatToolbarButton")
                }
                Button(action: host.onSettings) { Label("Settings", systemImage: "gearshape") }
                    .accessibilityIdentifier("settingsToolbarButton")
            }

            // Inline, as upstream's, the options are taller than an iPhone on its side.
            pageOptions(verticalSizeClass == .compact || dynamicTypeSize >= .xxxLarge)

            Divider()

            browseMenu
            sourceMenu
            if supportsMultipleWindows {
                Button("New Window", systemImage: "plus.rectangle.on.rectangle") {
                    host.beforeOpeningWindow()
                    openWindow(id: VReaderApp.libraryWindowGroupID)
                }
                .accessibilityIdentifier("libraryNewWindowButton")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(DSFont.toolbarIcon)
        }
        // The first item stays at the top wherever the menu opens.
        .menuOrder(.fixed)
        .accessibilityLabel("Library actions")
        .accessibilityIdentifier("libraryActionsMenu")
    }

    /// What the bar's former Browse button held.
    private var browseMenu: some View {
        Menu {
            ForEach(host.destinations) { group in
                Section(group.title) {
                    ForEach(group.items) { item in
                        Button { host.go(item.route) } label: {
                            Label(item.title, systemImage: item.symbol)
                        }
                        .accessibilityIdentifier(item.id)
                    }
                }
            }
        } label: {
            Label("Browse", systemImage: "rectangle.grid.1x2")
        }
        .accessibilityIdentifier("yueduCompactDestinations")
    }

    private var sourceMenu: some View {
        Menu {
            // A native picker publishes the selected trait. A checkmark
            // image alone leaves the active source ambiguous to VoiceOver.
            Picker("Reading source", selection: host.source) {
                Label("Library", systemImage: "books.vertical").tag(HomeSourceSelection.library)
                Label("HebrewBooks", systemImage: "book.closed").tag(HomeSourceSelection.hebrewBooks)
                ForEach(host.catalogs) { catalog in
                    Label(catalog.name, systemImage: "globe").tag(HomeSourceSelection.catalog(catalog.id))
                }
            }
            Divider()
            Button("Manage Catalogs…", systemImage: "slider.horizontal.3", action: host.onManageCatalogs)
        } label: {
            // Nested system menus can omit their accessibility value.
            Label("Reading source · \(sourceTitle)", systemImage: "books.vertical")
        }
        .accessibilityLabel("Reading source · \(sourceTitle)")
        .accessibilityValue(sourceTitle)
        .accessibilityIdentifier("homeSourceMenu")
    }

    private var sourceTitle: String {
        switch host.source.wrappedValue {
        case .library: String(localized: "Library")
        case .hebrewBooks: String(localized: "HebrewBooks")
        case .catalog(let id):
            host.catalogs.first { $0.id == id }?.name ?? String(localized: "Catalog")
        }
    }
}

/// List or grid: inline in the options menu, a submenu where that must be short.
struct LibraryLayoutPicker: View {
    @Binding var viewMode: LibraryViewMode
    let isShort: Bool

    var body: some View {
        if isShort {
            picker.pickerStyle(.menu).accessibilityIdentifier("viewModeToggle")
        } else {
            picker.pickerStyle(.inline).labelsHidden()
        }
    }

    private var picker: some View {
        Picker(shelfLocalized("Layout"), selection: $viewMode) {
            Label(shelfLocalized("List"), systemImage: "list.bullet").tag(LibraryViewMode.list)
            Label(shelfLocalized("Grid"), systemImage: "square.grid.2x2").tag(LibraryViewMode.grid)
        }
    }
}

/// The shelf's order, laid out as `LibraryLayoutPicker` is.
struct LibrarySortPicker: View {
    @Binding var sortOrder: LibrarySortOrder
    let isShort: Bool

    var body: some View {
        if isShort {
            picker.pickerStyle(.menu).accessibilityIdentifier("sortPicker")
        } else {
            picker.pickerStyle(.inline).labelsHidden()
        }
    }

    private var picker: some View {
        Picker("Sort books", selection: $sortOrder) {
            ForEach(LibrarySortOrder.allCases) { order in
                Text(order.label).tag(order)
            }
        }
    }
}

/// The add button. The host has one way to add a book, so it acts at once instead of opening
/// upstream's two-item menu.
struct LibraryImportButton: ToolbarContent {
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: action) {
                Image(systemName: "plus")
                    .font(DSFont.toolbarIcon)
            }
            .keyboardShortcut("i", modifiers: .command)
            .accessibilityLabel("Import books")
            .accessibilityIdentifier("importBooksToolbarButton")
        }
        // Never folded into the overflow, whatever else the bar holds.
        .visibilityPriority(ToolbarItemVisibilityPriority(higherThan: .high))
    }
}
