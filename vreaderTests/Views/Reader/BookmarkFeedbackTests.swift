// Purpose: The reader's bookmark button: what it adds, removes and recognizes as marked.
//
// @coordinates-with ReaderBookmarks.swift, HapticFeedback.swift

import Testing
import Foundation
@testable import vreader

@MainActor
private final class MockHapticProvider: HapticFeedbackProviding {
    private(set) var lightImpactCount = 0
    func triggerLightImpact() { lightImpactCount += 1 }
}

private enum MockPersistenceError: Error, Sendable { case intentional }

private let testFP = DocumentFingerprint(
    contentSHA256: "bookmark_feedback_test_sha256_000000000000000000000000000000",
    fileByteCount: 200,
    format: .txt
)

private func place(
    href: String? = nil, progression: Double? = nil, cfi: String? = nil, page: Int? = nil, offset: Int? = nil
) -> Locator {
    Locator(
        bookFingerprint: testFP,
        href: href, progression: progression, totalProgression: nil, cfi: cfi, page: page,
        charOffsetUTF16: offset, charRangeStartUTF16: nil, charRangeEndUTF16: nil,
        textQuote: nil, textContextBefore: nil, textContextAfter: nil
    )
}

@Suite("BookmarkFeedback")
struct BookmarkFeedbackTests {
    private let key = "feedback-test-key"

    @Test @MainActor func aSecondTapTakesTheBookmarkOff() async {
        let store = MockBookmarkStore(), haptic = MockHapticProvider()
        await ReaderBookmarks.toggle(at: place(offset: 500), bookKey: key, store: store, haptic: haptic)
        #expect(await store.allBookmarks().count == 1)
        await ReaderBookmarks.toggle(at: place(offset: 520), bookKey: key, store: store, haptic: haptic)
        #expect(await store.allBookmarks().isEmpty)
        #expect(haptic.lightImpactCount == 2)
    }

    @Test @MainActor func anotherPlaceKeepsItsBookmark() async {
        let store = MockBookmarkStore()
        await ReaderBookmarks.toggle(at: place(page: 3), bookKey: key, store: store, haptic: nil)
        await ReaderBookmarks.toggle(at: place(page: 4), bookKey: key, store: store, haptic: nil)
        #expect(await store.allBookmarks().count == 2)
        await ReaderBookmarks.toggle(at: place(page: 3), bookKey: key, store: store, haptic: nil)
        #expect(await store.allBookmarks().map(\.locator.page) == [4])
    }

    @Test @MainActor func noHapticWhenNothingWasSaved() async {
        let store = MockBookmarkStore(), haptic = MockHapticProvider()
        await store.setAddError(MockPersistenceError.intentional)
        await ReaderBookmarks.toggle(at: place(page: 1), bookKey: key, store: store, haptic: haptic)
        #expect(haptic.lightImpactCount == 0)
    }

    @Test func eachFormatRecognizesItsPlace() {
        #expect(ReaderBookmarks.marks(place(href: "a", progression: 0.2), place(href: "a", progression: 0.2001)))
        #expect(!ReaderBookmarks.marks(place(href: "a", progression: 0.2), place(href: "a", progression: 0.21)))
        #expect(!ReaderBookmarks.marks(place(href: "a", progression: 0.2), place(href: "b", progression: 0.2)))
        #expect(ReaderBookmarks.marks(place(href: "a", cfi: "x"), place(href: "a", cfi: "x")))
        #expect(!ReaderBookmarks.marks(place(href: "a", progression: 0.2, cfi: "x"), place(href: "a", progression: 0.2, cfi: "y")))
        #expect(!ReaderBookmarks.marks(place(offset: 0), place(offset: 400)))
        // Kindle bookmarks saved before the reader sent its position name no place.
        #expect(!ReaderBookmarks.marks(place(), place(href: "a", cfi: "x")))
        #expect(!ReaderBookmarks.marks(place(), place()))
    }
}
