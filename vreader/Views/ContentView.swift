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
            // Its own container: a bare identifier replaces that of the article workspace inside.
            .accessibilityElement(children: .contain)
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
        guard navigationPath.isEmpty else { return }
        librarySearchFocused = false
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
            selectedRootTab
        } set: { tab in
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
        if tab == .primary(.settings) {
            SettingsView(onRootDone: { selectRootTab(.primary(.explore)) })
        } else if tab == .primary(.library) && sidebarSelection == .bookSources {
            NavigationStack { BookSourceListView().toolbar { compactDestinations } }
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
                    subscriptions: { sidebarSelection = .articles },
                    catalogs: { isShowingOPDSCatalogs = true }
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
                .toolbar { compactDestinations }
            }
        } else if tab == selectedRootTab {
            // Only one mounted stack owns the VReader path. Ignore a departing
            // stack's pop notification during a size-class transition.
            NavigationStack(path: Binding(get: { navigationPath }, set: { path in
                if tab == selectedRootTab { navigationPath = path }
            })) {
                libraryDetailRoot
                    .toolbar {
                        if tab == .primary(.bookshelf) || tab == .primary(.library) {
                            compactDestinations
                        }
                    }
                    .navigationDestination(for: LibraryBookItem.self) { book in
                        // The reader keeps the ink it inherited from the former shell tint.
                        ReaderContainerView(book: book).tint(ReadrDesign.ink)
                            .hidesRootTabBar().keepsRootTabSidebarAway()
                    }
                    .navigationDestination(for: ReadrCatalogReaderRoute.self) { route in
                        CatalogTransientReaderView(book: route.book, isTransient: route.isTransient)
                            .tint(ReadrDesign.ink)
                            .hidesRootTabBar().keepsRootTabSidebarAway()
                    }
                    .refreshable {
                        await viewModel.refresh()
                        await checkForBookSourceUpdates()
                    }
            }
        }
    }
}
