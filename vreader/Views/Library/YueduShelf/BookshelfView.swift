// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Bookshelf/HomeView.swift (HomeView: shelfToolbar, bookshelfOptionsMenu,
// groupedShelf, shelfPager, folderPage, groupFilterBar, bookList, bookGrid; EmptyLibraryView).
// Host changes: the records, sort order and layout are the host's view model's; a page is one
// of the host's library destinations, so the sidebar and the group bar name the same places;
// a format, tag or series chosen from Browse or the sidebar joins the group bar as a last page
// while it is in view; the options menu ends with the host's own commands. Pinning and manual
// order are left out: the host stores neither.
import SwiftUI

/// What the shelf asks of the app around it.
struct BookshelfActions {
    let open: (LibraryBookItem) -> Void
    let delete: (LibraryBookItem) -> Void
    let deleteBooks: ([String]) -> Void
    let importBooks: () -> Void
    let search: () -> Void
    let openFolder: (String) -> Void
    /// Adds the books to the collection, made first when it is new.
    let addToCollection: (_ keys: Set<String>, _ name: String) -> Void
    let renameCollection: (String, String) -> Void
    let dissolveCollection: (String) -> Void
    let refresh: () async -> Void
    let bookMenu: (LibraryBookItem) -> AnyView
}

struct BookshelfView: View {
    /// The pages the shelf swipes between, or a collection opened from its folder.
    enum Place {
        case pager(Binding<ReadrLibraryDestination>)
        case folder(String)
    }

    @Bindable var viewModel: LibraryViewModel
    let collections: [CollectionRecord]
    let coverVersion: Int
    let translationProgress: [String: BookTranslationProgress]
    let place: Place
    let anchors: ShelfScrollAnchors
    let host: LibraryHostCommands
    let actions: BookshelfActions

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var editMode = EditMode.inactive
    @State private var selectedBookKeys: Set<String> = []
    @State private var showBulkDeleteAlert = false
    @State private var showAddToGroupSheet = false
    /// Rename from a folder's •••: the collection, and the name being typed for it.
    @State private var showsRenameGroupAlert = false
    @State private var groupToRename = ""
    @State private var groupRenameText = ""
    @State private var entriesMemo = ShelfEntriesMemo()
    @State private var gridGeometry = ShelfGridGeometry()
    /// A page beside the collections, kept until the pager has come to rest on another.
    @State private var scopePage: ReadrLibraryDestination?
    /// The page a book was opened from under Last Read, which goes back to its top once the
    /// book has moved to the front of it.
    @State private var pageToScrollUp: ShelfPage?
    @State private var scrollToTopPage: ShelfPage?
    @State private var scrollToTopRequest = 0

