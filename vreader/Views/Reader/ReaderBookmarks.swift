// Purpose: The reader's bookmark button, for every format.
//
// Key decisions:
// - One place, over the position each reader posts (`.readerPositionDidChange`). Each format's
//   view used to answer the button itself, always added, and some could not: the Readium EPUB
//   reader had no answer, so nothing was saved, and the Kindle reader saved no position.
// - A saved place is recognized with a little slack. A jump back to it can land some characters
//   off, and an exact comparison would show it unmarked and save it twice.
//
// @coordinates-with: ReaderContainerView.swift, ReaderContainerView+Sheets.swift,
//   ReaderTopChrome.swift, BookmarkPersisting.swift

import SwiftUI

enum ReaderBookmarks {
    /// Whether a bookmark marks the place in view.
    nonisolated static func marks(_ saved: Locator, _ current: Locator) -> Bool {
        guard saved.bookFingerprint == current.bookFingerprint else { return false }
        if let page = saved.page, let shown = current.page { return page == shown }
        if let cfi = saved.cfi, let shown = current.cfi { return cfi == shown }
        guard saved.href == current.href else { return false }
        if let offset = saved.charOffsetUTF16, let shown = current.charOffsetUTF16 {
            return abs(offset - shown) <= 60 // Less than any page, about a line or two.
        }
        if saved.href != nil, let progression = saved.progression, let shown = current.progression {
            return abs(progression - shown) < 0.0005 // Less than a page in a 1,000 page chapter.
        }
        return false
    }

    /// Takes the bookmarks off the place in view, or adds one where there is none.
    @MainActor
    static func toggle(
        at current: Locator, bookKey: String, store: any BookmarkPersisting,
        haptic: (any HapticFeedbackProviding)? = HapticFeedbackProvider()
    ) async {
        do {
            let here = try await store.fetchBookmarks(forBookWithKey: bookKey)
                .filter { marks($0.locator, current) }
            if here.isEmpty {
                _ = try await store.addBookmark(locator: current, title: nil, toBookWithKey: bookKey)
            } else {
                for bookmark in here { try await store.removeBookmark(bookmarkId: bookmark.bookmarkId) }
            }
            haptic?.triggerLightImpact()
        } catch {
            // Nothing was saved: the button keeps its state and there is no haptic.
        }
    }
}

/// Keeps the places the open book is marked at, whoever adds or removes them.
struct ReaderBookmarkObserver: ViewModifier {
    let bookKey: String
    let store: (any BookmarkPersisting)?
    @Binding var places: [Locator]

    func body(content: Content) -> some View {
        content
            .task(id: bookKey) { await load() }
            .onReceive(NotificationCenter.default.publisher(for: .readerAnnotationsDidChange)) { _ in
                Task { await load() }
            }
    }

    private func load() async {
        guard let store, let records = try? await store.fetchBookmarks(forBookWithKey: bookKey) else { return }
        places = records.map(\.locator)
    }
}
