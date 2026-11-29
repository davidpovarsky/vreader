// Readr's shared AI heading in either the native principal toolbar slot or
// a slim inspector row. Provider selection remains owned by AIReaderPanel.

#if canImport(UIKit)
import SwiftUI

/// Quiet iris mark and caption heading, matching Readr's shared AI header.
struct AIReaderPanelHeader: View {
    let theme: ReaderThemeV2

    var body: some View {
        HStack(spacing: 8) {
            Text(ReadrDesign.aiGlyph)
                .font(.subheadline)
                .foregroundStyle(ReadrPalette(theme: theme).iris)
            Text("AI ASSISTANT")
                .font(.caption2.weight(.semibold))
                .tracking(1.5)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isHeader)
        .accessibilityLabel("AI Assistant")
    }
}

/// The regular inspector has a leading caption header, not a second native
/// navigation bar. Keep VReader's explicit close action and its original ID.
struct AIReaderInspectorHeader: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let theme: ReaderThemeV2
    let onClose: () -> Void

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    AIReaderPanelHeader(theme: theme)
                    HStack { Spacer(minLength: 0); closeButton }
                }
            } else {
                HStack(spacing: 8) {
                    AIReaderPanelHeader(theme: theme)
                    Spacer(minLength: 8)
                    closeButton
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .overlay(alignment: .bottom) {
            ReadrPalette(theme: theme).line.frame(height: 0.5)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readrAIInspectorHeader")
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Text("Done")
                .readrSans(12.5, weight: .medium, relativeTo: .callout)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
        .accessibilityIdentifier("aiPanelDoneButton")
    }
}
#endif
