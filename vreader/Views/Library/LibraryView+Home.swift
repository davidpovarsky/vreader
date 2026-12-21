// The Explore page: Yuedu's own home (ExploreHome) over this window's library, stack and actions.
import SwiftUI

extension LibraryView {
    var homeContent: some View {
        ExploreHome(
            library: HomeLibrary(
                books: viewModel.books,
                collections: collectionRecords.map { .init(name: $0.name, bookCount: $0.bookCount) }),
            isLibraryEmpty: viewModel.isEmpty,
            coverVersion: coverPickCoordinator.coverVersion,
            path: $navigationPath,
            position: $explorePosition,
            toolbarActions: HomeToolbarActions(
                sourceSelection: sourceSelectionBinding,
                catalogs: savedOPDSCatalogs,
                manageCatalogs: { isShowingOPDSCatalogs = true },
                openArticles: { sidebarSelection = .articles },
                importBooks: { isShowingImporter = true },
                openAIChat: isAIChatAvailable ? { isShowingAIChat = true } : nil,
                // The new window takes keyboard ownership without a stale focused field.
                beforeOpeningWindow: { librarySearchFocused = false }),
            openBook: openBook,
            openCatalogBook: { book, isTransient in
                isPushingReader = true
                navigationPath.append(ReadrCatalogReaderRoute(book: book, isTransient: isTransient))
            },
            openArticles: { sidebarSelection = .articles },
            bookMenu: { AnyView(bookContextMenu(for: $0)) },
            refreshLibrary: {
                await viewModel.refresh()
                await checkForBookSourceUpdates()
            },
            onEditingChange: { isEditingHome = $0 },
            // A book's menu on a pushed page can lead to its notes, in another tab. Every tab shows
            // this window's one path, and only the home knows its pages.
            onPageGone: {
                if sidebarSelection != .home, !isPushingReader, !navigationPath.isEmpty { navigationPath = NavigationPath() }
            }
        )
    }
}
