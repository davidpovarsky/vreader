// Purpose: HighlightRenderer adapter for EPUB format (Phase R4a).
// Translates highlight operations into JavaScript strings for CSS Highlight API
// injection into WKWebView.
//
// Key decisions:
// - Uses onInjectJS callback (set by container) to deliver JS to the bridge.
// - Buffers JS when onInjectJS is nil and flushes when callback is set (bug #77).
// - currentHref must be set before restore() — filters highlights by chapter.
// - Delegates JS generation to EPUBHighlightBridge and EPUBHighlightActions
//   (existing pure-logic modules).
// - No WKWebView dependency — fully testable.
//
// @coordinates-with: HighlightRenderer.swift, EPUBHighlightBridge.swift,
//   EPUBHighlightActions.swift, EPUBReaderContainerView.swift,
//   HighlightCoordinator.swift

#if canImport(UIKit)
import Foundation

/// Highlight renderer for EPUB format.
/// Generates JavaScript for CSS Highlight API operations and delivers
/// via the `onInjectJS` callback. Buffers JS when callback is not yet set.
@MainActor
final class EPUBHighlightRenderer: HighlightRenderer {
    /// Current chapter href for filtering highlights during restore.
    var currentHref: String?

    /// The page of continuous scrolling, where chapters are sections of one document. Its bridge
    /// never reads `pendingHighlightJS`, and a stored range counts from its own chapter, so
    /// changes go straight to the page and name their section. Without this a new highlight,
    /// a new colour and a deletion showed only after the book was reopened.
    struct StitchedPage {
        let chapterHrefs: [String]
        let evaluate: (String) -> Void
    }
    var stitchedPage: StitchedPage?

    /// Buffered JS strings awaiting delivery (bug #77: race between .task and highlight creation).
    private var pendingJSBuffer: [String] = []

    /// Callback to inject JS into WKWebView. Set by the container view.
    /// On set, flushes any buffered JS.
    var onInjectJS: ((String) -> Void)? {
        didSet {
            guard let callback = onInjectJS, !pendingJSBuffer.isEmpty else { return }
            let buffered = pendingJSBuffer
            pendingJSBuffer.removeAll()
            for js in buffered {
                callback(js)
            }
        }
    }

    func apply(record: HighlightRecord) {
        if let stitchedPage {
            paint([record], on: stitchedPage)
            return
        }
        guard let js = EPUBHighlightActions.createHighlightJS(for: record) else { return }
        deliverOrBuffer(js)
    }

    func remove(id: UUID) {
        let js = EPUBHighlightBridge.removeHighlightJS(id: id.uuidString)
        if let stitchedPage {
            stitchedPage.evaluate(js)
            return
        }
        deliverOrBuffer(js)
    }

    func restore(
        records: [HighlightRecord],
        forHref href: String?,
        using evaluator: ((String) -> Void)?
    ) {
        // Several chapters can be on screen, so one href is not enough here. Also when the page
        // has just loaded: a place counts from its chapter, not from the stitched page.
        if let stitchedPage {
            paint(records, on: stitchedPage)
            return
        }
        // Bug #103 follow-up (Codex round 1 High): prefer the call's
        // explicit `forHref` over the renderer's mutable `currentHref`.
        // On fast chapter navigation, two concurrent
        // `restore(forHref: A, using: evalA)` and
        // `restore(forHref: B, using: evalB)` calls would otherwise
        // both read whichever value `currentHref` happens to hold by
        // the time they resume — cross-wiring chapter-B JS into evalA.
        // Falling back to `currentHref` only when the caller didn't
        // pass `forHref` keeps the existing `handleRemoval` path
        // (no async gap) working unchanged.
        let resolvedHref = href ?? currentHref
        guard let chapter = resolvedHref, !chapter.isEmpty else { return }
        let js = EPUBHighlightActions.restoreHighlightsJS(
            highlights: records, currentHref: chapter
        )
        guard !js.isEmpty else { return }
        // When an explicit evaluator is provided, use it directly
        // instead of routing through `onInjectJS`. This keeps the
        // page-ready injection path scoped to the restore call —
        // a concurrent `apply()` or `remove()` from a user-driven
        // highlight creation continues to use `onInjectJS` and lands
        // at the normal callback, not the restore-only one.
        if let evaluator {
            evaluator(js)
        } else {
            deliverOrBuffer(js)
        }
    }

    /// Sections that are not loaded now ignore the call and are painted when they are added.
    private func paint(_ records: [HighlightRecord], on page: StitchedPage) {
        for (index, href) in page.chapterHrefs.enumerated() {
            let js = EPUBHighlightActions.restoreHighlightsInSectionJS(
                highlights: records, href: href, spineIndex: index)
            if !js.isEmpty { page.evaluate(js) }
        }
    }

    /// Delivers JS to callback immediately, or buffers if callback is nil.
    private func deliverOrBuffer(_ js: String) {
        if let callback = onInjectJS {
            callback(js)
        } else {
            pendingJSBuffer.append(js)
        }
    }
}

// MARK: - ChapterScopedHighlightRenderer (Feature #64 WI-3)

extension EPUBHighlightRenderer: ChapterScopedHighlightRenderer {
    /// The chapter href the popover's recolor path captures before its
    /// persistence `await`. Surfaces the existing mutable `currentHref`
    /// through the protocol so `HighlightCoordinator.changeColor` does not
    /// depend on the concrete renderer type (R1-4).
    var currentChapterHref: String? { currentHref }
}
#endif
