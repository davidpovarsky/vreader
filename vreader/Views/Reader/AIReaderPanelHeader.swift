// Purpose: Feature #60 visual-identity v2 (WI-10) — the AI sheet's
// custom header row. Extracted from `AIReaderPanel` to keep that file
// under the ~300-line guideline.
//
// Readr presentation: a quiet iris star, caption heading, and Done.
// VReader's provider picker stays visible on its own row so long
// provider names and larger text never displace the dismissal action.
//
// @coordinates-with: AIReaderPanel.swift, AIProviderPicker.swift,
//   ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-panels.jsx`

#if canImport(UIKit)
import SwiftUI

/// The AI sheet's design header row (feature #60 WI-10).
struct AIReaderPanelHeader: View {
    /// Visual-identity-v2 theme tokens for the header.
    let theme: ReaderThemeV2
    /// The feature-#50 in-reader provider picker's view model.
    @Bindable var providerPickerViewModel: AIProviderPickerViewModel
    /// Sheet-dismiss action.
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                sparkleAvatar
                titles
                Spacer(minLength: 8)
                closeButton
            }
            // Feature #50 WI-7: in-reader provider picker — preserved
            // through the WI-10 re-skin so the user can still flip the
            // active provider without leaving the reader. Persists to
            // the shared ProviderProfileStore; every in-flight
            // AIService call picks the new provider up via
            // resolveProvider.
            AIProviderPicker(viewModel: providerPickerViewModel)
                .readrSans(12, weight: .medium, relativeTo: .caption)
                .tint(ReadrPalette(theme: theme).iris)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    // MARK: - Parts

    /// Readr's unboxed AI mark.
    private var sparkleAvatar: some View {
        Text(ReadrDesign.aiGlyph)
            .font(.system(size: 18))
            .foregroundStyle(ReadrPalette(theme: theme).iris)
            .frame(width: 22)
            .accessibilityHidden(true)
    }

    /// The "AI Assistant" + "with this book's context" title stack.
    private var titles: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("AI Assistant")
                .readrSans(12, weight: .semibold, relativeTo: .caption)
                .textCase(.uppercase)
                .tracking(1.5)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
            Text("with this book's context")
                .readrSans(11)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
        }
    }

    /// Text dismissal with a full touch target, preserving its stable identifier.
    private var closeButton: some View {
        Button(action: onDismiss) {
            Text("Done")
                .readrSans(13, weight: .semibold)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
        .accessibilityIdentifier("aiPanelDoneButton")
    }
}
#endif
