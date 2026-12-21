// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu cba03375, Modules/SharedUI/Components/RootTabTitle.swift and the
// offset reader of Modules/SharedUI/Components/ScrollOffsetReader.swift.
// Host changes: iOS 27 only, a smaller style for the library's named scopes, a title that
// yields to the page's buttons, and the existing accessibility identifiers of the title.
import Combine
import SwiftUI
import UIKit

/// What a tab root's navigation bar does as its page scrolls.
enum RootTabBarScrollBehavior {
    /// The title fades as the page leaves its top and the buttons stay (書架).
    case fadesTitle
    /// The whole bar slides away as the page scrolls down and comes back as it scrolls up
    /// (探索, 資源庫, 設定, 搜索).
    case minimizesBar
}

enum RootTabTitleStyle {
    /// Upstream's title of a tab's root page.
    case root
    /// A named scope hosted at a tab's root (a collection, a catalog, a format). Names can be
    /// long, so the title is smaller, is cut short and never fades, as an inline title.
    case scope
}

extension View {
    /// The title of a tab's root page: large and bold at the leading end of the navigation
    /// bar, on the row with the page's buttons.
    func rootTabTitle(
        _ title: String, onScroll behavior: RootTabBarScrollBehavior,
        style: RootTabTitleStyle = .root,
        identifier: String = "rootTabTitle", containerIdentifier: String = "rootTabTitleContainer"
    ) -> some View {
        modifier(RootTabTitleModifier(title: title, behavior: behavior, style: style,
                                      identifier: identifier, containerIdentifier: containerIdentifier))
    }

    /// Marks what a tab root scrolls, for its title's fade to follow: put it on a view
    /// inside the scroll content (the content stack, the grid, or a list's first row).
    func rootTabTitleScrollAnchor() -> some View {
        modifier(RootTabTitleScrollAnchor())
    }

    /// The scroll edge of a tab root whose minimizing bar carries a search field. From iOS 27,
    /// the host's oldest system, it is the system's own edge: soft behind the bar, and nothing
    /// under the field once it has risen to the top. Upstream's soft edge is for earlier ones.
    func rootTabSearchScrollEdges() -> some View { self }

    /// For a bar under a tab root's title: it goes with the title as the page leaves its
    /// top. Under VoiceOver it stays, so that it can always be reached.
    func fadesWithRootTabTitle() -> some View {
        modifier(FadesWithRootTabTitle())
    }
}

/// How far a tab root's title has faded. Only the title observes it, so the page does not
/// redraw as it scrolls.
@MainActor
private final class RootTabTitleFade: ObservableObject {
    @Published private(set) var opacity: Double = 1

    /// `offset`: how far the page has scrolled from its top, in points.
    func update(offset: CGFloat) {
        let progress = (offset - DSLayout.rootTabTitleFadeStart) / DSLayout.rootTabTitleFadeDistance
        let opacity = Double(min(1, max(0, 1 - progress)))
        if opacity != self.opacity { self.opacity = opacity }
    }
}

private struct RootTabTitleFadeKey: EnvironmentKey {
    static let defaultValue: RootTabTitleFade? = nil
}

private extension EnvironmentValues {
    var rootTabTitleFade: RootTabTitleFade? {
        get { self[RootTabTitleFadeKey.self] }
        set { self[RootTabTitleFadeKey.self] = newValue }
    }
}

private struct RootTabTitleScrollAnchor: ViewModifier {
    @Environment(\.rootTabTitleFade) private var fade

    /// The content keeps its identity as the fade comes and goes; only the measurer behind
    /// it does not.
    func body(content: Content) -> some View {
        content.background {
            if let fade {
                Color.clear.background(
                    ScrollOffsetMeasurer { fade.update(offset: $0) }.accessibilityHidden(true)
                )
            }
        }
    }
}

private struct FadesWithRootTabTitle: ViewModifier {
    @Environment(\.rootTabTitleFade) private var fade
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    func body(content: Content) -> some View {
        if let fade, !voiceOverEnabled {
            Fading(content: content, fade: fade)
        } else {
            content
        }
    }

    /// Observes the fade here, so the page around the bar does not redraw as it scrolls.
    private struct Fading<Bar: View>: View {
        let content: Bar
        @ObservedObject var fade: RootTabTitleFade

        /// Taps go through to the page once the bar is more gone than there.
        private var isShown: Bool { fade.opacity >= 0.5 }

        var body: some View {
            content
                .opacity(fade.opacity)
                .allowsHitTesting(isShown)
                .accessibilityHidden(!isShown)
        }
    }
}

private struct RootTabTitleModifier: ViewModifier {
    let title: String
    let behavior: RootTabBarScrollBehavior
    let style: RootTabTitleStyle
    let identifier: String
    let containerIdentifier: String

    /// Held, not observed: the title alone redraws as the fade changes.
    @State private var titleFade = RootTabTitleFade()
    @State private var pageWidth: CGFloat?
    /// The library's three buttons with their gaps, and the bar's margins, on an iPhone.
    private static let widthBesideTitle: CGFloat = 212

