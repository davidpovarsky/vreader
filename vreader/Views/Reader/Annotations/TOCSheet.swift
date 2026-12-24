// Purpose: Feature #62 WI-3 — the navigation half of the
// annotations-panel split: Contents + Bookmarks.
//
// `TOCSheet` is the "leave the current page" sheet. It wraps the shared
// `ReaderSheetChrome` with `title` set to the book title at runtime
// (the design's `TOCSheetV2` titles with the book name), a 2-tab
// segmented control with per-tab count badges, and the design-faithful
// `TOCContentsRow` / `TOCBookmarkRow` rows (`TOCSheetRows.swift`).
//
// The sheet OWNS its bookmark loading — a `BookmarkListViewModel`
// constructed in its own `.task` — so the Bookmarks count badge is live
// the moment the sheet appears even when it opens on the Contents tab
// (Gate-2 round-2 finding 5). The current-chapter determination reuses
// `TOCListView`'s `activeEntryIndex` matching logic, lifted here. The
// Contents list wraps a `ScrollViewReader` and auto-scrolls the active
// chapter into view on appear (Bug #248 restored what feature #62 WI-5
// dropped when it replaced the legacy `TOCListView`).
//
// Empty states use the shared `AnnotationsEmptyStateView` (WI-2) — the
// Contents-empty state carries an "Open Search" CTA. Both the Contents
// and Bookmarks empty states are gated on a load-completed flag
// (`tocDidLoad` / `bookmarksDidLoad`) so a tab tap during the
// still-in-flight load shows a neutral body, never a false empty state.
//
// @coordinates-with: TOCSheetRows.swift, AnnotationsEmptyStateView.swift,
//   AnnotationsEmptyStateArt.swift, AnnotationsSheetRoute.swift,
//   ReaderSheetChrome.swift, BookmarkListViewModel.swift, ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-annotations.jsx`

import SwiftUI
import SwiftData

/// The navigation annotations sheet — Contents + Bookmarks.
struct TOCSheet: View {
    let bookTitle: String
    let bookFingerprintKey: String
    let modelContainer: ModelContainer
    let tocEntries: [TOCEntry]
    /// True once the host's eager TOC build has completed. The Contents
    /// tab withholds its "No table of contents" empty state until this
    /// is set, so a Contents tap during the build does not flash a
    /// false empty state (mirrors `bookmarksDidLoad`).
    let tocDidLoad: Bool
    let currentLocator: Locator?
    /// Bug #313 r2: the book's full spine href order (EPUB only; empty for
    /// other formats) — lets the current-chapter match fall back to the
    /// nearest PRECEDING entry when the current spine item has no TOC entry.
    let spineHrefs: [String]
    let theme: ReaderThemeV2
    /// Contents-empty CTA — opens the reader search sheet.
    let onOpenSearch: () -> Void
    let onNavigate: (Locator) -> Void
    let onDismiss: () -> Void
    let excerpt: ((Locator) async -> String?)?

    // `@State` kept `internal` (not `private`) so `TOCSheet+Support.swift`
    // — the helpers / badge counts / DEBUG hooks extension — can read it.
    // Same cross-file-extension pattern `ReaderContainerView` uses for
    // its `+Sheets.swift` split.
    @State var selectedTab: TOCSheetTab
    /// Sheet-owned bookmark model — loaded in `.task` so the Bookmarks
    /// badge is live on appear regardless of the initial tab.
    @State var bookmarkVM: BookmarkListViewModel?
    /// True once the sheet-owned bookmark load has completed. Tracked
    /// separately from emptiness so the Bookmarks tab does not flash a
    /// false "No bookmarks yet" empty state on first paint while the
    /// load is still in flight (Gate-4 finding).
    @State var bookmarksDidLoad = false
    /// Feature #94 — the Contents-tab title filter query. Kept `internal`
    /// (not `private`) so the `TOCSheet+Filter.swift` extension can read
    /// it, same as `selectedTab` / `bookmarkVM` (Gate-2 round-2 Medium).
    @State var filterQuery = ""

    init(
        bookTitle: String,
        bookFingerprintKey: String,
        modelContainer: ModelContainer,
        tocEntries: [TOCEntry],
        tocDidLoad: Bool = true,
        currentLocator: Locator?,
        spineHrefs: [String] = [],
        theme: ReaderThemeV2,
        initialTab: TOCSheetTab = .contents,
        onNavigate: @escaping (Locator) -> Void,
        onOpenSearch: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        excerpt: ((Locator) async -> String?)? = nil
    ) {
        self.bookTitle = bookTitle
        self.bookFingerprintKey = bookFingerprintKey
        self.modelContainer = modelContainer
        self.tocEntries = tocEntries
        self.tocDidLoad = tocDidLoad
        self.currentLocator = currentLocator
        self.spineHrefs = spineHrefs
        self.theme = theme
        self.excerpt = excerpt
        self.onNavigate = onNavigate
        self.onOpenSearch = onOpenSearch
        self.onDismiss = onDismiss
        self._selectedTab = State(initialValue: initialTab)
    }

    // MARK: - Body

    var body: some View {
        ReaderContentsShell(theme: theme, bookTitle: bookTitle, selectedTab: $selectedTab,
                            query: $filterQuery,
                            canFilter: selectedTab == .contents ? !tocEntries.isEmpty : !orderedBookmarks.isEmpty,
                            onDismiss: onDismiss) {
            switch selectedTab {
            case .contents: contentsBody
            case .bookmarks: bookmarksBody
            }
        }
        .task {
            guard bookmarkVM == nil else { return }
            let vm = BookmarkListViewModel(
                bookFingerprintKey: bookFingerprintKey,
                store: PersistenceActor(modelContainer: modelContainer)
            )
            await vm.loadBookmarks()
            bookmarkVM = vm
            bookmarksDidLoad = true
        }
    }

    // MARK: - Contents body

    @ViewBuilder
    private var contentsBody: some View {
        if tocEntries.isEmpty && !tocDidLoad {
            // The outline is still being read: not yet an empty book.
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if tocEntries.isEmpty {
            ReaderContentsEmptyState(
                identifier: "tocEmptyState", title: String(localized: "No table of contents"), symbol: "list.bullet",
                message: String(localized: "This book doesn't ship a TOC. Use the scrubber to flip pages, or Search to jump to a passage."),
                searchLabel: "Open Search", onSearch: { onDismiss(); onOpenSearch() })
        } else {
            tocEntryList
        }
    }

    private var bookmarksBody: some View {
        ReaderBookmarkList(
            theme: theme, bookmarks: orderedBookmarks, query: filterQuery, didLoad: bookmarksDidLoad,
            errorMessage: bookmarkVM?.errorMessage,
            onRetry: { Task { await bookmarkVM?.loadBookmarks() } },
            chapterTitle: { chapterTitle(for: $0) }, excerpt: excerpt,
            onOpen: { onNavigate($0.locator); onDismiss() },
            onRemove: { id in Task { await bookmarkVM?.removeBookmark(bookmarkId: id) } },
            onRename: { id, title in Task { await bookmarkVM?.updateTitle(bookmarkId: id, title: title) } })
    }

    private var orderedBookmarks: [BookmarkRecord] {
        (bookmarkVM?.bookmarks ?? []).sorted { lhs, rhs in
            let a = matchedEntryIndex(for: lhs.locator) ?? -1, b = matchedEntryIndex(for: rhs.locator) ?? -1
            if a != b { return a < b }
            return lhs.locator.isBefore(rhs.locator) ?? (lhs.createdAt < rhs.createdAt)
        }
    }
}
