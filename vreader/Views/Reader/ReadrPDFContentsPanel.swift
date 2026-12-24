// Readr's Bookmarks-then-Contents document outline, using VReader's original
// bookmark persistence, filters/counts and canonical navigation routes.
#if canImport(UIKit)
import SwiftUI
import SwiftData

struct ReadrPDFContentsPanel: View {
    let connection: ReadrPDFViewConnection
    let fingerprint: DocumentFingerprint
    let modelContainer: ModelContainer
    let currentLocator: Locator?
    let theme: ReaderThemeV2
    let onNavigate: (Locator, ReadrPDFDestinationTarget?) -> Void
    let onDismiss: () -> Void
    let onOpenSearch: () -> Void
    let initialTab: TOCSheetTab
    let bookTitle: String
    let excerpt: ((Locator) async -> String?)?
    @State private var selectedTab: TOCSheetTab

    @State private var bookmarkVM: BookmarkListViewModel?
    @State private var bookmarksDidLoad = false
    @State private var filterQuery = ""
    @State private var retryAction: BookmarkAction = .load

    init(connection: ReadrPDFViewConnection, fingerprint: DocumentFingerprint, modelContainer: ModelContainer,
         currentLocator: Locator?, theme: ReaderThemeV2, initialTab: TOCSheetTab = .contents,
         bookTitle: String, excerpt: ((Locator) async -> String?)? = nil,
         onNavigate: @escaping (Locator, ReadrPDFDestinationTarget?) -> Void,
         onDismiss: @escaping () -> Void, onOpenSearch: @escaping () -> Void) {
        self.connection = connection
        self.fingerprint = fingerprint
        self.modelContainer = modelContainer
        self.currentLocator = currentLocator
        self.theme = theme
        self.bookTitle = bookTitle
        self.excerpt = excerpt
        self.onNavigate = onNavigate
        self.onDismiss = onDismiss
        self.onOpenSearch = onOpenSearch
        self.initialTab = initialTab
        _selectedTab = State(initialValue: initialTab)
    }

    private enum BookmarkAction { case load, remove(UUID), rename(UUID, String) }
    private var items: [ReadrPDFOutlineItem] { ReadrPDFOutlineSnapshot.items(in: connection) }
    private var projection: ReadrPDFContentsProjection {
        ReadrPDFContentsProjection(items: items, currentPage: currentLocator?.page, query: filterQuery)
    }
    private var bookmarks: [BookmarkRecord] {
        ReadrPDFContentsProjection.orderedBookmarks(bookmarkVM?.bookmarks ?? [])
    }
    private var bookmarkedPages: Set<Int> { Set(bookmarks.compactMap { $0.locator.page }) }

    var body: some View {
        ReaderContentsShell(theme: theme, bookTitle: bookTitle, selectedTab: $selectedTab,
                            query: $filterQuery,
                            canFilter: selectedTab == .contents ? !items.isEmpty : !bookmarks.isEmpty,
                            onDismiss: onDismiss) {
            switch selectedTab {
            case .contents: contentsList
            case .bookmarks: bookmarkList
            }
        }
        .task { await perform(.load) }
    }

    private var bookmarkList: some View {
        ReaderBookmarkList(
            theme: theme, bookmarks: bookmarks, query: filterQuery, didLoad: bookmarksDidLoad,
            errorMessage: bookmarkVM?.errorMessage, onRetry: { Task { await perform(retryAction) } },
            chapterTitle: { locator in
                ReadrPDFContentsProjection(items: items, currentPage: locator.page, query: "").current?.title
            },
            excerpt: excerpt,
            onOpen: { onNavigate($0.locator, nil); onDismiss() },
            onRemove: { id in Task { await perform(.remove(id)) } },
            onRename: { id, title in Task { await perform(.rename(id, title)) } })
    }

    @ViewBuilder private var contentsList: some View {
        if !connection.capabilities.isAvailable {
            ContentUnavailableView("PDF unavailable", systemImage: "doc")
        } else if connection.capabilities.isLocked {
            ContentUnavailableView("PDF locked", systemImage: "lock")
        } else if items.isEmpty {
            ReaderContentsEmptyState(
                identifier: "tocEmptyState", title: String(localized: "No table of contents"), symbol: "list.bullet",
                message: String(localized: "This book doesn't ship a TOC. Use the scrubber to flip pages, or Search to jump to a passage."),
                searchLabel: "Open Search", onSearch: openSearch)
        } else {
            ScrollViewReader { proxy in
                List {
                    if let pinned = projection.pinnedCurrent {
                        PinnedCurrentRow(theme: theme, title: pinned.title,
                            page: pinned.pageIndex.map { $0 + 1 }, onTap: { navigate(pinned) })
                    }
                    if projection.visible.isEmpty {
                        ReaderContentsEmptyState(
                            identifier: "tocFilterNoMatchState", title: String(localized: "No chapters match"),
                            symbol: "magnifyingglass",
                            message: String(localized: "Nothing in this book's contents matches “\(trimmedQuery)”. Looking for a phrase inside the text instead?"),
                            searchLabel: "Search full text", onSearch: openSearch)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    } else {
                        TOCFilterCountRow(theme: theme, visibleCount: projection.visible.count,
                                          totalCount: items.count, query: trimmedQuery)
                        ReadrPDFOutlineList(items: projection.visible, currentID: projection.current?.id,
                            bookmarkedPages: bookmarkedPages, theme: theme, onSelect: navigate)
                    }
                }
                .task(id: connection.generation) {
                    guard trimmedQuery.isEmpty, let current = projection.current?.id else { return }
                    proxy.scrollTo(current, anchor: .center)
                }
            }
        }
    }

    private var trimmedQuery: String { filterQuery.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func navigate(_ item: ReadrPDFOutlineItem) {
        guard let target = item.destination,
              ReadrPDFNavigationResolver.destination(for: target, in: connection) != nil,
              let locator = LocatorFactory.pdf(fingerprint: fingerprint, page: target.pageIndex) else { return }
        onNavigate(locator, target)
        onDismiss()
    }

    func openSearch() { onDismiss(); onOpenSearch() }

    private func perform(_ action: BookmarkAction) async {
        let vm: BookmarkListViewModel
        if let existing = bookmarkVM { vm = existing }
        else {
            vm = BookmarkListViewModel(bookFingerprintKey: fingerprint.canonicalKey,
                store: PersistenceActor(modelContainer: modelContainer))
            bookmarkVM = vm
        }
        retryAction = action
        switch action {
        case .load: await vm.loadBookmarks(); bookmarksDidLoad = true
        case .remove(let id): await vm.removeBookmark(bookmarkId: id)
        case .rename(let id, let title): await vm.updateTitle(bookmarkId: id, title: title)
        }
    }
}
#endif
