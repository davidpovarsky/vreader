// Readr Home: Continue Reading + the supplied screenshot's Recently Added shelf.
// All cards route through VReader's existing open/context-menu/cover contracts.
import SwiftUI

extension LibraryView {
    // HomeView keeps the source's 36pt rail gutters on iPhone as well as
    // iPad; the adaptive All Books grid has its own compact 20pt inset.
    var homeContentInset: CGFloat { 36 }

    var homeContent: some View {
        Group {
            if viewModel.isEmpty {
                GeometryReader { geometry in
                    ScrollView {
                        VStack(spacing: 0) {
                            emptyState.fixedSize(horizontal: false, vertical: true)
                            YueduHostHomeSections(books: viewModel.books, continueBooks: homeContinueBooks,
                                                  recentBooks: recentBooks, collections: collectionRecords,
                                                  openCollection: { sidebarSelection = .filter(.collection($0)) }, openArticles: { sidebarSelection = .articles }, openBook: openBook, contextActions: { AnyView(bookContextMenu(for: $0)) }) {
                                yueduConnectedSources
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                    }
                    .scrollPosition($explorePosition)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        YueduHostHomeSections(books: viewModel.books, continueBooks: homeContinueBooks,
                                              recentBooks: recentBooks, collections: collectionRecords,
                                                  openCollection: { sidebarSelection = .filter(.collection($0)) }, openArticles: { sidebarSelection = .articles }, openBook: openBook, contextActions: { AnyView(bookContextMenu(for: $0)) }) {
                            yueduConnectedSources
                        }
                    }
                    .padding(.vertical, 12)
                }
                .scrollPosition($explorePosition)
                .scrollDismissesKeyboard(.immediately)
            }
        }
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

struct ReadrLibraryShelf<Content: View>: View {
    let title: String
    let count: Int
    let inset: CGFloat
    let identifier: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .readrSerif(17, weight: .semibold, relativeTo: .headline)
                    .foregroundStyle(ReadrDesign.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(count.formatted())
                    .readrSans(11, relativeTo: .caption)
                    .foregroundStyle(ReadrDesign.faint)
            }
            .padding(.horizontal, inset).padding(.top, 10)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 24, content: content)
                    .padding(.horizontal, inset).padding(.vertical, 12)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}
