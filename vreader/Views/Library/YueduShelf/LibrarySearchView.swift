// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Search/BookSearchView.swift and UnifiedSearchResults.swift
// (UnifiedSearchRows, UnifiedSearchStatus).
// Host changes: the results come from `LibrarySearchSession`, grouped by where they were found
// instead of by medium; a result opens its book, or for the book sources the original online
// book page of the source that ranks first (the others are in its context menu); the
// query and the results belong to the window, because the host takes a tab's page down when
// another tab is chosen.
import SwiftData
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
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.bookImporter) private var bookImporter
    @Environment(\.persistenceActor) private var persistenceActor
    @AppStorage(RecentSearchQueries.storageKey) private var recentQueries = RecentSearchQueries()
    @AppStorage(LibrarySearchScope.storageKey) private var scope = LibrarySearchScope.all
    @State private var showsSourceScopeSheet = false
    @State private var onlineBook: OnlineBookRoute?
    @Query(filter: #Predicate<BookSource> { $0.enabled },
           sort: [SortDescriptor(\BookSource.customOrder), SortDescriptor(\BookSource.sourceName)])
    private var enabledSources: [BookSource]
    /// Reads and saves a found book, as the catalogs' own pages do.
    @StateObject private var actions = CatalogActionModel()

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// A source's book, opened on its page.
    private struct OnlineBookRoute: Identifiable, Hashable {
        let origin: SourceSearchOrigin
        var id: String { origin.source.sourceURL + "\n" + origin.bookURL }
        static func == (a: Self, b: Self) -> Bool { a.id == b.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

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
        .keepsBarWhileSearching()
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .onSubmit(of: .search) { submit() }
        .onChange(of: trimmedQuery) { _, newValue in
            // Emptying the field resets the search; other words stop what the old ones asked.
            if newValue.isEmpty { session.clear() } else if newValue != session.submittedQuery { session.stop() }
        }
        .sheet(isPresented: $showsSourceScopeSheet) {
            SearchSourceScopeSheet(sources: scopeSources, initialScope: scope) { newScope in
                guard newScope != scope else { return }
                scope = newScope
                // What was asked before does not answer the new scope.
                if isSubmitted { submit() }
            }
        }
        .navigationDestination(item: $onlineBook) { route in
            OnlineBookView(source: route.origin.source, bookURL: route.origin.bookURL, result: route.origin.result)
        }
        .fullScreenCover(item: $reader) { route in
            NavigationStack {
                CatalogTransientReaderView(book: route.book, isTransient: route.isTransient)
                    .tint(ReadrDesign.ink)
            }
            // The cover hides the window's own presentation.
            .modifier(AssistantPresentation())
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
            : shelfLocalized("\(scope.resolved(from: places).count + searchedSources.count) sources")
    }

    private var scopeSources: [SearchSourceScopeSheet.Source] {
        [
            .init(id: LibrarySearchPlace.bookText.key, name: LibrarySearchKind.bookText.title,
                  detail: shelfLocalized("The full text of the books in your library")),
            .init(id: LibrarySearchPlace.hebrewBooks.key, name: LibrarySearchKind.hebrewBooks.title,
                  detail: "hebrewbooks.org")
        ] + catalogs.map { .init(id: LibrarySearchPlace.catalog($0.id).key, name: $0.name, detail: $0.url) }
            + enabledSources.map {
                .init(id: LibrarySearchPlace.sourceKey($0.sourceURL), name: $0.sourceName, detail: $0.sourceURL)
            }
    }

    private var searchedSources: [BookSourceSnapshot] {
        scope.resolved(sources: enabledSources.map(BookSourceSnapshot.init(from:)))
    }

    // MARK: - Results

    /// One row, whatever it was found in.
    private struct Row: Identifiable {
        enum Target {
            case library(LibraryBookItem)
            case passage(BookTextMatch)
            case hebrewBooks(HebrewBooksCatalogBook)
            case catalog(CatalogSearchMatch, OPDSSavedCatalog)
            case online(SourceSearchRow)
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
                id: "bookSources", kind: .bookSources, title: LibrarySearchKind.bookSources.title,
                rows: session.sources.results.rows.map { row in
                    let first = row.origins[0].source.sourceName
                    return Row(id: "source|" + row.id,
                               content: .init(title: row.name, author: row.author,
                                              detail: row.origins.count > 1
                                                ? shelfLocalized("\(first) and \(row.origins.count - 1) more") : first),
                               target: .online(row))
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
            case .online(let found):
                // Upstream's book page switches between the sources; here each opens its own.
                ForEach(found.origins, id: \.source.sourceURL) { origin in
                    Button { onlineBook = OnlineBookRoute(origin: origin) } label: {
                        Label(origin.source.sourceName, systemImage: "globe")
                    }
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
        case .online(let found):
            RemoteBookCover(url: found.coverURL, title: found.name, author: found.author)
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
        return shelfLocalized("Press Search to look inside your books, in your book sources, in HebrewBooks and in your catalogs")
    }

    /// Under the results: what is still asked, and each place that could not answer.
    private func trailingStatus(hasRows: Bool) -> [String] {
        guard isSubmitted else { return [] }
        var lines = hasRows && session.isSearching ? [shelfLocalized("Searching…")] : []
        if session.unindexedBookCount > 0 {
            lines.append(shelfLocalized("The text of \(session.unindexedBookCount) books is not indexed yet and was not searched"))
        }
        return lines + session.failures.map(\.line) + sourceProblems
    }

    /// Many sources may fail at once: named while few, counted beyond.
    private var sourceProblems: [String] {
        let problems = session.sources.problems
        guard !problems.isEmpty else { return [] }
        guard problems.count > 3 else { return problems.map { $0.name + ": " + $0.reason } }
        return [shelfLocalized("\(problems.count) book sources did not answer")]
    }

    private func statusLine(_ text: String, anchors: Bool) -> some View {
        // A line's direction follows its first word, so in Hebrew one that opens with a Latin name
        // ("HebrewBooks: ...") had its words and full stop out of order. The mark sets it.
        Text((layoutDirection == .rightToLeft ? "\u{200F}" : "") + text)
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
        session.start(trimmedQuery, places: scope.resolved(from: places), books: books, catalogs: catalogs,
                      sources: searchedSources)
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
        case .online(let found):
            onlineBook = OnlineBookRoute(origin: found.origins[0])
        }
    }

    /// What the running action is for.
    private func itemID(of row: Row) -> String? {
        switch row.target {
        case .hebrewBooks(let book): book.stableCoverKey
        case .catalog(let match, _): match.id
        case .library, .passage, .online: nil
        }
    }

    private func begin(_ action: CatalogActionModel.Action, _ row: Row) {
        switch row.target {
        case .hebrewBooks(let book):
            actions.begin(action, book: book, importer: bookImporter, persistence: persistenceActor)
        case .catalog(let match, let catalog):
            actions.begin(action, item: match.item, itemID: match.id, catalogID: catalog.id,
                          importer: bookImporter, persistence: persistenceActor)
        case .library, .passage, .online: break
        }
    }
}
