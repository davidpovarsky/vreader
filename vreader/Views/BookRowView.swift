// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Bookshelf/HomeView.swift (BookRow, BookSyncIndicator).
// Host changes: the book is the host's record. Where upstream has the latest chapter and the
// update pill, which the host has no data for, a book whose file is not on the device shows
// its transfer state (feature #47).
import SwiftUI

struct BookRowView: View {
    let book: LibraryBookItem
    /// Bumped by parent when custom cover changes, to force reload.
    var coverVersion: Int = 0
    var isEditing: Bool = false
    var onTap: () -> Void = {}
    var menu: () -> AnyView = { AnyView(EmptyView()) }

    /// A row's cover. A collection's folder in the list takes the same frame.
    static let coverSize = CGSize(width: 45, height: 65)

    var body: some View {
        if isEditing {
            // Let List retain its native multi-selection accessibility actions.
            content
                .accessibilityIdentifier("bookRow_\(book.fingerprintKey)")
        } else {
            content
                .contextMenu { menu() }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityLabel)
                .accessibilityHint(accessibilityHint)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onTap() }
                .accessibilityActions { menu() }
                .accessibilityIdentifier("bookRow_\(book.fingerprintKey)")
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                // In edit mode the row is plain content so the List's native selection circle
                // handles taps; otherwise it's a button that opens the book.
                if isEditing {
                    rowContent
                } else {
                    Button(action: onTap) { rowContent }
                        .buttonStyle(.plain)

                    VStack {
                        Spacer(minLength: 0)
                        HStack(spacing: 12) {
                            if book.fileState == .downloading {
                                BookSyncIndicator()
                            }
                            BookOverflowMenu(iconSize: 16, menu: menu)
                        }
                    }
                }
            }
            .padding(.vertical, 10)

            Rectangle()
                .fill(DSColor.separator)
                .frame(height: 0.5)
        }
    }

    private var rowContent: some View {
        HStack(alignment: .top, spacing: 12) {
            bookCover

            VStack(alignment: .leading, spacing: 5) {
                Text(book.title)
                    .font(DSFont.bookshelfRowTitle)
                    .lineLimit(2)
                    .foregroundStyle(DSColor.textPrimary)

                if let author = book.author, !author.isEmpty {
                    Text(author)
                        .font(DSFont.footnote)
                        .foregroundStyle(DSColor.textSecondary)
                        .lineLimit(1)
                }

                HStack(spacing: 6) {
                    if let symbol = fileStateBadgeSymbol {
                        fileStateBadge(symbol)
                    }
                    progressBadge
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.top, 2)

            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    private var bookCover: some View {
        BookshelfCoverArtwork(book: book, coverVersion: coverVersion)
            .frame(width: Self.coverSize.width, height: Self.coverSize.height)
            .clipShape(RoundedRectangle(cornerRadius: ShelfLayout.coverCornerRadius))
            .shadow(color: .black.opacity(0.08), radius: 15, x: 0, y: 10)
            .overlay(alignment: .bottomTrailing) {
                if let symbol = ShelfMediaCoverBadge.symbol(for: book) {
                    ShelfMediaCoverBadge(systemImage: symbol, glyphSize: 7)
                }
            }
    }

    /// New until it is first opened, Finished at the end, and the share read between.
    @ViewBuilder
    private var progressBadge: some View {
        if let text = progressMetadataText {
            Text(text)
                .font(DSFont.caption)
                .foregroundStyle(DSColor.textSecondary)
        } else if book.lastOpenedAt == nil, book.lastReadAt == nil {
            Text(shelfLocalized("New"))
                .font(DSFont.fixed(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(ShelfColor.newBadge)
                .clipShape(Capsule())
        } else {
            Text("0%")
                .font(DSFont.caption)
                .foregroundStyle(DSColor.textSecondary)
        }
    }

    private var progressMetadataText: String? {
        switch book.readingProgressState {
        case .notStarted: nil
        case .finished: String(localized: "Finished")
        case .inProgress(let fraction): "\(Int(fraction * 100))%"
        }
    }

    // MARK: - File state (feature #47)

    private func fileStateBadge(_ symbol: String) -> some View {
        Label(fileStateBadgeText, systemImage: symbol)
            .font(DSFont.fixed(size: 11, weight: .bold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(DSColor.textSecondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(DSColor.neutralControlFill)
            .clipShape(Capsule())
    }

    private var fileStateBadgeText: String {
        switch book.fileState {
        case .local: book.formatBadge
        case .remoteOnly: String(localized: "Remote")
        case .downloading: String(localized: "Downloading")
        case .failed: String(localized: "Retry")
        case .missingRemote: String(localized: "Missing")
        }
    }

    /// Nil for a book on the device, which shows no badge.
    private var fileStateBadgeSymbol: String? {
        switch book.fileState {
        case .local: nil
        case .remoteOnly: "cloud"
        case .downloading: "arrow.down.circle"
        case .failed: "exclamationmark.icloud"
        case .missingRemote: "xmark.icloud"
        }
    }

    // MARK: - Accessibility and its testing surface

    var accessibilityLabelForTesting: String { accessibilityLabel }
    var accessibilityHintForTesting: String { accessibilityHint }
    var fileStateBadgeTextForTesting: String { fileStateBadgeText }
    var fileStateBadgeSymbolForTesting: String? { fileStateBadgeSymbol }
    var progressMetadataTextForTesting: String? { progressMetadataText }
    var progressStateForTesting: LibraryBookItem.ReadingProgressState { book.readingProgressState }

    private var accessibilityHint: String { String(localized: "Double tap to open") }

    private var accessibilityLabel: String {
        AccessibilityFormatters.accessibleBookDescription(
            title: book.title,
            author: book.author,
            format: book.format,
            readingTimeSeconds: book.totalReadingSeconds
        )
    }
}

extension BookRowView: @MainActor Equatable {
    static func == (lhs: BookRowView, rhs: BookRowView) -> Bool {
        lhs.book == rhs.book
            && lhs.coverVersion == rhs.coverVersion
            && lhs.isEditing == rhs.isEditing
    }
}

/// Shown on a row only while the book's file is downloading. The library's record holds no
/// share, so it is upstream's indeterminate form.
private struct BookSyncIndicator: View {
    var body: some View {
        ProgressView()
            .scaleEffect(0.7)
            .frame(width: 26, height: 26)
            .accessibilityLabel(String(localized: "Downloading"))
    }
}
