// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Bookshelf/HomeView.swift (BookshelfFolderCover, BookshelfFolderRow,
// BookshelfFolderGridCell, BookshelfFolderMenu, confirmsDissolving).
// Host changes: a folder is one of the host's collections.
import SwiftUI

/// A collection on All: the covers of its first four books, two by two, in the frame a
/// book's cover takes. It fills the frame it is given; `displaySize` is that frame, and sets
/// the margins.
private struct BookshelfFolderCover: View {
    let books: [LibraryBookItem]
    let displaySize: CGSize
    let coverVersion: Int

    var body: some View {
        let spacing = displaySize.width * ShelfLayout.folderSpacingRatio
        Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
            GridRow {
                cover(0)
                cover(1)
            }
            GridRow {
                cover(2)
                cover(3)
            }
        }
        .padding(displaySize.width * ShelfLayout.folderInsetRatio)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DSColor.surface)
    }

    private func cover(_ index: Int) -> some View {
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                if books.indices.contains(index) {
                    BookshelfCoverArtwork(book: books[index], coverVersion: coverVersion)
                }
            }
            .clipShape(RoundedRectangle(
                cornerRadius: ShelfLayout.coverCornerRadius * ShelfLayout.folderCoverRadiusRatio
            ))
    }
}

/// How a collection names itself: its name, and how many books are in it.
enum BookshelfFolderLabel {
    static func count(_ bookCount: Int) -> String {
        shelfLocalized("\(bookCount) books")
    }

    static func accessibilityLabel(name: String, books: [LibraryBookItem]) -> String {
        name + ", " + count(books.count)
    }
}

/// A collection on All in the list: its folder where a book's cover would be, its name, and
/// how many books it holds. A tap opens its page. Select takes books only, so the folder dims
/// and takes no taps while it is on, and its ••• goes as a book's does.
struct BookshelfFolderRow: View {
    let name: String
    let books: [LibraryBookItem]
    var coverVersion = 0
    var isSelecting = false
    let onOpen: () -> Void
    var onRename: () -> Void = {}
    var onDissolve: () -> Void = {}
    @State private var confirmsDissolving = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Button(action: onOpen) {
                    HStack(alignment: .top, spacing: 12) {
                        BookshelfFolderCover(
                            books: books, displaySize: BookRowView.coverSize, coverVersion: coverVersion)
                            .frame(width: BookRowView.coverSize.width, height: BookRowView.coverSize.height)
                            .clipShape(RoundedRectangle(cornerRadius: ShelfLayout.coverCornerRadius))
                            .shadow(color: .black.opacity(0.08), radius: 15, x: 0, y: 10)

                        VStack(alignment: .leading, spacing: 5) {
                            Text(name)
                                .font(DSFont.bookshelfRowTitle)
                                .lineLimit(2)
                                .foregroundStyle(DSColor.textPrimary)
                            Text(BookshelfFolderLabel.count(books.count))
                                .font(DSFont.footnote)
                                .foregroundStyle(DSColor.textSecondary)
                                .lineLimit(1)
                        }
                        .multilineTextAlignment(.leading)
                        .padding(.top, 2)

                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(isSelecting ? ShelfLayout.unselectedCoverOpacity : 1)

                if !isSelecting {
                    VStack {
                        Spacer(minLength: 0)
                        BookshelfFolderMenu(
                            iconSize: 16,
                            onRename: onRename,
                            onDissolve: { confirmsDissolving = true }
                        )
                        .confirmsDissolving(group: name, isPresented: $confirmsDissolving, onDissolve: onDissolve)
                    }
                }
            }
            .padding(.vertical, 10)

            Rectangle()
                .fill(DSColor.separator)
                .frame(height: 0.5)
        }
        .disabled(isSelecting)
        .modifier(FolderAccessibility(
            label: BookshelfFolderLabel.accessibilityLabel(name: name, books: books), isSelecting: isSelecting,
            onOpen: onOpen, onRename: onRename, onDissolve: { confirmsDissolving = true }
        ))
    }
}

/// A collection on All in the grid: its folder in a book's cover's place, its name in the
/// title's, and how many books it holds in the author's, with its ••• beside it.
struct BookshelfFolderGridCell: View {
    let name: String
    let books: [LibraryBookItem]
    var coverVersion = 0
    /// The cover's frame as the grid lays it out, which the folder takes.
    var coverDisplaySize: CGSize = .zero
    var isSelecting = false
    let onOpen: () -> Void
    var onRename: () -> Void = {}
    var onDissolve: () -> Void = {}
    @State private var confirmsDissolving = false

