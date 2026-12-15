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
    var initialTab: TOCSheetTab = .contents
    let onNavigate: (Locator, ReadrPDFDestinationTarget?) -> Void
    let onDismiss: () -> Void
    let onOpenSearch: () -> Void

    @State private var bookmarkVM: BookmarkListViewModel?
    @State private var bookmarksDidLoad = false
    @State private var filterQuery = ""
    @State private var renameBookmark: BookmarkRecord?
    @State private var renameTitle = ""
    @State private var retryAction: BookmarkAction = .load
    @State private var measuredRowsHeight: CGFloat = 0
    @State private var measuredHeaderHeight: CGFloat = 0
    @State private var didPositionInitialScroll = false
    private var maxPanelHeight: CGFloat { typeSize.isAccessibilitySize ? 560 : 420 }
    private var panelHeight: CGFloat {
        guard measuredRowsHeight > 0, measuredHeaderHeight > 0 else { return maxPanelHeight }
        return min(maxPanelHeight, max(76, measuredRowsHeight + measuredHeaderHeight))
    }
    @Environment(\.dynamicTypeSize) private var typeSize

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
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 0) {
                // Retain the existing Readr-style controls and the VReader
                // filter, but never include them in an outline scrollTo.
                // The earlier live AX witness put Bookmarks at y=572
                // while the actual popover began at y=770.
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Contents")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(ReadrPalette(theme: theme).ink)
                        Spacer()
                        Button("Done", action: onDismiss)
                            .font(.system(size: 14, weight: .medium))
                            .buttonStyle(.plain)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                            .accessibilityLabel("Close")
                            .accessibilityIdentifier("sheetCloseButton")
                    }
                    .padding(.horizontal, 12)
                    sectionAnchors(proxy)
                    if !items.isEmpty {
                        TOCFilterField(theme: theme, query: $filterQuery,
                            visibleCount: projection.visible.count, totalCount: items.count, isReadrPanel: true)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) {
                    if abs(measuredHeaderHeight - $0) > 0.5 { measuredHeaderHeight = $0 }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if let pinned = projection.pinnedCurrent {
                            PinnedCurrentRow(theme: theme, title: pinned.title,
                                page: pinned.pageIndex.map { $0 + 1 }, onTap: { navigate(pinned) })
                        }
                        LazyVStack(alignment: .leading, spacing: 0) {
                            bookmarkSection
                            contentsSection
                        }
                        .padding(.top, 6)
                        .padding(.bottom, 10)
                    }
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) {
                        if abs(measuredRowsHeight - $0) > 0.5 { measuredRowsHeight = $0 }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: filterQuery) { _, _ in
                    proxy.scrollTo("pdfContentsSection", anchor: .top)
                }
                .task(id: "\(connection.generation):\(bookmarksDidLoad)") {
                    guard bookmarksDidLoad, !didPositionInitialScroll else { return }
                    didPositionInitialScroll = true
                    // Readr's default order starts at Bookmarks. Do not
                    // jump to the current outline row on every update.
                    if initialTab == .bookmarks {
                        proxy.scrollTo("pdfBookmarksSection", anchor: .top)
                    }
                }
            }
        }
        // Source ContentsPopoverFrame: measured rows, capped height; the
        // fixed controls are included in that same total measurement.
        .frame(height: UIDevice.current.userInterfaceIdiom == .pad ? panelHeight : nil)
        .background(ReadrPalette(theme: theme).elevated)
        .presentationBackground(ReadrPalette(theme: theme).elevated)
        .task { await perform(.load) }
        .alert("Rename bookmark", isPresented: Binding(
            get: { renameBookmark != nil }, set: { if !$0 { renameBookmark = nil } })) {
            TextField("Title", text: $renameTitle)
            Button("Save") {
                if let bookmark = renameBookmark { Task { await perform(.rename(bookmark.bookmarkId, renameTitle)) } }
                renameBookmark = nil
            }
            Button("Cancel", role: .cancel) { renameBookmark = nil }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tocSheet")
    }

    private func sectionAnchors(_ proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 16) {
            anchor("Bookmarks", count: bookmarks.count, id: "tocSheetBookmarksTab") {
                proxy.scrollTo("pdfBookmarksSection", anchor: .top)
            }
            anchor("Contents", count: items.count, id: "tocSheetContentsTab") {
                proxy.scrollTo("pdfContentsSection", anchor: .top)
            }
        }
        .padding(.horizontal, 12)
        .overlay(alignment: .bottom) { ReadrPalette(theme: theme).line.frame(height: 0.5) }
    }

    private func anchor(_ title: String, count: Int, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).readrSans(13, weight: .medium, relativeTo: .callout)
                Text("\(count)").readrSans(10.5, relativeTo: .caption)
                    .foregroundStyle(ReadrPalette(theme: theme).faint)
            }
            .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    @ViewBuilder private var bookmarkSection: some View {
        sectionHeader("BOOKMARKS").id("pdfBookmarksSection")
        if let error = bookmarkVM?.errorMessage {
            VStack(spacing: 8) {
                Text(error).readrSans(12.5, relativeTo: .body)
                Button("Retry") { Task { await perform(retryAction) } }.frame(minHeight: 44)
                    .accessibilityIdentifier("pdfBookmarksRetryButton")
            }.padding(12)
        }
        ForEach(bookmarks) { bookmark in
            ReadrPDFContentsBookmarkRow(bookmark: bookmark, theme: theme,
                onNavigate: { onNavigate(bookmark.locator, nil); onDismiss() },
                onRemove: { Task { await perform(.remove(bookmark.bookmarkId)) } },
                onRename: { renameTitle = bookmark.title ?? ""; renameBookmark = bookmark })
        }
        if bookmarksDidLoad && bookmarks.isEmpty && bookmarkVM?.errorMessage == nil {
            guidance("No bookmarks yet", detail: "Use the bookmark button to save your place.")
                .accessibilityIdentifier("bookmarkEmptyState")
        }
    }

    @ViewBuilder private var contentsSection: some View {
        sectionHeader("CONTENTS").id("pdfContentsSection")
        if !connection.capabilities.isAvailable {
            guidance("PDF unavailable", detail: "Open the document to show its contents.")
        } else if connection.capabilities.isLocked {
            guidance("PDF locked", detail: "Unlock the document to show its contents.")
        } else if items.isEmpty {
            VStack(spacing: 4) {
                guidance("No table of contents", detail: "Use Search to find a passage in this PDF.")
                Button("Open Search", action: openSearch).frame(minHeight: 44)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("tocEmptyState")
        } else if projection.visible.isEmpty {
            VStack(spacing: 4) {
                guidance("No chapters match", detail: "Try another title or search the full text.")
                Button("Search full text", action: openSearch).frame(minHeight: 44)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("tocFilterNoMatchState")
        } else {
            ReadrPDFOutlineList(items: projection.visible, currentID: projection.current?.id,
                bookmarkedPages: bookmarkedPages, theme: theme, onSelect: navigate)
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title).readrSans(10.5, weight: .semibold, relativeTo: .caption).tracking(1.5)
            .foregroundStyle(ReadrPalette(theme: theme).faint)
            .padding(.horizontal, 12).padding(.vertical, 8).accessibilityAddTraits(.isHeader)
    }

    private func guidance(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).readrSans(12.5, weight: .medium, relativeTo: .body)
            Text(detail).readrSans(11, relativeTo: .caption).foregroundStyle(ReadrPalette(theme: theme).muted)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The enclosing empty-state identifier must identify a single
        // accessible group, not be propagated to both text children.
        .accessibilityElement(children: .contain)
    }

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
