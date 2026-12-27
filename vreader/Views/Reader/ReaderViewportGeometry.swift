// Purpose: Bar-independent geometry of the reading surface.
//
// The native navigation and bottom bars change the safe area when a tap shows
// or hides them. Formats that sized or inset their document from the live safe
// area therefore moved the text on every toggle. The reader bars are overlays:
// documents are laid out from window coordinates and from the clearance the
// SHOWN bars need, which is remembered while they are hidden.
//
// @coordinates-with: ReaderContainerView.swift, TXTReaderContainerView.swift,
//   MDReaderContainerView.swift, EPUBReaderContainerView.swift,
//   PDFReaderContainerView+Surface.swift, TXTTextViewBridgeCoordinator.swift

#if canImport(UIKit)
import SwiftUI
import UIKit
import WebKit

/// Space the shown bars (and the device's own safe area) need at each end.
struct ReaderViewportClearance: Equatable, Sendable {
    var top: CGFloat
    var bottom: CGFloat
    static let zero = ReaderViewportClearance(top: 0, bottom: 0)
}

/// Remembers the shown bars' clearance while they are hidden.
struct ReaderViewportMemory {
    struct Sample: Equatable {
        /// Top of the safe region, in window coordinates.
        let top: CGFloat
        /// Distance from the safe region to the window's bottom edge.
        let bottom: CGFloat
        let width: CGFloat
        let chromeVisible: Bool
        /// Something other than a reader bar (keyboard, narration) is part of
        /// the bottom inset, so it says nothing about the bars.
        let bottomIsOccupied: Bool

        var isUsable: Bool {
            top.isFinite && bottom.isFinite && width.isFinite && width > 0
        }
    }

    /// With the bars shown the latest measurement counts, even when it is
    /// smaller: during a push UIKit briefly reports the bar twice. Only while
    /// they are hidden, or still on their way back, is a smaller one ignored.
    private struct Edge {
        var value: CGFloat = 0
        /// Smallest inset seen since the bars were hidden.
        private var hidden: CGFloat = 0
        private var isHidden = false
        private var isReturning = false

        mutating func update(_ sample: CGFloat, chromeVisible: Bool) {
            guard chromeVisible else {
                hidden = isHidden ? min(hidden, sample) : min(value, sample)
                isHidden = true
                isReturning = true
                return
            }
            isHidden = false
            if isReturning, sample < value - 0.5 { return }
            isReturning = false
            value = sample
        }

        /// Rotated. The height of hidden bars is known only from before.
        mutating func resize(_ sample: CGFloat, chromeVisible: Bool) {
            let bars = isHidden && !chromeVisible ? value - hidden : 0
            value = sample + bars
            hidden = sample
            isHidden = !chromeVisible
            isReturning = !chromeVisible
        }
    }

    /// Bars depend on the width only. A toggle can pass through a layout of
    /// another height, which must not look like a new window.
    private var width: CGFloat?
    private var top = Edge()
    private var bottom = Edge()

    mutating func clearance(for sample: Sample) -> ReaderViewportClearance {
        if sample.isUsable {
            let resized = width != sample.width.rounded()
            width = sample.width.rounded()
            if resized {
                top.resize(max(0, sample.top), chromeVisible: sample.chromeVisible)
            } else {
                top.update(max(0, sample.top), chromeVisible: sample.chromeVisible)
            }
            if !sample.bottomIsOccupied {
                if resized {
                    bottom.resize(max(0, sample.bottom), chromeVisible: sample.chromeVisible)
                } else {
                    bottom.update(max(0, sample.bottom), chromeVisible: sample.chromeVisible)
                }
            }
        }
        return ReaderViewportClearance(top: top.value, bottom: bottom.value)
    }
}

enum ReaderViewportGeometry {
    enum Extent {
        /// The whole window height; the document scrolls beneath the bars.
        case window
        /// Below the top bar, down to the window's bottom edge.
        case belowTopBar
        /// Only the area no bar ever covers.
        case betweenBars
    }

