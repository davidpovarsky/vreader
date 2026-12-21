// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Bookshelf/BookshelfCoverArtwork.swift (BookshelfCoverArtwork) and
// HomeView.swift (BookOverflowMenu, BookshelfOverflowLabel).
// Host changes: the cover comes from the host's stores, in the host's order: the reader's
// own cover, the file's, then the generated one.
import SwiftUI

/// What a card shows. Always something: the book's own cover, one generated from its title,
/// or, for the moment a file's cover takes to read, a neutral placeholder. Fills the frame
/// the caller gives it.
struct BookshelfCoverArtwork: View {
    let book: LibraryBookItem
    /// Bumped when a custom cover changes, to read it again.
    var coverVersion: Int = 0

    @State private var preview: UIImage?
    @State private var resolvedKey: String?

    private var customCover: UIImage? {
        _ = coverVersion
        return CustomCoverStore.loadCover(for: book.fingerprintKey)
    }

    private var requestKey: String {
        [book.fingerprintKey, book.fileState.rawValue, String(coverVersion)].joined(separator: "|")
    }

    var body: some View {
        let image = customCover ?? preview
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .reportsCoverImage(image)
            } else if resolvedKey == nil, book.isReadable {
                // Only while a file is being read. A neutral slot, not the generated cover:
                // that would read as this book's cover and then change.
                Rectangle()
                    .fill(DSColor.neutralControlFill)
            } else {
                GeneratedBookCover(title: book.title, author: book.author)
            }
        }
        .task(id: requestKey) {
            let key = requestKey
            guard resolvedKey != key else { return }
            guard book.isReadable, !CustomCoverStore.hasCover(for: book.fingerprintKey) else {
                preview = nil
                resolvedKey = key
                return
            }
            let data = await BookCoverPreviewStore.shared.preview(
                for: book.fingerprintKey, source: .local(format: book.format))
            guard !Task.isCancelled else { return }
            preview = data.flatMap { UIImage(data: $0) }
            resolvedKey = key
        }
        .accessibilityHidden(true)
    }
}

/// The ••• of a book's menu and of a collection's.
struct BookshelfOverflowLabel: View {
    let iconSize: CGFloat
    let controlSize: CGFloat

    var body: some View {
        Image(systemName: "ellipsis")
            .font(DSFont.fixed(size: iconSize, weight: .semibold))
            .foregroundStyle(DSColor.textSecondary)
            .frame(width: controlSize, height: controlSize)
            .contentShape(Rectangle())
    }
}

/// A book's •••. The shelf supplies the actions, the same ones a long press offers.
struct BookOverflowMenu: View {
    let iconSize: CGFloat
    var controlSize: CGFloat = 44
    let menu: () -> AnyView

    var body: some View {
        Menu {
            menu()
        } label: {
            BookshelfOverflowLabel(iconSize: iconSize, controlSize: controlSize)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(shelfLocalized("More"))
    }
}
