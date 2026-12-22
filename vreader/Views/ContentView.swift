// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu cba03375, RootTabCustomization.swift and ContentView.swift.
// See docs/third-party/Yuedu-root-tabs.md for source and changes.
import NookReaderUI
import SwiftUI

struct ContentView: View {
    let viewModel: LibraryViewModel
    var syncMonitor: SyncStatusMonitor?

    var body: some View {
        LibraryView(viewModel: viewModel, syncMonitor: syncMonitor)
            .accessibilityIdentifier("libraryView")
    }
}

// Yuedu ContentView.visibleTabsTabView. Typed Tab carries the original tag and
// tabItem label so that SwiftUI can also host secondary TabSections.
enum RootRoute: Hashable {
    case primary(RootTabItem)
    case detail(ReadrLibraryDestination)
    case catalogs, manageCollections
}

extension LibraryView {
    var usesCompactRoutes: Bool { horizontalSizeClass == .compact }

    var selectedRootTab: RootRoute {
        let destination = sidebarSelection ?? .home
        switch destination {
        case .home: return .primary(.explore)
        case .sourceIndex, .articles: return .primary(.library)
        case .settings: return .primary(.settings)
        case .search: return .primary(.search)
        // iPadOS temporarily promotes a selected sidebarOnly tab into the
        // closed strip. Keep the original primary selected and let it host
        // the exact secondary destination in both size classes.
        case .catalog, .hebrewBooks, .bookSources: return .primary(.library)
        default: return .primary(.bookshelf)
        }
    }

    func selectRootTab(_ route: RootRoute) {
        guard !isReaderOnPath else { return }
        librarySearchFocused = false
        switch route {
        // The tab in view chosen again goes back to its own page.
        case selectedRootTab where !navigationPath.isEmpty && route == .primary(stackTab):
            navigationPath = NavigationPath()
            return
        // A place on the library's stack is shown from its start.
        case .detail(let destination) where destination.isOnShelf || destination == .notes:
            closeFolder()
        default: break
        }
        switch route {
        case .primary(.explore): sidebarSelection = .home
        case .primary(.bookshelf): sidebarSelection = libraryTabDestination
        case .primary(.library): sidebarSelection = .sourceIndex
        case .primary(.settings): sidebarSelection = .settings
        case .primary(.search): sidebarSelection = .search
        case .primary(.rss): sidebarSelection = .articles
        case .detail(let destination):
            sidebarSelection = destination
        case .catalogs: isShowingOPDSCatalogs = true
        case .manageCollections: openCollections()
        }
    }

    var visibleTabsTabView: some View {
        TabView(selection: Binding {
            strandedSidebarTab ?? selectedRootTab
        } set: { tab in
            guard tab != refusedSidebarTab else { return }
            selectRootTab(tab)
        }) {
            ForEach(RootTabItem.tabs) { tab in
                Tab(value: RootRoute.primary(tab), role: tab == .search ? .search : nil) {
                    rootTabContent(for: .primary(tab))
                        .background { RootTabBarHider(visibility: rootTabBar) }
                } label: {
                    rootTabItemLabel(for: tab)
                }
                .customizationID("root." + tab.rawValue)
                .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                .accessibilityIdentifier("yueduRootTab_" + tab.rawValue)
            }
            if !usesCompactRoutes && sidebarPresented {
                ForEach(destinationGroups) { group in
                    TabSection(group.title) {
                        ForEach(group.items) { item in
                            Tab(value: item.route) {
                                rootTabContent(for: item.route)
                                    .background { RootTabBarHider(visibility: rootTabBar) }
                            } label: {
                                Label(item.title, systemImage: item.symbol)
                            }
                            .customizationID("destination." + item.id)
                            .defaultVisibility(.hidden, for: .tabBar)
                            .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                            .tabPlacement(.sidebarOnly)
                            .badge(item.count.map { Text($0.formatted()) })
                            .accessibilityIdentifier(item.id)
                        }
                    }
                    .customizationID("group." + group.id)
                    .defaultVisibility(.hidden, for: .tabBar)
                    .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                    .tabPlacement(.sidebarOnly)
                }
            }
        }
    }

