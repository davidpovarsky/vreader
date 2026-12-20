// Readr card composition around the original VReader settings destinations.
// No destination, statistics callback, or feature gate is replaced here.

import SwiftUI
import NookReaderUI
import FeedbackUI

extension SettingsView {
    // MARK: - Cloud & Sync (design `SettingsSheet` group 1)

    /// Backup + content-source destinations — the design's "Cloud &
    /// Sync" group. (The design's OPDS-catalogs row routes through the
    /// Library nav bar, not this sheet, so it is not duplicated here.)
    var cloudAndSyncSection: some View {
        ReadrSettingsCard(String(localized: "Cloud & Sync")) {
            NavigationLink {
                WebDAVSettingsView()
            } label: {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.webDAVBackup.symbolName),
                    iconBackground: SettingsRowPalette.webDAVBackup.background.color,
                    title: String(localized: "WebDAV Backup"),
                    showsChevron: true
                )
            }
            .accessibilityIdentifier("settingsWebDAV")

            ReadrDesign.line.frame(height: 1)

            NavigationLink {
                BookSourceListView()
            } label: {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.bookSources.symbolName),
                    iconBackground: SettingsRowPalette.bookSources.background.color,
                    title: String(localized: "Book Sources"),
                    showsChevron: true
                )
            }
            .accessibilityIdentifier("settingsBookSources")
        }
        .buttonStyle(.plain)
    }

    // MARK: - Reading (design `SettingsSheet` group 3)

    /// Reading-feature destinations — the design's "Reading" group.
    var readingSection: some View {
        ReadrSettingsCard(String(localized: "Reading")) {
            NavigationLink {
                ReplacementRulesView()
            } label: {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.replacementRules.symbolName),
                    iconBackground: SettingsRowPalette.replacementRules.background.color,
                    title: String(localized: "Replacement Rules"),
                    showsChevron: true
                )
            }
            .accessibilityIdentifier("settingsReplacementRules")

            ReadrDesign.line.frame(height: 1)

            NavigationLink {
                HTTPTTSSettingsView()
            } label: {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.httpTTS.symbolName),
                    iconBackground: SettingsRowPalette.httpTTS.background.color,
                    title: String(localized: "HTTP TTS"),
                    showsChevron: true
                )
            }
            .accessibilityIdentifier("settingsHTTPTTS")

            ReadrDesign.line.frame(height: 1)

            NavigationLink {
                NookReaderUI.ArticleReaderSettingsView()
            } label: {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: "newspaper"),
                    iconBackground: SettingsRowPalette.bookSources.background.color,
                    title: ArticleReaderSettingsView.localizedTitle,
                    showsChevron: true
                )
            }
            .accessibilityIdentifier("settingsArticleReading")
        }
        .buttonStyle(.plain)
    }

    // MARK: - Support (design `DiagSupportGroup`, #1597 — feature #96 WI-2)

    /// The Support group at the bottom of the sheet. Per the committed #1597
    /// design (`design-notes/diagnostics-log-viewer.md`), the former "About"
    /// group is REGROUPED under "Support" with the new Diagnostics row first —
    /// so the scripted bug-report ask ("Settings → Diagnostics → tap share") is
    /// one direct row. The existing Help & Feedback + Version rows are retained
    /// (the design mock collapsed About to a single version row; this is a
    /// non-destructive superset). Pinned to `vreader-diagnostics.jsx`
    /// `DiagSupportGroup`.
    var supportSection: some View {
        ReadrSettingsCard(String(localized: "Support")) {
            NavigationLink {
                DiagnosticsLogView(theme: theme)
            } label: {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.diagnostics.symbolName),
                    iconBackground: SettingsRowPalette.diagnostics.background.color,
                    title: String(localized: "Diagnostics"),
                    showsChevron: true
                )
            }
            .accessibilityIdentifier("settingsDiagnostics")

            ReadrDesign.line.frame(height: 1)

            AsufaActionsToggle()
            Button { showFeedback = true } label: {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.helpFeedback.symbolName),
                    iconBackground: SettingsRowPalette.helpFeedback.background.color,
                    title: String(localized: "Help & Feedback"),
                    showsChevron: false
                )
            }
            .accessibilityIdentifier("settingsHelpFeedback")
            .sheet(isPresented: $showFeedback) {
                NavigationStack {
                    FeedbackComposeView(privacy: diagnosticsPrivacy, isSheet: true, transport: nil)
                }
            }

            SettingsIconRow(
                theme: theme,
                icon: Image(systemName: SettingsRowPalette.version.symbolName),
                iconBackground: SettingsRowPalette.version.background.color,
                title: String(localized: "Version"),
                trailingValue: Self.appVersion,
                showsChevron: false
            )
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("settingsVersion")
        }
        .buttonStyle(.plain)
    }

}
