// Purpose: Feature #60 WI-9 — the grid / list body, empty state, and
// per-book context menu for the re-skinned `LibraryView`. Split out of
// `LibraryView.swift` to keep each file near the ~300-line guideline
// (rule 50 §9). The split mirrors `ReaderContainerView` ↔
// `ReaderContainerView+Sheets.swift`.
//
// Behavior is preserved verbatim from the pre-#60 `LibraryView`: the
// 3-column grid, the rounded list card, list-mode swipe-to-delete, the
// empty-state CTA, and the Info / Share / Set-Cover / Remove-Cover /
// Add-to-Collection / Delete context menu (feature #47 share gating +
// bug #85 collections submenu + bug #155 in-memory refresh).
//
// Key decision: list mode is a native `List` (insetGrouped style) so
// `.swipeActions` swipe-to-delete survives the re-skin. `List` cannot
// nest inside a `ScrollView`, so the Continue-reading rail + the "All
// books" sort header are list rows at the top of the `List` in list
// mode. Grid mode keeps a `ScrollView` + `LazyVGrid`.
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

    /// 3-column generative-cover grid — design `GridView`'s
    /// `repeat(3, 1fr)` with the design's `22px 14px` gaps.
    var gridBody: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(
                minimum: dynamicTypeSize.isAccessibilitySize ? 220 : (horizontalSizeClass == .compact ? 140 : 158),
                maximum: dynamicTypeSize.isAccessibilitySize ? 320 : (horizontalSizeClass == .compact ? 200 : 220)
            ), spacing: horizontalSizeClass == .compact ? 20 : 26, alignment: .top)],
            alignment: .leading,
            spacing: 30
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
    }

    // MARK: - List body

    /// Rounded white list card — design `ListView`. A native `List`
    /// with the inset-grouped style gives the design's 20pt-radius
    /// `#fff` card + hairline dividers natively, and — unlike a
    /// `LazyVStack` — keeps `.swipeActions` swipe-to-delete working.
    /// The rail + sort header ride as leading rows because `List`
    /// cannot nest inside a `ScrollView`.
    var listBody: some View {
        List {
            Section {
                ForEach(displayedBooks) { book in
                    listRow(for: book).id(book.fingerprintKey)
                }
            }
            .listRowBackground(LibraryCardTokens.listCardBackground)
            .listRowSeparatorTint(ReadrDesign.line)
        }
        .scrollPosition(id: bookAnchor)
        .listStyle(.plain)
        .contentMargins(.horizontal, contentInset, for: .scrollContent)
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

    var emptyState: some View {
        VStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(ReadrDesign.faint, lineWidth: 1.5)
                .frame(width: 54, height: 70)
                .overlay(alignment: .leading) {
                    ReadrDesign.faint.frame(width: 1)
                        .padding(.vertical, 1.5).padding(.leading, 7)
                }
                .overlay {
                    Text(ReadrDesign.aiGlyph).font(.system(size: 15))
                        .foregroundStyle(ReadrDesign.faint)
                }
                .accessibilityHidden(true)
            Text("Your library is empty")
                .readrSerif(19, weight: .semibold, relativeTo: .title3)
                .foregroundStyle(ReadrDesign.ink)
            Text("Import a file to start reading — EPUB, PDF, TXT, Markdown, AZW3, or MOBI.")
                .readrSans(12.5)
                .foregroundStyle(ReadrDesign.muted)
                .multilineTextAlignment(.center).lineSpacing(3)
                .frame(maxWidth: 340)
            Button { isShowingImporter = true } label: {
                Text("Import a book")
                    .readrSans(13, weight: .semibold)
                    .padding(.horizontal, 22).padding(.vertical, 10)
                    .foregroundStyle(ReadrDesign.paper)
                    .frame(minHeight: 44)
                    .background(ReadrDesign.ink, in: Capsule())
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
            .accessibilityIdentifier("importBooksButton")
        }
        .padding(32)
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
