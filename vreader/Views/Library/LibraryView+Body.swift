// Purpose: Feature #60 WI-9 — the grid / list body, empty state, and
// per-book context menu for the re-skinned `LibraryView`. Split out of
// `LibraryView.swift` to keep each file near the ~300-line guideline
// (rule 50 §9). The split mirrors `ReaderContainerView` ↔
// `ReaderContainerView+Sheets.swift`.
//
// Behavior is preserved verbatim from the pre-#60 `LibraryView`: the
// 3-column grid, the rounded list card, list-mode swipe-to-delete, the
// empty state, and the Info / Share / Set-Cover / Remove-Cover /
// Add-to-Collection / Delete context menu (feature #47 share gating +
// bug #85 collections submenu + bug #155 in-memory refresh).
//
// Key decision: list mode is a native `List` so `.swipeActions`
// swipe-to-delete survives. Grid mode keeps a `ScrollView` + `LazyVGrid`.
// Metrics follow Yuedu cba03375, Bookshelf/HomeView.swift (MPL-2.0).
//
// @coordinates-with: LibraryView.swift, BookCardView.swift,
//   BookRowView.swift, LibrarySectionHeader.swift, ContinueReadingRail.swift,
//   LibraryCardTokens.swift, CustomCoverStore.swift,
//   AccessibilityFormatters.swift, PersistenceActor+Collections.swift

import SwiftUI

extension LibraryView {

    var bookAnchor: Binding<String?> {
        let destination = sidebarSelection ?? .home
        return Binding(get: { routeAnchors[destination] }, set: { key in
            guard sidebarSelection == destination, let key else { return }
            routeAnchors[destination] = key
        })
    }

    // MARK: - Grid body

    /// Yuedu's shelf grid: three covers across a phone, 12pt between columns and
    /// 16pt between rows. A wider window fits more covers.
    var gridBody: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(
                minimum: dynamicTypeSize.isAccessibilitySize ? 220 : (horizontalSizeClass == .compact ? 100 : 158)
            ), spacing: DSSpacing.md, alignment: .top)],
            alignment: .leading,
            spacing: DSSpacing.lg
        ) {
            ForEach(displayedBooks) { book in
                Button {
                    openBook(book)
                } label: {
                    BookCardView(
                        book: book,
                        coverVersion: coverPickCoordinator.coverVersion,
                        translateProgress: translationProgressByBook[book.fingerprintKey]
                            ?? .idle(total: 0))
                }
                .buttonStyle(.plain)
                .contextMenu {
                    bookContextMenu(for: book)
                }
                .accessibilityIdentifier("bookCard_\(book.fingerprintKey)")
                .accessibilityLabel(AccessibilityFormatters.accessibleBookDescription(
                    title: book.title,
                    author: book.author,
                    format: book.format,
                    readingTimeSeconds: book.totalReadingSeconds
                ))
                .accessibilityHint("Double tap to open")
                .id(book.fingerprintKey)
            }
        }
        .scrollTargetLayout()
        .padding(.horizontal, contentInset)
        .padding(.vertical, DSSpacing.md)
    }

    // MARK: - List body

    /// Yuedu's shelf list: plain rows on the page background, each drawing its own
    /// hairline. A native `List` keeps `.swipeActions` swipe-to-delete working.
    var listBody: some View {
        let books = displayedBooks
        let firstKey = books.first?.fingerprintKey
        return List {
            ForEach(books) { book in
                listRow(for: book)
                    .background {
                        // The first row measures the scroll for the title's fade.
                        if book.fingerprintKey == firstKey {
                            Color.clear.rootTabTitleScrollAnchor()
                        }
                    }
                    .id(book.fingerprintKey)
            }
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: contentInset, bottom: 0, trailing: contentInset))
            .listRowBackground(Color.clear)
        }
        .scrollPosition(id: bookAnchor)
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
    }

    /// One list row — the WI-8 `BookRowView` wrapped with the open tap,
    /// the context menu, and the trailing swipe-to-delete action.
    private func listRow(for book: LibraryBookItem) -> some View {
        Button {
            openBook(book)
        } label: {
            BookRowView(book: book, coverVersion: coverPickCoordinator.coverVersion)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            bookContextMenu(for: book)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                bookToDelete = book
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .accessibilityIdentifier("bookRowDelete_\(book.fingerprintKey)")
        }
        .accessibilityIdentifier("bookRow_\(book.fingerprintKey)")
        .accessibilityLabel(AccessibilityFormatters.accessibleBookDescription(
            title: book.title,
            author: book.author,
            format: book.format,
            readingTimeSeconds: book.totalReadingSeconds
        ))
        .accessibilityHint("Double tap to open")
    }

    // MARK: - Empty state

    /// Yuedu's EmptyLibraryView. Its add button stays in the toolbar, the library's one
    /// import action.
    var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "books.vertical")
                .font(DSFont.fixed(size: 72))
                .foregroundStyle(DSColor.textSecondary.opacity(0.35))
                .accessibilityHidden(true)
            Text("Your library is empty")
                .font(DSFont.title2.weight(.semibold))
                .foregroundStyle(DSColor.textPrimary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("emptyLibraryState")
    }

    // MARK: - Context menu

    /// Per-book long-press context menu — Info / Share / Set Cover /
    /// Remove Cover / Add to Collection / Delete. Preserved verbatim
    /// from the pre-#60 `LibraryView`.
    @ViewBuilder
    func bookContextMenu(for book: LibraryBookItem) -> some View {
        Button {
            bookForInfo = book
        } label: {
            Label("Info", systemImage: "info.circle")
        }

        // Share gated by feature #47 WI-5: only `.local` rows have
        // bytes to share. Non-`.local` rows omit the item rather than
        // showing it disabled.
        if book.canShare {
            Button {
                bookToShare = book
            } label: {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }

        Divider()

        Button {
            selectedNotesBookKey = book.fingerprintKey
            sidebarSelection = .notes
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

        Divider()

        // Add to Collection submenu (bug #85). Bug #210 / GH #809:
        // stable identifiers so the Verification XCUITest can target the
        // submenu and each collection button precisely — a `label
        // CONTAINS 'Collection'` query is ambiguous against feature
        // #60's "Collections" toolbar button and per-collection chips.
        Menu {
            if collectionRecords.isEmpty {
                Text("No collections yet")
            } else {
                ForEach(collectionRecords, id: \.name) { collection in
                    Button {
                        addBook(book, toCollection: collection.name)
                    } label: {
                        Label(collection.name, systemImage: "folder")
                    }
                    .accessibilityIdentifier(
                        "addToCollectionMenuItem_\(collection.name)"
                    )
                }
            }
        } label: {
            Label("Add to Collection", systemImage: "folder.badge.plus")
        }
        .accessibilityIdentifier("addToCollectionMenu")

        Divider()

        Button(role: .destructive) {
            bookToDelete = book
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    /// Adds a book to a collection, then refreshes both the collection
    /// records and `viewModel.books` so the in-memory
    /// `LibraryBookItem.collectionNames` is current (bug #155).
    private func addBook(_ book: LibraryBookItem, toCollection name: String) {
        Task {
            let persistence = PersistenceActor(modelContainer: modelContext.container)
            try? await persistence.addBookToCollection(
                bookFingerprintKey: book.fingerprintKey,
                collectionName: name
            )
            collectionRecords = (try? await persistence.fetchAllCollections()) ?? []
            await viewModel.refresh(force: true)
        }
    }
}
