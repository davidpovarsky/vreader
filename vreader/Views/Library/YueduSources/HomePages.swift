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
    /// All of a section of the library.
    case list(HomeListRoute)
    case feed(HomeFeedRoute)
    case hebrewBooks(query: String, title: String)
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

/// The page a route shows.
struct HomeRoutePage: View {
    let route: HomeRoute
    let library: HomeLibrary
    let open: (HomeCardContent) -> Void
    let openCatalogBook: (LibraryBookItem, Bool) -> Void
    let cardMenu: (HomeCardContent) -> AnyView

    var body: some View {
        switch route {
        case .section(let id):
            HomeSectionPage(sectionID: id, library: library)
        case .configurations:
            HomeConfigurationsPage()
        case .list(let list):
            HomeListPage(route: list, library: library, open: open, cardMenu: cardMenu)
        case .feed(let feed):
            if let catalog = HomeCatalogStore.loadCatalogs().first(where: { $0.id.uuidString == feed.catalogID }),
               let url = URL(string: feed.address) {
                HomeCatalogBrowserView(catalogURL: url, catalogName: feed.title, credentials: HomeCatalogStore.credentials(for: catalog),
                                       viewMode: .grid, searchQuery: "", onOpenReader: openCatalogBook)
                    .navigationTitle(feed.title)
                    .toolbarTitleDisplayMode(.inline)
            } else {
                ContentUnavailableView(HomeSourceError.catalogRemoved.localizedDescription, systemImage: "globe")
            }
        case .hebrewBooks(let query, let title):
            HomeHebrewBooksPage(query: query, title: title, openCatalogBook: openCatalogBook)
        case .article(let id):
            RSSArticlePage(articleID: id)
        }
    }
}

/// HebrewBooks' own browser under the section's name, narrowed as the section is.
private struct HomeHebrewBooksPage: View {
    @State var query: String
    let title: String
    let openCatalogBook: (LibraryBookItem, Bool) -> Void

    var body: some View {
        HebrewBooksBrowserView(viewMode: .grid, searchQuery: query, onOpenReader: openCatalogBook)
            .searchable(text: $query)
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)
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

// MARK: - Opening a catalog's book

/// Brings a card of HebrewBooks or of an OPDS feed into the library: to be read at once, kept only
/// if the reader saves it, or saved without opening. The same steps the two catalogs' own pages
/// take (`HebrewBooksBrowserView`, `HomeCatalogBrowserView`), through the same services.
@MainActor
final class HomeCatalogOpener: ObservableObject {
    @Published private(set) var openingTitle: String?
    @Published var errorMessage: String?

    /// - Parameter open: nil saves the book without opening it.
    func acquire(_ card: HomeCardContent, importer: (any BookImporting)?, persistence: PersistenceActor?,
                 open: ((LibraryBookItem, Bool) -> Void)?) async {
        guard openingTitle == nil else { return }
        guard let importer, let persistence else {
            errorMessage = String(localized: "The book importer is unavailable.")
            return
        }
        openingTitle = card.title
        defer { openingTitle = nil }
        do {
            let file = try await download(card)
            defer { try? FileManager.default.removeItem(at: file) }
            let result = try await importer.importFile(at: file, source: .localCopy, titleOverride: card.title)
            guard let book = try await persistence.fetchAllLibraryBooks().first(where: { $0.fingerprintKey == result.fingerprintKey }) else {
                throw HomeOpenError(text: String(localized: "The book downloaded successfully but could not be opened."))
            }
            if let open {
                let isTransient = !result.isDuplicate
                if isTransient { CatalogTransientStore.mark(book.fingerprintKey) }
                open(book, isTransient)
            } else {
                CatalogTransientStore.unmark(book.fingerprintKey)
                NotificationCenter.default.post(name: .bookDidImport, object: nil, userInfo: ["fingerprintKey": book.fingerprintKey])
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func download(_ card: HomeCardContent) async throws -> URL {
        switch card.cover {
        case .hebrewBooks(let book):
            return try await HebrewBooksCatalogService.shared.downloadPDF(bookID: book.id)
        case .opds(let book):
            guard let link = HomeCatalogBrowserView.preferredAcquisitionLink(for: book.entry) else {
                throw HomeOpenError(text: String(localized: "This entry has no supported EPUB or PDF download."))
            }
            guard let url = link.resolvedHref(against: book.baseURL) else {
                throw HomeOpenError(text: String(localized: "The catalog returned an invalid download URL."))
            }
            guard let catalog = HomeCatalogStore.loadCatalogs().first(where: { $0.id == book.catalogID }) else {
                throw HomeSourceError.catalogRemoved
            }
            let file = try await OPDSClient().downloadBook(url: url, credentials: HomeCatalogStore.credentials(for: catalog))
            // The importer reads the format from the name.
            let named = FileManager.default.temporaryDirectory.appendingPathComponent("vreader-catalog-\(UUID().uuidString)")
                .appendingPathExtension(HomeCatalogBrowserView.fileExtension(for: link))
            try FileManager.default.moveItem(at: file, to: named)
            return named
        case .shelf, .article, .placeholder:
            throw HomeOpenError(text: String(localized: "The book downloaded successfully but could not be opened."))
        }
    }
}

private struct HomeOpenError: LocalizedError {
    let text: String
    var errorDescription: String? { text }
}

/// The download's progress and failure. No upstream counterpart: its cards open a page of the
/// work, where the host's open the book.
struct HomeCatalogOpening: ViewModifier {
    @ObservedObject var opener: HomeCatalogOpener

    func body(content: Content) -> some View {
        content
            .overlay {
                if let title = opener.openingTitle {
                    ProgressView(title)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .padding(DSSpacing.xl)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: DSRadius.lg))
                        .padding(DSSpacing.xl)
                        .accessibilityIdentifier("home.opening")
                }
            }
            .alert("Error", isPresented: Binding(get: { opener.errorMessage != nil }, set: { if !$0 { opener.errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(opener.errorMessage ?? "")
            }
    }
}
