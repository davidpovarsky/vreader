// Purpose: Temporary catalog-reader lifecycle.
//
// The existing reader expects a normal persisted LibraryBookItem. Rather than
// duplicate every PDF/EPUB reader engine, catalog opens reuse the exact upstream
// importer + reader and mark a newly imported book as transient. If the user
// leaves the reader without choosing "Save to Library", this layer removes the
// database record and sandbox file. Existing library duplicates are never
// transient and are therefore never deleted.
//
// CatalogTransientStore keeps the registry that makes this crash-safe.

import Foundation
import SwiftUI

extension Notification.Name {
    static let catalogBookSavedToLibrary =
        Notification.Name("vreader.catalog.savedToLibrary")
}

struct CatalogTransientReaderView: View {
    let book: LibraryBookItem
    let isTransient: Bool

    @Environment(\.persistenceActor) private var persistenceActor

    @State private var keepBook: Bool
    @State private var cleanupStarted = false

    init(book: LibraryBookItem, isTransient: Bool) {
        self.book = book
        self.isTransient = isTransient
        _keepBook = State(initialValue: !isTransient)
    }

    var body: some View {
        ReaderContainerView(book: book)
            .onReceive(NotificationCenter.default.publisher(
                for: .catalogBookSavedToLibrary
            )) { notification in
                guard let key = notification.userInfo?["fingerprintKey"] as? String,
                      key == book.fingerprintKey else { return }
                keepBook = true
            }
            .onDisappear {
                // Without its mark the book was saved elsewhere meanwhile, as by importing its file.
                guard isTransient, !keepBook, !cleanupStarted,
                      CatalogTransientStore.isMarked(book.fingerprintKey) else { return }
                cleanupStarted = true

                Task {
                    await CatalogTransientStore.removeTransientBook(
                        book,
                        using: persistenceActor
                    )
                }
            }
    }
}
