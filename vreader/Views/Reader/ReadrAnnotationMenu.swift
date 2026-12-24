// Adapted from readr-ai/readr, App/Views/Reader/AnnotationMenuView.swift
// at acfa21a0 (MIT; see docs/readr-ui/READR_NOTICE.md).
// The shared create/edit strip uses Readr's 19pt swatches, selected ring,
// quiet Note/Ask labels and Listen/Copy icons. VReader's extra actions live
// in the native overflow menu. Every action is owned by the existing host.
#if canImport(UIKit)
import SwiftUI

struct ReadrAnnotationMenuItem: Identifiable {
    let id: String
    let title: String
    let systemImage: String
    let action: () -> Void
}

struct ReadrAnnotationMenu: View {
    enum Mode {
        case create
        case edit(currentColor: NamedHighlightColor, hasNote: Bool)

        var currentColor: NamedHighlightColor? {
            if case let .edit(color, _) = self { return color }
            return nil
        }
        var hasNote: Bool {
            if case let .edit(_, hasNote) = self { return hasNote }
            return false
        }
    }

    let mode: Mode
    let theme: ReaderThemeV2
    let colorIdentifierPrefix: String
    let noteIdentifier: String
    let askIdentifier: String
    let listenIdentifier: String
    let copyIdentifier: String
    let moreIdentifier: String
    let removeIdentifier: String
    let pressedColor: NamedHighlightColor?
    let onHighlight: (NamedHighlightColor) -> Void
    let onNote: () -> Void
    let onAsk: (() -> Void)?
    let onListen: (() -> Void)?
    let onCopy: () -> Void
    let onRemove: (() -> Void)?
    let additionalItems: [ReadrAnnotationMenuItem]
    var showsAnnotationActions = true
    /// Off where the panel around the menu is already its surface.
    var drawsSurface = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                accessibleStrip
            } else {
                ViewThatFits(in: .horizontal) {
                    horizontalStrip.fixedSize(horizontal: true, vertical: false)
                    compactStrip
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(drawsSurface ? palette.elevated : .clear)
        .clipShape(RoundedRectangle(cornerRadius: drawsSurface ? 28 : 0, style: .continuous))
        .overlay {
            if drawsSurface {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(palette.line, lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
        }
    }

    private var horizontalStrip: some View {
        HStack(spacing: 8) {
            if showsAnnotationActions { colors }
            if let onRemove { removeButton(onRemove) }
            if showsAnnotationActions || onRemove != nil {
                Rectangle().fill(palette.line).frame(width: 1, height: 16)
            }
            primaryActions
        }
    }

    private var compactStrip: some View {
        VStack(spacing: 2) {
            if showsAnnotationActions || onRemove != nil {
                HStack(spacing: 4) {
                    if showsAnnotationActions { colors }
                    if let onRemove { removeButton(onRemove) }
                }
                Rectangle().fill(palette.line).frame(height: 0.5)
            }
            HStack(spacing: 4) { primaryActions }
        }
    }

    private var accessibleStrip: some View {
        VStack(spacing: 4) {
            if showsAnnotationActions { HStack(spacing: 0) { colors } }
            // Flow the real actions across full-width rows at large text sizes.
            // An adaptive grid containing a ViewBuilder with multiple controls
            // can overflow its last column and make the native More Menu inert.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) { primaryActions }
                VStack(spacing: 4) { primaryActions }
            }
            if let onRemove { removeButton(onRemove) }
        }
    }

    private var colors: some View {
        HStack(spacing: 0) {
            ForEach(NamedHighlightColor.allCases, id: \.self) { color in
                ReadrAnnotationColorButton(
                    color: color, selected: mode.currentColor == color,
                    pressed: pressedColor == color, theme: theme,
                    identifier: colorIdentifierPrefix + color.rawValue
                ) { onHighlight(color) }
            }
        }
    }

    @ViewBuilder
    private var primaryActions: some View {
        if showsAnnotationActions {
            Button(action: onNote) {
                Text(mode.hasNote ? "Edit Note" : "Note")
                    .font(.callout.weight(.medium))
                    .multilineTextAlignment(.center)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(palette.ink)
            .accessibilityIdentifier(noteIdentifier)
        }
        if let onAsk {
            Button(action: onAsk) {
                Text("\(ReadrDesign.aiGlyph) Ask")
                    .font(.callout.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(palette.iris)
            .accessibilityLabel("Ask")
            .accessibilityIdentifier(askIdentifier)
        }
        if let onListen {
            iconButton(showsAnnotationActions ? "Listen from here" : "Read selected text",
                systemImage: "headphones", identifier: listenIdentifier, action: onListen)
        }
        iconButton("Copy", systemImage: "doc.on.doc", identifier: copyIdentifier, action: onCopy)
        if !additionalItems.isEmpty {
            ReadrAnnotationOverflow(items: additionalItems, identifier: moreIdentifier,
                                    palette: palette)
        }
    }

    private func removeButton(_ action: @escaping () -> Void) -> some View {
        // A cross means "close" everywhere else in the app, and here it deleted the highlight.
        iconButton("Remove highlight", systemImage: "trash",
            identifier: removeIdentifier, tint: palette.danger, action: action)
    }

    private func iconButton(_ title: LocalizedStringKey, systemImage: String,
                            identifier: String, tint: Color? = nil,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(tint ?? palette.ink)
        .accessibilityLabel(Text(title))
        .accessibilityIdentifier(identifier)
    }
}

/// Keep native actions anchored to the ellipsis, away from the underlying
/// selection strip. Hand off only after UIKit has dismissed the popover.
private struct ReadrAnnotationOverflow: View {
    let items: [ReadrAnnotationMenuItem]
    let identifier: String
    let palette: ReadrPalette
    @State private var presented = false
    @State private var pending: ReadrAnnotationMenuItem?

    var body: some View {
        Button {
            guard pending == nil else { return }
            presented = true
        } label: {
            Image(systemName: "ellipsis")
                .font(.body)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(palette.ink)
        .accessibilityLabel("More selection actions")
        .accessibilityIdentifier(identifier)
        .popover(isPresented: $presented) {
            ViewThatFits(in: .vertical) {
                rows.fixedSize(horizontal: false, vertical: true)
                ScrollView { rows }
            }
            .frame(width: 264)
            .background {
                ReadrPopoverDismissalObserver(isPresented: $presented) {
                    guard let action = pending else { return }
                    pending = nil
                    action.action()
                }
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .presentationCompactAdaptation(.popover)
            .presentationBackground(palette.elevated)
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                Button {
                    guard presented, pending == nil else { return }
                    pending = item
                    presented = false
                } label: {
                    Label(LocalizedStringKey(item.title), systemImage: item.systemImage)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(item.id)
            }
        }
        .foregroundStyle(palette.ink)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

/// Same visual and touch contract for create and edit modes. Stored colors
/// retain their original values; adopting Readr does not remap annotation data.
struct ReadrAnnotationColorButton: View {
    let color: NamedHighlightColor
    let selected: Bool
    let pressed: Bool
    let theme: ReaderThemeV2
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color(readerHexString: color.hex) ?? .yellow)
                    .overlay(Circle().strokeBorder(.black.opacity(0.12), lineWidth: 1))
                    .frame(width: 26, height: 26)
                if selected {
                    Circle()
                        .strokeBorder(ReadrPalette(theme: theme).ink, lineWidth: 2)
                        .frame(width: 34, height: 34)
                }
            }
            .scaleEffect(pressed ? 0.94 : 1)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(color.displayName) highlight")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}
#endif
