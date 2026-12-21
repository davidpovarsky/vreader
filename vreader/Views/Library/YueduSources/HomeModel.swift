// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Services/Works/HomeModel.swift and
// HomeSectionGroup.swift, over the host's own services: the library as the page holds it, the
// shared article store, HebrewBooks' catalog and the saved OPDS catalogs. Nothing is fetched
// until a section that shows it comes into view.
import NookKit
import SwiftUI

@MainActor
final class HomeModel: ObservableObject {
    /// The most books a section draws; its "see all" has the rest.
    static let limit = 20

    private struct Key: Hashable {
        let binding: HomeSectionBinding
        let parameters: [String: String]
    }
    private struct Remote {
        var state = HomeRowState.idle
        var content = HomeRowContent()
    }

    @Published private var remote: [Key: Remote] = [:]
    @Published private var articlesReady = false

    private func isRemote(_ binding: HomeSectionBinding) -> Bool {
        switch binding {
        case .hebrewBooks, .opdsFeed: true
        default: false
        }
    }

    // MARK: What a section shows

    /// - Parameter keepsEveryCard: the section's form shows a list with nothing in it too, to be picked.
    func group(_ section: HomeSection, library: HomeLibrary, keepsEveryCard: Bool = false) -> HomeSectionGroup {
        guard section.drawsLists else {
            let (state, content) = content(of: section.binding, parameters: section.parameters, library: library)
            return HomeSectionGroup(section: section, state: state, content: content)
        }
        var states: [HomeRowState] = []
        var result = HomeRowContent()
        func add(_ summary: CollectionSummary, _ content: HomeRowContent) {
            result.collections.append(summary)
            result.lists[summary.id] = content
        }
        for (index, card) in section.listCards.enumerated() {
            let photoID = HomeListCardPhotoID(section: section.id, binding: card.binding, parameters: card.parameters)
            // All Books gives its collections, a card each, as upstream's shelf gives its groups.
            if card.binding == .bookshelf, !library.collections.isEmpty {
                states.append(.loaded)
                for collection in library.collections {
                    let binding = HomeSectionBinding.collection(name: collection.name)
                    let books = library.books(for: binding) ?? []
                    guard keepsEveryCard || !books.isEmpty else { continue }
                    let content = HomeRowContent(cards: books.prefix(Self.limit).map(HomeCardContent.init(book:)))
                    let id = result.lists[collection.name] == nil ? collection.name : "\(collection.name)#\(index)"
                    add(CollectionSummary(id: id, title: collection.name, cards: content.cards, bookCount: books.count,
                                          sourceName: homeText("Library"), opening: binding, cardIndex: index, photoID: photoID), content)
                }
                continue
            }
            let (state, content) = content(of: card.binding, parameters: card.parameters, library: library)
            states.append(state)
            guard keepsEveryCard || (state == .loaded && !content.isEmpty) else { continue }
            let id = result.lists[card.binding.cardID] == nil ? card.binding.cardID : "\(card.binding.cardID)#\(index)"
            let owner = card.binding.sourceName
            let count = library.books(for: card.binding)?.count
            add(CollectionSummary(id: id, title: card.name, cards: content.cards, articles: content.articles, bookCount: count,
                                  sourceName: owner, blurb: count == nil ? owner : nil, opening: card.binding,
                                  parameters: card.parameters, cardIndex: index, photoID: photoID), content)
        }
        // The section shows once every card has loaded, and fails only when every card did.
        let isLoading = states.contains { $0 == .idle || $0 == .loading }
        let failures = states.compactMap { if case .failed(let message) = $0 { message } else { nil } }
        let state: HomeRowState = if keepsEveryCard { .loaded }
            else if isLoading { .loading }
            else if !states.isEmpty, failures.count == states.count { .failed(failures[0]) }
            else { .loaded }
        return HomeSectionGroup(section: section, state: state, content: result)
    }

    private func content(of binding: HomeSectionBinding, parameters: [String: String],
                         library: HomeLibrary) -> (HomeRowState, HomeRowContent) {
        if let books = library.books(for: binding) {
            return (.loaded, HomeRowContent(cards: books.prefix(Self.limit).map(HomeCardContent.init(book:))))
        }
        if binding == .subscriptionArticles {
            return articlesReady ? (.loaded, HomeRowContent(articles: SubscriptionArticle.newest(Self.limit))) : (.idle, HomeRowContent())
        }
        guard isRemote(binding) else { return (.loaded, HomeRowContent()) }
        let row = remote[Key(binding: binding, parameters: parameters)] ?? Remote()
        return (row.state, row.content)
    }

