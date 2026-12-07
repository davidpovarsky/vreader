// Readr library jackets and captions for the existing HebrewBooks catalog.
import SwiftUI

// MARK: - Exact Library-card presentation

struct HebrewBooksBookCard: View {
    let book: HebrewBooksCatalogBook
    let isOpening: Bool

    var body: some View {
        VStack(
            alignment: .leading,
            spacing: LibraryCardTokens.cardStackSpacing
        ) {
            HebrewBooksGeneratedCover(
                book: book,
                cornerRadius: LibraryCardTokens.cardCoverCornerRadius
            )
            .overlay {
                if isOpening {
                    ZStack {
                        Color.black.opacity(0.16)
                        ProgressView()
                            .tint(.white)
                    }
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: LibraryCardTokens.cardCoverCornerRadius
                        )
                    )
                }
            }

            ReadrBookCaption(title: book.title, author: book.author)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HebrewBooksBookRow: View {
    let book: HebrewBooksCatalogBook
    let isOpening: Bool

    var body: some View {
        HStack(spacing: LibraryCardTokens.rowContentSpacing) {
            HebrewBooksGeneratedCover(
                book: book,
                cornerRadius: LibraryCardTokens.rowCoverCornerRadius
            )
            .frame(
                width: LibraryCardTokens.rowCoverWidth,
                height: LibraryCardTokens.rowCoverHeight
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(book.title)
                    .readrLibraryTitle(LibraryCardTokens.rowTitleFontSize)
                    .fontWeight(.semibold)
                    .foregroundStyle(LibraryCardTokens.ink)
                    .lineLimit(1)

                if let author = book.author {
                    Text(author)
                        .font(
                            .system(
                                size: LibraryCardTokens.rowAuthorFontSize
                            )
                        )
                        .foregroundStyle(LibraryCardTokens.subText)
                        .lineLimit(1)
                }

                HStack(spacing: 6) {
                    Text("PDF")
                        .font(
                            .system(
                                size: LibraryCardTokens.rowChipFontSize,
                                weight: .semibold
                            )
                        )
                        .tracking(0.5)
                        .foregroundStyle(LibraryCardTokens.subText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(LibraryCardTokens.chipBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 4))

                    if let detail = book.metadataLine {
                        Text(detail)
                            .font(
                                .system(
                                    size: LibraryCardTokens.rowAuthorFontSize
                                )
                            )
                            .foregroundStyle(LibraryCardTokens.subText)
                            .lineLimit(1)
                    }
                }
                .padding(.top, 3)
            }

            Spacer(minLength: 0)

            if isOpening {
                ProgressView()
                    .tint(LibraryCardTokens.accent)
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(LibraryCardTokens.subText)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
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

