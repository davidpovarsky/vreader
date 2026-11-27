// Purpose: The persistent ~40px context bar docked directly above the Chat
// composer (Feature #86 WI-3, design #1455). WI-3 renders the left **scope chip**
// (tap → ChatScopeMenu); WI-4 adds the right **sources chip**. The bar shares the
// composer's top rule and never scrolls away — scope is a thread-wide property,
// not a one-shot like the Summarize chips.
//
// The scope chip is a quiet outline pill: a Sparkle accent glyph, the muted
// "Context" label, the bold current-scope name, and a chevron. It tints to a
// faint accent wash only while its menu is open (accent discipline — the bar is
// permanently docked, so it can't shout).
//
// @coordinates-with: ChatScopeMenu.swift, AIChatView.swift, ChatContextScope.swift,
//   ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/chat-context-artboards.jsx`

#if canImport(UIKit)
import SwiftUI

/// The Chat context bar: a left scope chip + a right sources chip (Feature #86
/// WI-3 + WI-4).
struct ChatContextBar: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let scope: ChatContextScope
    let theme: ReaderThemeV2
    /// Whether the scope menu is currently open (drives the chip's accent wash).
    let isScopeMenuOpen: Bool
    /// Tapped the scope chip.
    let onScopeTap: () -> Void
    /// Number of toggled-on source kinds (the green badge; 0 ⇒ "Off").
    let sourcesCount: Int
    /// Whether the sources menu is currently open.
    let isSourcesMenuOpen: Bool
    /// Tapped the sources chip.
    let onSourcesTap: () -> Void

    static let scopeChipIdentifier = "chatContextScopeChip"
    static let sourcesChipIdentifier = "chatContextSourcesChip"

    /// The "on" green — matches `PillSwitch` ON across the app (design `#3a6a5a`).
    static let accentGreen = UIColor(red: 0x3a / 255, green: 0x6a / 255, blue: 0x5a / 255, alpha: 1)

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                stackedChips
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        scopeChip
                        Spacer(minLength: 8)
                        sourcesChip
                    }
                    stackedChips
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 9)
        .padding(.bottom, 2)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(ReadrPalette(theme: theme).line)
                .frame(height: 0.5)
        }
        .accessibilityIdentifier("chatContextBar")
    }

    private var stackedChips: some View {
        VStack(alignment: .leading, spacing: 4) {
            scopeChip
            sourcesChip
        }
    }

    @ViewBuilder
    private var sourcesChip: some View {
        let on = sourcesCount > 0
        Button(action: onSourcesTap) {
            HStack(spacing: 6) {
                Image(systemName: "note.text")
                    .readrSans(12, weight: .regular)
                    .foregroundStyle(on ? ReadrPalette(theme: theme).iris : ReadrPalette(theme: theme).muted)
                Text("Sources")
                    .readrSans(12.5, weight: .medium)
                    .foregroundStyle(on ? ReadrPalette(theme: theme).ink : ReadrPalette(theme: theme).muted)
                if on {
                    Text("\(sourcesCount)")
                        .readrSans(11, weight: .bold)
                        .foregroundStyle(ReadrPalette(theme: theme).onIris)
                        .frame(minWidth: 16)
                        .padding(.horizontal, 3)
                        .frame(minHeight: 16)
                        .background(Capsule().fill(ReadrPalette(theme: theme).iris))
                } else {
                    Text("Off")
                        .readrSans(12)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                }
            }
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize,
                       vertical: dynamicTypeSize.isAccessibilitySize)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color(sourcesChipFill(on: on))))
            .overlay(
                Capsule().stroke(
                    isSourcesMenuOpen ? ReadrPalette(theme: theme).iris : ReadrPalette(theme: theme).line,
                    lineWidth: 1
                )
            )
            .frame(minHeight: ReadrDesign.minimumTarget)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(Self.sourcesChipIdentifier)
        .accessibilityLabel(on ? "Chat sources: \(sourcesCount) on" : "Chat sources: off")
    }

    /// Soft green wash when any source is on; transparent when all off.
    private func sourcesChipFill(on: Bool) -> UIColor {
        guard on else { return .clear }
        return UIColor(ReadrPalette(theme: theme).iris).withAlphaComponent(0.10)
    }

    @ViewBuilder
    private var scopeChip: some View {
        Button(action: onScopeTap) {
            HStack(spacing: 6) {
                Text(ReadrDesign.aiGlyph)
                    .readrSans(12, weight: .semibold)
                    .foregroundStyle(ReadrPalette(theme: theme).iris)
                Text("Context")
                    .readrSans(12, weight: .medium)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                Text(scope.displayName)
                    .readrSans(12.5, weight: .semibold)
                    .foregroundStyle(ReadrPalette(theme: theme).ink)
                Image(systemName: isScopeMenuOpen ? "chevron.up" : "chevron.down")
                    .readrSans(10, weight: .semibold)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
            }
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize,
                       vertical: dynamicTypeSize.isAccessibilitySize)
            .padding(.leading, 11)
            .padding(.trailing, 10)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(Color(chipFill))
            )
            .overlay(
                Capsule().stroke(
                    isScopeMenuOpen ? ReadrPalette(theme: theme).iris : ReadrPalette(theme: theme).line,
                    lineWidth: 1
                )
            )
            .frame(minHeight: ReadrDesign.minimumTarget)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(Self.scopeChipIdentifier)
        .accessibilityLabel("Chat context scope: \(scope.displayName)")
    }

    /// Transparent at rest; a faint accent wash while the menu is open.
    private var chipFill: UIColor {
        guard isScopeMenuOpen else { return .clear }
        return UIColor(ReadrPalette(theme: theme).iris).withAlphaComponent(0.10)
    }
}
#endif
