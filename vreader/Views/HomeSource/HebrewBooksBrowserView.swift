// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/Explore/PublicLibrary/
// PublicLibraryBooksView.swift (PublicLibraryFeedView) and, for its list, Modules/Features/
// Bookshelf/OPDSImportView.swift. Upstream has no HebrewBooks: the page is its public-library
// page over the host's own catalog, a local database of some 60,000 books, searched as you type.
//
// @coordinates-with: HebrewBooksCatalogService.swift, HebrewBooksBookDetailView.swift,
//   CatalogActionModel.swift

import SwiftUI

private struct HebrewBooksSearchTaskKey: Hashable {
    let query: String
    let catalogReady: Bool
}

struct HebrewBooksBrowserView: View {
    /// The sidebar's HebrewBooks, at the root of its tab, carries a tab root's title.
    private let isTabRoot: Bool
    private let title: String

    @Environment(\.bookImporter) private var bookImporter
    @Environment(\.persistenceActor) private var persistenceActor
    @AppStorage("vreader.yuedu.sources.hebrewBooksShowsGrid") private var showsGrid = true
    @StateObject private var actions = CatalogActionModel()

    @State private var query: String
    @State private var books: [HebrewBooksCatalogBook] = []
    @State private var isPreparingCatalog = true
    @State private var isLoadingPage = false
    @State private var isRefreshingCatalog = false
    @State private var errorMessage: String?
    @State private var hasMore = false
    @State private var catalogReady = false
    @State private var hasLoaded = false
    /// The search the books on screen answer. Coming back from a book asks nothing again, and a
    /// page that belongs to an earlier search is never added to a later one's.
    @State private var loadedQuery: String?

    private let pageSize = 120
    private let service = HebrewBooksCatalogService.shared

    /// `query` is where the search starts: a home section shows a part of the catalog.
    init(isTabRoot: Bool = false, title: String = "HebrewBooks", query: String = "") {
        self.isTabRoot = isTabRoot
        self.title = title
        _query = State(initialValue: query)
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        content
            .overlay { placeholder }
            .modifier(HebrewBooksTitle(title: title, isTabRoot: isTabRoot))
            .searchable(text: $query, prompt: sourcesText("Search HebrewBooks"))
            .keepsBarWhileSearching()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { menu }
            }
            .refreshable { await refreshCatalog() }
            .task {
                guard !hasLoaded else { return }
                await bootstrapCatalog()
            }
            .task(id: HebrewBooksSearchTaskKey(query: trimmedQuery, catalogReady: catalogReady)) {
                guard catalogReady, loadedQuery != trimmedQuery else { return }
                // Small debounce, so typing does not run a query for every keystroke. Having
                // catalogReady in the task's identity covers typing begun while the first
                // catalog is still downloading.
                if hasLoaded { try? await Task.sleep(for: .milliseconds(220)) }
                guard !Task.isCancelled else { return }
                await reloadBooks()
            }
            .catalogReader(actions)
            .onDisappear { actions.cancelForDisappearance() }
            .alert(sourcesText("Couldn’t complete the action"), isPresented: Binding(
                get: { actions.failed && actions.message != nil },
                set: { if !$0 { actions.clearMessage() } }
            )) {
                Button("OK") { actions.clearMessage() }
            } message: {
                Text(actions.message ?? "")
            }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if showsGrid {
            ScrollView {
                LazyVStack(spacing: DSSpacing.lg) {
                    if !books.isEmpty {
                        PublicLibraryBooksGrid {
                            ForEach(books) { book in
                                link(book) {
                                    PublicLibraryBookCard(title: book.title, author: book.author,
                                                          detail: detail(of: book), isBusy: isBusy(book)) {
                                        HebrewBooksGeneratedCover(book: book, cornerRadius: DSRadius.searchListCover)
                                    }
                                }
                                .buttonStyle(ExploreTileButtonStyle())
                            }
                        }
                    }
                    if hasMore {
                        nextPageButton
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                    }
                }
                .padding(.bottom, DSSpacing.xxl)
            }
            .sourcesPageSurface()
        } else {
            List {
                Section {
                    ForEach(books) { book in
                        link(book) { row(book) }
                    }
                    if hasMore { nextPageButton }
                }
                .sourcesSectionSurface()
            }
            .sourcesPageSurface()
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if books.isEmpty {
            if let errorMessage {
                ContentUnavailableView {
                    Label("HebrewBooks Unavailable", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Retry") { Task { await bootstrapCatalog(forceRefresh: true) } }
                        .disabled(isPreparingCatalog)
                }
            } else if isPreparingCatalog {
                ProgressView("Preparing HebrewBooks…")
            } else if isLoadingPage || loadedQuery != trimmedQuery {
                ProgressView()
            } else if !trimmedQuery.isEmpty {
                ContentUnavailableView.search(text: trimmedQuery)
            }
        }
    }

    private var nextPageButton: some View {
        Button { Task { await loadNextPage() } } label: {
            HStack(spacing: DSSpacing.sm) {
                Text("Load More")
                if isLoadingPage { ProgressView() }
            }
        }
        .disabled(isLoadingPage)
        .accessibilityIdentifier("hebrewBooksLoadMore")
    }

    private func row(_ book: HebrewBooksCatalogBook) -> some View {
        HStack(spacing: DSSpacing.md) {
            HebrewBooksGeneratedCover(book: book, cornerRadius: DSRadius.sm)
                .frame(width: SourcesLayout.listCoverWidth, height: SourcesLayout.listCoverHeight)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(book.title).foregroundStyle(DSColor.textPrimary).lineLimit(2)
                if let author = book.author {
                    Text(author).font(DSFont.caption).foregroundStyle(DSColor.textSecondary).lineLimit(1)
                }
                Text(detail(of: book)).font(DSFont.caption).foregroundStyle(DSColor.textSecondary).lineLimit(1)
            }
            .multilineTextAlignment(.leading)
            if isBusy(book) {
                Spacer(minLength: 0)
                ProgressView()
            }
        }
    }