    var body: some View {
        VStack(alignment: .leading, spacing: DSLayout.bookshelfGridCoverTitleSpacing) {
            Button(action: onOpen) {
                Color.clear
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .overlay(BookshelfFolderCover(
                        books: books, displaySize: coverDisplaySize, coverVersion: coverVersion))
                    .clipShape(RoundedRectangle(cornerRadius: ShelfLayout.coverCornerRadius))
                    .shadow(color: .black.opacity(0.18), radius: 4, x: 0, y: 2)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(DSFont.bookshelfGridTitle)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(DSColor.textPrimary)

                HStack(alignment: .center, spacing: 2) {
                    Text(BookshelfFolderLabel.count(books.count))
                        .font(DSFont.caption2)
                        .foregroundStyle(DSColor.textSecondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    BookshelfFolderMenu(
                        iconSize: 14,
                        controlSize: 32,
                        onRename: onRename,
                        onDissolve: { confirmsDissolving = true }
                    )
                    .confirmsDissolving(group: name, isPresented: $confirmsDissolving, onDissolve: onDissolve)
                    // It keeps its room while selecting, so the shelf does not reflow.
                    .opacity(isSelecting ? 0 : 1)
                    .allowsHitTesting(!isSelecting)
                }
            }
            // The name and the count open the folder as the cover does; the ••• keeps its taps.
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(isSelecting ? ShelfLayout.unselectedCoverOpacity : 1)
        .disabled(isSelecting)
        .modifier(FolderAccessibility(
            label: BookshelfFolderLabel.accessibilityLabel(name: name, books: books), isSelecting: isSelecting,
            onOpen: onOpen, onRename: onRename, onDissolve: { confirmsDissolving = true }
        ))
    }
}

/// One element for the folder. The ••• is not its own, so its items are the folder's actions.
private struct FolderAccessibility: ViewModifier {
    let label: String
    let isSelecting: Bool
    let onOpen: () -> Void
    let onRename: () -> Void
    let onDissolve: () -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onOpen() }
            .accessibilityActions {
                if !isSelecting {
                    Button(shelfLocalized("Rename Collection")) { onRename() }
                    Button(shelfLocalized("Dissolve Collection"), role: .destructive) { onDissolve() }
                }
            }
            .accessibilityIdentifier("home_group_folder")
    }
}

/// A collection's •••: rename, then dissolve last, as Delete is last in a book's.
private struct BookshelfFolderMenu: View {
    let iconSize: CGFloat
    var controlSize: CGFloat = 44
    let onRename: () -> Void
    /// Asks first: the folder puts `confirmsDissolving` on this menu.
    let onDissolve: () -> Void

    var body: some View {
        Menu {
            BookshelfGroupActions(onRename: onRename, onDissolve: onDissolve)
        } label: {
            BookshelfOverflowLabel(iconSize: iconSize, controlSize: controlSize)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(shelfLocalized("More"))
    }
}

struct BookshelfGroupActions: View {
    let onRename: () -> Void
    let onDissolve: () -> Void

    var body: some View {
        Button { onRename() } label: {
            Label(shelfLocalized("Rename Collection"), systemImage: "pencil")
        }
        Button(role: .destructive) { onDissolve() } label: {
            Label(shelfLocalized("Dissolve Collection"), systemImage: "folder.badge.minus")
        }
    }
}

extension View {
    /// Dissolve's question, from the collection's •••; on iPad a popover pointing at it. The
    /// books stay in the library, and the question says so.
    func confirmsDissolving(
        group: String, isPresented: Binding<Bool>, onDissolve: @escaping () -> Void
    ) -> some View {
        confirmationDialog(
            shelfLocalized("Dissolve “\(group)”?"),
            isPresented: isPresented,
            titleVisibility: .visible
        ) {
            Button(shelfLocalized("Dissolve Collection"), role: .destructive, action: onDissolve)
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: {
            Text(shelfLocalized("The books stay in the library. They only leave this collection."))
        }
    }
}

extension BookshelfFolderGridCell: @MainActor Equatable {
    static func == (lhs: BookshelfFolderGridCell, rhs: BookshelfFolderGridCell) -> Bool {
        lhs.name == rhs.name
            && lhs.books == rhs.books
            && lhs.coverVersion == rhs.coverVersion
            && lhs.coverDisplaySize == rhs.coverDisplaySize
            && lhs.isSelecting == rhs.isSelecting
    }
}

extension BookshelfFolderRow: @MainActor Equatable {
    static func == (lhs: BookshelfFolderRow, rhs: BookshelfFolderRow) -> Bool {
        lhs.name == rhs.name && lhs.books == rhs.books && lhs.coverVersion == rhs.coverVersion
            && lhs.isSelecting == rhs.isSelecting
    }
}
