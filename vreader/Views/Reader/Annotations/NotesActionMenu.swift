// Purpose: Bug #249 / GH #1080 — the ⋯ button + action-menu surfaces for
// `HighlightsSheet`'s cards, translated from the committed design
// `dev-docs/designs/vreader-fidelity-v1/project/vreader-notes-delete.jsx`.
//
// This file holds the menu-side pieces (all SHEET-driven — state lives on
// `HighlightsSheet`):
//   - `NotesActionKind` — the highlight-vs-standalone distinction the labels
//     and confirm copy switch on (`'highlight'` / `'standalone'`).
//   - `NotesDeleteInk` — the shared destructive / amber inks (identical to
//     `HighlightPopoverDeleteConfirm`'s, so the review-sheet and in-reader
//     delete surfaces match).
//   - `NotesMoreButton` — the trailing ⋯ icon button in each card's meta row
//     (JSX `NotesMoreButton`). The canonical, discoverable, accessible
//     affordance.
//   - `NotesActionMenu` — the Edit · Copy · Delete popover anchored to the ⋯
//     button (JSX `NotesActionMenu`). Delete carries destructive ink + a
//     divider above it.
//
// The body-replacement / trailing surfaces (`NotesDeleteConfirm`,
// `NotesRowError`, `NotesSwipeActions`) live in `NotesDeleteConfirm.swift`.
//
// @coordinates-with: HighlightAnnotationCard.swift, HighlightsSheet.swift,
//   NotesDeleteConfirm.swift, NotesRowState.swift,
//   HighlightPopoverDeleteConfirm.swift, ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-notes-delete.jsx`

import Foundation

/// Positions the menu in the visible scroll viewport around the More button.
enum NotesActionMenuGeometry {
    static let maxWidth: CGFloat = 184
    static let edgeInset: CGFloat = 4
    private static let anchorGap: CGFloat = 4

    static func frame(anchoredTo anchor: CGRect, menuSize: CGSize,
                      viewport: CGRect, isRightToLeft: Bool) -> CGRect {
        let available = viewport.insetBy(
            dx: min(edgeInset, viewport.width / 2),
            dy: min(edgeInset, viewport.height / 2)
        )
        let width = min(menuSize.width, available.width)
        let height = min(menuSize.height, available.height)
        let below = anchor.maxY + anchorGap
        let above = anchor.minY - anchorGap
        let belowSpace = available.maxY - below
        let aboveSpace = above - available.minY
        let preferredY = belowSpace >= height || belowSpace >= aboveSpace ? below : above - height
        let preferredX = isRightToLeft ? anchor.minX : anchor.maxX - width
        return CGRect(
            x: min(max(preferredX, available.minX), available.maxX - width),
            y: min(max(preferredY, available.minY), available.maxY - height),
            width: width, height: height
        )
    }
}

#if canImport(UIKit)
import SwiftUI
import UIKit

struct NotesActionMenuAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

/// Measures scaled menu content before placing it in the viewport.
struct NotesActionMenuPlacement: Layout {
    let source: CGRect

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                       subviews: Subviews, cache: inout ()) {
        guard let menu = subviews.first else { return }
        let width = max(0, min(NotesActionMenuGeometry.maxWidth,
                               bounds.width - 2 * NotesActionMenuGeometry.edgeInset))
        let size = menu.sizeThatFits(ProposedViewSize(width: width, height: nil))
        let isRightToLeft = subviews.layoutDirection == .rightToLeft
        let frame = NotesActionMenuGeometry.frame(anchoredTo: source, menuSize: size,
            viewport: CGRect(origin: .zero, size: bounds.size), isRightToLeft: isRightToLeft)
        // The resolved anchor is in physical coordinates. SwiftUI mirrors
        // placements in an RTL layout, so pass the corresponding logical x.
        let x = isRightToLeft ? bounds.width - frame.midX : frame.midX
        menu.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + frame.midY),
                   anchor: .center, proposal: ProposedViewSize(frame.size))
    }
}

/// Which card kind a notes-row action applies to — drives the menu labels
/// and the confirm-strip copy (JSX `kind`).
enum NotesActionKind: Equatable, Sendable {
    case highlight
    case standalone
}

// MARK: - Shared destructive ink

