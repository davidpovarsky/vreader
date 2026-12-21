// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375: PublicLibraryBooksView.swift and
// OPDSImportView.swift. The host supplies OPDS entries and the shared book jacket.
import SwiftUI

// MARK: - Catalog presentation components

struct CatalogBookCard: View {
    let entry: OPDSEntry
    let baseURL: URL?
    let isOpening: Bool

    var body: some View {
        SourcesBookCard(title: entry.title, author: entry.author, isOpening: isOpening) {
            CatalogRemoteCover(entry: entry, baseURL: baseURL, cornerRadius: DSRadius.sm)
        }
    }
}

struct CatalogBookRow: View {
    let entry: OPDSEntry
    let baseURL: URL?
    let isOpening: Bool

    var body: some View {
        SourcesBookRow(
            title: entry.title,
            author: entry.author,
            details: [HomeCatalogBrowserView.preferredAcquisitionLink(for: entry)?.formatLabel].compactMap { $0 },
            isOpening: isOpening
        ) {
            CatalogRemoteCover(entry: entry, baseURL: baseURL, cornerRadius: DSRadius.sm)
        }
        .padding(.vertical, DSSpacing.sm)
    }
}

struct CatalogRemoteCover: View {
    let entry: OPDSEntry
    let baseURL: URL?
    let cornerRadius: CGFloat

    var body: some View {
        Color.clear
            .aspectRatio(DSLayout.discoverCoverAspectRatio, contentMode: .fit)
            .overlay(alignment: .bottomLeading) {
                if let coverURL = entry.coverURL(against: baseURL) {
                    AsyncImage(url: coverURL) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                                .shadow(color: SourcesLayout.detailCoverShadow, radius: 10, y: 6)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        case .empty:
                            // Upstream BookCoverImage's skeleton while the cover loads.
                            RoundedRectangle(cornerRadius: cornerRadius).fill(DSColor.neutralControlFill)
                        default:
                            placeholder
                        }
                    }
                } else {
                    placeholder
                }
            }
    }

    /// The jacket every library cover in the app falls back to.
    private var placeholder: some View {
        ReadrCoverPlaceholder(title: entry.title, author: entry.author)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .shadow(color: SourcesLayout.detailCoverShadow, radius: 10, y: 6)
    }
}
