// Derived from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
// Adapted from Modules/Features/Settings/ProfileView.swift (SettingsView's form sections).
// Every destination, callback and feature gate is the host's own.

import SwiftUI
import NookReaderUI
import FeedbackUI

extension SettingsView {
    // Upstream's groups in its order: general, sources, reading, data, support.

    // MARK: - General

    /// Upstream's appearance row is left out: the app has no themes of its own.
    var generalSection: some View {
        Section {
            DSSettingsRow(icon: "globe", title: homeText("Language")) {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .accessibilityIdentifier("settingsLanguage")
        } header: {
            sectionHeader(homeText("General"))
        } footer: {
            Text(homeText("Follows the system language. Set it apart in Settings → \(AppBrand.name) → Language."))
                .yueduSettingsFooter()
        }
        .listRowBackground(DSColor.surface)
    }

    // MARK: - Sources

    var sourcesSection: some View {
        Section {
            NavigationLink {
                BookSourceListView()
            } label: {
                rowLabel(String(localized: "Book Sources"), systemImage: "books.vertical.fill")
            }
            .accessibilityIdentifier("settingsBookSources")

            NavigationLink {
                OPDSCatalogListView()
                    .navigationTitle("OPDS Catalogs")
                    .toolbarTitleDisplayMode(.inline)
            } label: {
                rowLabel(String(localized: "OPDS Catalogs"), systemImage: "server.rack")
            }
            .accessibilityIdentifier("settingsCatalogs")
        } header: {
            sectionHeader(homeText("Sources"))
        }
        .listRowBackground(DSColor.surface)
    }

    // MARK: - Reading

    /// Upstream's three rows in its order, each followed by the host's page nearest to it.
    var readingSection: some View {
        Section {
            ReaderInterfaceKitPicker {
                rowLabel(String(localized: "Reading interface"), systemImage: "rectangle.bottomthird.inset.filled")
            }

            DSSettingsRow(icon: "waveform", title: homeText("Read Aloud Settings")) { showTTSSettings = true }
                .accessibilityIdentifier("settingsHTTPTTS")

            NavigationLink {
                NavonSettingsDestination()
            } label: {
                rowLabel(String(localized: "AI Assistant Settings"), systemImage: "sparkles")
            }
            .accessibilityIdentifier("navonSettings")

            Toggle(isOn: Binding(get: { usesAITools }, set: { isOn in
                usesAITools = isOn
                FeatureFlags.shared.setOverride(isOn, for: .agenticTools)
            })) {
                rowLabel(String(localized: "Let the assistant use your books"), systemImage: "books.vertical")
            }
            .accessibilityIdentifier("aiReaderToolsToggle")

            NavigationLink {
                ReplacementRulesView()
            } label: {
                rowLabel(String(localized: "Replacement Rules"), systemImage: "text.magnifyingglass")
            }
            .accessibilityIdentifier("settingsReplacementRules")

            NavigationLink {
                NookReaderUI.ArticleReaderSettingsView()
            } label: {
                rowLabel(ArticleReaderSettingsView.localizedTitle, systemImage: "newspaper")
            }
            .accessibilityIdentifier("settingsArticleReading")
        } header: {
            sectionHeader(String(localized: "Reading"))
        }
        .listRowBackground(DSColor.surface)
    }

    // MARK: - Data

    var dataSection: some View {
        Section {
            DSSettingsRow(icon: "arrow.triangle.2.circlepath.icloud", title: BackupSyncView.title, detail: "WebDAV") {
                showBackupSync = true
            }
            .accessibilityIdentifier("settingsWebDAV")
        } header: {
            sectionHeader(homeText("Data"))
        }
        .listRowBackground(DSColor.surface)
    }

    // MARK: - Support

    /// Diagnostics comes first, so a bug report's "Settings → Diagnostics" is one direct row.
    var supportSection: some View {
        Section {
            NavigationLink {
                DiagnosticsLogView()
            } label: {
                rowLabel(String(localized: "Diagnostics"), systemImage: "stethoscope")
            }
            .accessibilityIdentifier("settingsDiagnostics")

            AsufaActionsToggle()

            DSSettingsRow(
                icon: "exclamationmark.bubble",
                title: String(localized: "Help & Feedback"),
                action: { showFeedback = true }
            )
            .accessibilityIdentifier("settingsHelpFeedback")

            // Yuedu's own row, from its About page (ProfileView.swift:468-479).
            NavigationLink {
                OpenSourceLicensesView()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(DSFont.fixed(size: 18, weight: .medium))
                        .frame(width: 28, height: 28)
                        .foregroundStyle(DSColor.textPrimary)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(OpenSourceLicensesView.title)
                            .foregroundStyle(DSColor.textPrimary)
                        Text(homeText("The source and licences of the projects in this version"))
                            .font(DSFont.caption)
                            .foregroundStyle(DSColor.textSecondary)
                            .lineLimit(2)
                    }
                }
            }
            .accessibilityIdentifier("settingsOpenSource")

            HStack {
                rowLabel(String(localized: "Version"), systemImage: "info.circle.fill")
                Spacer(minLength: 12)
                Text(Self.appVersion)
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("settingsVersion")
        } header: {
            sectionHeader(String(localized: "Support"))
        }
        .listRowBackground(DSColor.surface)
    }

    /// The feedback composer, presented from the form rather than from its lazy row.
    var feedbackSheetContent: some View {
        NavigationStack {
            FeedbackComposeView(privacy: diagnosticsPrivacy, isSheet: true, transport: nil,
                                hostAdapter: SettingsDiagnosticsReport.shared)
        }
    }

    // MARK: - Private

    private func rowLabel(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .foregroundStyle(DSColor.textPrimary)
            .labelStyle(IconConsistentLabelStyle())
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title).foregroundStyle(DSColor.textSecondary)
    }
}
