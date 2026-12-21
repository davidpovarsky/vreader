// Adapted from NookiOS/RootView.swift, 1203-1439 at 29def665f25b265ea896926a4702b9120540e5c8.
// MIT, see Vendor/NookKit/LICENSE.
// The publishing button is left out: this app has no publishing account.
import SwiftUI
import UIKit

/// Hides the system tab bar wherever the custom liquid-glass bar replaces it
/// (iOS 26); earlier systems keep the native bar untouched.
struct NativeTabBarHider: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.toolbarVisibility(.hidden, for: .tabBar)
        } else {
            content
        }
    }
}

/// Reserves the custom tab bar's footprint as a bottom safe-area inset.
/// Applied to each screen's content INSIDE its NavigationStack — insets added
/// outside the stack (on the tab child or the TabView) don't reliably reach
/// the nested scroll views and fixed bottom content, which left Settings
/// buttons and list tails covered by the floating bar. Collapses to zero
/// whenever the bar is away (reader/detail pushes). No-op below iOS 26 and
/// where `enabled` is false (the iPad settings sheet).
struct TabBarInset: ViewModifier {
    var enabled: Bool = true
    @Environment(TabBarChrome.self) private var chrome

    /// The expanded bar's visual footprint: 44pt items + 8pt capsule padding
    /// + 6pt breathing room.
    static let barFootprint: CGFloat = 58

    func body(content: Content) -> some View {
        if enabled, #available(iOS 26, *) {
            content.safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear
                    .frame(height: chrome.barHidden ? 0 : Self.barFootprint)
                    .allowsHitTesting(false)
                    .animation(.spring(response: 0.4, dampingFraction: 0.85), value: chrome.barHidden)
            }
        } else {
            content
        }
    }
}

/// Overlays the custom tab bar at the bottom of the shell (iOS 26); each tab
/// reserves its footprint via `NativeTabBarHider`, so content lays out above
/// it while still scrolling under the glass strip. Below iOS 26 this is a
/// no-op and the native bar stays. Pushing a reader or a Settings detail
/// dismisses the bar with a slide-down + shrink-away pop; popping brings it
/// back the same way.
struct LiquidGlassTabBarHost: ViewModifier {
    @Binding var selection: AppTab
    var onReselect: (AppTab) -> Void
    @Environment(TabBarChrome.self) private var chrome

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.overlay(alignment: .bottom) {
                ZStack {
                    if !chrome.barHidden {
                        LiquidGlassTabBar(
                            selection: $selection,
                            collapsed: chrome.collapsed,
                            onExpand: { chrome.expand() },
                            onReselect: onReselect
                        )
                        .transition(
                            .move(edge: .bottom)
                                .combined(with: .scale(scale: 0.6, anchor: .bottom))
                                .combined(with: .opacity)
                        )
                    }
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: chrome.barHidden)
            }
        } else {
            content
        }
    }
}

/// The custom bottom bar, Instagram-on-iOS-26 style: a liquid-glass capsule
/// holding the tab icons, the selected item sitting on a solid (no-glass) pill
/// that slides between items like a segmented control. While the list scrolls
/// down the whole bar shrinks in place; scrolling up (or tapping it) restores
/// the full size.
@available(iOS 26, *)
private struct LiquidGlassTabBar: View {
    @Binding var selection: AppTab
    let collapsed: Bool
    var onExpand: () -> Void
    var onReselect: (AppTab) -> Void

    /// Bumped on taps that aren't a selection change (restoring the minimized
    /// bar, re-tap scroll-to-top) so they get their own impact haptic.
    @State private var tapFeedback = 0
    @Environment(\.layoutDirection) private var layoutDirection

    /// The pill slide: a low-damping spring for a chewy, overshooting settle.
    private static let selectionSpring = Animation.spring(response: 0.4, dampingFraction: 0.62)

    private static let tabOrder: [AppTab] = [.home, .feeds, .starred, .settings]
    private static let itemWidth: CGFloat = 74
    private static let itemHeight: CGFloat = 44
    private static let itemSpacing: CGFloat = 2

    var body: some View {
        GlassEffectContainer {
            HStack(spacing: 8) {
                tabRow
            }
        }
        // Scroll-down minimizes the bar in place (the whole capsule scales,
        // nothing rearranges); any touch or scroll-up restores it.
        .scaleEffect(collapsed ? 0.72 : 1, anchor: .bottom)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 2)
        // Hug the home indicator: sit right on the bottom safe-area edge.
        .padding(.bottom, 0)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: collapsed)
        // Haptics: crisp selection tick on tab changes; a light impact for the
        // non-selection taps (restore, re-tap scroll-to-top).
        .sensoryFeedback(.selection, trigger: selection)
        .sensoryFeedback(.impact(weight: .light), trigger: tapFeedback)
    }

    private var tabRow: some View {
        Group {
            HStack(spacing: Self.itemSpacing) {
                tabButton(.home, label: Text("Home", bundle: .module))
                tabButton(.feeds, label: Text("Feeds", bundle: .module))
                tabButton(.starred, label: Text("Starred", bundle: .module))
                tabButton(.settings, label: Text("Settings", bundle: .module))
            }
            // One pill translated between seats. A transform-only animation:
            // unlike matchedGeometryEffect (which re-laid-out all four buttons
            // — and thus recomposed the glass — on every spring frame, jamming
            // the same frames as the tab-content swap), an offset change
            // animates on the render server for near-free.
            .background(alignment: .leading) {
                Capsule()
                    .fill(Color(uiColor: .secondarySystemFill))
                    .frame(width: Self.itemWidth, height: Self.itemHeight)
                    .offset(x: selectionPillOffset)
            }
            .animation(Self.selectionSpring, value: selection)
            .padding(4)
            .glassEffect(.regular, in: Capsule())
        }
    }

    private func tabButton(_ tab: AppTab, label: Text) -> some View {
        Button {
            if collapsed {
                // A minimized bar's first tap just restores it, like the native
                // minimize; re-tap semantics apply only to the full-size bar.
                onExpand()
                if selection == tab { tapFeedback &+= 1 }
                selection = tab
            } else if selection == tab {
                tapFeedback &+= 1
                onReselect(tab)
            } else {
                selection = tab
            }
        } label: {
            icon(for: tab)
                .foregroundStyle(selection == tab ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: Self.itemWidth, height: Self.itemHeight)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier("nookTab_\(tab)")
        .accessibilityAddTraits(selection == tab ? [.isSelected] : [])
    }

    /// The selection pill's leading offset within the item row — the solid
    /// (no-glass) seat under the active tab, slid segmented-control style.
    private var selectionPillOffset: CGFloat {
        let index = CGFloat(Self.tabOrder.firstIndex(of: selection) ?? 0)
        let offset = index * (Self.itemWidth + Self.itemSpacing)
        // Host: an offset is not mirrored, and the leading seat is on the right in Hebrew.
        return layoutDirection == .rightToLeft ? -offset : offset
    }

    @ViewBuilder
    private func icon(for tab: AppTab) -> some View {
        switch tab {
        case .home:
            Image(uiImage: TabGlyph.nest).renderingMode(.template)
        case .feeds:
            Image(uiImage: TabGlyph.symbol(selection == .feeds ? "square.stack.fill" : "square.stack"))
                .renderingMode(.template)
        case .starred:
            Image(uiImage: TabGlyph.symbol(selection == .starred ? "star.fill" : "star"))
                .renderingMode(.template)
        case .settings:
            Image(uiImage: TabGlyph.symbol(selection == .settings ? "gearshape.fill" : "gearshape"))
                .renderingMode(.template)
        }
    }
}
