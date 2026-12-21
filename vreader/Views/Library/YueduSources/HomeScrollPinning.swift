// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// From Yuedu-reader cba03375, Modules/SharedUI/Components/ScrollOffsetReader.swift, unchanged but
// for the offset and height readers, which the host has no use for here.
import SwiftUI
import UIKit

extension View {
    /// Calls `action` as the reader starts dragging the scroll view this view sits in — a
    /// scroll, a fling or a pull to refresh, never a scroll the app or the system makes.
    /// SwiftUI reports a scroll view's phase only from iOS 18, so this listens to the scroll
    /// view's own pan recognizer, as an added target that never competes with the scroll.
    /// Put it inside the scroll content.
    func onScrollDragBegan(_ action: @escaping () -> Void) -> some View {
        background(ScrollDragObserver(onBegan: action).accessibilityHidden(true))
    }

    /// While `pins` holds, keeps the scroll view this view sits in at the end of its content:
    /// through each change of the content's size — frame by frame while SwiftUI animates it,
    /// which `ScrollViewProxy.scrollTo` and `defaultScrollAnchor(_:for: .sizeChanges)` both
    /// skip, jumping to the final size's end while the content still has the first one — and
    /// of `bottomInset`, the safe area left by the bars under the scroll view. While a change
    /// of `morph` animates, the page travels to the end along the morph's curve, from as far
    /// from it as it was, and is held on that way through every move of the offset: SwiftUI
    /// moves it as it lays the animated content out. After that, a move of the offset that
    /// neither the content nor the bars made — a scroll of any kind: a drag, VoiceOver's, the
    /// status bar's — takes the page off its end for good: `scrolledAway` is called, and
    /// nothing more is followed until `pins` is set again. Put it inside the scroll content.
    func pinsScrollToEnd(_ pins: Bool, through morph: Bool, bottomInset: CGFloat,
                         scrolledAway: @escaping () -> Void) -> some View {
        modifier(ScrollEndPinning(pins: pins, progress: morph ? 1 : 0, target: morph ? 1 : 0, bottomInset: bottomInset,
                                  scrolledAway: scrolledAway))
    }
}

/// `morph` as a number that animates with it, so the pin knows on every frame how far the
/// morph has come — `progress` on its way to `target` — and that it has ended on the frame it
/// does. Not `withAnimation`'s completion: the morph's never came, though another animation
/// started with the same curve beside it completed in 0.65 s (探索's 編輯首頁, iOS 27 simulator).
private struct ScrollEndPinning: ViewModifier, Animatable {
    let pins: Bool
    var progress: Double
    let target: Double
    let bottomInset: CGFloat
    let scrolledAway: () -> Void

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let morphed = pins && progress != target ? 1 - abs(target - progress) : nil
        return content.background(ScrollEndPin(pins: pins, morphed: morphed, bottomInset: bottomInset,
                                               scrolledAway: scrolledAway)
            .accessibilityHidden(true))
    }
}

private struct ScrollEndPin: UIViewRepresentable {
    let pins: Bool
    /// How much of the morph is done, from 0 to 1, while it runs. Only then is every other move
    /// of the offset undone: VoiceOver's scrolls, a tap on the status bar and a drop's autoscroll
    /// are none of them a drag, and held longer the page undid each of them.
    let morphed: Double?
    /// Read by nothing here: its change calls `updateUIView`, which pins again. The bars coming
    /// and going change the scroll view's insets and set neither its size nor its offset.
    let bottomInset: CGFloat
    let scrolledAway: () -> Void

    func makeUIView(context: Context) -> PinView {
        PinView()
    }

    func updateUIView(_ view: PinView, context: Context) {
        view.pins = pins
        view.morphed = morphed
        view.scrolledAway = scrolledAway
        view.pin()
    }

