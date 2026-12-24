// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Features/Explore/ExploreDestinations.swift
// (ExplorePlace) and Modules/Features/Explore/Home/HomeListPage.swift, for the host's sources.
import NookReaderUI
import SwiftUI

/// What the home pushes on the window's stack.
enum HomeRoute: Hashable {
    /// A section's form.
    case section(UUID)
    case configurations
    /// A configuration's photo and name.
    case configuration(HomeConfigurationID)
    /// All of a section of the library.
    case list(HomeListRoute)
    case feed(HomeFeedRoute)
    case hebrewBooks(query: String, title: String)
    /// A catalog's book, on the page the catalog itself opens it on.
    case hebrewBook(HebrewBooksCatalogBook)
    case opdsBook(OPDSBookItem, catalogID: UUID)
    case article(String)
}

struct HomeListRoute: Hashable {
    let title: String
    let binding: HomeSectionBinding
}

struct HomeFeedRoute: Hashable {
    let catalogID: String
    let address: String
    let title: String
}

/// Where "see all" and a list's card lead.
enum HomePlace {
    case page(HomeRoute)
    /// The Articles page, which the window shows in its own place.
    case articles

    /// All of what `binding` shows the start of. Upstream has no such page for its shelf, which is
    /// another tab's; the host's library sections open theirs as a grid (`HomeListPage`), the page
    /// upstream opens a shelf group on.
    static func page(of binding: HomeSectionBinding, parameters: [String: String], title: String) -> HomePlace? {
        switch binding {
        case .continueReading, .readBefore, .bookshelf, .latest, .pdfs, .collection:
            .page(.list(HomeListRoute(title: title, binding: binding)))
        case .subscriptionArticles: .articles
        case .hebrewBooks: .page(.hebrewBooks(query: parameters[HomeSection.hebrewBooksQueryKey] ?? "", title: title))
        case .opdsFeed(let connectionID, let url): .page(.feed(HomeFeedRoute(catalogID: connectionID, address: url, title: title)))
        default: nil
        }
    }

    /// What a section's header opens. A section of lists has none, each card opening its own, except
    /// a chart of one ranking, whose header names that ranking.
    static func showAll(_ section: HomeSection) -> HomePlace? {
        if section.drawsLists {
            guard section.headerNamesItsList, let card = section.listCards.first, card.binding != .bookshelf else { return nil }
            return page(of: card.binding, parameters: card.parameters, title: section.editorTitle())
        }
        return page(of: section.binding, parameters: section.parameters, title: section.editorTitle())
    }
}

/// The page a route shows. As upstream, the forms and an article take the tab bar's place and
/// the lists keep it; a book's own page hides it itself.
struct HomeRoutePage: View {
    let route: HomeRoute
    let library: HomeLibrary
    let openLayouts: (HomeLayoutRoute) -> Void
    let editConfiguration: (HomeConfigurationID) -> Void
    let open: (HomeCardContent) -> Void
    let cardMenu: (HomeCardContent) -> AnyView

    var body: some View {
        switch route {
        case .section(let id):
            HomeSectionPage(sectionID: id, library: library, openLayouts: openLayouts).hidesRootTabBar()
        case .configurations:
            HomeConfigurationsPage(edit: editConfiguration).hidesRootTabBar()
        case .configuration(let id):
            HomeConfigurationForm(configurationID: id).hidesRootTabBar()
        case .list(let list):
            HomeListPage(route: list, library: library, open: open, cardMenu: cardMenu)
        case .feed(let feed):
            HomeFeedPage(route: feed)
        case .hebrewBooks(let query, let title):
            HomeHebrewBooksPage(query: query, title: title)
        case .hebrewBook(let book):
            HebrewBooksBookDetailView(book: book)
        case .opdsBook(let item, let catalogID):
            OPDSBookDetailView(item: item, catalogID: catalogID)
        case .article(let id):
            RSSArticlePage(articleID: id).hidesRootTabBar().keepsRootTabSidebarAway()
        }
    }
}

/// All the books of a section of the library, or of a card of one, as a grid. Live, where
/// upstream's is frozen: a book read or removed here is seen at once.
struct HomeListPage: View {
    let route: HomeListRoute
    let library: HomeLibrary
    let open: (HomeCardContent) -> Void
    let cardMenu: (HomeCardContent) -> AnyView

    var body: some View {
        let cards = (library.books(for: route.binding) ?? []).map(HomeCardContent.init(book:))
        ScrollView {
            // Not a `LazyVStack`: the grid draws its covers once it has measured its width. The
            // grid itself is lazy.
            VStack(spacing: DSSpacing.lg) {
                if cards.isEmpty {
                    ContentUnavailableView(homeText("There is nothing here"), systemImage: "books.vertical")
                } else {
                    HomeSectionCards(layout: HomeSectionLayout(style: .coverGrid), cards: cards,
                                     rowID: "home.list.\(route.title)", hasShowAll: false, open: { card, _ in open(card) },
                                     contextActions: cardMenu)
                }
            }
            .padding(.vertical, DSSpacing.lg)
        }
        .yueduSettingsSurface()
        .navigationTitle(route.title)
        .toolbarTitleDisplayMode(.inline)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("homeListPage")
    }
}