    /// A book opens its page; a long press reads or saves it at once.
    private func link<Content: View>(_ book: HebrewBooksCatalogBook, @ViewBuilder label: () -> Content) -> some View {
        NavigationLink {
            HebrewBooksBookDetailView(book: book)
        } label: {
            label()
        }
        .contextMenu {
            Button { begin(.read, book) } label: { Label(sourcesText("Start reading"), systemImage: "book") }
            Button { begin(.addToLibrary, book) } label: {
                Label("Save to Library", systemImage: "square.and.arrow.down")
            }
        }
        .accessibilityIdentifier("hebrewBooksBook_\(book.id)")
    }

    private func detail(of book: HebrewBooksCatalogBook) -> String {
        if actions.savedItemIDs.contains(book.stableCoverKey) { return sourcesText("In the library") }
        return book.metadataLine ?? "PDF"
    }

    private func isBusy(_ book: HebrewBooksCatalogBook) -> Bool { actions.activeItemID == book.stableCoverKey }

    private var menu: some View {
        Menu {
            Toggle(isOn: $showsGrid) {
                Label(sourcesText("Grid"), systemImage: "square.grid.2x2")
            }
            Divider()
            Button { Task { await refreshCatalog() } } label: {
                Label(sourcesText("Update the catalog"), systemImage: "arrow.clockwise")
            }
            .disabled(isRefreshingCatalog || isPreparingCatalog)
        } label: {
            Label(sourcesText("Catalog actions"), systemImage: "ellipsis").labelStyle(.iconOnly)
        }
        .accessibilityIdentifier("hebrewBooksActions")
    }

    private func begin(_ action: CatalogActionModel.Action, _ book: HebrewBooksCatalogBook) {
        actions.begin(action, book: book, importer: bookImporter, persistence: persistenceActor)
    }

    // MARK: Catalog

    private func bootstrapCatalog(forceRefresh: Bool = false) async {
        errorMessage = nil
        do {
            if try await service.databaseExists() {
                catalogReady = true
                isPreparingCatalog = false
                await reloadBooks()
                await checkForCatalogUpdate(force: forceRefresh)
                return
            }
            isPreparingCatalog = true
            try await service.installCatalogIfMissing()
            catalogReady = true
            isPreparingCatalog = false
            await reloadBooks()
        } catch {
            isPreparingCatalog = false
            catalogReady = false
            // Left before it was ready: the next visit starts over, with nothing to report.
            if !Task.isCancelled { errorMessage = error.localizedDescription }
        }
    }

    private func checkForCatalogUpdate(force: Bool) async {
        isRefreshingCatalog = true
        defer { isRefreshingCatalog = false }
        do {
            if try await service.refreshCatalog(force: force) { await reloadBooks() }
        } catch {
            // A failed version check must not hide a working cached catalog.
            if books.isEmpty, loadedQuery == nil { errorMessage = error.localizedDescription }
        }
    }

    private func refreshCatalog() async {
        guard catalogReady else {
            await bootstrapCatalog(forceRefresh: true)
            return
        }
        await checkForCatalogUpdate(force: true)
    }

    private func reloadBooks() async {
        let asked = trimmedQuery
        isLoadingPage = true
        errorMessage = nil
        defer { isLoadingPage = false }
        do {
            let page = try await service.books(matching: asked, limit: pageSize, offset: 0)
            guard asked == trimmedQuery else { return }
            books = page
            hasMore = page.count == pageSize
        } catch {
            guard asked == trimmedQuery else { return }
            books = []
            hasMore = false
            errorMessage = error.localizedDescription
        }
        loadedQuery = asked
        hasLoaded = true
    }

    private func loadNextPage() async {
        guard catalogReady, hasMore, !isLoadingPage, let asked = loadedQuery, asked == trimmedQuery else { return }
        isLoadingPage = true
        defer { isLoadingPage = false }
        do {
            let page = try await service.books(matching: asked, limit: pageSize, offset: books.count)
            guard asked == loadedQuery else { return }
            books.append(contentsOf: page)
            hasMore = page.count == pageSize
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension CatalogActionModel {
    /// Reads or saves a HebrewBooks scan.
    func begin(_ action: Action, book: HebrewBooksCatalogBook,
               importer: (any BookImporting)?, persistence: PersistenceActor?) {
        let id = book.id
        begin(action, itemID: book.stableCoverKey, title: book.title, importer: importer, persistence: persistence) {
            try await HebrewBooksCatalogService.shared.downloadPDF(bookID: id)
        }
    }
}

struct HebrewBooksGeneratedCover: View {
    let book: HebrewBooksCatalogBook
    let cornerRadius: CGFloat

    var body: some View {
        BookCoverArtView(
            image: nil, fingerprintKey: book.stableCoverKey,
            title: book.title, author: book.author, cornerRadius: cornerRadius,
            previewSource: .hebrewBooks(bookID: book.id)
        )
    }
}

private struct HebrewBooksTitle: ViewModifier {
    let title: String
    let isTabRoot: Bool

    func body(content: Content) -> some View {
        if isTabRoot {
            content.rootTabTitle(title, onScroll: .fadesTitle, style: .scope, identifier: "readrLibraryTitle",
                                 containerIdentifier: "readrLibraryHeader")
        } else {
            content
                .navigationTitle(title)
                .toolbarTitleDisplayMode(.inline)
        }
    }
}