    private func sources(of section: HomeSection) -> [(HomeSectionBinding, [String: String])] {
        section.drawsLists ? section.listCards.map { ($0.binding, $0.parameters) } : [(section.binding, section.parameters)]
    }

    // MARK: Loading

    /// The section came into view: what has not loaded yet does.
    func load(_ section: HomeSection) async {
        await fetch(sources(of: section)) { $0 == .idle }
    }

    /// Try again: every list of the section that failed.
    func retry(_ section: HomeSection) async {
        await fetch(sources(of: section)) { if case .failed = $0 { true } else { false } }
    }

    /// Pull to refresh, and the menu's Refresh: what the page has shown, read again. What it shows
    /// stays until the new books are here.
    func reload(_ sections: [HomeSection]) async {
        let sources = sections.filter(\.isEnabled).flatMap(sources(of:))
        // Only a home that shows articles asks the feeds for new ones.
        async let feeds: Void = sources.contains { $0.0 == .subscriptionArticles } ? ReaderStore.shared.refreshAllAndWait() : ()
        let shown = Set(remote.keys)
        await fetch(sources.filter { shown.contains(Key(binding: $0.0, parameters: $0.1)) }) { $0 != .loading }
        await feeds
    }

    private func fetch(_ sources: [(HomeSectionBinding, [String: String])], when isWanted: (HomeRowState) -> Bool) async {
        if !articlesReady, sources.contains(where: { $0.0 == .subscriptionArticles }) {
            await ReaderStore.shared.bootstrap()
            await ReaderStore.shared.configureLocalStorageIfNeeded()
            articlesReady = true
        }
        let keys = Set(sources.filter { isRemote($0.0) }.map { Key(binding: $0.0, parameters: $0.1) })
            .filter { isWanted(remote[$0]?.state ?? .idle) }
        for key in keys where remote[key]?.content.isEmpty ?? true { remote[key] = Remote(state: .loading) }
        await withTaskGroup(of: Void.self) { group in
            for key in keys {
                group.addTask { await self.fetch(key) }
            }
        }
    }

    private func fetch(_ key: Key) async {
        do {
            remote[key] = Remote(state: .loaded, content: try await Self.read(key))
        } catch {
            if Task.isCancelled || error is CancellationError {
                // Scrolled away before it came: asked for again when it is back in view.
                if remote[key]?.state == .loading { remote[key] = Remote() }
            } else if remote[key]?.content.isEmpty ?? true {
                remote[key] = Remote(state: .failed(error.localizedDescription))
            }
        }
    }

    private static func read(_ key: Key) async throws -> HomeRowContent {
        switch key.binding {
        case .hebrewBooks:
            let service = HebrewBooksCatalogService.shared
            try await service.installCatalogIfMissing()
            let books = try await service.books(matching: key.parameters[HomeSection.hebrewBooksQueryKey] ?? "", limit: limit, offset: 0)
            return HomeRowContent(cards: books.map(HomeCardContent.init(hebrewBook:)))
        case .opdsFeed(let connectionID, let address):
            guard let catalog = HomeCatalogStore.loadCatalogs().first(where: { $0.id.uuidString == connectionID }),
                  let url = URL(string: address) else { throw HomeSourceError.catalogRemoved }
            return content(of: try await OPDSClient().fetchFeed(url: url, credentials: HomeCatalogStore.credentials(for: catalog)),
                           catalogID: catalog.id)
        default:
            return HomeRowContent()
        }
    }

    /// Books, and the feeds beside them as chips.
    static func content(of feed: OPDSFeed, catalogID: UUID) -> HomeRowContent {
        var content = HomeRowContent()
        for entry in feed.entries {
            if !entry.acquisitionLinks.isEmpty {
                guard content.cards.count < limit else { continue }
                content.cards.append(HomeCardContent(opdsBook: HomeOPDSBook(catalogID: catalogID, entry: entry, baseURL: feed.baseURL)))
            } else if content.locations.count < limit, let url = entry.navigationURL(against: feed.baseURL) {
                content.locations.append(CollectionLocation(id: url.absoluteString, title: entry.title))
            }
        }
        return content
    }
}

enum HomeSourceError: LocalizedError {
    case catalogRemoved

    var errorDescription: String? { homeText("This catalog is no longer saved.") }
}
