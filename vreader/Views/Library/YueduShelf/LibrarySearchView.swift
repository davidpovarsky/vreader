// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Search/BookSearchView.swift and UnifiedSearchResults.swift
// (UnifiedSearchRows, UnifiedSearchStatus).
// Host changes: the results come from `LibrarySearchSession`, grouped by where they were found
// instead of by medium; a result opens its book, since the host has no page for a work; the
// query and the results belong to the window, because the host takes a tab's page down when
// another tab is chosen.
import SwiftUI

/// A book opened from the search, full screen over it as upstream does: pushed onto the
/// stack, the active search field would put back the bar the reader hides.
struct SearchReaderRoute: Identifiable {
    let id = UUID()
    let book: LibraryBookItem
    var isTransient = false
}

struct LibrarySearchView: View {
    @Binding var query: String
    @Binding var reader: SearchReaderRoute?
    let session: LibrarySearchSession
    let books: [LibraryBookItem]
    let catalogs: [OPDSSavedCatalog]
    let coverVersion: Int
    /// Opens a book that is not on this device, which downloads it.
    let openRemote: (LibraryBookItem) -> Void
    let bookMenu: (LibraryBookItem) -> AnyView

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.bookImporter) private var bookImporter
    @Environment(\.persistenceActor) private var persistenceActor
    @AppStorage(RecentSearchQueries.storageKey) private var recentQueries = RecentSearchQueries()
    @AppStorage(LibrarySearchScope.storageKey) private var scope = LibrarySearchScope.all
    @State private var showsSourceScopeSheet = false
    /// Reads and saves a found book, as the catalogs' own pages do.
    @StateObject private var actions = CatalogActionModel()

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var places: [LibrarySearchPlace] {
        [.bookText, .hebrewBooks] + catalogs.map { .catalog($0.id) }
    }

    /// The answers belong to the words in the field.
    private var isSubmitted: Bool { !trimmedQuery.isEmpty && session.submittedQuery == trimmedQuery }

    var body: some View {
        VStack(spacing: 0) {
            sourceScopeBar
            ZStack {
                if !trimmedQuery.isEmpty {
                    resultList
                } else {
                    SearchIdleContent(
                        books: books, coverVersion: coverVersion, onSearch: searchAgain, onOpenBook: { open($0) }
                    ) {
                        hintView
                            .rootTabTitleScrollAnchor()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: sizeClass == .regular ? ShelfLayout.readableExpandedWidth : .infinity)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .searchable(
            text: $query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: shelfLocalized("Title, author or text")
        )
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .onSubmit(of: .search) { submit() }
        .onChange(of: trimmedQuery) { _, newValue in
            // Emptying the field resets the search.
            if newValue.isEmpty { session.clear() }
        }
        .sheet(isPresented: $showsSourceScopeSheet) {
            SearchSourceScopeSheet(sources: scopeSources, initialScope: scope) { newScope in
                guard newScope != scope else { return }
                scope = newScope
                // What was asked before does not answer the new scope.
                if isSubmitted { submit() }
            }
        }
        .fullScreenCover(item: $reader) { route in
            NavigationStack {
                CatalogTransientReaderView(book: route.book, isTransient: route.isTransient)
                    .tint(ReadrDesign.ink)
            }
        }
        .onChange(of: actions.reading) { _, reading in
            guard let reading else { return }
            actions.reading = nil
            reader = SearchReaderRoute(book: reading.book, isTransient: reading.isTransient)
        }
        .onDisappear { actions.cancelForDisappearance() }
        .alert("Error", isPresented: Binding(
            get: { actions.failed && actions.message != nil }, set: { if !$0 { actions.clearMessage() } }
        )) {
            Button("OK") { actions.clearMessage() }
        } message: {
            Text(actions.message ?? "")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("librarySearchView")
    }

    // MARK: - Scope

    /// The filter chips: the kind of result, and the places a submit asks; at the other end,
    /// while a search runs or is paused, its progress ring.
    private var sourceScopeBar: some View {
        HStack(spacing: DSSpacing.sm) {
            SearchKindFilterChip(session: session)
            Button { showsSourceScopeSheet = true } label: {
                SearchFilterChipLabel(title: scopeSummary)
            }
            .searchFilterChip(isActive: scope.chosen != nil)
            .accessibilityLabel(shelfLocalized("Search in"))
            .accessibilityValue(scopeSummary)
            .accessibilityIdentifier("search.scope")
            .frame(minHeight: DSLayout.minimumTapTarget)
            Spacer(minLength: DSSpacing.sm)
            if session.isInProgress {
                SearchProgressControl(session: session)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, DSSpacing.lg)
        .padding(.vertical, DSSpacing.xs)
        .animation(reduceMotion ? nil : DSAnimation.standard, value: session.isInProgress)
    }

    private var scopeSummary: String {
        scope.chosen == nil
            ? shelfLocalized("All sources")
            : shelfLocalized("\(scope.resolved(from: places).count) sources")
    }

    private var scopeSources: [SearchSourceScopeSheet.Source] {
        [
            .init(id: LibrarySearchPlace.bookText.key, name: LibrarySearchKind.bookText.title,
                  detail: shelfLocalized("The full text of the books in your library")),
            .init(id: LibrarySearchPlace.hebrewBooks.key, name: LibrarySearchKind.hebrewBooks.title,
                  detail: "hebrewbooks.org")
        ] + catalogs.map { .init(id: LibrarySearchPlace.catalog($0.id).key, name: $0.name, detail: $0.url) }
    }

    // MARK: - Results

    /// One row, whatever it was found in.
    private struct Row: Identifiable {
        enum Target {
            case library(LibraryBookItem)
            case passage(BookTextMatch)
            case hebrewBooks(HebrewBooksCatalogBook)
            case catalog(CatalogSearchMatch, OPDSSavedCatalog)
        }

        let id: String
        let content: SearchBookListRowContent
        let target: Target
    }

    private struct RowGroup: Identifiable {
        let id: String
        let kind: LibrarySearchKind
        let title: String
        let rows: [Row]
    }

    private var groups: [RowGroup] {
        let library = LibraryContainerModel(searchQuery: trimmedQuery, activeFilter: .allBooks)
            .matchingBooks(in: books)
            .map { Row(id: "library|" + $0.id, content: .init(book: $0), target: .library($0)) }
        var groups = [RowGroup(id: "library", kind: .library, title: LibrarySearchKind.library.title, rows: library)]
        if isSubmitted {
            groups.append(RowGroup(
                id: "bookText", kind: .bookText, title: LibrarySearchKind.bookText.title,
                rows: session.textMatches.map {
                    Row(id: "text|" + $0.id,
                        content: .init(title: $0.book.title, author: "", detail: $0.snippet, detailLines: 3),
                        target: .passage($0))
                }))
            groups.append(RowGroup(
                id: "hebrewBooks", kind: .hebrewBooks, title: LibrarySearchKind.hebrewBooks.title,
                rows: session.hebrewBooks.map {
                    Row(id: "hb|\($0.id)",
                        content: .init(title: $0.title, author: $0.author ?? "",
                                       detail: [$0.metadataLine, "PDF"].compactMap { $0 }.joined(separator: " · ")),
                        target: .hebrewBooks($0))
                }))
            for catalog in catalogs {
                groups.append(RowGroup(
                    id: catalog.id.uuidString, kind: .catalogs, title: catalog.name,
                    rows: (session.catalogMatches[catalog.id] ?? []).map { match in
                        Row(id: match.id,
                            content: .init(title: match.item.title, author: match.item.author ?? "",
                                           detail: match.item.preferredFormat?.name ?? catalog.name),
                            target: .catalog(match, catalog))
                    }))
            }
        }
        return groups.filter { !$0.rows.isEmpty }
    }

    private var resultList: some View {
        let all = groups
        let shown = all.filter { session.kindFilter == nil || $0.kind == session.kindFilter }
        let leading = leadingStatus(hasRows: !shown.isEmpty, isFilteredOut: shown.isEmpty && !all.isEmpty)
        let firstID = shown.first?.rows.first?.id
        return List {
            if let leading { statusLine(leading, anchors: true) }
            ForEach(shown) { group in
                Section {
                    ForEach(group.rows) { row in
                        resultRow(row)
                            .listRowSeparator(row.id == group.rows.first?.id ? .hidden : .automatic, edges: .top)
                            .background {
                                // The first row, not its header: a plain list's header stays pinned.
                                if leading == nil, row.id == firstID { Color.clear.rootTabTitleScrollAnchor() }
                            }
                    }
                } header: {
                    Text(group.title)
                        .font(DSFont.headline)
                        .foregroundStyle(DSColor.textPrimary)
                        .textCase(nil)
                }
            }
            ForEach(trailingStatus(hasRows: !shown.isEmpty), id: \.self) { statusLine($0, anchors: false) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .accessibilityIdentifier("librarySearchResults")
    }

    private func resultRow(_ row: Row) -> some View {
        Button { open(row) } label: {
            SearchBookListRow(content: row.content) { cover(row.target) }
                .overlay(alignment: .trailing) { if let id = actions.activeItemID, id == itemID(of: row) { ProgressView() } }
        }
        .disabled(actions.action != nil)
        .contextMenu {
            switch row.target {
            case .library(let book): bookMenu(book)
            case .passage(let match): bookMenu(match.book)
            case .hebrewBooks, .catalog:
                Button { begin(.addToLibrary, row) } label: {
                    Label("Save to Library", systemImage: "square.and.arrow.down")
                }
            }
        }
        .accessibilityIdentifier("searchResult_" + row.id)
        .searchListRow()
    }

    @ViewBuilder
    private func cover(_ target: Row.Target) -> some View {
        switch target {
        case .library(let book): BookshelfCoverArtwork(book: book, coverVersion: coverVersion)
        case .passage(let match): BookshelfCoverArtwork(book: match.book, coverVersion: coverVersion)
        case .hebrewBooks(let book): HebrewBooksGeneratedCover(book: book, cornerRadius: DSRadius.searchListCover)
        case .catalog(let match, let catalog):
            RemoteBookCover(url: match.item.coverURL, title: match.item.title, author: match.item.author,
                            credentials: HomeCatalogStore.credentials(for: catalog))
        }
    }

    /// Above the results while there is none: searching, paused, or the one empty state.
    private func leadingStatus(hasRows: Bool, isFilteredOut: Bool) -> String? {
        guard !hasRows else { return nil }
        if isSubmitted, session.isSearching { return shelfLocalized("Searching…") }
        if isSubmitted, session.isPaused { return shelfLocalized("Paused") }
        if isFilteredOut { return shelfLocalized("Nothing of this kind was found") }
        if isSubmitted { return shelfLocalized("Nothing was found for “\(trimmedQuery)”") }
        // Host only: says what the keyboard's Search adds to the titles matched so far.
        return shelfLocalized("Press Search to look inside your books, in HebrewBooks and in your catalogs")
    }

    /// Under the results: what is still asked, and each place that could not answer.
    private func trailingStatus(hasRows: Bool) -> [String] {
        guard isSubmitted else { return [] }
        var lines = hasRows && session.isSearching ? [shelfLocalized("Searching…")] : []
        if session.unindexedBookCount > 0 {
            lines.append(shelfLocalized("The text of \(session.unindexedBookCount) books is not indexed yet and was not searched"))
        }
        return lines + session.failures.map(\.line)
    }

    private func statusLine(_ text: String, anchors: Bool) -> some View {
        Text(text)
            .font(DSFont.subheadline)
            .foregroundStyle(DSColor.textSecondary)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .background { if anchors { Color.clear.rootTabTitleScrollAnchor() } }
    }

    private var hintView: some View {
        ContentUnavailableView {
            Label {
                Text(shelfLocalized("Search by title, author or text")).foregroundStyle(DSColor.textPrimary)
            } icon: {
                Image(systemName: "text.magnifyingglass").foregroundStyle(DSColor.textSecondary)
            }
        }
    }

    // MARK: - Actions

    /// The keyboard's Search: every place in the scope. Titles in the library are there already.
    private func submit() {
        guard !trimmedQuery.isEmpty else { return }
        recentQueries = recentQueries.recording(trimmedQuery)
        session.start(trimmedQuery, places: scope.resolved(from: places), books: books, catalogs: catalogs)
    }

    /// The same search again, as if typed and submitted.
    private func searchAgain(_ recent: String) {
        query = recent
        submit()
    }

    private func open(_ book: LibraryBookItem) {
        if book.isReadable { reader = SearchReaderRoute(book: book) } else { openRemote(book) }
    }

    private func open(_ row: Row) {
        switch row.target {
        case .library(let book):
            open(book)
        case .passage(let match):
            guard match.book.isReadable else { return open(match.book) }
            Task {
                await AIPendingBookNavigationStore.shared.set(match.locator, for: match.book.fingerprintKey)
                open(match.book)
            }
        case .hebrewBooks, .catalog:
            begin(.read, row)
        }
    }

    /// What the running action is for.
    private func itemID(of row: Row) -> String? {
        switch row.target {
        case .hebrewBooks(let book): book.stableCoverKey
        case .catalog(let match, _): match.id
        case .library, .passage: nil
        }
    }

    private func begin(_ action: CatalogActionModel.Action, _ row: Row) {
        switch row.target {
        case .hebrewBooks(let book):
            actions.begin(action, book: book, importer: bookImporter, persistence: persistenceActor)
        case .catalog(let match, let catalog):
            let credentials = HomeCatalogStore.credentials(for: catalog)
            let format = match.item.preferredFormat
            actions.begin(action, itemID: match.id, title: match.item.title,
                          importer: bookImporter, persistence: persistenceActor) {
                guard let format, format.isSupported else { throw NoSupportedFile() }
                return try await format.download(client: OPDSClient(), credentials: credentials)()
            }
        case .library, .passage: break
        }
    }
}

private struct NoSupportedFile: LocalizedError {
    var errorDescription: String? { String(localized: "This entry has no supported EPUB or PDF download.") }
}
