// Library detail routes under Yuedu's tab title and toolbar. The navigation stack lives once
// in LibraryView; changing a sidebar route never replaces a live reader stack.
import SwiftUI

extension LibraryView {
    var libraryDetailRoot: some View {
        VStack(spacing: 0) {
            if isSearchVisible || sidebarSelection == .search {
                LibrarySearchBar(query: $searchQuery)
                    .focused($librarySearchFocused)
            }
            if let syncMonitor, syncMonitor.status != .disabled {
                SyncStatusView(monitor: syncMonitor)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.bottom, DSSpacing.xs)
            }
            if viewModel.isInitialLoad {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityIdentifier("libraryLoadingIndicator")
            } else {
                librarySelectedContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Upstream PageBackgroundView: Explore's sections shade a white page.
        .background((sidebarSelection == .home ? DSColor.background : DSColor.groupedBackground).ignoresSafeArea())
        .rootTabTitle(
            detailTitle, onScroll: titleScrollBehavior, style: titleStyle,
            identifier: sidebarSelection == .home ? "readrHomeTitle" : "readrLibraryTitle",
            containerIdentifier: "readrLibraryHeader"
        )
        .toolbar {
            if !(isEditingHome && sidebarSelection == .home) { libraryToolbar }
        }
    }

    private var titleStyle: RootTabTitleStyle {
        switch sidebarSelection ?? .home {
        case .home, .allBooks, .search: return .root
        default: return .scope
        }
    }

    /// As upstream: 探索 and 搜索 minimize the bar, 書架 fades its title, and 探索 keeps its bar
    /// while it is edited.
    private var titleScrollBehavior: RootTabBarScrollBehavior {
        switch sidebarSelection ?? .home {
        case .home: return isEditingHome ? .fadesTitle : .minimizesBar
        case .search: return .minimizesBar
        default: return .fadesTitle
        }
    }

    private var detailTitle: String {
        if containerModel.normalizedQuery != nil, homeSourceSelection == .library { return String(localized: "Results") }
        switch sidebarSelection ?? .home {
        case .bookSources: return String(localized: "Legado Book Sources")
        case .sourceIndex: return String(localized: "Sources")
        case .settings: return String(localized: "Settings")
        case .search: return String(localized: "Search")
        // Upstream heads this page with its tab's own name.
        case .home: return String(localized: "Explore")
        case .allBooks: return String(localized: "All Books")
        case .books: return String(localized: "Books")
        case .pdfs: return String(localized: "PDFs")
        case .finished: return String(localized: "Finished")
        case .notes: return String(localized: "Highlights & Notes")
        case .articles: return String(localized: "Articles")
        case .hebrewBooks: return String(localized: "HebrewBooks")
        case .catalog(let id): return savedOPDSCatalogs.first { $0.id == id }?.name ?? String(localized: "Catalog")
        case .filter(let filter): return filter.displayName
        }
    }

    private var libraryToolbar: LibraryNavBar {
        LibraryNavBar(
            viewMode: viewModel.viewMode,
            isAIChatAvailable: isAIChatAvailable,
            isSearchEnabled: homeSourceSelection != .library || !viewModel.isEmpty,
            onSettings: { isShowingSettings = true },
            onSearchToggle: {
                if sidebarSelection == .search {
                    sidebarSelection = .allBooks
                    searchQuery = ""
                    return
                }
                isSearchVisible.toggle()
                if !isSearchVisible { searchQuery = "" }
            },
            onViewModeToggle: {
                viewModel.toggleViewMode()
                if sidebarSelection == .home { sidebarSelection = .allBooks }
            },
            onCollections: { openCollections() },
            onOPDSCatalogs: { isShowingOPDSCatalogs = true },
            onAIChat: { isShowingAIChat = true },
            onImport: { isShowingImporter = true },
            onOpenArticles: sidebarSelection == .home ? { sidebarSelection = .articles } : nil,
            // Preserve this scene's search text, but let the new window
            // take keyboard ownership without a stale focused field.
            beforeOpeningWindow: { librarySearchFocused = false },
            sortOrder: homeSourceSelection == .library && sidebarSelection != .home && sidebarSelection != .notes
                ? $viewModel.sortOrder : nil,
            sourceSelection: sourceSelectionBinding,
            catalogs: savedOPDSCatalogs
        )
    }

    @ViewBuilder private var librarySelectedContent: some View {
        switch homeSourceSelection {
        case .hebrewBooks:
            HebrewBooksBrowserView(
                viewMode: viewModel.viewMode, searchQuery: searchQuery,
                onOpenReader: openCatalogReader
            )
                .id("hebrewbooks")
        case .catalog(let id):
            if let catalog = savedOPDSCatalogs.first(where: { $0.id == id }),
               let url = URL(string: catalog.url) {
                HomeCatalogBrowserView(
                    catalogURL: url, catalogName: catalog.name,
                    credentials: HomeCatalogStore.credentials(for: catalog),
                    viewMode: viewModel.viewMode, searchQuery: searchQuery,
                    onOpenReader: openCatalogReader
                )
                .id(catalog.id)
            } else {
                ContentUnavailableView {
                    Label("Catalog Unavailable", systemImage: "globe")
                } description: {
                    EmptyView()
                } actions: {
                    Button("Back to Library") { sidebarSelection = .allBooks }
                }
            }
        case .library:
            if sidebarSelection == .notes {
                ReadrLibraryNotesView(
                    books: viewModel.books,
                    modelContainer: modelContext.container,
                    selectedBookKey: $selectedNotesBookKey,
                    onCountChange: { annotationCount = $0 },
                    onNavigate: { book, locator in
                        Task { @MainActor in
                            await AIPendingBookNavigationStore.shared.set(locator, for: book.fingerprintKey)
                            openBook(book)
                        }
                    }
                )
            } else if sidebarSelection == .home && containerModel.normalizedQuery == nil {
                homeContent
            } else if viewModel.isEmpty {
                emptyState
            } else if displayedBooks.isEmpty {
                ContentUnavailableView.search(text: containerModel.normalizedQuery ?? detailTitle)
            } else {
                // Yuedu's AdaptiveContentContainer: a centred shelf in a regular window.
                libraryBooksBody
                    .frame(maxWidth: horizontalSizeClass == .regular ? DSLayout.readableShelfWidth : .infinity,
                           alignment: .top)
                    .frame(maxWidth: .infinity, alignment: .top)
            }
        }
    }

    @ViewBuilder private var libraryBooksBody: some View {
        switch viewModel.viewMode {
        case .grid:
            ScrollView {
                gridBody.rootTabTitleScrollAnchor()
            }
            .scrollPosition(id: bookAnchor)
            .scrollDismissesKeyboard(.immediately)
        case .list:
            listBody
        }
    }

    private func openCatalogReader(_ book: LibraryBookItem, _ isTransient: Bool) {
        isPushingReader = true
        navigationPath.append(ReadrCatalogReaderRoute(book: book, isTransient: isTransient))
    }
}

/// A presentation route only. The original transient reader remains the sole
/// owner of Save-to-Library and unsaved-close cleanup.
struct ReadrCatalogReaderRoute: Hashable {
    let book: LibraryBookItem
    let isTransient: Bool
}