    /// Vertical span in window coordinates. `region` is the live safe region;
    /// only its bottom PLUS the bottom inset (the window edge) is used, a sum
    /// that no bar changes. A narration bar really shortens the viewport.
    static func span(_ extent: Extent, region: CGRect, bottomInset: CGFloat,
                     clearance: ReaderViewportClearance,
                     endsAtRegion: Bool = false) -> (minY: CGFloat, height: CGFloat) {
        let windowBottom = region.maxY + max(0, bottomInset)
        let top = extent == .window ? 0 : clearance.top
        var bottom = extent == .betweenBars ? windowBottom - clearance.bottom : windowBottom
        if endsAtRegion { bottom = min(bottom, region.maxY) }
        return (top, max(0, bottom - top))
    }

    /// Scroll offset that shows a line in the area the bars leave free.
    /// `lineY` is in text-container space and `topInset` is the container's
    /// whole top inset, which already includes `clearance.top` once.
    /// `contentHeight` is nil while the end of the text is not laid out yet.
    static func scrollOffset(lineY: CGFloat, topInset: CGFloat, viewportHeight: CGFloat,
                             clearance: ReaderViewportClearance, headroomFraction: CGFloat,
                             contentHeight: CGFloat?) -> CGFloat {
        let visible = max(0, viewportHeight - clearance.top - clearance.bottom)
        let headroom = visible * min(max(headroomFraction, 0), 0.9)
        let target = max(0, lineY + topInset - clearance.top - headroom)
        guard let contentHeight else { return target }
        return min(target, max(0, contentHeight - viewportHeight))
    }

    /// The same rule for a scroll view that reserves the bars as contentInset.
    static func insetScrollOffset(targetY: CGFloat, viewportHeight: CGFloat,
                                  insetTop: CGFloat, insetBottom: CGFloat,
                                  contentHeight: CGFloat) -> CGFloat {
        let minimum = -insetTop
        return min(max(minimum, targetY - insetTop),
                   max(minimum, contentHeight + insetBottom - viewportHeight))
    }

    /// A document that fills the window gets exactly the bars' room. PDFKit may
    /// centre a shorter one with a larger inset; only our own earlier value is
    /// replaced there, for example after rotation.
    static func reservedInset(current: CGFloat, applied: CGFloat?, wanted: CGFloat,
                              fillsViewport: Bool) -> CGFloat {
        fillsViewport || current == applied ? wanted : max(current, wanted)
    }
}

/// Keeps a PDF at its start until the reader moves it.
///
/// PDFKit repositions its scroll view by itself: `go(to:)` while opening adds
/// the safe area on top of the content inset, and a safe-area change can drop
/// the inset and leave the first lines under the bar. Neither is navigation.
struct ReaderDocumentStart {
    private(set) var isAtStart = true

    /// Returns the offset to apply, or nil to leave the document alone.
    /// `firstPageTop` is the first page's top edge in content coordinates.
    mutating func correction(offset: CGFloat, insetTop: CGFloat, firstPageTop: CGFloat,
                             isInteracting: Bool) -> CGFloat? {
        let start = -insetTop
        if isInteracting {
            isAtStart = offset <= start + 0.5
            return nil
        }
        if offset < start - 0.5 {
            isAtStart = true
            return start
        }
        if isAtStart, offset <= firstPageTop + 0.5 {
            return offset > start + 0.5 ? start : nil
        }
        isAtStart = offset <= start + 0.5
        return nil
    }

    /// A finished `go(to:)` that lands on the first page's top means the start.
    mutating func didNavigate() { isAtStart = true }
}

@MainActor
final class ReaderViewportStorage {
    fileprivate var memory = ReaderViewportMemory()
    fileprivate var isChromeVisible = true
}

