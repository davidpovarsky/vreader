// The Explore page: Yuedu's editable sections, then the connected sources.
// All cards route through VReader's existing open/context-menu/cover contracts.
import SwiftUI

extension LibraryView {
    // Upstream's home puts every section 16pt from the page's edge and starts at the top. A
    // shelf with no books takes no room, so an empty library shows its state after the sources.
    var homeContent: some View {
        ScrollView {
            YueduHostHomeSections(
                books: viewModel.books, continueBooks: homeContinueBooks,
                recentBooks: recentBooks, collections: collectionRecords,
                openCollection: { sidebarSelection = .filter(.collection($0)) },
                openBook: openBook,
                contextActions: { AnyView(bookContextMenu(for: $0)) },
                onEditingChange: { isEditingHome = $0 }
            ) {
                yueduConnectedSources
                if viewModel.isEmpty {
                    emptyState.padding(.top, DSSpacing.xl)
                }
            }
            .padding(.vertical, DSSpacing.lg)
            .rootTabTitleScrollAnchor()
        }
        .scrollPosition($explorePosition)
        .scrollDismissesKeyboard(.immediately)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readrHomeView")
    }

    private var homeContinueBooks: [LibraryBookItem] {
        viewModel.books.filter {
            ($0.lastOpenedAt != nil || $0.lastReadAt != nil) && $0.readingProgressState != .finished
        }.sorted {
            ($0.lastReadAt ?? $0.lastOpenedAt ?? .distantPast)
                > ($1.lastReadAt ?? $1.lastOpenedAt ?? .distantPast)
        }
    }

    private var recentBooks: [LibraryBookItem] {
        // Unlike upstream's newer "Not started yet", the supplied Home image
        // intentionally shows Recently Added and may repeat a Continue book.
        _ = coverPickCoordinator.coverVersion
        return Array(viewModel.books.sorted { $0.addedAt > $1.addedAt }.prefix(12))
    }
}
