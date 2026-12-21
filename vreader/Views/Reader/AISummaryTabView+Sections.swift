// Purpose: Feature #90 WI-3 (Gate-4 Low) — the Summarize tab's non-summary
// STATE sections (idle / loading / error / feature-disabled / consent-required +
// the shared info-state layout) split out of `AISummaryTabView.swift` so the
// base file stays under the ~300-line guide. The base keeps the body, the
// `stateBody` router, the scope wiring, the bilingual `summarySection`, and
// `runSummarize`; this extension holds the surrounding states.
//
// The members are `internal` (not `private`): a same-type extension in a
// SEPARATE file cannot see `private` members, and the base file's `stateBody`
// references these. This mirrors the `AISummaryTabView+Bilingual.swift` pattern.
//
// @coordinates-with: AISummaryTabView.swift, AISummaryCard.swift,
//   ReaderThemeV2.swift, ReaderTypography.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-panels.jsx`

#if canImport(UIKit)
import SwiftUI

extension AISummaryTabView {

    /// The idle prompt — design's sparkle glyph + serif headline + a
    /// pill primary action, re-skinned to v2 tokens.
    @ViewBuilder
    var idleSection: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "sparkles")
                .readrSans(36)
                .foregroundStyle(ReadrPalette(theme: theme).iris)
                .accessibilityHidden(true)
            Text("Summarize the current section")
                .readrSerif(16)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
            Button(action: runSummarize) {
                Text("Summarize")
                    .readrSans(14, weight: .semibold)
                    .foregroundStyle(ReadrPalette(theme: theme).onIris)
                    .frame(maxWidth: 220)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(ReadrPalette(theme: theme).iris)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("aiSummarizeButton")
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The loading state — while a summary is in flight the generate
    /// control IS the Stop affordance (feature #87 WI-3, design note
    /// "the generate/language control doubles as the stop affordance").
    /// Per Rule 51 there is NO separate standalone stop button: the
    /// in-flight indicator itself morphs into a tappable Stop disc (white
    /// `square.fill` + sweeping ring, matching the Chat/Translate stop
    /// visual); tapping it aborts via `cancelStreaming()`.
    @ViewBuilder
    var loadingSection: some View {
        VStack(spacing: 14) {
            Spacer()
            Button(action: { viewModel.cancelStreaming() }) {
                ZStack {
                    Circle()
                        .fill(ReadrPalette(theme: theme).iris)
                    Image(systemName: "square.fill")
                        .readrSans(14, weight: .bold)
                        .foregroundStyle(ReadrPalette(theme: theme).onIris)
                    // The sweeping ring signals the in-flight request.
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(ReadrPalette(theme: theme).onIris)
                        .scaleEffect(0.85)
                }
                .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("aiSummaryStopButton")
            .accessibilityLabel("Stop")
            Text("Generating summary\u{2026} Tap to stop")
                .readrSans(13)
                .multilineTextAlignment(.center)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("aiPanelLoading")
    }

    /// The error state — a warning glyph + the message + a retry chip.
    @ViewBuilder
    var errorSection: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "exclamationmark.triangle")
                .readrSans(34)
                .foregroundStyle(ReadrPalette(theme: theme).iris)
                .accessibilityHidden(true)
            Text(errorMessage)
                .readrSerif(14)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button(action: runSummarize) {
                Text("Try Again")
                    .readrSans(13, weight: .semibold)
                    .foregroundStyle(ReadrPalette(theme: theme).iris)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(
                        Capsule().fill(Color(chipFillColor))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("aiRetryButton")
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("aiPanelError")
    }

    /// The feature-disabled state — a slashed-sparkle glyph + copy.
    @ViewBuilder
    var featureDisabledSection: some View {
        infoState(
            systemImage: "sparkles.slash",
            title: String(localized: "AI features are currently disabled."),
            detail: String(localized: "Enable AI in Settings to use this feature."),
            identifier: "aiPanelDisabled"
        )
    }

    /// The consent-required state — a raised-hand glyph + a grant chip.
    @ViewBuilder
    var consentRequiredSection: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "hand.raised")
                .readrSans(34)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
                .accessibilityHidden(true)
            Text("AI features require your consent.")
                .readrSerif(14)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .multilineTextAlignment(.center)
            Text("Grant consent in Settings to use AI features.")
                .readrSans(12)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
            Button { viewModel.grantConsent() } label: {
                Text("Grant Consent")
                    .readrSans(14, weight: .semibold)
                    .foregroundStyle(ReadrPalette(theme: theme).onIris)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(ReadrPalette(theme: theme).iris)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("aiGrantConsentButton")
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("aiPanelConsent")
    }

    /// Shared layout for the glyph + title + detail info states.
    @ViewBuilder
    func infoState(
        systemImage: String,
        title: String,
        detail: String,
        identifier: String
    ) -> some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: systemImage)
                .readrSans(34)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
                .accessibilityHidden(true)
            Text(title)
                .readrSerif(14)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .multilineTextAlignment(.center)
            Text(detail)
                .readrSans(12)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier(identifier)
    }

    /// The current error message, if the state is `.error`.
    var errorMessage: String {
        if case .error(let message) = viewModel.state { return message }
        return ""
    }

    /// The neutral chip wash — design `chipBtn`.
    var chipFillColor: UIColor {
        theme.isDark
            ? UIColor.white.withAlphaComponent(0.07)
            : UIColor.black.withAlphaComponent(0.05)
    }
}
#endif