/// What the hosts share. The provider can be laid out while the reader is still
/// being pushed and the bar is not at its final place, and a pure move does not
/// lay it out again. Each surface therefore checks the bars' clearance against
/// its own, current position.
struct ReaderViewportContext: Equatable {
    let storage: ReaderViewportStorage
    let measured: ReaderViewportClearance
    /// Changes when the reader only moved, so the surfaces measure again.
    let revision: Int

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.storage === rhs.storage && lhs.measured == rhs.measured && lhs.revision == rhs.revision
    }

    @MainActor
    func clearance(region: CGRect, bottomInset: CGFloat) -> ReaderViewportClearance {
        // The bottom may include narration here; only the provider sees it alone.
        storage.memory.clearance(for: ReaderViewportMemory.Sample(
            top: region.minY, bottom: bottomInset, width: region.width,
            chromeVisible: storage.isChromeVisible, bottomIsOccupied: true))
    }
}

private struct ReaderViewportContextKey: EnvironmentKey {
    static let defaultValue: ReaderViewportContext? = nil
}

extension EnvironmentValues {
    /// nil outside the reader container (previews, standalone hosts).
    var readerViewport: ReaderViewportContext? {
        get { self[ReaderViewportContextKey.self] }
        set { self[ReaderViewportContextKey.self] = newValue }
    }
}

/// Measures the bars once for every format host below it.
struct ReaderViewportProvider: ViewModifier {
    let isChromeVisible: Bool
    // Reference-only memoization: the value is derived during layout and must
    // not publish a state change from there.
    @State private var storage = ReaderViewportStorage()
    @State private var keyboardVisible = false
    @State private var revision = 0
    /// The document stays transparent over the page colour until the bars'
    /// clearance has held for a moment, so an opening book is not seen to jump.
    @State private var isSettled = false

    private func measure(_ region: CGRect, bottom: CGFloat) -> ReaderViewportContext {
        storage.isChromeVisible = isChromeVisible
        let clearance = storage.memory.clearance(for: ReaderViewportMemory.Sample(
            top: region.minY, bottom: bottom, width: region.width,
            chromeVisible: isChromeVisible,
            bottomIsOccupied: keyboardVisible))
        return ReaderViewportContext(storage: storage, measured: clearance, revision: revision)
    }

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let context = measure(proxy.frame(in: .global), bottom: proxy.safeAreaInsets.bottom)
            content
                .frame(width: proxy.size.width, height: proxy.size.height)
                .environment(\.readerViewport, context)
                .opacity(isSettled ? 1 : 0)
                .task(id: context.measured) {
                    guard !isSettled else { return }
                    do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                    isSettled = true
                }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .global).minY
        } action: { _ in
            revision &+= 1
        }
        .onReceive(NotificationCenter.default.publisher(
            for: UIResponder.keyboardWillShowNotification)) { _ in keyboardVisible = true }
        .onReceive(NotificationCenter.default.publisher(
            for: UIResponder.keyboardDidHideNotification)) { _ in keyboardVisible = false }
    }
}

/// Places a document at a frame that showing or hiding the bars cannot change.
struct ReaderViewportSurface<Content: View>: View {
    let extent: ReaderViewportGeometry.Extent
    /// True while the narration bar occupies the bottom of the reader.
    var endsAtRegion = false
    @ViewBuilder let content: (ReaderViewportClearance) -> Content
    @Environment(\.readerViewport) private var viewport

    var body: some View {
        GeometryReader { proxy in
            let region = proxy.frame(in: .global)
            let bottom = proxy.safeAreaInsets.bottom
            let clearance = viewport?.clearance(region: region, bottomInset: bottom)
                ?? ReaderViewportClearance(top: max(0, region.minY), bottom: bottom)
            let span = ReaderViewportGeometry.span(extent, region: region, bottomInset: bottom,
                clearance: clearance, endsAtRegion: endsAtRegion)
            content(ReaderViewportClearance(top: clearance.top,
                                            bottom: endsAtRegion ? 0 : clearance.bottom))
                .frame(width: proxy.size.width, height: span.height)
                .offset(y: span.minY - region.minY)
        }
    }
}

