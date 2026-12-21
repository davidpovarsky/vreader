// Library detail routes under Yuedu's tab title and toolbar. The navigation stack lives once
// in LibraryView; changing a sidebar route never replaces a live reader stack.
import SwiftUI

extension LibraryView {
    var libraryDetailRoot: some View {
        Group {
            if viewModel.isInitialLoad {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityIdentifier("libraryLoadingIndicator")
            } else {
                libraryPage
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let syncMonitor, syncMonitor.status != .disabled {
                SyncStatusView(monitor: syncMonitor)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.bottom, DSSpacing.xs)
            }
        }
        // Upstream PageBackgroundView: Explore's sections shade a white page.
        .background((sidebarSelection == .home ? DSColor.background : DSColor.groupedBackground).ignoresSafeArea())
        .rootTabTitle(
            detailTitle, onScroll: titleScrollBehavior, style: titleStyle,
            identifier: sidebarSelection == .home ? "readrHomeTitle" : "readrLibraryTitle",
            containerIdentifier: "readrLibraryHeader"
        )
    }

    /// Each page brings its own toolbar, as upstream's tabs do.
    @ViewBuilder private var libraryPage: some View {
        switch sidebarSelection ?? .home {
        case .home:
            // The home page's toolbar belongs to the page: `homeContent` in
            // LibraryView+Home.swift applies it. Nothing is added here.
            homeContent
        case .search:
            // As upstream, the field and its chips are the page's only controls.
            searchPage
        case .notes:
            notesPage.toolbar { hostToolbar }
        case .hebrewBooks:
            HebrewBooksBrowserView(
                viewMode: viewModel.viewMode, searchQuery: searchQuery,
                onOpenReader: openCatalogReader
            )
            .id("hebrewbooks")
            .modifier(CatalogSearchField(query: $searchQuery, focus: $librarySearchFocused))
            .toolbar { catalogToolbar }
        case .catalog(let id):
            catalogPage(id)
                .modifier(CatalogSearchField(query: $searchQuery, focus: $librarySearchFocused))
                .toolbar { catalogToolbar }
        default:
            shelfPage
        }
    }

    // MARK: - Title

    private var titleStyle: RootTabTitleStyle {
        switch sidebarSelection ?? .home {
        case .notes, .hebrewBooks, .catalog: return .scope
        default: return .root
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

    /// A tab's root carries its tab's own name. On the shelf the group bar names the page.
    private var detailTitle: String {
        switch sidebarSelection ?? .home {
        case .home: return String(localized: "Explore")
        case .search: return String(localized: "Search")
        case .notes: return String(localized: "Highlights & Notes")
        case .hebrewBooks: return String(localized: "HebrewBooks")
        case .catalog(let id): return savedOPDSCatalogs.first { $0.id == id }?.name ?? String(localized: "Catalog")
        default: return String(localized: "Library")
        }
    }

    // MARK: - Host pages

    /// Host only: pages upstream has no counterpart for keep the library's options menu.
    @ToolbarContentBuilder private var hostToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            LibraryOptionsMenu(host: hostCommands) { _ in EmptyView() }
        }
        .visibilityPriority(.high)
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        LibraryImportButton { isShowingImporter = true }
    }

    @ToolbarContentBuilder private var catalogToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            LibraryOptionsMenu(host: hostCommands) { isShort in
                LibraryLayoutPicker(
                    viewMode: Binding(get: { viewModel.viewMode }, set: { viewModel.viewMode = $0 }),
                    isShort: isShort)
            }
        }
        .visibilityPriority(.high)
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        LibraryImportButton { isShowingImporter = true }
    }

    private var notesPage: some View {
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
    }

    @ViewBuilder private func catalogPage(_ id: UUID) -> some View {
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
    }

    private func openCatalogReader(_ book: LibraryBookItem, _ isTransient: Bool) {
        isPushingReader = true
        navigationPath.append(ReadrCatalogReaderRoute(book: book, isTransient: isTransient))
    }
}

/// The system's search field over a catalog's page, which filters it as you type.
private struct CatalogSearchField: ViewModifier {
    @Binding var query: String
    let focus: FocusState<Bool>.Binding

    func body(content: Content) -> some View {
        content
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: shelfLocalized("Title or author")
            )
            .searchFocused(focus)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }
}

/// A presentation route only. The original transient reader remains the sole
/// owner of Save-to-Library and unsaved-close cleanup.
struct ReadrCatalogReaderRoute: Hashable {
    let book: LibraryBookItem
    let isTransient: Bool
}
