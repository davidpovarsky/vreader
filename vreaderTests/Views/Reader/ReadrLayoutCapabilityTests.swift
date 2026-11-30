#if canImport(UIKit)
import SwiftUI
import Testing
@testable import vreader

@Suite("Readr layout follows the live native reader capability")
@MainActor
struct ReadrLayoutCapabilityTests {
    @Test func aScrollingOnlyBookPreservesThePreferenceForOtherBooks() throws {
        let suite = "ReadrLayoutCapabilityTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ReaderSettingsStore(defaults: defaults)
        store.epubLayout = .paged
        store.prefersFacingPages = true
        let panel = ReaderSettingsPanel(store: store, bookFormat: .txt,
                                        nativePagingAvailable: false)
        #expect(panel.availableReadingLayouts == [.scroll])
        #expect(panel.readingLayoutBinding.wrappedValue == .scroll)
        #expect(store.epubLayout == .paged && store.prefersFacingPages)
        panel.readingLayoutBinding.wrappedValue = .singlePage
        #expect(store.epubLayout == .paged && store.prefersFacingPages,
                "An unavailable action cannot overwrite the user's preference")
    }

    @Test func aLiveNativePagingReaderExposesAllThreeWorkingLayouts() throws {
        let suite = "ReadrLayoutCapabilityTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ReaderSettingsStore(defaults: defaults)
        let panel = ReaderSettingsPanel(store: store, bookFormat: .txt,
                                        nativePagingAvailable: true)
        #expect(panel.availableReadingLayouts == [.scroll, .singlePage, .twoPages])
        panel.readingLayoutBinding.wrappedValue = .twoPages
        #expect(store.epubLayout == .paged && store.prefersFacingPages)
        panel.readingLayoutBinding.wrappedValue = .scroll
        #expect(store.epubLayout == .scroll)
        #expect(store.prefersFacingPages, "Scrolling does not erase the preferred wide paged layout")
    }
}
#endif
