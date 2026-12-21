// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Purpose: HebrewBooks browsing inside the Library page.
// Presentation adapted from CHANG-JUI-LIN/Yuedu-reader cba03375: PublicLibraryBooksView.swift
// and OPDSImportView.swift. The catalog and the transient-save flow are the host's.
//
// Tapping a result is one action: download PDF -> import -> open reader.
// A long-press/context menu offers "Save to Library" without opening.

import SwiftUI

private struct HebrewBooksOpenRoute: Identifiable {
    let book: LibraryBookItem
    let isTransient: Bool

    var id: String { book.fingerprintKey }
}

private struct HebrewBooksSearchTaskKey: Hashable {
    let query: String
    let catalogReady: Bool
}

struct HebrewBooksBrowserView: View {
    let viewMode: LibraryViewMode
    let searchQuery: String
    /// The split shell owns this route while its source list can change.
    /// Standalone callers retain the original local destination by default.
    var onOpenReader: ((LibraryBookItem, Bool) -> Void)? = nil
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private var contentInset: CGFloat { horizontalSizeClass == .compact ? 20 : 36 }

    @Environment(\.bookImporter) private var bookImporter
    @Environment(\.persistenceActor) private var persistenceActor

    @State private var books: [HebrewBooksCatalogBook] = []
    @State private var isPreparingCatalog = true
    @State private var isLoadingPage = false
    @State private var isRefreshingCatalog = false
    @State private var errorMessage: String?
    @State private var openingBookID: Int?
    @State private var openedRoute: HebrewBooksOpenRoute?
    @State private var hasMore = true
    @State private var catalogReady = false
    @State private var bookCount: Int?

    private let pageSize = 120
    private let service = HebrewBooksCatalogService.shared

