// Purpose: One loading indicator from opening an EPUB until its first page shows.
//
// Readium creates each spread with `scrollView.alpha = 0` and sets it to 1 in
// `showSpread()`, after pagination, the restore jump and its settle delays.
// No delegate call reports that moment: `locationDidChange` depends only on the
// navigator being idle. The indicator therefore reads the page's visibility.
//
// @coordinates-with: ReadiumEPUBHost+Body.swift,
//   Vendor/Readium/Sources/Navigator/EPUB/EPUBSpreadView.swift (showSpread)

#if canImport(UIKit)
import SwiftUI
import UIKit
import WebKit

@MainActor
enum ReadiumFirstSpread {
    /// A resource that never loads raises no navigator error either.
    static let longestWait: Duration = .seconds(15)

    /// Whether a page is showing inside `root`. Preloaded neighbours sit
    /// outside its bounds and do not count.
    static func isVisible(in root: UIView) -> Bool {
        root.window != nil && containsVisiblePage(root, root: root)
    }

    /// Returns when the first page shows, after `timeout`, or when cancelled.
    static func waitUntilVisible(timeout: Duration = ReadiumFirstSpread.longestWait, root: () -> UIView?) async {
        let deadline = ContinuousClock.now + timeout
        while !Task.isCancelled, ContinuousClock.now < deadline {
            if let view = root(), isVisible(in: view) { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private static func containsVisiblePage(_ view: UIView, root: UIView) -> Bool {
        guard !view.isHidden, view.alpha > 0.01 else { return false }
        if let page = view as? WKWebView {
            return page.scrollView.alpha > 0.01
                && page.convert(page.bounds, to: root).intersects(root.bounds)
        }
        return view.subviews.contains { containsVisiblePage($0, root: root) }
    }
}

/// The reader's plain spinner. It covers only the area between the bars and
/// takes no touches, so Back and the bars stay usable.
struct ReadiumOpeningIndicator: View {
    /// Hides Readium's own spinner beneath; nil over a custom background.
    let pageColor: Color?
    @State private var isShown = false

    var body: some View {
        ReaderViewportSurface(extent: .betweenBars) { _ in
            ZStack {
                if isShown {
                    pageColor
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
        .task {
            // A fast open shows the page without a flash of the indicator.
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            isShown = true
        }
    }
}
#endif
