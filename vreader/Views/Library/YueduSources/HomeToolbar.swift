// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Features/Explore/Home/ExploreHome.swift (toolbar,
// configurationsButton, ExploreMoreMenu). The menu keeps upstream's groups: the home, its
// sources, then what the page does. The host's own commands that act from any page follow.
import SwiftUI

/// What the home's menu does outside the home.
struct HomeToolbarActions {
    let sourceSelection: Binding<HomeSourceSelection>
    let catalogs: [OPDSSavedCatalog]
    let manageCatalogs: () -> Void
    let openArticles: () -> Void
    let importBooks: () -> Void
    /// Nil where the assistant is not offered.
    let openAIChat: (() -> Void)?
    let beforeOpeningWindow: () -> Void
}

struct HomeToolbar: ToolbarContent {
    let isEditing: Bool
    /// False when a later build saved this home: it is shown, not edited.
    let canEdit: Bool
    let configurationName: String
    let edit: () -> Void
    let done: () -> Void
    let addSection: () -> Void
    let openConfigurations: () -> Void
    let refresh: () -> Void
    let actions: HomeToolbarActions

    var body: some ToolbarContent {
        if isEditing {
            ToolbarItem(placement: .confirmationAction) {
                Button(homeText("Done"), action: done)
                    .accessibilityIdentifier("home.editDoneBar")
            }
            // The add button is in the middle, where the tab bar was.
            ToolbarItemGroup(placement: .bottomBar) {
                Spacer()
                Button(action: addSection) {
                    Image(systemName: "plus")
                        .accessibilityHidden(true)
                }
                .accessibilityLabel(homeText("Add Section"))
                .accessibilityIdentifier("homeEditor.addSection")
                Spacer()
            }
        } else {
            if canEdit {
                ToolbarItem(placement: .topBarTrailing) { configurationsButton }
                    .visibilityPriority(.high)
                // The configurations in their own glass, apart from the menu.
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            ToolbarItem(placement: .topBarTrailing) {
                HomeMoreMenu(canEdit: canEdit, edit: edit, refresh: refresh, actions: actions)
            }
            .visibilityPriority(ToolbarItemVisibilityPriority(higherThan: .high))
        }
    }

    private var configurationsButton: some View {
        Button(action: openConfigurations) {
            Image(systemName: "square.stack")
                .accessibilityHidden(true)
        }
        .accessibilityLabel(homeText("Home Configurations"))
        .accessibilityValue(configurationName)
        .accessibilityIdentifier("explore.configurations")
    }
}

/// A view of its own, so the window environment is read by a mounted view.
private struct HomeMoreMenu: View {
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @Environment(\.openWindow) private var openWindow
    let canEdit: Bool
    let edit: () -> Void
    let refresh: () -> Void
    let actions: HomeToolbarActions

    var body: some View {
        Menu {
            if canEdit {
                Button(action: edit) {
                    Label(homeText("Edit Home"), systemImage: "pencil")
                }
                .accessibilityIdentifier("explore.editHome")
            }
            Section {
                sourceMenu
                Button(action: actions.manageCatalogs) {
                    Label("OPDS Catalogs", systemImage: "square.stack.3d.up")
                }
                .accessibilityIdentifier("opdsCatalogsToolbarButton")
                Button(action: actions.openArticles) {
                    Label("Read article", systemImage: "doc.text.magnifyingglass")
                }
                .accessibilityIdentifier("homeReadArticleButton")
            }
            Section {
                Button(action: refresh) {
                    Label(homeText("Refresh"), systemImage: "arrow.clockwise")
                }
                .accessibilityIdentifier("explore.refresh")
                Button(action: actions.importBooks) {
                    Label("Import books", systemImage: "plus")
                }
                .accessibilityIdentifier("importBooksToolbarButton")
            }
            // The host's own, with no place upstream.
            Section {
                if supportsMultipleWindows {
                    Button("New Window", systemImage: "plus.rectangle.on.rectangle") {
                        actions.beforeOpeningWindow()
                        openWindow(id: VReaderApp.libraryWindowGroupID)
                    }
                    .accessibilityIdentifier("libraryNewWindowButton")
                }
                if let openAIChat = actions.openAIChat {
                    Button(action: openAIChat) { Label("AI Chat", systemImage: "sparkles") }
                        .accessibilityIdentifier("aiChatToolbarButton")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .accessibilityHidden(true)
        }
        .accessibilityLabel(yueduSourceLocalized("更多"))
        // The name the library's menu has too, for the commands both hold.
        .accessibilityIdentifier("libraryActionsMenu")
    }

    private var sourceTitle: String {
        switch actions.sourceSelection.wrappedValue {
        case .library: String(localized: "Library")
        case .hebrewBooks: "HebrewBooks"
        case .catalog(let id): actions.catalogs.first { $0.id == id }?.name ?? String(localized: "Catalog")
        }
    }

    /// The window's reading source, as the library's own menu offers it.
    private var sourceMenu: some View {
        Menu {
            Picker("Reading source", selection: actions.sourceSelection) {
                Label("Library", systemImage: "books.vertical").tag(HomeSourceSelection.library)
                Label("HebrewBooks", systemImage: "book.closed").tag(HomeSourceSelection.hebrewBooks)
                ForEach(actions.catalogs) { catalog in
                    Label(catalog.name, systemImage: "globe").tag(HomeSourceSelection.catalog(catalog.id))
                }
            }
        } label: {
            // Nested system menus can omit their accessibility value.
            Label("Reading source · \(sourceTitle)", systemImage: "books.vertical")
        }
        .accessibilityIdentifier("homeSourceMenu")
    }
}
