// Readr's Marginalia presentation language, adapted to VReader's complete UI.
// Reference/attribution: docs/readr-ui/DESIGN_CATALOG.md and READR_NOTICE.md.
// This namespace contains appearance only; it never changes reader preferences.

import SwiftUI
import UIKit

enum ReadrDesign {
    static let canvas = adaptive(light: 0xEFEBE1, dark: 0x131109)
    static let paper = adaptive(light: 0xFAF7F0, dark: 0x1E1B14)
    static let elevated = adaptive(light: 0xFFFFFF, dark: 0x282419)
    static let ink = adaptive(light: 0x26221C, dark: 0xE7E0D1)
    // The slightly stronger secondary light ink retains legibility at small sizes.
    static let muted = adaptive(light: 0x71695D, dark: 0xADA493)
    // Small metadata is readable text, so keep it above 4.5:1 on the canvas.
    static let faint = adaptive(light: 0x71695D, dark: 0x9C9483)
    static let line = adaptive(light: 0x26221C, dark: 0xE7E0D1, alpha: 0.14)
    static let iris = adaptive(light: 0x5B57C7, dark: 0x938EE9)
    static let sage = adaptive(light: 0x4D6953, dark: 0x9EB49B)
    static let aiGlyph = "✦"
    static let noteGlyph = "❋"
    static let coverRadius: CGFloat = 6
    static let cardRadius: CGFloat = 12
    static let controlRadius: CGFloat = 8
    static let minimumTarget: CGFloat = 44

    static func color(_ hex: UInt32, alpha: CGFloat = 1) -> Color {
        Color(uiColor: uiColor(hex, alpha: alpha))
    }

    static func uiColor(_ hex: UInt32, alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xff) / 255,
                green: CGFloat((hex >> 8) & 0xff) / 255,
                blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
    }

    private static func adaptive(
        light: UInt32, dark: UInt32, alpha: CGFloat = 1
    ) -> Color {
        Color(uiColor: UIColor { traits in
            uiColor(traits.userInterfaceStyle == .dark ? dark : light, alpha: alpha)
        })
    }
}

/// Quiet ink button used for primary non-AI actions (Import, Continue).
struct ReadrPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .readrSans(13, weight: .semibold, relativeTo: .callout)
            .padding(.horizontal, 18)
            .frame(minHeight: ReadrDesign.minimumTarget)
            .foregroundStyle(ReadrDesign.paper)
            .background(ReadrDesign.ink, in: Capsule())
            .opacity(!isEnabled ? 0.45 : configuration.isPressed ? 0.78 : 1)
    }
}

/// Applies the same paper treatment to system forms without replacing controls.
struct ReadrFormStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(ReadrDesign.canvas)
            .foregroundStyle(ReadrDesign.ink)
            .toolbarBackground(ReadrDesign.canvas, for: .navigationBar)
            .tint(ReadrDesign.ink)
    }
}


/// Insets for custom bars, measured in their own attached UIKit window.
/// System window controls and status-bar changes never alter reader-engine insets.
struct ReadrWindowBarInsets: Equatable {
    let top: CGFloat
    let left: CGFloat
    let right: CGFloat

    static let zero = ReadrWindowBarInsets(top: 0, left: 0, right: 0)

    func horizontalPadding(minimum: CGFloat, layoutDirection: LayoutDirection) -> EdgeInsets {
        let physicalLeft = max(minimum, left)
        let physicalRight = max(minimum, right)
        return EdgeInsets(
            top: 0,
            leading: layoutDirection == .rightToLeft ? physicalRight : physicalLeft,
            bottom: 0,
            trailing: layoutDirection == .rightToLeft ? physicalLeft : physicalRight
        )
    }
}

/// Measure the full bar bounds, outside its inset control row, to avoid feedback.
/// UIKit's horizontal corner adaptation excludes the native iPad window controls.
struct ReadrWindowBarProbe: UIViewRepresentable {
    let onChange: (ReadrWindowBarInsets) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView(frame: .zero)
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.onChange = onChange
        view.setNeedsLayout()
    }

    final class ProbeView: UIView {
        var onChange: ((ReadrWindowBarInsets) -> Void)?
        private var pendingInsets: ReadrWindowBarInsets?
        private weak var pendingWindow: UIWindow?
        private var deliveredInsets: ReadrWindowBarInsets?
        private var deliveryScheduled = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            configure()
        }

        required init?(coder: NSCoder) {
            super.init(coder: coder)
            configure()
        }

        private func configure() {
            backgroundColor = .clear
            isOpaque = false
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            accessibilityElementsHidden = true
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            pendingInsets = nil
            pendingWindow = nil
            deliveredInsets = nil
            setNeedsLayout()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            setNeedsLayout()
        }

        override func layoutMarginsDidChange() {
            super.layoutMarginsDidChange()
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let attachedWindow = window, bounds.width > 0 else { return }
            #if targetEnvironment(macCatalyst)
            let margins = layoutMargins
            #else
            let margins = edgeInsets(for: .margins(cornerAdaptation: .horizontal))
            #endif
            let value = ReadrWindowBarInsets(
                top: max(0, attachedWindow.safeAreaInsets.top),
                left: max(0, margins.left),
                right: max(0, margins.right)
            )
            pendingInsets = value
            pendingWindow = attachedWindow
            guard !deliveryScheduled, value != deliveredInsets else { return }
            deliveryScheduled = true
            // SwiftUI state must not be changed during UIKit's layout/update pass.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.deliveryScheduled = false
                guard let currentWindow = self.window,
                      let measuredWindow = self.pendingWindow,
                      currentWindow === measuredWindow,
                      let latest = self.pendingInsets,
                      latest != self.deliveredInsets else { return }
                self.deliveredInsets = latest
                self.onChange?(latest)
            }
        }
    }
}
