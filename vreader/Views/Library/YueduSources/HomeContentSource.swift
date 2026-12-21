// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375: Modules/Services/Works/HomeContentSource.swift, and the
// section names of Modules/Features/Explore/Home/HomeRowView.swift, for the host's sources.
import Foundation

/// Who serves a binding, as the content picker groups it and marks the current one.
enum HomeContentOwner: Hashable, Sendable {
    case appData
    case collections
    case hebrewBooks
    case catalog(id: String)

    /// The name the picker and the form give it.
    var name: String {
        switch self {
        case .appData: homeText("App Data")
        case .collections: homeText("Collections")
        case .hebrewBooks: "HebrewBooks"
        case .catalog(let id): HomeCatalogStore.loadCatalogs().first { $0.id.uuidString == id }?.name ?? homeText("Catalog")
        }
    }
}

extension HomeSectionBinding {
    /// Nil for a binding the form does not offer, a later build's among them.
    var contentOwner: HomeContentOwner? {
        switch self {
        case .continueReading, .readBefore, .bookshelf, .latest, .pdfs, .subscriptionArticles: .appData
        case .collection: .collections
        case .hebrewBooks: .hebrewBooks
        case .opdsFeed(let connectionID, _): .catalog(id: connectionID)
        // A section of lists from one source is that source's; from several, no one's.
        case .lists(let cards):
            Set(cards.map(\.binding.contentOwner)).count == 1 ? cards.first?.binding.contentOwner : nil
        default: nil
        }
    }

    /// The app's own lists, in the order they are offered.
    static let appData: [HomeSectionBinding] = [.continueReading, .readBefore, .bookshelf, .latest, .pdfs, .subscriptionArticles]

    /// Names the list on its card: a collection by its name, so its card keeps its identity.
    var cardID: String {
        switch self {
        case .collection(let name): name
        case .opdsFeed(let connectionID, let url): "opds.\(connectionID).\(url)"
        default: "\(self)"
        }
    }

    /// Where the list is from, on its card.
    var sourceName: String {
        switch contentOwner {
        case .hebrewBooks, .catalog: contentOwner?.name ?? ""
        case .appData where self == .subscriptionArticles: homeText("Articles")
        default: homeText("Library")
        }
    }
}

extension HomeSection {
    /// The words a HebrewBooks section is narrowed to, among its parameters.
    static let hebrewBooksQueryKey = "query"

    /// The section's name, over its row and in the editor: the one the reader gave it, else its
    /// binding's; empty for a feed, which has none of its own.
    var displayTitle: String {
        if !title.isEmpty { return title }
        switch binding {
        case .continueReading: return homeText("Continue Reading")
        case .latest: return homeText("Recently Added")
        case .bookshelf: return homeText("All Books")
        case .readBefore: return homeText("Finished")
        case .pdfs: return homeText("PDFs")
        case .collection(let name): return name
        case .subscriptionArticles: return homeText("Latest Articles")
        case .hebrewBooks:
            let query = parameters[Self.hebrewBooksQueryKey] ?? ""
            return query.isEmpty ? "HebrewBooks" : query
        case .lists: return layoutTitle ?? homeText("Lists")
        default: return ""
        }
    }

    func editorTitle() -> String {
        displayTitle.isEmpty ? homeText("Catalog") : displayTitle
    }

    /// The line under the name: the one the reader wrote, else what the books are, for the few
    /// bindings whose name does not say it. Nil draws none.
    var displaySubtitle: String? {
        if !subtitle.isEmpty { return subtitle }
        return binding == .readBefore ? homeText("Books you have read, to read again any time.") : nil
    }
}

extension HomeListCard {
    /// Its own name, else its list's.
    var name: String {
        if !title.isEmpty { return title }
        return HomeSection(layout: .row, binding: binding, parameters: parameters).editorTitle()
    }

    /// Its list's name, whatever the reader named the card; a feed has only the card's.
    var listName: String {
        binding.namesItsList ? HomeListCard(binding: binding, parameters: parameters).name : title
    }
}
