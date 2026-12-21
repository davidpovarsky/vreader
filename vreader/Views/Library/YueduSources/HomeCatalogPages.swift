// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Where the home meets the pages of HebrewBooks and of the saved OPDS catalogs. Everything the
// home asks of those pages is here. As upstream's home does, a card opens its book's own page,
// which reads or saves it.
import SwiftUI

extension OPDSEntry {
    /// The kind of file the entry opens as.
    var homeFileKind: String? { acquisitionLinks.compactMap(\.formatLabel).first }
}

extension HomeCardContent {
    /// The page of a catalog's book; nil for a book of the library.
    var catalogPage: HomeRoute? {
        switch cover {
        case .hebrewBooks(let book): .hebrewBook(book)
        case .opds(let book): .opdsBook(OPDSBookItem(entry: book.entry, baseURL: book.baseURL), catalogID: book.catalogID)
        case .shelf, .article, .placeholder: nil
        }
    }
}

/// A feed of a saved catalog.
struct HomeFeedPage: View {
    let route: HomeFeedRoute

    var body: some View {
        if let id = UUID(uuidString: route.catalogID), let url = URL(string: route.address),
           HomeCatalogStore.loadCatalogs().contains(where: { $0.id == id }) {
            OPDSFeedView(route: OPDSFeedRoute(catalogID: id, url: url, title: route.title))
        } else {
            ContentUnavailableView(HomeSourceError.catalogRemoved.localizedDescription, systemImage: "globe")
        }
    }
}

extension CatalogActionModel {
    /// Adds a card's book to the library without opening it.
    func save(_ card: HomeCardContent, importer: (any BookImporting)?, persistence: PersistenceActor?) {
        switch card.cover {
        case .hebrewBooks(let book):
            begin(.addToLibrary, book: book, importer: importer, persistence: persistence)
        case .opds(let book):
            let item = OPDSBookItem(entry: book.entry, baseURL: book.baseURL)
            begin(.addToLibrary, itemID: item.id, title: item.title, importer: importer, persistence: persistence) {
                guard let format = item.preferredFormat, format.isSupported else { throw HomeSaveError() }
                let catalog = HomeCatalogStore.loadCatalogs().first { $0.id == book.catalogID }
                return try await format.download(client: OPDSClient(), credentials: catalog.flatMap(HomeCatalogStore.credentials(for:)))()
            }
        case .shelf, .article, .placeholder: break
        }
    }
}

private struct HomeSaveError: LocalizedError {
    var errorDescription: String? { String(localized: "This entry has no supported EPUB or PDF download.") }
}

/// The progress and the outcome of a book saved from its card's menu.
struct HomeCatalogSaving: ViewModifier {
    @ObservedObject var actions: CatalogActionModel

    func body(content: Content) -> some View {
        content
            .overlay {
                if let action = actions.action {
                    ProgressView(action.progressTitle)
                        .padding(DSSpacing.xl)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: DSRadius.lg))
                        .accessibilityIdentifier("home.saving")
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
