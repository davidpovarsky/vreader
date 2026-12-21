// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Where the home meets the pages of HebrewBooks and of the saved OPDS catalogs. Everything the
// home asks of those pages is here.
import SwiftUI

extension OPDSEntry {
    /// The kind of file the entry opens as.
    @MainActor var homeFileKind: String? { HomeCatalogBrowserView.preferredAcquisitionLink(for: self)?.formatLabel }
}

/// A feed of a saved catalog.
struct HomeFeedPage: View {
    let route: HomeFeedRoute
    let openCatalogBook: (LibraryBookItem, Bool) -> Void

    var body: some View {
        if let catalog = HomeCatalogStore.loadCatalogs().first(where: { $0.id.uuidString == route.catalogID }),
           let url = URL(string: route.address) {
            HomeCatalogBrowserView(catalogURL: url, catalogName: route.title, credentials: HomeCatalogStore.credentials(for: catalog),
                                   viewMode: .grid, searchQuery: "", onOpenReader: openCatalogBook)
                .navigationTitle(route.title)
                .toolbarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView(HomeSourceError.catalogRemoved.localizedDescription, systemImage: "globe")
        }
    }
}

/// HebrewBooks' own browser under the section's name, narrowed as the section is.
struct HomeHebrewBooksPage: View {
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
            // A feed is untrusted: a link to a local file is no download.
            guard let url = link.resolvedHref(against: book.baseURL), ["http", "https"].contains(url.scheme?.lowercased()) else {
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