/// The destructive ink the delete affordance uses — pinned to the committed
/// design's `ndDanger(t)` (and identical to `HighlightPopoverDeleteConfirm`'s
/// `dangerColor`, so the review-sheet and in-reader-popover delete surfaces
/// match exactly).
enum NotesDeleteInk {
    static func danger(_ theme: ReaderThemeV2) -> Color {
        Color(theme.isDark
            ? UIColor(red: 0.91, green: 0.56, blue: 0.56, alpha: 1)   // #e89090
            : UIColor(red: 0.66, green: 0.23, blue: 0.23, alpha: 1))  // #a83a3a
    }

    /// The swipe-drawer Edit cell's amber — the design's `ndAmber(t)`.
    static func amber(_ theme: ReaderThemeV2) -> Color {
        Color(theme.isDark
            ? UIColor(red: 0.878, green: 0.659, blue: 0.353, alpha: 1) // #e0a85a
            : UIColor(red: 0.659, green: 0.455, blue: 0.165, alpha: 1)) // #a8742a
    }
}

// MARK: - Trailing ⋯ button

/// The trailing ⋯ icon button — the canonical visible affordance. Lives in
/// the meta row AFTER the date as a 28×28 target (the design's
/// `NotesMoreButton`). Stays visible at rest so it's discoverable on a touch
/// device; sized to a 44×44 hit target via `.contentShape` for the HIG /
/// accessibility minimum while keeping the designed 16pt glyph.
struct NotesMoreButton: View {
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }
    let theme: ReaderThemeV2
    let isActive: Bool
    let accessibilityLabel: String
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.muted)
                .frame(width: 28, height: 28)
                .background(
                    Circle().fill(activeBackground)
                )
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(isActive ? "Expanded" : "Collapsed")
        .accessibilityIdentifier("notesRowMoreButton")
        .anchorPreference(key: NotesActionMenuAnchorKey.self, value: .bounds) {
            isActive ? $0 : nil
        }
    }

    private var activeBackground: Color {
        guard isActive else { return .clear }
        return palette.ink.opacity(theme.isDark ? 0.10 : 0.07)
    }
}

// MARK: - Action menu (Edit · Copy · Delete)

/// The small popover anchored to the ⋯ button — three items, Delete last
/// with destructive ink and a divider above it (the design's
/// `NotesActionMenu`). Labels switch on `kind`.
struct NotesActionMenu: View {
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }
    let theme: ReaderThemeV2
    let kind: NotesActionKind
    let onEdit: () -> Void
    let onCopy: () -> Void
    let onDelete: () -> Void

    private var editLabel: String { kind == .standalone ? String(localized: "Edit note") : String(localized: "Edit note…") }
    private var copyLabel: String { kind == .standalone ? String(localized: "Copy note") : String(localized: "Copy quote") }
    private var deleteLabel: String { kind == .standalone ? String(localized: "Delete note") : String(localized: "Delete highlight") }

    var body: some View {
        ViewThatFits(in: .vertical) {
            menuItems.fixedSize(horizontal: false, vertical: true)
            ScrollView { menuItems }
        }
        .frame(maxWidth: NotesActionMenuGeometry.maxWidth)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(palette.elevated)
                .shadow(color: .black.opacity(0.14), radius: 14, x: 0, y: 6)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(palette.line, lineWidth: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notesActionMenu")
    }

    private var menuItems: some View {
        VStack(spacing: 0) {
            menuItem(editLabel, systemImage: "pencil", action: onEdit,
                     identifier: "notesActionEdit")
            menuItem(copyLabel, systemImage: "doc.on.doc", action: onCopy,
                     identifier: "notesActionCopy")
            menuItem(deleteLabel, systemImage: "trash", action: onDelete,
                     isDestructive: true, hasDivider: true,
                     identifier: "notesActionDelete")
        }
    }

    @ViewBuilder
    private func menuItem(
        _ label: String,
        systemImage: String,
        action: @escaping () -> Void,
        isDestructive: Bool = false,
        hasDivider: Bool = false,
        identifier: String
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: systemImage)
                    .font(.system(size: 15))
                    .frame(width: 18)
                Text(label)
                    .readrSans(13.5, weight: isDestructive ? .semibold : .medium,
                                           relativeTo: .callout)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(isDestructive ? NotesDeleteInk.danger(theme) : palette.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .overlay(alignment: .top) {
                if hasDivider {
                    Rectangle().fill(palette.line).frame(height: 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

}

#endif
