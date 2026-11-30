#if canImport(UIKit)
import Testing
import UIKit
@testable import vreader

@Suite("Readr facing pages on native TextKit")
@MainActor
struct ReadrFacingPagesTests {
    private let text = (0..<120).map { "\($0) שלום עולם. A paragraph with emoji 👩🏽‍💻 and e\u{301}." }
        .joined(separator: "\n")

    @Test func narrowFallbackDoesNotChangeTheRequestedPreference() {
        #expect(ReadrPageSpread.columns(requested: true, layout: .paged, width: 699) == 1)
        #expect(ReadrPageSpread.columns(requested: true, layout: .paged, width: 700) == 2)
        #expect(ReadrPageSpread.columns(requested: false, layout: .paged, width: 1024) == 1)
        #expect(ReadrPageSpread.columns(requested: true, layout: .scroll, width: 1024) == 1)
    }

    @Test func nativePagesCoverEveryCharacterOnce() throws {
        let navigator = makeNavigator()
        navigator.configureSpread(columns: 2)
        var reconstructed = ""
        var seen: [Int] = []
        repeat {
            for page in navigator.visiblePageIndices {
                let range = try #require(navigator.charRange(at: page))
                reconstructed += (text as NSString).substring(with: range)
                seen.append(page)
            }
            if navigator.isOnLastSpread { break }
            navigator.nextPage()
        } while true
        #expect(reconstructed == text)
        #expect(seen == Array(0..<navigator.totalPages))
        let last = navigator.currentPage
        navigator.nextPage()
        #expect(navigator.currentPage == last)
    }

    @Test func secondColumnSourceAnchorSurvivesNarrowAndWide() throws {
        let navigator = makeNavigator()
        navigator.configureSpread(columns: 2)
        let right = try #require(navigator.charRange(at: 1))
        let exactOffset = right.location + min(8, right.length - 1)
        navigator.jumpToOffset(utf16Offset: exactOffset)
        #expect(navigator.visiblePageIndices == [0, 1])
        #expect(navigator.currentAnchorUTF16 == exactOffset)

        navigator.configureSpread(columns: 1)
        navigator.paginate(text: text, font: .systemFont(ofSize: 18),
            viewportSize: CGSize(width: 330, height: 420))
        #expect(navigator.currentAnchorUTF16 == exactOffset)
        #expect(NSLocationInRange(exactOffset, try #require(navigator.currentPageCharRange)))

        navigator.configureSpread(columns: 2)
        navigator.paginate(text: text, font: .systemFont(ofSize: 18),
            viewportSize: CGSize(width: 280, height: 420))
        #expect(navigator.currentAnchorUTF16 == exactOffset)
        #expect(navigator.visiblePageIndices.contains(try #require(navigator.pageContainingOffset(utf16Offset: exactOffset))))
    }

    @Test func previousMovesOneWholeSpreadAndClampsAtStart() {
        let navigator = makeNavigator()
        navigator.configureSpread(columns: 2)
        navigator.nextPage()
        #expect(navigator.visiblePageIndices == [2, 3])
        navigator.previousPage()
        #expect(navigator.visiblePageIndices == [0, 1])
        navigator.previousPage()
        #expect(navigator.visiblePageIndices == [0, 1])
    }

    @Test func oddLastSpreadKeepsItsEmptySecondSlot() {
        #expect(ReadrPageSpread.indices(containing: 4, total: 5, columns: 2) == [4])
        #expect(ReadrPageSpread.visualSlots(indices: [4], columns: 2, isRTL: false) == [4, nil])
        #expect(ReadrPageSpread.visualSlots(indices: [4], columns: 2, isRTL: true) == [nil, 4])
        #expect(ReadrPageSpread.visualSlots(indices: [0, 1], columns: 2, isRTL: true) == [1, 0])
    }

    @Test func actualSourcePreferenceSurvivesStoreReopenAndReconciliation() throws {
        let suite = "ReadrFacingPagesTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = ReaderSettingsStore(defaults: defaults)
        #expect(first.prefersFacingPages == false)
        first.prefersFacingPages = true
        first.epubLayout = .paged
        let reopened = ReaderSettingsStore(defaults: defaults)
        #expect(reopened.prefersFacingPages)
        #expect(reopened.epubLayout == .paged)
        defaults.set(false, forKey: ReaderSettingsStore.prefersFacingPagesKey)
        reopened.reconcileFromDefaults()
        #expect(reopened.prefersFacingPages == false)
    }

    private func makeNavigator() -> NativeTextPageNavigator {
        let navigator = NativeTextPageNavigator()
        navigator.paginate(text: text, font: .systemFont(ofSize: 18),
            viewportSize: CGSize(width: 280, height: 420))
        return navigator
    }
}
#endif
