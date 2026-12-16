// Readr detail routes and in-content header. The navigation stack lives once
// in LibraryView; changing a sidebar route never replaces a live reader stack.
import SwiftUI

extension LibraryView {
    var libraryDetailRoot: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                libraryHeader(availableWidth: geometry.size.width)
                if isSearchVisible || sidebarSelection == .search {
                    LibrarySearchBar(query: $searchQuery)
                        .focused($librarySearchFocused)
                        .padding(.bottom, 12)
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
            .background(ReadrDesign.canvas.ignoresSafeArea())
        }
    }

    private var detailTitle: String {
        if containerModel.normalizedQuery != nil, homeSourceSelection == .library { return "Results" }
        switch sidebarSelection ?? .home {
        case .bookSources: return "Legado Book Sources"
        case .sourceIndex: return "Sources"
        case .settings: return "Settings"
        case .search: return "Search"
        case .home: return "Home"
        case .allBooks: return "All Books"
        case .books: return "Books"
        case .pdfs: return "PDFs"
        case .finished: return "Finished"
        case .notes: return "Highlights & Notes"
        case .articles: return "Articles"
        case .hebrewBooks: return "HebrewBooks"
        case .catalog(let id): return savedOPDSCatalogs.first { $0.id == id }?.name ?? "Catalog"
        case .filter(let filter): return filter.displayName
        }
    }

    private func libraryHeader(availableWidth: CGFloat) -> some View {
        LibraryNavBar(
            viewMode: viewModel.viewMode,
            isAIChatAvailable: isAIChatAvailable,
            isSearchEnabled: homeSourceSelection != .library || !viewModel.isEmpty,
            syncMonitor: syncMonitor,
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
            // Preserve this scene's search text, but let the new window
            // take keyboard ownership without a stale focused field.
            beforeOpeningWindow: { librarySearchFocused = false },
            title: detailTitle,
            titleIdentifier: sidebarSelection == .home ? "readrHomeTitle" : "readrLibraryTitle",
            horizontalInset: sidebarSelection == .home && containerModel.normalizedQuery == nil
                ? homeContentInset : contentInset,
            availableWidth: availableWidth,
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
                    Text("This catalog is no longer available. Choose Library or another catalog.")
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
                libraryBooksBody
            }
        }
    }

    @ViewBuilder private var libraryBooksBody: some View {
        switch viewModel.viewMode {
        case .grid:
            ScrollView {
                gridBody.padding(.top, 6).padding(.bottom, 36)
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