/// Keeps scrolled text from running through the clock and battery.
struct ReaderStatusAreaBackdrop: View {
    let color: Color
    @Environment(\.readerFloatingBars) private var bars

    var body: some View {
        // Under floating bars the text shows through up to the top of the screen.
        if bars != .shown { backdrop }
    }

    private var backdrop: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 0)
                .background(color, ignoresSafeAreaEdges: .top)
            Spacer(minLength: 0)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Resolves the reader's window, and with it the status bar, in the reader
/// theme while a reader is on screen. `preferredColorScheme` would do the same,
/// but fed a layout loop through the toolbar preferences (cf3c5917).
struct ReaderWindowAppearance: UIViewControllerRepresentable {
    let theme: ReaderThemeV2

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.style = theme.isDark ? .dark : .light
    }

    /// One entry per window. A newer reader takes the entry over, so the older
    /// one's late dismissal cannot undo it, and the first original value stays.
    @MainActor
    final class Ledger {
        static let shared = Ledger()
        private final class Entry {
            let original: UIUserInterfaceStyle
            weak var owner: AnyObject?
            init(original: UIUserInterfaceStyle) { self.original = original }
        }
        private let entries = NSMapTable<UIWindow, Entry>.weakToStrongObjects()

        func apply(_ style: UIUserInterfaceStyle, to window: UIWindow, owner: AnyObject) {
            let entry = entries.object(forKey: window)
                ?? Entry(original: window.overrideUserInterfaceStyle)
            entry.owner = owner
            entries.setObject(entry, forKey: window)
            if window.overrideUserInterfaceStyle != style {
                window.overrideUserInterfaceStyle = style
            }
        }

        /// Returns whether no reader styles the window any more.
        @discardableResult
        func restore(_ window: UIWindow, owner: AnyObject) -> Bool {
            guard let entry = entries.object(forKey: window),
                  entry.owner === owner || entry.owner == nil else { return false }
            entries.removeObject(forKey: window)
            window.overrideUserInterfaceStyle = entry.original
            return true
        }
    }

    final class Controller: UIViewController {
        var style = UIUserInterfaceStyle.unspecified {
            didSet { if style != oldValue { apply() } }
        }
        private weak var styledWindow: UIWindow?
        private var isOnScreen = false

        override func loadView() {
            let view = UIView()
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            view.backgroundColor = .clear
            self.view = view
        }

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            isOnScreen = true
            apply()
        }

        // At the start of a pop, so the library slides in as itself. A
        // cancelled back swipe appears again.
        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            isOnScreen = false
            if let styledWindow, Ledger.shared.restore(styledWindow, owner: self) {
                publishToLaunchOverride(nil)
            }
            styledWindow = nil
        }

        private func apply() {
            guard isOnScreen, style != .unspecified, let window = view.window else { return }
            Ledger.shared.apply(style, to: window, owner: self)
            styledWindow = window
            publishToLaunchOverride(style == .dark ? .dark : .light)
        }

        private func publishToLaunchOverride(_ scheme: ColorScheme?) {
#if DEBUG
            // Not inside the SwiftUI update or UIKit transition calling this.
            Task { @MainActor in
                if ReaderLaunchAppearance.shared.scheme != scheme {
                    ReaderLaunchAppearance.shared.scheme = scheme
                }
            }
#endif
        }
    }
}

#if DEBUG
/// `--force-dark` / `--force-light` stand in for the system appearance, but a
/// root `preferredColorScheme` outranks a window's style, which the system
/// appearance does not. `TestLaunchModifier` lets an open reader win here.
@MainActor @Observable
final class ReaderLaunchAppearance {
    static let shared = ReaderLaunchAppearance()
    var scheme: ColorScheme?

    /// Without a launch override nothing is forced, as in a release build.
    static func resolve(launch: ColorScheme?, reader: ColorScheme?) -> ColorScheme? {
        launch == nil ? nil : (reader ?? launch)
    }
}
#endif

