// Purpose: A named part of the library: a collection, a tag or a series.
//
// @coordinates-with: ReadrLibrarySidebar.swift, YueduShelf/ShelfModels.swift,
//   LibraryContainerModel.swift

import Foundation

/// Represents the active filter for the library.
enum LibraryFilter: Equatable, Hashable, Sendable {
    case allBooks
    case collection(String)
    case tag(String)
    case series(String)

    var displayName: String {
        switch self {
        case .allBooks: return String(localized: "All Books")
        case .collection(let name): return name
        case .tag(let name): return name
        case .series(let name): return name
        }
    }

    /// Whether `book` is shown under this filter. Names match exactly: duplicate rejection
    /// when a collection is made is what makes them case-insensitive.
    func matches(_ book: LibraryBookItem) -> Bool {
        switch self {
        case .allBooks: return true
        case .collection(let name): return book.collectionNames.contains(name)
        case .tag(let name): return book.tags.contains(name)
        case .series(let name): return book.seriesName == name
        }
    }
}