    var body: some View {
        content
            .frame(maxWidth: sizeClass == .regular ? DSLayout.readableShelfWidth : .infinity, alignment: .top)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(DSAnimation.standard, value: viewModel.isEmpty)
            .toolbar { shelfToolbar }
            // In edit mode, hide the app tab bar so the contextual bottom bar (delete, add to
            // collection, share) takes its place, as Photos and Files do.
            .hidesRootTabBar(isSelecting, hasBottomBar: true)
            .onChange(of: groupNames) { _, groups in
                // A collection that is gone has no page left to show: All takes over.
                if case .pager(let selection) = place,
                   case .filter(.collection(let name)) = selection.wrappedValue, !groups.contains(name) {
                    selection.wrappedValue = .allBooks
                }
            }
            .onChange(of: viewModel.books.first?.fingerprintKey) {
                guard let page = pageToScrollUp else { return }
                pageToScrollUp = nil
                scrollToTopPage = page
                scrollToTopRequest += 1
            }
            .sheet(isPresented: $showAddToGroupSheet) {
                BookshelfAddToGroupSheet(
                    groups: collections,
                    onCreate: addSelection(toGroup:),
                    onChoose: addSelection(toGroup:)
                )
            }
            .alert(shelfLocalized("Rename Collection"), isPresented: $showsRenameGroupAlert) {
                TextField("Collection name", text: $groupRenameText)
                Button("Cancel", role: .cancel) {}
                Button("OK") { actions.renameCollection(groupToRename, groupRenameText) }
            }
            .alert(shelfLocalized("Delete Books"), isPresented: $showBulkDeleteAlert) {
                Button("Delete", role: .destructive) {
                    let keys = selectedBooks.map(\.fingerprintKey)
                    selectedBookKeys = []
                    actions.deleteBooks(keys)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(shelfLocalized("Delete \(selectedBooks.count) books? This cannot be undone."))
            }
    }

    @ViewBuilder
    private var content: some View {
        switch place {
        case .folder(let name):
            shelfContent(.folder(name), isInView: true)
        case .pager(let selection):
            if viewModel.isEmpty {
                EmptyLibraryView(onAdd: actions.importBooks, onSearch: actions.search)
                    .rootTabTitleScrollAnchor()
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98)))
            } else {
                groupedShelf(pages: pages(selection.wrappedValue), selection: selection)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98)))
            }
        }
    }

    // MARK: - Pages

    private var isSelecting: Bool { editMode == .active }

    private var groupNames: [String] {
        ShelfContents.groupNames(books: viewModel.books, collections: collections)
    }

    /// All, then each collection, then the scope in view when it is neither.
    private func pages(_ selection: ReadrLibraryDestination) -> [ReadrLibraryDestination] {
        let shelf = [.allBooks] + groupNames.map { ReadrLibraryDestination.filter(.collection($0)) }
        if !shelf.contains(selection) { return shelf + [selection] }
        if let scopePage, !shelf.contains(scopePage) { return shelf + [scopePage] }
        return shelf
    }

    private var activePage: ShelfPage {
        switch place {
        case .folder(let name): .folder(name)
        case .pager(let selection): .pager(selection.wrappedValue)
        }
    }

    private func entries(on page: ShelfPage) -> [ShelfEntry] {
        entriesMemo.entries(on: page, books: viewModel.books, groups: groupNames, sortOrder: viewModel.sortOrder)
    }

    /// The books Select can take on the page in view: on All, the ones outside a folder.
    private var selectableBooks: [LibraryBookItem] { entries(on: activePage).compactMap(\.book) }

    private var selectedBooks: [LibraryBookItem] {
        viewModel.books.filter { selectedBookKeys.contains($0.fingerprintKey) }
    }

    private var isAllSelected: Bool {
        let keys = Set(selectableBooks.map(\.fingerprintKey))
        return !keys.isEmpty && keys.isSubset(of: selectedBookKeys)
    }

    // MARK: - Toolbar

    /// The options menu and, on the shelf itself, the add button; while selecting, Select All
    /// and done, with delete, add to collection and share in a bottom bar.
    @ToolbarContentBuilder
    private var shelfToolbar: some ToolbarContent {
        if isSelecting {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if isAllSelected {
                        selectedBookKeys = []
                    } else {
                        selectedBookKeys = Set(selectableBooks.map(\.fingerprintKey))
                    }
                } label: {
                    Text(isAllSelected ? shelfLocalized("Deselect All") : shelfLocalized("Select All"))
                        .font(DSFont.subheadline.weight(.medium))
                        .foregroundStyle(DSColor.textPrimary)
                }
                // Its own pill, so it does not merge with the done button.
                .buttonStyle(.borderedProminent)
                .tint(.clear)
                .accessibilityIdentifier("home_select_all")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: endSelecting) {
                    Image(systemName: "checkmark")
                        .font(DSFont.toolbarIcon)
                }
                .accessibilityLabel(String(localized: "Done"))
                .accessibilityIdentifier("home_select_done")
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button(role: .destructive) {
                    if !selectedBooks.isEmpty { showBulkDeleteAlert = true }
                } label: {
                    Image(systemName: "trash")
                }
                .tint(.red)
                .disabled(selectedBookKeys.isEmpty)
                .accessibilityLabel(String(localized: "Delete"))
                .accessibilityIdentifier("home_delete_selected")

                Spacer()

                Button {
                    if !selectedBookKeys.isEmpty { showAddToGroupSheet = true }
                } label: {
                    ShelfToolbarLabel(
                        title: String(localized: "Add to Collection"),
                        systemImage: "text.badge.plus",
                        width: ShelfLayout.addToGroupLabelWidth
                    )
                }
                .disabled(selectedBookKeys.isEmpty)
                .accessibilityLabel(String(localized: "Add to Collection"))
                .accessibilityIdentifier("home_add_to_group")

                Spacer()

                ShareLink(items: selectedShareableURLs) {
                    Image(systemName: "square.and.arrow.up")
                }
                .disabled(selectedShareableURLs.isEmpty)
                .accessibilityLabel(String(localized: "Share"))
                .accessibilityIdentifier("home_share_selected")
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                LibraryOptionsMenu(host: host) { shelfOptions(isShort: $0) }
            }
            .visibilityPriority(.high)
            if case .pager = place {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                LibraryImportButton(action: actions.importBooks)
            }
        }
    }

    /// Upstream's options, in its order. Its AI organizer has no counterpart here.
    @ViewBuilder
    private func shelfOptions(isShort: Bool) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : DSAnimation.standard) { editMode = .active }
        } label: {
            Label(shelfLocalized("Select"), systemImage: "checkmark.circle")
        }
        .disabled(viewModel.isEmpty)
        .accessibilityIdentifier("home_select")
        Divider()
        LibraryLayoutPicker(viewMode: $viewModel.viewMode, isShort: isShort)
        Divider()
        LibrarySortPicker(sortOrder: $viewModel.sortOrder, isShort: isShort)
    }

    private func endSelecting() {
        withAnimation(reduceMotion ? nil : DSAnimation.standard) {
            editMode = .inactive
            selectedBookKeys = []
        }
    }

    /// Files of the selected books that are on this device.
    private var selectedShareableURLs: [URL] {
        selectedBooks.filter(\.canShare).map(ShareSheet.namedFile(for:))
    }

    private func beginRenaming(group: String) {
        groupToRename = group
        groupRenameText = group
        showsRenameGroupAlert = true
    }

    private func addSelection(toGroup group: String) {
        guard !group.isEmpty, !selectedBookKeys.isEmpty else { return }
        actions.addToCollection(selectedBookKeys, group)
        endSelecting()
    }

    // MARK: - Pager

    /// The group bar is a safe-area bar: it and the navigation bar are one surface that the
    /// pages scroll on under. The chips go with the title as the page leaves its top.
    private func groupedShelf(
        pages: [ReadrLibraryDestination], selection: Binding<ReadrLibraryDestination>
    ) -> some View {
        shelfPager(pages: pages, selection: selection)
            .safeAreaBar(edge: .top, spacing: 0) {
                if pages.count > 1 {
                    groupFilterBar(pages: pages, selection: selection)
                        .fadesWithRootTabTitle()
                }
            }
    }

    /// The selection is the page in view: a chip tapped pages to its collection, and a page
    /// swiped past halfway selects its chip.
    private func shelfPager(
        pages: [ReadrLibraryDestination], selection: Binding<ReadrLibraryDestination>
    ) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(pages, id: \.self) { page in
                    let isInView = page == selection.wrappedValue
                    shelfContent(.pager(page), isInView: isInView)
                        // VoiceOver reads the page in view and moves between pages with the
                        // group bar, instead of walking out of one collection into the next.
                        .accessibilityHidden(!isInView)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: Binding(
            get: { selection.wrappedValue },
            set: { page in
                if let page, page != selection.wrappedValue { selection.wrappedValue = page }
            }
        ), anchor: .center)
        .scrollIndicators(.hidden)
        // All alone, with no collection yet, does not page at all.
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollEdgeEffectHidden(true, for: .all)
        .onChange(of: selection.wrappedValue, initial: true) { _, page in
            if !page.isShelfGroup { scopePage = page }
        }
        .onScrollPhaseChange { _, phase in
            if phase == .idle, let scopePage, scopePage != selection.wrappedValue { self.scopePage = nil }
        }
    }

    private func groupFilterBar(
        pages: [ReadrLibraryDestination], selection: Binding<ReadrLibraryDestination>
    ) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DSSpacing.sm) {
                    ForEach(pages, id: \.self) { page in
                        DSChip(title: page.shelfTitle, isSelected: selection.wrappedValue == page) {
                            withAnimation(reduceMotion ? nil : DSAnimation.standard) {
                                selection.wrappedValue = page
                            }
                        }
                        .accessibilityIdentifier("home_group_chip")
                        .id(page)
                    }
                }
                .padding(.horizontal, DSSpacing.lg).padding(.vertical, 2)
            }
            // A page swiped to brings its chip into view when they overflow the bar.
            .onChange(of: selection.wrappedValue) { _, page in
                withAnimation(reduceMotion ? nil : DSAnimation.standard) {
                    proxy.scrollTo(page, anchor: .center)
                }
            }
        }
    }

    /// One page as the shelf shows it, in a list or a grid. `isInView`: the page on screen,
    /// not one the pager has laid out beside it.
    @ViewBuilder
    private func shelfContent(_ page: ShelfPage, isInView: Bool) -> some View {
        let listed = entries(on: page)
        if listed.isEmpty {
            // Host only: a collection or a format can have no books, which upstream's groups cannot.
            ContentUnavailableView(shelfLocalized("No books here"), systemImage: "books.vertical")
        } else if viewModel.viewMode == .grid {
            bookGrid(entries: listed, page: page, isInView: isInView)
        } else {
            bookList(entries: listed, page: page, isInView: isInView)
        }
    }

    private func open(_ book: LibraryBookItem, from page: ShelfPage) {
        if viewModel.sortOrder == .lastReadAt, entries(on: page).first?.book != book { pageToScrollUp = page }
        actions.open(book)
    }

    /// The page in view answers to `home_book_list` / `home_book_grid`, a collection's page
    /// pushed from its folder to `home_folder_list` / `home_folder_grid`.
    private func shelfIdentifier(for page: ShelfPage, isInView: Bool, grid: Bool) -> String {
        let kind = grid ? "grid" : "list"
        if !page.isOnPager { return "home_folder_\(kind)" }
        return isInView ? "home_book_\(kind)" : "home_book_\(kind)_offscreen"
    }

    /// Where the page was scrolled to, given back when the tab is shown again.
    private func anchor(for page: ShelfPage) -> Binding<String?> {
        Binding(get: { anchors.entries[page] }, set: { if let id = $0 { anchors.entries[page] = id } })
    }

    // MARK: - Book List

    private func bookList(entries: [ShelfEntry], page: ShelfPage, isInView: Bool) -> some View {
        ScrollViewReader { proxy in
            bookListContent(entries: entries, page: page, isInView: isInView)
                .onChange(of: scrollToTopRequest) {
                    if scrollToTopPage == page, let first = entries.first {
                        proxy.scrollTo(first.id, anchor: .top)
                    }
                }
        }
    }

    private func bookListContent(entries: [ShelfEntry], page: ShelfPage, isInView: Bool) -> some View {
        let offersSwipe = BookshelfRowSwipe.isOffered(
            voiceOverEnabled: voiceOverEnabled, switchControlEnabled: switchControlEnabled
        )
        let inset: CGFloat = sizeClass == .regular ? 32 : 20
        // Native multi-select: binding the selection drives the system selection circles in
        // edit mode. A book row is tagged with its key; a folder has none to select.
        return List(selection: $selectedBookKeys) {
            ForEach(entries) { entry in
                Group {
                    switch entry {
                    case .book(let book):
                        BookRowView(
                            book: book,
                            coverVersion: coverVersion,
                            isEditing: isSelecting,
                            onTap: { open(book, from: page) },
                            menu: { actions.bookMenu(book) }
                        )
                        .equatable()
                        .tag(book.fingerprintKey)
                        // The pager would take the swipe below.
                        .background {
                            if page.isOnPager { ShelfPagerRowSwipeArbiter() }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if !isSelecting, offersSwipe {
                                Button(role: .destructive) { actions.delete(book) } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                .accessibilityIdentifier("bookRowDelete_\(book.fingerprintKey)")
                            }
                        }
                    case .folder(let name, let books):
                        BookshelfFolderRow(
                            name: name,
                            books: books,
                            coverVersion: coverVersion,
                            isSelecting: isSelecting,
                            onOpen: { actions.openFolder(name) },
                            onRename: { beginRenaming(group: name) },
                            onDissolve: { actions.dissolveCollection(name) }
                        )
                        .equatable()
                    }
                }
                .id(entry.id)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: inset, bottom: 0, trailing: inset))
                .listRowBackground(Color.clear)
                .background {
                    // The first row of the page in view measures its scroll for the title's fade.
                    if isInView, page.isOnPager, entry.id == entries.first?.id {
                        Color.clear.rootTabTitleScrollAnchor()
                    }
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .leading)))
            }
        }
        .scrollPosition(id: anchor(for: page))
        .scrollEdgeEffectHidden(true, for: .all)
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, $editMode)
        .animation(reduceMotion ? nil : DSAnimation.standard, value: entries.map(\.id))
        .accessibilityIdentifier(shelfIdentifier(for: page, isInView: isInView, grid: false))
        .refreshable { await actions.refresh() }
    }

    // MARK: - Book Grid

    private var gridHorizontalInset: CGFloat { sizeClass == .regular ? 32 : 20 }

    /// The count across the window's narrower side. A wider window keeps that cover width and
    /// fits as many more columns as there is room for. At accessibility text sizes two columns
    /// leave a title room to be read.
    private var gridColumnCount: Int {
        let regular = sizeClass == .regular ? ShelfLayout.regularColumnCount : ShelfLayout.compactColumnCount
        let chosen = dynamicTypeSize.isAccessibilitySize ? 2 : regular
        let portraitWidth = gridGeometry.portraitWidth
        guard portraitWidth > 0, gridGeometry.width > portraitWidth else { return chosen }
        let coverWidth = gridCellWidth(containerWidth: portraitWidth, columns: chosen)
        guard coverWidth > 0 else { return chosen }
        let room = gridGeometry.width - gridHorizontalInset * 2 + DSSpacing.md
        return max(chosen, Int(room / (coverWidth + DSSpacing.md)))
    }

    /// One flexible column's share of `containerWidth` after the insets and the gaps.
    private func gridCellWidth(containerWidth: CGFloat, columns: Int) -> CGFloat {
        let count = CGFloat(max(columns, 1))
        return (containerWidth - gridHorizontalInset * 2 - DSSpacing.md * (count - 1)) / count
    }

    private var gridCoverDisplaySize: CGSize {
        let width = gridCellWidth(containerWidth: gridGeometry.width, columns: gridColumnCount)
        guard width > 0 else { return .zero }
        return CGSize(width: width, height: width * 3 / 2)
    }

    /// The grid's content, for `ScrollViewReader.scrollTo` to bring back to the top.
    private static let gridTopAnchorID = "bookshelf-grid-top"

    private func bookGrid(entries: [ShelfEntry], page: ShelfPage, isInView: Bool) -> some View {
        ScrollViewReader { proxy in
            bookGridScrollView(entries: entries, page: page, isInView: isInView)
                .onChange(of: scrollToTopRequest) {
                    if scrollToTopPage == page { proxy.scrollTo(Self.gridTopAnchorID, anchor: .top) }
                }
        }
    }

    private func bookGridScrollView(entries: [ShelfEntry], page: ShelfPage, isInView: Bool) -> some View {
        let coverSize = gridCoverDisplaySize
        let liftScale = BookshelfGridSelectionStyle.liftScale(coverSize: coverSize, columnSpacing: DSSpacing.md)
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: DSSpacing.md, alignment: .top), count: gridColumnCount
        )
        return ScrollView {
            LazyVGrid(columns: columns, spacing: DSSpacing.lg) {
                ForEach(entries) { entry in
                    switch entry {
                    case .book(let book):
                        BookCardView(
                            book: book,
                            coverVersion: coverVersion,
                            translateProgress: translationProgress[book.fingerprintKey] ?? .idle(total: 0),
                            isEditing: isSelecting,
                            isSelected: selectedBookKeys.contains(book.fingerprintKey),
                            selectedCoverScale: liftScale,
                            onOpen: { open(book, from: page) },
                            onToggleSelection: { toggleSelection(of: book.fingerprintKey) },
                            menu: { actions.bookMenu(book) }
                        )
                        .equatable()
                    case .folder(let name, let books):
                        BookshelfFolderGridCell(
                            name: name,
                            books: books,
                            coverVersion: coverVersion,
                            coverDisplaySize: coverSize,
                            isSelecting: isSelecting,
                            onOpen: { actions.openFolder(name) },
                            onRename: { beginRenaming(group: name) },
                            onDissolve: { actions.dissolveCollection(name) }
                        )
                        .equatable()
                    }
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, gridHorizontalInset)
            .padding(.vertical, DSSpacing.md)
            .background {
                // The page in view measures its scroll for the title's fade.
                if isInView, page.isOnPager {
                    Color.clear.rootTabTitleScrollAnchor()
                }
            }
            .id(Self.gridTopAnchorID)
        }
        .scrollPosition(id: anchor(for: page), anchor: .top)
        .accessibilityIdentifier(shelfIdentifier(for: page, isInView: isInView, grid: true))
        .scrollEdgeEffectHidden(true, for: .all)
        .animation(reduceMotion ? nil : DSAnimation.standard, value: entries.map(\.id))
        .refreshable { await actions.refresh() }
        .onGeometryChange(for: ShelfGridGeometry.self) { proxy in
            ShelfGridGeometry(proxy: proxy)
        } action: { geometry in
            gridGeometry = geometry
        }
    }

    /// Puts the book into the selection, or takes it out.
    private func toggleSelection(of key: String) {
        if selectedBookKeys.remove(key) == nil {
            selectedBookKeys.insert(key)
        }
    }
}