/// Whether the bars float over a scrolling document. Pages that end between the bars keep solid
/// ones: a transparent bar would have nothing to show there. See decision 0003.
enum ReaderFloatingBars {
    case none, shown, hidden

    var float: Bool { self != .none }

    static func resolve(format: BookFormat, layout: EPUBLayoutPreference, textCanBePaged: Bool,
                        pdfReadingView: Bool, chromeVisible: Bool) -> ReaderFloatingBars {
        let scrolls: Bool
        switch format {
        case .pdf: scrolls = !pdfReadingView
        // A text too large to be paged scrolls whatever the setting says.
        case .txt: scrolls = layout == .scroll || !textCanBePaged
        case .md, .epub: scrolls = layout == .scroll
        default: scrolls = false
        }
        guard scrolls else { return .none }
        return chromeVisible ? .shown : .hidden
    }

    /// The automatic edge style fills the bar with the page colour. The soft one blurs the text
    /// behind it, and reaches lower, so it is used only while the bars are there.
    @MainActor func applyEdgeEffect(to scroll: UIScrollView) {
        let style: UIScrollEdgeEffect.Style = self == .shown ? .soft : .automatic
        if scroll.topEdgeEffect.style != style { scroll.topEdgeEffect.style = style }
    }

    /// A web page keeps the old theme's colour in the edge under the bar until it is scrolled.
    /// The edge has to be away for a drawn frame: hidden and shown in one pass, it stays as it was.
    /// WebKit tints the edge with the colour under the page, which it may update late, so an opaque
    /// page's new colour is handed to it.
    @MainActor private static func redrawTopEdge(in view: UIView, pageColor: UIColor?) async {
        let scrolls = scrollViews(in: view)
        for scroll in scrolls {
            (scroll.superview as? WKWebView)?.underPageBackgroundColor = pageColor
        }
        let edges = scrolls.map(\.topEdgeEffect).filter { !$0.isHidden }
        edges.forEach { $0.isHidden = true }
        try? await Task.sleep(for: .milliseconds(80))
        edges.forEach { $0.isHidden = false }
    }

    /// Call this once the page has been told its new colour. WebKit can still take a while to draw
    /// it on a busy device, and the edge then keeps the old one, so it is redrawn again later.
    @MainActor static func redrawTopEdgeAfterThemeChange(
        in view: UIView, pageColor: UIColor?, isCurrent: () -> Bool
    ) async {
        for delay in [0, 300, 1200] {
            if delay > 0 { try? await Task.sleep(for: .milliseconds(delay)) }
            guard isCurrent() else { return }
            await redrawTopEdge(in: view, pageColor: pageColor)
        }
    }

    @MainActor private static func scrollViews(in view: UIView) -> [UIScrollView] {
        (view as? UIScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews)
    }
}

private struct ReaderFloatingBarsKey: EnvironmentKey {
    static let defaultValue = ReaderFloatingBars.none
}

extension EnvironmentValues {
    var readerFloatingBars: ReaderFloatingBars {
        get { self[ReaderFloatingBarsKey.self] }
        set { self[ReaderFloatingBarsKey.self] = newValue }
    }
}

/// The native bars follow the reader theme, not the app appearance.
struct ReaderBarAppearance: ViewModifier {
    let theme: ReaderThemeV2
    let pageColor: UIColor
    /// The document runs beneath floating glass buttons, as in Apple Books. The bar has no surface
    /// of its own; the scroll view's edge effect keeps its title legible.
    let overlaysPages: Bool

    private var barStyle: AnyShapeStyle {
        overlaysPages ? AnyShapeStyle(.clear) : AnyShapeStyle(Color(pageColor))
    }

    func body(content: Content) -> some View {
        content
            .toolbarBackground(barStyle, for: .navigationBar)
            .toolbarBackgroundVisibility(overlaysPages ? .hidden : .visible, for: .navigationBar)
            .toolbarColorScheme(theme.preferredColorScheme, for: .navigationBar, .bottomBar)
    }
}
#endif