    private func rootTabItemLabel(for tab: RootTabItem) -> some View {
        Label(tab.title, systemImage: tab.defaultSystemImage)
    }

    @ViewBuilder
    private func rootTabContent(for tab: RootRoute) -> some View {
        if case .primary = tab {} else {
            // A sidebar row's own tab stays empty: its page is shown in a primary tab, which
            // SwiftUI selects right after the tap. After the tabs are rebuilt (back from the
            // article workspace) UIKit can come up on the tab of the row used before, and the
            // selection SwiftUI was given last has not changed: a blank page (iOS 27.2 iPad
            // simulator, "Legado Book Sources" after HebrewBooks). A tab still on screen a moment
            // later is reported as the selection and taken back, a change SwiftUI applies.
            Color.clear.task {
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled else { return }
                refusedSidebarTab = tab
                strandedSidebarTab = tab
                try? await Task.sleep(for: .milliseconds(20))
                strandedSidebarTab = nil
                // SwiftUI answers the report through the binding, as if the row were chosen.
                // Not in this task, which ends with the tab's page.
                Task {
                    try? await Task.sleep(for: .milliseconds(300))
                    if refusedSidebarTab == tab { refusedSidebarTab = nil }
                }
            }
        }
        if tab == .primary(.settings) {
            SettingsView(onRootDone: { selectRootTab(.primary(.explore)) })
        } else if tab == .primary(.library) && sidebarSelection == .bookSources {
            NavigationStack { BookSourceListView() }
        } else if tab == .primary(.library) && (sidebarSelection == .sourceIndex || sidebarSelection == .articles) {
            NavigationStack {
                LibraryTabRoot(
                    position: $sourcePosition,
                    query: $searchQuery,
                    entries: ConnectedSourcesProjection.entries(
                        catalogs: savedOPDSCatalogs,
                        bookCount: viewModel.books.count,
                        pdfCount: viewModel.books.filter { $0.format.lowercased() == "pdf" }.count
                    ),
                    open: openConnectedSource,
                    subscriptions: { sidebarSelection = .articles }
                )
                .navigationDestination(isPresented: Binding(
                    get: { sidebarSelection == .articles && articleInterface == .yuedu },
                    set: { presented in
                        if !presented && sidebarSelection == .articles && articleInterface == .yuedu {
                            sidebarSelection = articleReturnDestination
                        }
                    }
                )) {
                    NookReaderUI.RSSListView { page in
                        AnyView(page.hidesRootTabBar().keepsRootTabSidebarAway())
                    }
                }
            }
        } else if tab == .primary(.library) && homeSourceSelection != .library {
            // A catalog's folders and books are pushed on a stack of its own, so they never
            // hold the library's reader path, and with it the tab bar.
            NavigationStack {
                SourceCatalogTabRoot(selection: homeSourceSelection) { sidebarSelection = .allBooks }
            }
            .id(homeSourceSelection)
        } else if tab == selectedRootTab {
            // Only the tab in view has a mounted stack, over its own path. A departing
            // stack's pop, as the tab or the size class changes, must not empty it.
            NavigationStack(path: Binding(get: { tab == selectedRootTab ? navigationPath : NavigationPath() }, set: { path in
                if tab == selectedRootTab { navigationPath = path }
            })) {
                libraryDetailRoot
                    .navigationDestination(for: ShelfFolderRoute.self) { shelfFolderPage($0.name) }
                    .navigationDestination(for: LibraryBookItem.self) { book in
                        // The reader keeps the ink it inherited from the former shell tint.
                        ReaderContainerView(book: book).tint(ReadrDesign.ink)
                            .hidesRootTabBar().keepsRootTabSidebarAway()
                    }
                    // A book the home opens from one of its catalog sections.
                    .navigationDestination(for: ReadrCatalogReaderRoute.self) { route in
                        CatalogTransientReaderView(book: route.book, isTransient: route.isTransient)
                            .tint(ReadrDesign.ink)
                            .hidesRootTabBar().keepsRootTabSidebarAway()
                    }
                    // No `.refreshable` here: each page has its own. One around the shelf also
                    // reaches its sideways pager, and iOS 27.2 then insets the books twice: a
                    // gap as tall as the bar over the first row.
            }
        }
    }
}
