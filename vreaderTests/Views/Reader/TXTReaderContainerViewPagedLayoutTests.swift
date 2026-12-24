// Purpose: Bug #284 / GH #1261 — unit tests for the TXT paged-mode layout
// helpers (`TXTReaderContainerView+Paged.swift`). Locks the chrome-aware
// viewport formulas the paged renderer depends on, mirroring
// `MDReaderContainerViewPagedLayoutTests` (the TXT formulas are intentionally
// identical so both reflowable formats paginate to the same per-page box;
// they are duplicated rather than shared because the two containers are
// independent value types).
//
// - `pagedBottomPadding(chromeVisible:)` reserves space for the opaque
//   `ReaderBottomChrome` overlay (design §3.1).
// - `paginatorViewportSize(proxy:chromeVisible:)` subtracts the chrome-aware
//   bottom padding, the page-indicator's reserved height (chrome-hidden only),
//   and the paged textView's `textContainerInset` so the paginator's
//   `NSTextContainer` matches the renderer's interior box.
//
// @coordinates-with: TXTReaderContainerView+Paged.swift, NativeTextPagedView.swift

import Testing
import Foundation
#if canImport(UIKit)
import UIKit
#endif
@testable import vreader

#if canImport(UIKit)
@Suite("TXTReaderContainerView paged layout helpers")
@MainActor
struct TXTReaderContainerViewPagedLayoutTests {

    // MARK: - pagedBottomPadding

    @Test func pagedBottomPadding_always_reservesChromeHeightPlusBreath() {
        #expect(TXTReaderContainerView.pagedBottomPadding == 136)
    }

    @Test func pagedTitleRoom_keepsTheFirstLineBelowTheChapterTitle() {
        for columns in [1, 2] {
            let firstLine = ReadrPageSpread.topInset(columns: columns)
                + TXTReaderContainerView.pagedTitleRoom(columns: columns)
            #expect(firstLine >= ChapterTitleOverlay.reservedHeight)
        }
    }

    // MARK: - paginatorViewportSize

    @Test func paginatorViewportSize_always_subtractsChromePaddingAndInset() {
        // 400×900 proxy, chrome visible: bottom=136, indicator=0, inset=16/side.
        // Width = 400 - 32 = 368; Height = 900 - 136 - 0 - 32 = 732.
        let proxy = CGSize(width: 400, height: 900)
        let viewport = TXTReaderContainerView.paginatorViewportSize(
            proxy: proxy
        )
        #expect(viewport.width == 368)
        #expect(viewport.height == 732)
    }

    @Test func paginatorViewportSize_degenerateProxy_clampsToPositive() {
        let tiny = CGSize(width: 10, height: 10)
        let viewport = TXTReaderContainerView.paginatorViewportSize(
            proxy: tiny
        )
        #expect(viewport.width >= 1)
        #expect(viewport.height >= 1)
    }

    // MARK: - Parity with MD (both reflowable formats paginate to the same box)

    @Test func txt_matchesMDFormula_forParity() {
        let proxy = CGSize(width: 393, height: 852) // iPhone 17 Pro points
        let txt = TXTReaderContainerView.paginatorViewportSize(
            proxy: proxy
        )
        let md = MDReaderContainerView.paginatorViewportSize(
            proxy: proxy
        )
        #expect(txt == md, "TXT + MD paged viewport formulas must stay identical")
    }
}
#endif
