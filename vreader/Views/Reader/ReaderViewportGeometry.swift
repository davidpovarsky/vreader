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

/// Space the shown bars (and the device's own safe area) need at each end.
struct ReaderViewportClearance: Equatable, Sendable {
    var top: CGFloat
    var bottom: CGFloat
    static let zero = ReaderViewportClearance(top: 0, bottom: 0)
}

/// Remembers the shown bars' clearance for one window size.
struct ReaderViewportMemory {
    struct Sample: Equatable {
        /// Top of the safe region, in window coordinates.
        let top: CGFloat
        /// Distance from the safe region to the window's bottom edge.
        let bottom: CGFloat
        let width: CGFloat
        let windowHeight: CGFloat
        let chromeVisible: Bool
        /// The keyboard is part of the bottom inset, but is not a reader bar.
        let keyboardVisible: Bool

        var isUsable: Bool {
            top.isFinite && bottom.isFinite && width.isFinite && windowHeight.isFinite
                && width > 0 && windowHeight > 0
        }
    }

    private var size: CGSize?
    private var value = ReaderViewportClearance.zero
    private var lowest = ReaderViewportClearance.zero

    mutating func clearance(for sample: Sample) -> ReaderViewportClearance {
        guard sample.isUsable else { return value }
        let top = max(0, sample.top)
        let bottom = sample.keyboardVisible ? nil : max(0, sample.bottom)
        let key = CGSize(width: sample.width.rounded(), height: sample.windowHeight.rounded())
        guard size == key else {
            // Rotated or resized. While the bars are hidden their height is
            // only known from the previous size.
            let hiddenBars = sample.chromeVisible || size == nil
                ? ReaderViewportClearance.zero
                : ReaderViewportClearance(top: value.top - lowest.top,
                                          bottom: value.bottom - lowest.bottom)
            size = key
            lowest = ReaderViewportClearance(top: top, bottom: bottom ?? lowest.bottom)
            value = ReaderViewportClearance(top: lowest.top + hiddenBars.top,
                                            bottom: lowest.bottom + hiddenBars.bottom)
            return value
        }
        lowest.top = min(lowest.top, top)
        value.top = max(value.top, top)
        if let bottom {
            lowest.bottom = min(lowest.bottom, bottom)
            value.bottom = max(value.bottom, bottom)
        }
        return value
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

    /// PDFKit may need a larger inset to centre a short document. Our own
    /// earlier value is replaced, for example after rotation.
    static func reservedInset(current: CGFloat, applied: CGFloat?, wanted: CGFloat) -> CGFloat {
        current == applied ? wanted : max(current, wanted)
    }
}

private struct ReaderViewportClearanceKey: EnvironmentKey {
    static let defaultValue: ReaderViewportClearance? = nil
}

extension EnvironmentValues {
    /// nil outside the reader container (previews, standalone hosts).
    var readerViewportClearance: ReaderViewportClearance? {
        get { self[ReaderViewportClearanceKey.self] }
        set { self[ReaderViewportClearanceKey.self] = newValue }
    }
}

/// Measures the bars once for every format host below it.
struct ReaderViewportProvider: ViewModifier {
    @MainActor private final class Storage {
        var memory = ReaderViewportMemory()
    }

    let isChromeVisible: Bool
    // Reference-only memoization: the value is derived during layout and must
    // not publish a state change from there.
    @State private var storage = Storage()
    @State private var keyboardVisible = false

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let region = proxy.frame(in: .global)
            let bottom = proxy.safeAreaInsets.bottom
            let clearance = storage.memory.clearance(for: ReaderViewportMemory.Sample(
                top: region.minY, bottom: bottom, width: region.width,
                windowHeight: region.maxY + bottom, chromeVisible: isChromeVisible,
                keyboardVisible: keyboardVisible))
            content
                .frame(width: proxy.size.width, height: proxy.size.height)
                .environment(\.readerViewportClearance, clearance)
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
    @Environment(\.readerViewportClearance) private var measured

    var body: some View {
        GeometryReader { proxy in
            let region = proxy.frame(in: .global)
            let bottom = proxy.safeAreaInsets.bottom
            let clearance = measured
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

    var body: some View {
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

/// The native bars follow the reader theme, not the app appearance.
struct ReaderBarAppearance: ViewModifier {
    let theme: ReaderThemeV2
    let pageColor: UIColor
    /// Original PDF pages show through a translucent bar.
    let overlaysPages: Bool

    private var barStyle: AnyShapeStyle {
        overlaysPages ? AnyShapeStyle(.regularMaterial)
            : AnyShapeStyle(Color(pageColor))
    }

    func body(content: Content) -> some View {
        content
            .toolbarBackground(barStyle, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
            .toolbarColorScheme(theme.preferredColorScheme, for: .navigationBar, .bottomBar)
    }
}
#endif
