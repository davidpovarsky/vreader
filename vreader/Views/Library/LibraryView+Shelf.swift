// The library's side of the ported shelf and search: it hands Yuedu's views the host's
// records and routes their actions to the host's existing stores and sheets.
import SwiftUI

/// Where a reader was pushed: the pages under it stay when it closes.
struct ReaderPlace: Equatable {
    let tab: RootTabItem
    let depth: Int
}

/// Books waiting for a collection to be chosen from a book's own menu.
struct CollectionAssignment: Identifiable {
    let id = UUID()
    let keys: Set<String>
}

extension LibraryView {
    // MARK: - Pages

    /// The shelf's page in view. The sidebar, Browse and the group bar all move the same one.
    private var shelfSelection: Binding<ReadrLibraryDestination> {
        Binding(
            get: {
                let destination = sidebarSelection ?? .allBooks
                if destination == .filter(.allBooks) { return .allBooks }
                return destination.isOnShelf ? destination : libraryTabDestination
            },
            set: { page in
                // The pager can report a page while the tab is being left.
                guard sidebarSelection?.isOnShelf == true else { return }
                sidebarSelection = page
            }
        )
    }

    var shelfPage: some View { bookshelf(.pager(shelfSelection)) }

    /// A collection opened from its folder: its books as the shelf shows them, under its name.
    func shelfFolderPage(_ name: String) -> some View {
        bookshelf(.folder(name))
            .background(DSColor.groupedBackground.ignoresSafeArea())
            .navigationTitle(name)
            .toolbarTitleDisplayMode(.inline)
    }

    private func bookshelf(_ place: BookshelfView.Place) -> some View {
        BookshelfView(
            viewModel: viewModel,
            collections: collectionRecords,
            coverVersion: coverPickCoordinator.coverVersion,
            translationProgress: translationProgressByBook,
            place: place,
            anchors: shelfAnchors,
            host: hostCommands,
            actions: BookshelfActions(
                open: openBook,
                delete: { bookToDelete = $0 },
                deleteBooks: deleteBooks,
                importBooks: { isShowingImporter = true },
                search: { selectRootTab(.primary(.search)) },
                openFolder: openFolder,
                addToCollection: addBooks(_:toCollection:),
                renameCollection: renameCollection,
                dissolveCollection: dissolveCollection,
                refresh: {
                    await viewModel.refresh()
                    await checkForBookSourceUpdates()
                },
                bookMenu: { AnyView(bookContextMenu(for: $0)) }
            )
        )
    }

    var searchPage: some View {
        LibrarySearchView(
            query: $searchQuery,
            reader: $searchReader,
            session: searchSession,
            books: viewModel.books,
            catalogs: savedOPDSCatalogs,
            coverVersion: coverPickCoordinator.coverVersion,
            openRemote: openBook,
            bookMenu: { AnyView(bookContextMenu(for: $0)) }
        )
    }

    /// The shelf's empty state, which the home page shows too.
    var emptyState: some View {
        EmptyLibraryView(
            onAdd: { isShowingImporter = true },
            onSearch: { selectRootTab(.primary(.search)) }
        )
    }

    /// The host's commands in a library page's options menu.
    var hostCommands: LibraryHostCommands {
        LibraryHostCommands(
            destinations: destinationGroups,
            go: selectRootTab,
            source: sourceSelectionBinding,
            catalogs: savedOPDSCatalogs,
            onManageCatalogs: { isShowingOPDSCatalogs = true },
            onAIChat: isAIChatAvailable ? { isShowingAIChat = true } : nil,
            onSettings: { isShowingSettings = true },
            // Preserve this scene's search text, but let the new window
            // take keyboard ownership without a stale focused field.
            beforeOpeningWindow: { librarySearchFocused = false }
        )
    }

    // MARK: - Stacks

    /// The tab whose stack this window's pages are pushed on. Settings and Sources have
    /// stacks of their own; a book opened while one of them shows goes to the library's.
    var stackTab: RootTabItem {
        switch selectedRootTab {
        case .primary(.explore): .explore
        case .primary(.search): .search
        default: .bookshelf
        }
    }

    /// The pages pushed in the tab in view.
    var navigationPath: NavigationPath {
        get { navigationPaths[stackTab] ?? NavigationPath() }
        nonmutating set { navigationPaths[stackTab] = newValue }
    }

    var navigationPathBinding: Binding<NavigationPath> {
        Binding(get: { navigationPath }, set: { navigationPath = $0 })
    }

    /// A reader is on the stack in view, which hides the tab bar.
    var isReaderOnPath: Bool {
        guard let openReader, openReader.tab == stackTab else { return false }
        return navigationPath.count >= openReader.depth
    }

    func openFolder(_ name: String) {
        guard openedFolder == nil, navigationPath.isEmpty else { return }
        openedFolder = name
        navigationPath.append(ShelfFolderRoute(name: name))
    }

    /// Takes the library back to its own page, from a folder's.
    func closeFolder() {
        guard navigationPaths[.bookshelf]?.isEmpty == false else { return }
        openedFolder = nil
        navigationPaths[.bookshelf] = NavigationPath()
    }