    var body: some View {
        ZStack {
            DSColor.groupedBackground
                .ignoresSafeArea()

            Group {
                if isPreparingCatalog && !catalogReady {
                    preparingState
                } else if let errorMessage, books.isEmpty {
                    errorState(errorMessage)
                } else if books.isEmpty,
                          !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    emptySearchState
                } else {
                    booksContent
                }
            }
            .tint(DSColor.accent)
        }
        .task {
            await bootstrapCatalog()
        }
        .task(
            id: HebrewBooksSearchTaskKey(
                query: searchQuery,
                catalogReady: catalogReady
            )
        ) {
            guard catalogReady else { return }

            // Small debounce so typing in the existing LibrarySearchBar does not
            // issue a SQLite query for every keystroke. Including catalogReady
            // in the task identity also covers the edge case where the user
            // begins typing while the first catalog download is still running.
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            await reloadBooks()
        }
        .navigationDestination(
            isPresented: Binding(
                get: { openedRoute != nil },
                set: { if !$0 { openedRoute = nil } }
            )
        ) {
            if let route = openedRoute {
                CatalogTransientReaderView(
                    book: route.book,
                    isTransient: route.isTransient
                )
            }
        }
    }

    // MARK: - Content

    private var booksContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                sourceHeader

                switch viewMode {
                case .grid:
                    SourcesBooksGrid {
                        ForEach(books) { book in
                            gridButton(book)
                        }
                    }
                case .list:
                    SourcesRowsCard {
                        ForEach(Array(books.enumerated()), id: \.element.id) { index, book in
                            listButton(book)

                            if index < books.count - 1 {
                                Divider().padding(.leading, SourcesLayout.listCoverWidth + DSSpacing.md)
                            }
                        }
                    }
                }

                loadMoreButton
            }
            .padding(.horizontal, contentInset)
            .padding(.bottom, DSSpacing.xl)
        }
        .refreshable {
            await refreshCatalog()
        }
    }

    private var sourceHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            SourcesSectionTitle(
                title: searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Books" : "Results"
            )

            Spacer()

            if let bookCount,
               searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(bookCount.formatted())
                    .font(DSFont.subheadline)
                    .foregroundStyle(DSColor.textSecondary)
            }

            if isRefreshingCatalog {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func gridButton(_ book: HebrewBooksCatalogBook) -> some View {
        Button {
            guard openingBookID == nil else { return }
            Task { await open(book) }
        } label: {
            HebrewBooksBookCard(
                book: book,
                isOpening: openingBookID == book.id
            )
        }
        .buttonStyle(ExploreTileButtonStyle())
        .disabled(openingBookID != nil)
        .contextMenu {
            Button {
                Task { await saveWithoutOpening(book) }
            } label: {
                Label("Save to Library", systemImage: "square.and.arrow.down")
            }
        }
        .accessibilityLabel("Open \(book.title)")
    }

    private func listButton(_ book: HebrewBooksCatalogBook) -> some View {
        Button {
            guard openingBookID == nil else { return }
            Task { await open(book) }
        } label: {
            HebrewBooksBookRow(
                book: book,
                isOpening: openingBookID == book.id
            )
        }
        .buttonStyle(.plain)
        .disabled(openingBookID != nil)
        .contextMenu {
            Button {
                Task { await saveWithoutOpening(book) }
            } label: {
                Label("Save to Library", systemImage: "square.and.arrow.down")
            }
        }
        .accessibilityLabel("Open \(book.title)")
    }

    @ViewBuilder
    private var loadMoreButton: some View {
        if hasMore {
            SourcesLoadMore(isLoading: isLoadingPage, identifier: "hebrewBooksLoadMore") {
                Task { await loadNextPage() }
            }
        }
    }

    // MARK: - States

    private var preparingState: some View {
        ProgressView("Preparing HebrewBooks…")
            .foregroundStyle(DSColor.textSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorState(_ message: String) -> some View {
        SourcesUnavailableView(
            title: "HebrewBooks Unavailable", systemImage: "exclamationmark.triangle", message: message,
            retry: { Task { await bootstrapCatalog(forceRefresh: true) } }
        )
    }

    private var emptySearchState: some View {
        SourcesUnavailableView(title: "No Matching Books", systemImage: "magnifyingglass")
    }

    // MARK: - Catalog lifecycle

    @MainActor
    private func bootstrapCatalog(forceRefresh: Bool = false) async {
        errorMessage = nil

        do {
            let alreadyInstalled = try await service.databaseExists()

            if alreadyInstalled {
                catalogReady = true
                isPreparingCatalog = false
                await reloadBooks()
                await refreshBookCount()
                await checkForCatalogUpdate(force: forceRefresh)
                return
            }

            isPreparingCatalog = true
            try await service.installCatalogIfMissing()
            catalogReady = true
            isPreparingCatalog = false
            await reloadBooks()
            await refreshBookCount()
        } catch {
            isPreparingCatalog = false
            catalogReady = false
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func checkForCatalogUpdate(force: Bool) async {
        isRefreshingCatalog = true
        defer { isRefreshingCatalog = false }

        do {
            let updated = try await service.refreshCatalog(force: force)
            if updated {
                await reloadBooks()
                await refreshBookCount()
            }
        } catch {
            // A network/version-check failure must not hide a working cached
            // catalog. Surface it only when there is no usable data.
            if books.isEmpty {
                errorMessage = error.localizedDescription
            }
        }
    }

    @MainActor
    private func refreshCatalog() async {
        guard catalogReady else {
            await bootstrapCatalog(forceRefresh: true)
            return
        }
        await checkForCatalogUpdate(force: true)
    }

    @MainActor
    private func refreshBookCount() async {
        do {
            bookCount = try await service.countBooks()
        } catch {
            bookCount = nil
        }
    }

    @MainActor
    private func reloadBooks() async {
        guard catalogReady else { return }

        isLoadingPage = true
        errorMessage = nil
        defer { isLoadingPage = false }

        do {
            let firstPage = try await service.books(
                matching: searchQuery,
                limit: pageSize,
                offset: 0
            )
            books = firstPage
            hasMore = firstPage.count == pageSize
        } catch {
            books = []
            hasMore = false
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func loadNextPage() async {
        guard catalogReady, hasMore, !isLoadingPage else { return }

        isLoadingPage = true
        defer { isLoadingPage = false }

        do {
            let next = try await service.books(
                matching: searchQuery,
                limit: pageSize,
                offset: books.count
            )
            books.append(contentsOf: next)
            hasMore = next.count == pageSize
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Open / save

    @MainActor
    private func open(_ book: HebrewBooksCatalogBook) async {
        await acquire(book, openAfterImport: true)
    }

    @MainActor
    private func saveWithoutOpening(_ book: HebrewBooksCatalogBook) async {
        await acquire(book, openAfterImport: false)
    }

    @MainActor
    private func acquire(
        _ catalogBook: HebrewBooksCatalogBook,
        openAfterImport: Bool
    ) async {
        guard let bookImporter, let persistenceActor else {
            errorMessage = String(localized: "The book importer is unavailable.")
            return
        }

        openingBookID = catalogBook.id
        defer { openingBookID = nil }

        var downloadedURL: URL?

        do {
            let url = try await service.downloadPDF(bookID: catalogBook.id)
            downloadedURL = url

            let result = try await bookImporter.importFile(
                at: url,
                source: .localCopy,
                titleOverride: catalogBook.title
            )

            let libraryBooks = try await persistenceActor.fetchAllLibraryBooks()
            guard let book = libraryBooks.first(where: {
                $0.fingerprintKey == result.fingerprintKey
            }) else {
                throw HebrewBooksOpenError.importedBookNotFound
            }

            if openAfterImport {
                let isTransient = !result.isDuplicate

                if isTransient {
                    CatalogTransientStore.mark(book.fingerprintKey)
                }

                if let onOpenReader {
                    onOpenReader(book, isTransient)
                } else {
                    openedRoute = HebrewBooksOpenRoute(
                        book: book,
                        isTransient: isTransient
                    )
                }
            } else {
                CatalogTransientStore.unmark(book.fingerprintKey)
                NotificationCenter.default.post(
                    name: .bookDidImport,
                    object: nil,
                    userInfo: ["fingerprintKey": book.fingerprintKey]
                )
            }
        } catch {
            errorMessage = error.localizedDescription
        }

        if let downloadedURL {
            try? FileManager.default.removeItem(at: downloadedURL)
        }
    }
}

private enum HebrewBooksOpenError: LocalizedError {
    case importedBookNotFound

    var errorDescription: String? {
        switch self {
        case .importedBookNotFound:
            return String(localized: "The book downloaded successfully but could not be opened.")
        }
    }
}
