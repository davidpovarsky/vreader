// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu cba03375, RootTabCustomization.swift and ContentView.swift.
// See docs/third-party/Yuedu-root-tabs.md for source and changes.
import NookReaderUI
import SwiftUI

extension LibraryView {
    var yueduConnectedSources: some View {
        YueduConnectedSources(
            entries: ConnectedSourcesProjection.entries(
                catalogs: savedOPDSCatalogs,
                bookCount: viewModel.books.count,
                pdfCount: viewModel.books.filter { $0.format.lowercased() == "pdf" }.count
            ),
            onOpen: { route in
                switch route {
                case .allBooks: sidebarSelection = .allBooks
                case .pdfs: sidebarSelection = .pdfs
                case .hebrewBooks: sidebarSelection = .hebrewBooks
                case .catalog(let id): sidebarSelection = .catalog(id)
                }
            },
            onManage: { isShowingOPDSCatalogs = true }
        )
        .padding(.horizontal, homeContentInset)
        .padding(.vertical, 12)
    }
}


enum RootTabItem: String, CaseIterable, Codable, Hashable, Identifiable {
    case bookshelf
    case explore
    /// 資源庫 (Phase 5 plan, decisions 30 and 31): every library and source, RSS's feeds too.
    case library
    case search
    case settings
    /// No longer a tab (decision 30): its feeds are in 資源庫. Kept so a reader's custom RSS
    /// tab icon and the lists and theme packs naming it still decode; never drawn.
    case rss

    var id: String { rawValue }

    /// The tabs drawn, in their default order: 探索・書架・資源庫・設定・搜尋 (decision 30; 搜尋
    /// moved to the far right, 2026-10-16; 探索 first, and the app opens on it, 2026-10-25). The
    /// reader can rearrange them (#92, `GlobalSettings.rootTabOrderIDs`); with no saved order
    /// this is the order drawn. The saved visible list keeps this order regardless.
    static let tabs: [RootTabItem] = [.explore, .bookshelf, .library, .settings, .search]

    var defaultSystemImage: String {
        switch self {
        case .bookshelf: return "books.vertical.fill"
        case .explore: return "safari.fill"
        case .library: return "building.columns.fill"
        case .rss: return "newspaper.fill"
        case .settings: return "gearshape.fill"
        // No filled variant exists for the glass; this is the intended icon.
        case .search: return "magnifyingglass"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .explore: "Explore"
        case .bookshelf: "Library"
        case .library: "Sources"
        case .settings: "Settings"
        case .search: "Search"
        case .rss: "RSS"
        }
    }
}

extension LibraryView {
    // Use the sidebar destination as the sole selection. A source card, a
    // keyboard navigation action and a tab tap must resolve to the same page.
    private var selectedRootTab: RootTabItem {
        switch sidebarSelection ?? .home {
        case .home: .explore
        case .sourceIndex, .articles, .catalog, .hebrewBooks: .library
        case .settings: .settings
        case .search: .search
        default: .bookshelf
        }
    }

    private func selectRootTab(_ tab: RootTabItem) {
        guard navigationPath.isEmpty else { return }
        switch tab {
        case .explore: sidebarSelection = .home
        case .bookshelf: sidebarSelection = .allBooks
        case .library: sidebarSelection = .sourceIndex
        case .settings: sidebarSelection = .settings
        case .search: sidebarSelection = .search
        case .rss: sidebarSelection = .articles
        }
        preferredCompactColumn = .detail
    }

    var visibleTabsTabView: some View {
        TabView(selection: Binding {
            selectedRootTab
        } set: { tab in
            selectRootTab(tab)
        }) {
            ForEach(RootTabItem.tabs) { tab in
                // Keep Search at the trailing edge of the iPad strip even
                // when the split-view sidebar compresses the remaining items.
                Tab(value: tab, role: tab == .search ? .search : nil) {
                    rootTabContent(for: tab)
                } label: {
                    Label(tab.title, systemImage: tab.defaultSystemImage)
                }
                .accessibilityIdentifier("yueduRootTab_" + tab.rawValue)
            }
        }
    }

    @ViewBuilder
    private func rootTabContent(for tab: RootTabItem) -> some View {
        // Only the selected tab may own the shared reader path.
        if tab != selectedRootTab {
            Color.clear.accessibilityHidden(true)
        } else if sidebarSelection == .settings {
            SettingsView(onRootDone: { selectRootTab(.explore) })
        } else if sidebarSelection == .articles {
            NavigationStack {
                ArticleWorkspace(onExitToLibrary: { sidebarSelection = .allBooks })
            }
        } else if sidebarSelection == .sourceIndex {
            NavigationStack {
                ScrollView {
                    yueduConnectedSources
                    Button { sidebarSelection = .articles } label: {
                        Label("Articles & RSS", systemImage: "newspaper")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .accessibilityIdentifier("yueduSourceArticles")
                    Button("OPDS Catalogs") { isShowingOPDSCatalogs = true }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("yueduSourceCatalogs")
                }
                .navigationTitle("Sources")
            }
        } else {
                NavigationStack(path: $navigationPath) {
                    libraryDetailRoot
                        .navigationTitle("")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbarBackground(ReadrDesign.canvas, for: .navigationBar)
                        .navigationDestination(for: LibraryBookItem.self) { book in
                            ReaderContainerView(book: book).toolbar(.hidden, for: .tabBar)
                        }
                        .navigationDestination(for: ReadrCatalogReaderRoute.self) { route in
                            CatalogTransientReaderView(book: route.book, isTransient: route.isTransient)
                                .toolbar(.hidden, for: .tabBar)
                        }
                        .refreshable {
                            await viewModel.refresh()
                            await checkForBookSourceUpdates()
                        }
                }
        }
    }
}