    // MARK: - Collections

    private var persistence: PersistenceActor { PersistenceActor(modelContainer: modelContext.container) }

    private func reloadCollections() async {
        collectionRecords = (try? await persistence.fetchAllCollections()) ?? []
    }

    /// Adds the books to a collection, made first when it is new. No other membership changes.
    func addBooks(_ keys: Set<String>, toCollection name: String) {
        Task {
            do {
                let name = try await ensureCollection(name)
                for key in keys {
                    try await persistence.addBookToCollection(bookFingerprintKey: key, collectionName: name)
                }
            } catch {
                viewModel.setError(Self.message(for: error))
            }
            await reloadCollections()
            await viewModel.refresh(force: true)
        }
    }

    func createCollection(_ name: String) {
        Task {
            do { _ = try await persistence.createCollection(name: name) } catch {
                viewModel.setError(Self.message(for: error))
            }
            await reloadCollections()
        }
    }

    func renameCollection(_ name: String, to newName: String) {
        let trimmed = String(newName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        guard !trimmed.isEmpty, trimmed != name else { return }
        Task {
            do {
                try await persistence.renameCollection(oldName: name, newName: trimmed)
                await reloadCollections()
                await viewModel.refresh(force: true)
                if sidebarSelection == .filter(.collection(name)) {
                    sidebarSelection = .filter(.collection(trimmed))
                }
            } catch {
                viewModel.setError(Self.message(for: error))
            }
        }
    }

    /// Deletes the collection. Its books stay in the library.
    func dissolveCollection(_ name: String) {
        Task {
            do { try await persistence.deleteCollection(name: name) } catch {
                viewModel.setError(Self.message(for: error))
            }
            await reloadCollections()
            await viewModel.refresh(force: true)
        }
    }

    /// The stored name of the collection, which is made when there is none. Names differing
    /// only in case are one collection, as the store has it.
    private func ensureCollection(_ name: String) async throws -> String {
        let wanted = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        let existing = try await persistence.fetchAllCollections().map(\.name)
        if let match = existing.first(where: { $0.lowercased() == wanted.lowercased() }) { return match }
        return try await persistence.createCollection(name: wanted)
    }

    private static func message(for error: any Error) -> String {
        if case CollectionError.duplicateName(let name) = error {
            return shelfLocalized("A collection named “\(name)” already exists.")
        }
        return ErrorMessageAuditor.sanitize(error)
    }

    // MARK: - Books

    private func deleteBooks(_ keys: [String]) {
        Task {
            for key in keys { await viewModel.deleteBook(fingerprintKey: key) }
        }
    }

    /// Writes what the book info page changed. Throws when nothing could be saved.
    func saveBookInfo(_ edit: BookInfoEdit, for book: LibraryBookItem) async throws {
        do {
            if edit.title != book.title || edit.author != (book.author ?? "") {
                try await persistence.updateBookInfo(
                    fingerprintKey: book.fingerprintKey, title: edit.title, author: edit.author)
            }
            let before = Set(book.collectionNames)
            for name in edit.collections.subtracting(before) {
                let stored = try await ensureCollection(name)
                try await persistence.addBookToCollection(
                    bookFingerprintKey: book.fingerprintKey, collectionName: stored)
            }
            for name in before.subtracting(edit.collections) {
                try await persistence.removeBookFromCollection(
                    bookFingerprintKey: book.fingerprintKey, collectionName: name)
            }
        } catch {
            await reloadCollections()
            await viewModel.refresh(force: true)
            throw error
        }
        await reloadCollections()
        await viewModel.refresh(force: true)
    }

    /// A book's •••, and its long press on every page: upstream's Edit Book Info first and
    /// Delete last, with the host's own actions between.
    @ViewBuilder
    func bookContextMenu(for book: LibraryBookItem) -> some View {
        Button {
            bookForInfo = book
        } label: {
            Label("Book Info", systemImage: "pencil")
        }
        .accessibilityIdentifier("bookInfoAction")

        // Only a book on this device has a file to share (feature #47).
        if book.canShare {
            Button {
                bookToShare = book
            } label: {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }

        Button {
            selectedNotesBookKey = book.fingerprintKey
            selectRootTab(.detail(.notes))
        } label: {
            Label("Highlights & Notes", systemImage: "highlighter")
        }
        .accessibilityIdentifier("bookNotes_\(book.fingerprintKey)")

        Button {
            coverPickCoordinator.present(for: book)
        } label: {
            Label("Set Cover", systemImage: "photo")
        }

        if CustomCoverStore.hasCover(for: book.fingerprintKey) {
            Button(role: .destructive) {
                try? CustomCoverStore.removeCover(for: book.fingerprintKey)
                coverPickCoordinator.bumpCoverVersion()
            } label: {
                Label("Remove Cover", systemImage: "photo.badge.minus")
            }
        }

        Button {
            collectionAssignment = CollectionAssignment(keys: [book.fingerprintKey])
        } label: {
            Label("Add to Collection", systemImage: "folder.badge.plus")
        }
        .accessibilityIdentifier("addToCollectionMenu")

        Button(role: .destructive) {
            bookToDelete = book
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}
