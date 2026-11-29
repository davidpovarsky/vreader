// Readr's AISheetHeader composition for the native principal toolbar slot.
// Provider selection and Done are separate controls in AIReaderPanel.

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
#endif
