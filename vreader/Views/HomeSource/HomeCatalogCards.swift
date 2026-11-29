// Readr library jackets and captions for the existing OPDS source browser.
import SwiftUI

// MARK: - Catalog presentation components

struct CatalogBookCard: View {
    let entry: OPDSEntry
    let baseURL: URL?
    let isOpening: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: LibraryCardTokens.cardStackSpacing) {
            CatalogRemoteCover(
                entry: entry,
                baseURL: baseURL,
                cornerRadius: LibraryCardTokens.cardCoverCornerRadius
            )
            .overlay {
                if isOpening {
                    ZStack {
                        Color.black.opacity(0.16)
                        ProgressView()
                            .tint(.white)
                    }
                    .clipShape(RoundedRectangle(
                        cornerRadius: LibraryCardTokens.cardCoverCornerRadius
                    ))
                }
            }

            ReadrBookCaption(title: entry.title, author: entry.author)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CatalogBookRow: View {
    let entry: OPDSEntry
    let baseURL: URL?
    let isOpening: Bool

    var body: some View {
        HStack(spacing: LibraryCardTokens.rowContentSpacing) {
            CatalogRemoteCover(
                entry: entry,
                baseURL: baseURL,
                cornerRadius: LibraryCardTokens.rowCoverCornerRadius
            )
            .frame(
                width: LibraryCardTokens.rowCoverWidth,
                height: LibraryCardTokens.rowCoverHeight
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .readrLibraryTitle(LibraryCardTokens.rowTitleFontSize)
                    .fontWeight(.semibold)
                    .foregroundStyle(LibraryCardTokens.ink)
                    .lineLimit(1)

                if let author = entry.author {
                    Text(author)
                        .font(.system(size: LibraryCardTokens.rowAuthorFontSize))
                        .foregroundStyle(LibraryCardTokens.subText)
                        .lineLimit(1)
                }

                if let link = HomeCatalogBrowserView.preferredAcquisitionLink(for: entry),
                   let format = link.formatLabel {
                    Text(format)
                        .font(.system(size: LibraryCardTokens.rowChipFontSize))
                        .fontWeight(.semibold)
                        .tracking(0.5)
                        .foregroundStyle(LibraryCardTokens.subText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(LibraryCardTokens.chipBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .padding(.top, 3)
                }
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

struct CatalogRemoteCover: View {
    let entry: OPDSEntry
    let baseURL: URL?
    let cornerRadius: CGFloat

    var body: some View {
        Color.clear
            .aspectRatio(LibraryCardTokens.coverAspectRatio, contentMode: .fit)
            .overlay(alignment: .bottomLeading) {
                if let coverURL = entry.coverURL(against: baseURL) {
                    AsyncImage(url: coverURL) { phase in
                        if case .success(let image) = phase {
                            image.resizable().scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                                .shadow(color: .black.opacity(0.16), radius: 10, y: 6)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        } else {
                            placeholder
                        }
                    }
                } else {
                    placeholder
                }
            }
    }

    private var placeholder: some View {
        ReadrCoverPlaceholder(title: entry.title, author: entry.author)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(.black.opacity(0.08), lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(0.16), radius: 10, y: 6)
    }
}

