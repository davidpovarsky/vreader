// From Nook (commit 29def665f25b265ea896926a4702b9120540e5c8), NookiOS/RootView.swift (TabBarChrome); an excerpt.
// MIT License, Copyright (c) 2026 Tim. The full notice is in Vendor/NookKit/LICENSE.
import SwiftUI
import Observation
@MainActor
@Observable
final class TabBarChrome {
    private(set) var collapsed = false
    /// True while an article reader is pushed; the bar pops away entirely.
    /// Driven by `ReaderPushingList`'s pushed state (the store's
    /// `selectedArticleID` deliberately survives a pop for retention, so it
    /// can't serve as this signal).
    private(set) var readerOpen = false
    /// True while a Settings detail screen is pushed — the bar hides there too.
    private(set) var settingsDetailOpen = false

    /// Whether the bar (and its reserved bottom inset) should be gone.
    var barHidden: Bool { readerOpen || settingsDetailOpen }

    /// The explicit NavigationStack path is the source of truth. In particular,
    /// a cancelled interactive pop returns to a non-zero depth, so the bar
    /// cannot remain visible over a Settings detail screen.
    func setSettingsDetailDepth(_ depth: Int) {
        let open = depth > 0
        guard settingsDetailOpen != open else { return }
        settingsDetailOpen = open
        if !open { expand() }
    }
    /// Non-observed bookkeeping: only `collapsed` flips invalidate views.
    @ObservationIgnored private var lastY: CGFloat = 0
    @ObservationIgnored private var accum: CGFloat = 0

    /// Monotonic signal fired when the selected tab is re-tapped: the visible
    /// list scrolls back to the top, like the native tab bar's re-tap.
    private(set) var scrollToTopSignal = 0
    /// Set by an explicit user expand (tapping the bar, switching tabs) so an
    /// in-flight scroll's remaining travel can't immediately re-minimize what
    /// the user just restored. Cleared when the scroll comes to rest.
    @ObservationIgnored private var holdExpandedUntilIdle = false

    func setReaderOpen(_ open: Bool) {
        guard readerOpen != open else { return }
        readerOpen = open
        // Coming back from the reader always shows the full bar.
        if !open { expand() }
    }

    func requestScrollToTop() {
        scrollToTopSignal &+= 1
    }

    func noteScroll(offsetY: CGFloat) {
        let delta = offsetY - lastY
        lastY = offsetY
        // A different list took over (tab switch, push/pop) — resync silently.
        if abs(delta) > 300 {
            accum = 0
            return
        }
        // The bar always shows near the top.
        if offsetY < 60 {
            accum = 0
            setCollapsed(false)
            return
        }
        if (delta > 0) != (accum > 0) { accum = 0 }
        accum += delta
        if accum > 44 {
            // A user-restored bar stays restored for the rest of this scroll.
            if !holdExpandedUntilIdle { setCollapsed(true) }
        } else if accum < -44 {
            setCollapsed(false)
        }
    }

    /// The scroll settled — or a fresh gesture began. Either way the expand
    /// hold is spent: it only ever protects the remainder of the scroll that
    /// was in flight when the user tapped, never the NEXT scroll (a hold that
    /// outlived its gesture made the first scroll after a tab switch or a
    /// reader pop fail to minimize the bar).
    func releaseExpandHold() {
        holdExpandedUntilIdle = false
    }

    func expand() {
        accum = 0
        holdExpandedUntilIdle = true
        setCollapsed(false)
    }

    private func setCollapsed(_ value: Bool) {
        guard collapsed != value else { return }
        accum = 0
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            collapsed = value
        }
    }
}