    final class PinView: UIView {
        var pins = false {
            didSet { if !pins { hasScrolledAway = false } }
        }
        var morphed: Double?
        var scrolledAway: () -> Void = {}
        /// A scroll took the page off its end, and the pin lets it be until `pins` is cleared:
        /// SwiftUI hears of it on the main actor's next turn, and an update before that still
        /// reads `pins` set.
        private var hasScrolledAway = false
        /// What the page was last put at the end of. The offset moving while all of it stays is
        /// no layout's doing but a scroll's: VoiceOver's or the status bar's are not drags, and
        /// followed on, a section that changed its size later — its books arriving, or hidden —
        /// took the page back to its end.
        private var pinnedLayout: PinnedLayout?
        /// How far above the end the page was as the morph began. Put at the end at once, a page
        /// left at the editor's top by the bar's 完成 swapped to its end in one frame and only then
        /// morphed; from the end itself, this is 0 and the page stays there.
        private var startDistance: CGFloat?
        /// The passes over the content in this frame of the morph (`MorphFrame`).
        private var morphFrame: MorphFrame?
        private weak var scrollView: UIScrollView?
        private var observations: [NSKeyValueObservation] = []

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            var ancestor = superview
            while let view = ancestor, !(view is UIScrollView) {
                ancestor = view.superview
            }
            let scrollView = ancestor as? UIScrollView
            guard scrollView !== self.scrollView || observations.isEmpty else { return }
            self.scrollView = scrollView
            // Both change on the main thread. The size only when it is another: SwiftUI sets the
            // same size again on each frame of a scroll, and the page went back to its end as the
            // status bar took it to its top.
            observations = scrollView.map { scrollView in
                [scrollView.observe(\.contentSize, options: [.old, .new]) { [weak self] _, change in
                    guard change.oldValue != change.newValue else { return }
                    MainActor.assumeIsolated { self?.pin() }
                 },
                 scrollView.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
                    MainActor.assumeIsolated { self?.offsetChanged() }
                 }]
            } ?? []
            pin()
        }

        private func offsetChanged() {
            guard pins, !hasScrolledAway, let scrollView else { return }
            // The morph moves it as it lays the content out; the content or the bars changing do.
            guard morphed == nil, PinnedLayout(scrollView) == pinnedLayout else {
                pin()
                return
            }
            // Within a point is still the end: SwiftUI puts the offset on an end of its own as it
            // updates the scroll view, worked out from the size rounded to a whole point — 633 for
            // 632.33 (iOS 27 simulator, Reduce Motion, 完成), and the page stopped following there.
            guard abs(scrollView.contentOffset.y - Self.end(of: scrollView)) >= 1 else { return }
            hasScrolledAway = true
            // Published on the next turn: a scroll's move can come in the middle of a view update.
            Task { @MainActor [weak self] in self?.scrolledAway() }
        }

        func pin() {
            guard pins, !hasScrolledAway, let scrollView else {
                startDistance = nil
                morphFrame = nil
                pinnedLayout = nil
                return
            }
            let insets = scrollView.adjustedContentInset
            let top = -insets.top
            var end = Self.end(of: scrollView)
            pinnedLayout = PinnedLayout(scrollView)
            var offset = end
            if let morphed {
                let distance = startDistance ?? max(0, end - scrollView.contentOffset.y)
                startDistance = distance
                if morphFrame?.morphed != morphed { morphFrame = MorphFrame(morphed: morphed) }
                guard let measuredEnd = morphFrame?.end(afterPass: scrollView.contentSize.height, end: end,
                                                        offset: scrollView.contentOffset.y) else { return }
                end = measuredEnd
                offset = max(top, end - distance * (1 - morphed))
            } else {
                startDistance = nil
                morphFrame = nil
            }
            // Within half a point: setting the offset calls the offset's observer again.
            guard abs(scrollView.contentOffset.y - offset) > 0.5 else { return }
            // Never animated. The tab bar coming back changes the safe area inside UIKit's own
            // animation, and an offset set there went with it: the page then showed that
            // animation's offset, not the one set each frame after, and jumped 646 points when
            // it ended (編輯首頁's 完成, iOS 27 simulator).
            UIView.performWithoutAnimation { scrollView.contentOffset.y = offset }
        }

        private static func end(of scrollView: UIScrollView) -> CGFloat {
            let insets = scrollView.adjustedContentInset
            return max(-insets.top, scrollView.contentSize.height + insets.bottom - scrollView.bounds.height)
        }
    }

    /// One frame of the morph's passes over the content, which tells the content's end from a lazy
    /// stack's guess at it. A guard: off the screen, a lazy stack's last rows are guessed at the
    /// height of those on it, and the page, sent each pass to where the morph had it from that
    /// end, drew the rows at their own height, so the end moved back, and sent back, put them off
    /// the screen again — in one frame without end: the app hung at full CPU (iOS 27 simulator,
    /// 2026-10-28: 探索's 完成 from the editor's top, six hidden sections last, its lazy stack 1888
    /// and 1117 points tall by turns; and its 編輯首頁 on a home that ends on the screen, 1292 and 716).
    /// So a height that comes back after another settles the frame on the end of a pass that had
    /// the last rows on the screen. Delete it when the morph stops following the content's size,
    /// or when a lazy stack stops guessing at the rows it has not drawn.
    private struct MorphFrame {
        let morphed: Double
        private var passes: [(height: CGFloat, end: CGFloat, isAtEnd: Bool)] = []
        private var isSettled = false

        init(morphed: Double) {
            self.morphed = morphed
        }

        /// The end to travel to after a pass that laid the content out `height` tall, its end at
        /// `end` with the page at `offset`; nil once the frame has settled, and the page stays.
        mutating func end(afterPass height: CGFloat, end: CGFloat, offset: CGFloat) -> CGFloat? {
            guard !isSettled else { return nil }
            let pass = (height: height, end: end, isAtEnd: offset >= end - 0.5)
            // Again and again at one height is the offset's observer, not a cycle.
            let comesBack = passes.last.map { abs($0.height - height) > 0.5 } == true
                && passes.dropLast().contains { abs($0.height - height) <= 0.5 }
            passes.append(pass)
            guard comesBack else { return end }
            isSettled = true
            let measured = passes.filter { $0.isAtEnd }
            return (measured.isEmpty ? passes : measured).map { $0.end }.min() ?? end
        }
    }

    /// Everything the end depends on.
    private struct PinnedLayout: Equatable {
        let contentSize: CGSize
        let insets: UIEdgeInsets
        let boundsSize: CGSize

        @MainActor
        init(_ scrollView: UIScrollView) {
            contentSize = scrollView.contentSize
            insets = scrollView.adjustedContentInset
            boundsSize = scrollView.bounds.size
        }
    }
}

private struct ScrollDragObserver: UIViewRepresentable {
    let onBegan: () -> Void

    func makeUIView(context: Context) -> ObserverView {
        ObserverView(onBegan: onBegan)
    }

    func updateUIView(_ view: ObserverView, context: Context) {
        view.onBegan = onBegan
    }

    final class ObserverView: UIView {
        var onBegan: () -> Void
        private weak var scrollView: UIScrollView?

        init(onBegan: @escaping () -> Void) {
            self.onBegan = onBegan
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            scrollView?.panGestureRecognizer.removeTarget(self, action: #selector(panned(_:)))
            scrollView = nil
            guard window != nil else { return }
            var ancestor = superview
            while let view = ancestor, !(view is UIScrollView) {
                ancestor = view.superview
            }
            scrollView = ancestor as? UIScrollView
            scrollView?.panGestureRecognizer.addTarget(self, action: #selector(panned(_:)))
        }

        @objc private func panned(_ recognizer: UIPanGestureRecognizer) {
            if recognizer.state == .began { onBegan() }
        }
    }
}
