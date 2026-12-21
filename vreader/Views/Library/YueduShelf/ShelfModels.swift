// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Bookshelf/HomeView.swift (ShelfPage, ShelfEntriesMemo, ShelfEntry,
// computeEntries).
// Host changes: a group is a collection, and a book may be in several. It is then in the
// folder of each one; no membership is dropped. A collection without books keeps a folder,
// because the host stores collections on their own.
import Foundation

/// A place on the shelf that lists books: a page the shelf swipes between, or a collection
/// opened from its folder.
enum ShelfPage: Hashable {
    case pager(ReadrLibraryDestination)
    case folder(String)

    /// One of the pages the shelf swipes between, not a folder's page pushed over it.
    var isOnPager: Bool {
        if case .folder = self { false } else { true }
    }
}

/// The value a folder's page is pushed with.
struct ShelfFolderRoute: Hashable {
    let name: String
}

enum ShelfEntry: Identifiable, Equatable {
    case book(LibraryBookItem)
    /// A collection, with its books in the shelf's order.
    case folder(name: String, books: [LibraryBookItem])

    var id: String {
        switch self {
        case .book(let book): "book:" + book.fingerprintKey
        case .folder(let name, _): "group:" + name
        }
    }

    var book: LibraryBookItem? {
        if case .book(let book) = self { book } else { nil }
    }

    /// What Title sorts it by: a folder goes by its collection's name.
    var sortTitle: String {
        switch self {
        case .book(let book): book.title
        case .folder(let name, _): name
        }
    }
}

/// What a page lists, computed from the library's records alone.
enum ShelfContents {
    /// Every collection: the stored ones, and any a book names before they are loaded.
    static func groupNames(books: [LibraryBookItem], collections: [CollectionRecord]) -> [String] {
        var names = collections.map(\.name)
        var known = Set(names)
        for name in books.flatMap(\.collectionNames) where known.insert(name).inserted {
            names.append(name)
        }
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// `books` come in the shelf's order. On All each collection is one folder, where its
    /// first book would be, except under Title, which sorts a folder by its name.
    static func entries(
        on page: ShelfPage, books: [LibraryBookItem], groups: [String], sortOrder: LibrarySortOrder
    ) -> [ShelfEntry] {
        switch page {
        case .folder(let name):
            return books.filter { $0.collectionNames.contains(name) }.map(ShelfEntry.book)
        case .pager(.allBooks):
            return allEntries(books: books, groups: groups, sortOrder: sortOrder)
        case .pager(.filter(let filter)):
            return books.filter(filter.matches).map(ShelfEntry.book)
        case .pager(let destination):
            return books.filter(destination.includes).map(ShelfEntry.book)
        }
    }

    private static func allEntries(
        books: [LibraryBookItem], groups: [String], sortOrder: LibrarySortOrder
    ) -> [ShelfEntry] {
        var members: [String: [LibraryBookItem]] = [:]
        for book in books {
            for name in Set(book.collectionNames) { members[name, default: []].append(book) }
        }
        var placed = Set<String>()
        var entries: [ShelfEntry] = []
        for book in books {
            if book.collectionNames.isEmpty {
                entries.append(.book(book))
                continue
            }
            for name in groups where book.collectionNames.contains(name) && placed.insert(name).inserted {
                entries.append(.folder(name: name, books: members[name] ?? []))
            }
        }
        for name in groups where placed.insert(name).inserted {
            entries.append(.folder(name: name, books: []))
        }
        if sortOrder == .title {
            entries.sort { $0.sortTitle.localizedCaseInsensitiveCompare($1.sortTitle) == .orderedAscending }
        }
        return entries
    }
}

/// Each page's entries, kept until anything they are computed from changes. The body asks
/// for them for every page the pager lays out plus the toolbar's selection state. Held in
/// `@State` and not observed: storing a result must not invalidate the view.
@MainActor
final class ShelfEntriesMemo {
    private var books: [LibraryBookItem] = []
    private var groups: [String] = []
    private var sortOrder: LibrarySortOrder?
    private var entries: [ShelfPage: [ShelfEntry]] = [:]

    func entries(
        on page: ShelfPage, books: [LibraryBookItem], groups: [String], sortOrder: LibrarySortOrder
    ) -> [ShelfEntry] {
        // Comparing an array with the copy it came from is constant time.
        if books != self.books || groups != self.groups || sortOrder != self.sortOrder {
            self.books = books
            self.groups = groups
            self.sortOrder = sortOrder
            entries.removeAll(keepingCapacity: true)
        }
        if let cached = entries[page] { return cached }
        let computed = ShelfContents.entries(on: page, books: books, groups: groups, sortOrder: sortOrder)
        entries[page] = computed
        return computed
    }
}

/// Where each page was scrolled to, for as long as the window lives: the tab's stack is
/// taken down when another tab is chosen. Not observed, so a scroll redraws nothing.
@MainActor
final class ShelfScrollAnchors {
    var entries: [ShelfPage: String] = [:]
}
