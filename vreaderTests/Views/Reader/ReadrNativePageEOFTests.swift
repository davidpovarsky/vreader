#if canImport(UIKit)
import Testing
import UIKit
@testable import vreader

@Suite("Readr native pagination restores the source EOF caret")
@MainActor
struct ReadrNativePageEOFTests {
    @Test func endOfSourceOpensLastPageAndSurvivesRepaginationWithoutLosingItsAnchor() throws {
        let text = String(repeating: "Visible source paragraph with שלום and 👩🏽‍💻.\n", count: 80)
        let nav = NativeTextPageNavigator()
        nav.paginate(text: text, font: .systemFont(ofSize: 18),
            viewportSize: CGSize(width: 260, height: 300))
        #expect(nav.totalPages > 2)
        nav.configureSpread(columns: 2)
        nav.jumpToOffset(utf16Offset: text.utf16.count)
        #expect(nav.currentPage == nav.totalPages - 1)
        #expect(nav.currentAnchorUTF16 == text.utf16.count)
        #expect(NSMaxRange(try #require(nav.currentPageCharRange)) == text.utf16.count)

        nav.paginate(text: text, font: .systemFont(ofSize: 21),
            viewportSize: CGSize(width: 320, height: 420))
        nav.configureSpread(columns: 1)
        #expect(nav.currentPage == nav.totalPages - 1)
        #expect(nav.currentAnchorUTF16 == text.utf16.count)
    }

    @Test func offsetsBeyondEOFAndBeforeStartRemainInvalid() {
        let text = String(repeating: "Source line.\n", count: 80)
        let nav = NativeTextPageNavigator()
        nav.paginate(text: text, font: .systemFont(ofSize: 18),
            viewportSize: CGSize(width: 260, height: 300))
        nav.jumpToOffset(utf16Offset: 15)
        let page = nav.currentPage
        nav.jumpToOffset(utf16Offset: text.utf16.count + 1)
        nav.jumpToOffset(utf16Offset: -1)
        #expect(nav.currentPage == page)
        #expect(nav.currentAnchorUTF16 == 15)
    }
}
#endif
