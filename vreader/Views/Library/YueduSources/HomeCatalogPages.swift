// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Where the home meets the pages of HebrewBooks and of the saved OPDS catalogs. Everything the
// home asks of those pages is here. As upstream's home does, a card opens its book's own page;
// its long press reads or saves the book at once.
import SwiftUI

extension OPDSEntry {
    /// The kind of file the entry opens as.
    @MainActor var homeFileKind: String? { OPDSBookItem.preferredLink(of: self)?.formatLabel }
}

extension HomeCardContent {
    /// The page of a catalog's book; nil for a book of the library, which opens in the reader.
    var catalogPage: HomeRoute? {
        switch cover {
        case .hebrewBooks(let book): .hebrewBook(book)
        case .opds(let book):
            .opdsBook(OPDSBookItem(entry: book.entry, baseURL: book.baseURL), catalogID: book.catalogID)
        case .shelf, .article, .placeholder: nil
        }
    }
}

/// A feed of a saved catalog.
struct HomeFeedPage: View {
    let route: HomeFeedRoute

    var body: some View {
        if let catalog = HomeCatalogStore.loadCatalogs().first(where: { $0.id.uuidString == route.catalogID }),
           let url = URL(string: route.address) {
            OPDSFeedView(route: OPDSFeedRoute(catalogID: catalog.id, url: url, title: route.title))
        } else {
            ContentUnavailableView(HomeSourceError.catalogRemoved.localizedDescription, systemImage: "globe")
        }
    }
}

/// HebrewBooks' own page under the section's name, narrowed as the section is.
struct HomeHebrewBooksPage: View {
    let query: String
    let title: String

    var body: some View {
        HebrewBooksBrowserView(title: title, query: query)
    }
}

// MARK: - Acting on a catalog's book without its page

extension CatalogActionModel {
    /// Reads or saves a book of a saved catalog, in the format its page would start with.
    func begin(_ action: Action, item: OPDSBookItem, itemID: String, catalogID: UUID,
               importer: (any BookImporting)?, persistence: PersistenceActor?) {
        begin(action, itemID: itemID, title: item.title, importer: importer, persistence: persistence) {
            guard let format = item.preferredFormat, format.isSupported else { throw NoSupportedFile() }
            guard let catalog = HomeCatalogStore.loadCatalogs().first(where: { $0.id == catalogID }) else {
                throw HomeSourceError.catalogRemoved
            }
            return try await format.download(client: OPDSClient(), credentials: HomeCatalogStore.credentials(for: catalog))()
        }
    }

    /// Reads or saves the book of a home card.
    func begin(_ action: Action, card: HomeCardContent, importer: (any BookImporting)?, persistence: PersistenceActor?) {
        switch card.catalogPage {
        case .hebrewBook(let book): begin(action, book: book, importer: importer, persistence: persistence)
        case .opdsBook(let item, let catalogID):
            begin(action, item: item, itemID: card.id.item, catalogID: catalogID, importer: importer, persistence: persistence)
        default: break
        }
    }
}

private struct NoSupportedFile: LocalizedError {
    var errorDescription: String? { String(localized: "This entry has no supported EPUB or PDF download.") }
}

/// The progress and the failure of what a card's long press began.
struct HomeCatalogActionStatus: ViewModifier {
    @ObservedObject var actions: CatalogActionModel

    func body(content: Content) -> some View {
        content
            .overlay {
                if let action = actions.action {
                    ProgressView(action.progressTitle)
                        .multilineTextAlignment(.center)
                        .padding(DSSpacing.xl)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: DSRadius.lg))
                        .padding(DSSpacing.xl)
                        .accessibilityIdentifier("home.opening")
                }
            }
            .alert("Error", isPresented: Binding(get: { actions.failed && actions.message != nil },
                                                 set: { if !$0 { actions.clearMessage() } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(actions.message ?? "")
            }
    }
}