/// The grid's own width, and the width it would have in portrait: the window's narrower side.
struct ShelfGridGeometry: Equatable {
    var width: CGFloat = 0
    var portraitWidth: CGFloat = 0

    init() {}

    init(proxy: GeometryProxy) {
        let insets = proxy.safeAreaInsets
        width = proxy.size.width
        portraitWidth = min(
            proxy.size.width + insets.leading + insets.trailing,
            proxy.size.height + insets.top + insets.bottom
        )
    }
}

extension ReadrLibraryDestination {
    /// A page the shelf always has: All or a collection.
    var isShelfGroup: Bool {
        switch self {
        case .allBooks, .filter(.collection): true
        default: false
        }
    }

    /// One of the places the shelf shows.
    var isOnShelf: Bool {
        switch self {
        case .allBooks, .books, .pdfs, .finished, .filter: true
        default: false
        }
    }

    /// Its chip in the group bar.
    var shelfTitle: String {
        switch self {
        case .books: String(localized: "Books")
        case .pdfs: String(localized: "PDFs")
        case .finished: String(localized: "Finished")
        case .filter(let filter) where filter != .allBooks: filter.displayName
        default: shelfLocalized("All")
        }
    }
}

// MARK: - Empty Bookshelf

struct EmptyLibraryView: View {
    let onAdd: () -> Void
    let onSearch: () -> Void
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "books.vertical")
                .font(DSFont.fixed(size: 72))
                .foregroundStyle(DSColor.textSecondary.opacity(0.35))
                .accessibilityHidden(true)
            Text("Your library is empty")
                .font(DSFont.title2.weight(.semibold))
                .foregroundStyle(DSColor.textPrimary)
                .multilineTextAlignment(.center)
            Text(shelfLocalized("Import books from Files, or find one\nin HebrewBooks and your catalogs"))
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textSecondary)
                .multilineTextAlignment(.center)
            Button(action: onAdd) {
                Label("Import books", systemImage: "plus")
                    .font(DSFont.headline)
                    .foregroundStyle(DSColor.textOnFixedFill)
                    .padding(.horizontal, DSSpacing.xxl).padding(.vertical, 14)
                    .background(DSColor.accent).clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("emptyLibraryAdd")
            Button(action: onSearch) {
                Label(shelfLocalized("Search for books"), systemImage: "magnifyingglass")
                    .font(DSFont.subheadline.weight(.medium))
                    .foregroundStyle(DSColor.textPrimary)
                    .frame(minHeight: DSLayout.minimumTapTarget)
                    // A plain button is only as tall as its text without it.
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("emptyLibrarySearch")
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(DSAnimation.standard) { appeared = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("emptyLibraryState")
    }
}
