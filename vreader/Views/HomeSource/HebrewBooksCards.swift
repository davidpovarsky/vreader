// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375: PublicLibraryBooksView.swift and
// OPDSImportView.swift. The host supplies HebrewBooks records and their covers.
import SwiftUI

struct HebrewBooksBookCard: View {
    let book: HebrewBooksCatalogBook
    let isOpening: Bool

    var body: some View {
        SourcesBookCard(title: book.title, author: book.author, isOpening: isOpening) {
            HebrewBooksGeneratedCover(book: book, cornerRadius: DSRadius.sm)
        }
    }
}

struct HebrewBooksBookRow: View {
    let book: HebrewBooksCatalogBook
    let isOpening: Bool

    var body: some View {
        SourcesBookRow(
            title: book.title,
            author: book.author,
            details: [book.metadataLine, "PDF"].compactMap { $0 },
            isOpening: isOpening
        ) {
            HebrewBooksGeneratedCover(book: book, cornerRadius: DSRadius.sm)
        }
        .padding(.vertical, DSSpacing.sm)
    }
}

struct HebrewBooksGeneratedCover: View {
    let book: HebrewBooksCatalogBook
    let cornerRadius: CGFloat

    var body: some View {
        BookCoverArtView(
            image: nil, fingerprintKey: book.stableCoverKey,
            title: book.title, author: book.author, cornerRadius: cornerRadius,
            previewSource: .hebrewBooks(bookID: book.id)
        )
    }
}