    private var maxWidth: CGFloat {
        let styled = style == .root ? CGFloat.infinity : DSLayout.rootTabScopeTitleMaxWidth
        return min(styled, max(0, (pageWidth ?? .infinity) - Self.widthBesideTitle))
    }

    /// The fade, unless the system moves the whole bar.
    private var fade: RootTabTitleFade? {
        behavior == .fadesTitle && style == .root ? titleFade : nil
    }

    func body(content: Content) -> some View {
        content
            .environment(\.rootTabTitleFade, fade)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                // Without the hidden background the title sits in a glass capsule, like a button.
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 0) {
                        RootTabTitleText(title: title, style: style, maxWidth: maxWidth,
                                         identifier: identifier, fade: fade)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(containerIdentifier)
                }
                .sharedBackgroundVisibility(.hidden)
                .visibilityPriority(.low)
            }
            .toolbarMinimizationBehavior(behavior == .minimizesBar ? .onScrollDown : .automatic,
                                         for: .navigationBar)
            // One host stack shows several pages in turn. The next page starts with its title
            // in full until its own scroll view reports.
            .onChange(of: title) { titleFade.update(offset: 0) }
    }
}

private struct RootTabTitleText: View {
    let title: String
    let style: RootTabTitleStyle
    let maxWidth: CGFloat
    let identifier: String
    let fade: RootTabTitleFade?

    var body: some View {
        if let fade {
            FadingTitle(title: title, style: style, maxWidth: maxWidth, identifier: identifier, fade: fade)
        } else {
            TitleText(title: title, style: style, maxWidth: maxWidth, identifier: identifier)
        }
    }

    /// Observes the fade here, so the page around it does not redraw as it scrolls.
    private struct FadingTitle: View {
        let title: String
        let style: RootTabTitleStyle
        let maxWidth: CGFloat
        let identifier: String
        @ObservedObject var fade: RootTabTitleFade

        var body: some View {
            TitleText(title: title, style: style, maxWidth: maxWidth, identifier: identifier)
                .opacity(fade.opacity)
        }
    }

    private struct TitleText: View {
        let title: String
        let style: RootTabTitleStyle
        let maxWidth: CGFloat
        let identifier: String

        var body: some View {
            CappedWidth(maxWidth: maxWidth) {
                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(identifier)
            }
                .font(style == .root ? DSFont.largeTitle.weight(.bold) : DSFont.title2.weight(.bold))
                .foregroundStyle(DSColor.textPrimary)
                .fixedSize()
                // The bar keeps its height at every text size, as the system's own large
                // title does in the bar; a long press shows the title enlarged instead.
                .dynamicTypeSize(...DynamicTypeSize.large)
                .accessibilityShowsLargeContentViewer()
        }
    }
}

/// Its one view at its own width, or cut short at `maxWidth`, whatever the bar proposes.
private struct CappedWidth: Layout {
    let maxWidth: CGFloat

    private func proposal(for subviews: Subviews) -> ProposedViewSize {
        let ideal = subviews.first?.sizeThatFits(.unspecified).width ?? 0
        return ProposedViewSize(width: min(ideal, maxWidth), height: nil)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(self.proposal(for: subviews)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: self.proposal(for: subviews))
    }
}

/// Reports how far the nearest scroll view above it has scrolled from its top: once when it
/// is placed, then each time the reader scrolls.
private struct ScrollOffsetMeasurer: UIViewRepresentable {
    let onChange: (CGFloat) -> Void

    func makeUIView(context: Context) -> MeasuringView {
        MeasuringView(onChange: onChange)
    }

    func updateUIView(_ view: MeasuringView, context: Context) {
        view.onChange = onChange
    }

    final class MeasuringView: UIView {
        var onChange: (CGFloat) -> Void
        private var observation: NSKeyValueObservation?
        private weak var observedScrollView: UIScrollView?

        init(onChange: @escaping (CGFloat) -> Void) {
            self.onChange = onChange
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
            if scrollView !== observedScrollView || observation == nil {
                observedScrollView = scrollView
                observation = scrollView.map(observe)
            }
            // The value as placed goes out on the main actor's next turn: publishing while
            // SwiftUI adds this view to the window is a change during a view update.
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let observedScrollView {
                    report(observedScrollView)
                } else {
                    onChange(0)
                }
            }
        }

        /// The offset changes on the main thread, so the change handler runs there.
        private func observe(_ scrollView: UIScrollView) -> NSKeyValueObservation {
            scrollView.observe(\.contentOffset, options: [.new]) { [weak self] scrollView, _ in
                MainActor.assumeIsolated {
                    self?.report(scrollView)
                }
            }
        }

        private func report(_ scrollView: UIScrollView) {
            onChange(scrollView.contentOffset.y + scrollView.adjustedContentInset.top)
        }
    }
}
