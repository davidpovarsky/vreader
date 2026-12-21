// Readr-style settings card for VReader's existing AI configuration.
// The master availability gate, provider/agent routes and consent binding
// retain their original order, identifiers and persistence owners.
// Provider profiles load only when their existing destination appears.

import SwiftUI

/// Settings card containing the existing AI controls.
struct AISettingsSection: View {
    @Bindable var viewModel: AISettingsViewModel

    /// Follows the same light/dark presentation as the Settings destination.
    @Environment(\.colorScheme) private var colorScheme
    private var theme: ReaderThemeV2 { colorScheme == .dark ? .dark : .paper }

    var body: some View {
        ReadrSettingsCard("AI") {
            // Master gate — always visible (Variant A). The
            // `aiToggle` identifier lands on the underlying `Toggle`
            // (the actionable switch), not the row container.
            SettingsToggleRow(
                theme: theme,
                icon: Image(systemName: SettingsRowPalette.aiAssistant.symbolName),
                iconBackground: SettingsRowPalette.aiAssistant.background.color,
                title: String(localized: "Enable AI Assistant"),
                detail: String(localized: "Translation, summarize, ask about the text"),
                isOn: $viewModel.isAIEnabled,
                toggleAccessibilityIdentifier: "aiToggle"
            )

            if viewModel.isAIEnabled {
                ReadrDesign.line.frame(height: 1)

                NavigationLink {
                    AIProviderListView(viewModel: viewModel)
                } label: {
                    providerRowForTesting
                }
                .accessibilityIdentifier("aiProvidersNavLink")

                ReadrDesign.line.frame(height: 1)

                NavigationLink {
                    AIAgentSettingsView()
                } label: {
                    SettingsIconRow(
                        theme: theme,
                        icon: Image(systemName: "slider.horizontal.3"),
                        iconBackground: Color.accentColor,
                        title: String(localized: "AI Agent & Capabilities", defaultValue: "AI Agent & Capabilities"),
                        detail: String(localized: "Tools, permissions, retrieval and MCP", defaultValue: "Tools, permissions, retrieval and MCP"),
                        showsChevron: true
                    )
                }
                .accessibilityIdentifier("aiAgentSettingsNavLink")

                ReadrDesign.line.frame(height: 1)

                SettingsToggleRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.aiDataSharing.symbolName),
                    iconBackground: SettingsRowPalette.aiDataSharing.background.color,
                    title: String(localized: "Allow AI data sharing"),
                    detail: String(localized: "Send passages and chat history for better answers"),
                    isOn: $viewModel.hasConsent,
                    toggleAccessibilityIdentifier: "consentToggle"
                )
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Restyled provider row (feature #67 WI-5)

    /// The AI Provider row composed from the design palette. Exposed
    /// so the WI-5 composition test can pin the spec without a
    /// render path. The convention mirrors `SettingsView`'s
    /// `profileCardForTesting` testing seam.
    var providerRowForTesting: AISettingsProviderRow {
        AISettingsProviderRow(
            theme: theme,
            spec: SettingsRowPalette.aiProvider,
            title: String(localized: "AI Providers"),
            trailingValue: activeProfileSummary
        )
    }

    /// The palette keys for the rows this section renders, in render
    /// order — exposed for the feature #67 WI-5/WI-6 composition tests.
    /// The master AI Assistant toggle (`aiAssistant`) is always present;
    /// the AI Provider (`aiProvider`) + Allow-AI-data-sharing
    /// (`aiDataSharing`) rows are present only when AI is enabled
    /// (Variant A render order).
    var rowPaletteKeysForTesting: [String] {
        guard viewModel.isAIEnabled else {
            return [SettingsRowPalette.aiAssistant.paletteKey]
        }
        return [
            SettingsRowPalette.aiAssistant.paletteKey,
            SettingsRowPalette.aiProvider.paletteKey,
            SettingsRowPalette.aiDataSharing.paletteKey
        ]
    }

    /// Summary text shown to the right of the "AI Providers" row.
    /// Reflects the most recently loaded list state — empty before any
    /// load, "None" if loaded but no profile is active, otherwise the
    /// active profile's name.
    private var activeProfileSummary: String {
        guard !viewModel.profiles.isEmpty else { return "" }
        if let active = viewModel.profiles.first(where: { $0.id == viewModel.activeID }) {
            return active.name
        }
        return String(localized: "None")
    }
}

// MARK: - Provider row

/// The AI Provider row's `SettingsIconRow` form, factored so the
/// WI-5 composition test can assert on the `spec` identity without
/// reaching into private state.
struct AISettingsProviderRow: View {
    let theme: ReaderThemeV2
    let spec: SettingsRowSpec
    let title: String
    let trailingValue: String

    /// Exposed for the WI-5 composition test — pins the row's
    /// design-data identity to `SettingsRowPalette.aiProvider`.
    var specForTesting: SettingsRowSpec { spec }

    var body: some View {
        SettingsIconRow(
            theme: theme,
            icon: Image(systemName: spec.symbolName),
            iconBackground: spec.background.color,
            title: title,
            trailingValue: trailingValue.isEmpty ? nil : trailingValue,
            showsChevron: true
        )
    }
}
