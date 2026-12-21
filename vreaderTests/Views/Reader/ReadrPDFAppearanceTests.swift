#if canImport(UIKit)
import SwiftUI
import Testing
@testable import vreader

@Suite("Readr PDF appearance follows the live reading surface")
@MainActor
struct ReadrPDFAppearanceTests {
    @Test func originalPagesRetainTheirExistingLayoutControlWithoutErasingFacingPreference() throws {
        let suite = "ReadrPDFAppearanceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ReaderSettingsStore(defaults: defaults)
        store.epubLayout = .paged
        store.prefersFacingPages = true
        let panel = ReaderSettingsPanel(store: store, bookFormat: .pdf,
            pdfReadingViewActive: false, pdfCapabilities: readable)
        #expect(!panel.typographyControlsEnabled)
        #expect(panel.availableReadingLayouts == [.scroll, .singlePage])
        #expect(panel.readingLayoutBinding.wrappedValue == .singlePage)
        panel.readingLayoutBinding.wrappedValue = .scroll
        #expect(store.epubLayout == .scroll && store.prefersFacingPages,
            "The pre-existing native PDF layout control remains usable; its absent second column cannot erase the preference")
    }

    @Test func readingViewEnablesNativeTypographyAndItsSupportedLayouts() throws {
        let suite = "ReadrPDFAppearanceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ReaderSettingsStore(defaults: defaults)
        let panel = ReaderSettingsPanel(store: store, bookFormat: .pdf,
            pdfReadingViewActive: true, pdfCapabilities: readable)
        #expect(panel.typographyControlsEnabled)
        #expect(panel.availableReadingLayouts == [.scroll, .singlePage, .twoPages])
        panel.readingLayoutBinding.wrappedValue = .twoPages
        #expect(store.epubLayout == .paged && store.prefersFacingPages)
    }

    @Test(arguments: [false, true])
    func unavailableOrLockedTextCannotEnableReadingControls(locked: Bool) {
        let capabilities = ReadrPDFCapabilities(isAvailable: locked, isLocked: locked,
            allowsCopying: true, allowsContentAccessibility: true, allowsCommenting: true)
        let panel = ReaderSettingsPanel(store: ReaderSettingsStore(), bookFormat: .pdf,
            pdfReadingViewActive: true, pdfCapabilities: capabilities)
        #expect(!panel.typographyControlsEnabled)
    }

    @Test func fixedPagesOfferNoTextConversionAndTextFormatsKeepEverything() {
        let fixed = ReaderSettingsPanel(store: ReaderSettingsStore(), bookFormat: .pdf,
            pdfReadingViewActive: false, pdfCapabilities: readable)
        #expect(!fixed.typographyControlsEnabled && !fixed.showsChineseConversion)
        for format in [BookFormat.txt, .md, .epub, .azw3] {
            let panel = ReaderSettingsPanel(store: ReaderSettingsStore(), bookFormat: format)
            #expect(panel.typographyControlsEnabled && panel.showsChineseConversion)
        }
    }

    @Test func accessibilityTextCanBeReadWithoutGrantingCopying() {
        let capabilities = ReadrPDFCapabilities(isAvailable: true, isLocked: false,
            allowsCopying: false, allowsContentAccessibility: true, allowsCommenting: false)
        let panel = ReaderSettingsPanel(store: ReaderSettingsStore(), bookFormat: .pdf,
            pdfReadingViewActive: true, pdfCapabilities: capabilities)
        #expect(panel.typographyControlsEnabled)
        #expect(!capabilities.canSelectText)
    }

    private var readable: ReadrPDFCapabilities {
        .init(isAvailable: true, isLocked: false, allowsCopying: true,
            allowsContentAccessibility: true, allowsCommenting: true)
    }
}
#endif
