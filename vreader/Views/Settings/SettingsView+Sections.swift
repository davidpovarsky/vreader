// Derived from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
// Adapted from Modules/Features/Settings/ProfileView.swift (SettingsView's form sections).
// Every destination, callback and feature gate is the host's own.

import SwiftUI
import NookReaderUI
import FeedbackUI

extension SettingsView {
    // MARK: - Cloud & Sync

    /// Backup + content-source destinations.
    var cloudAndSyncSection: some View {
        Section {
            NavigationLink {
                WebDAVSettingsView()
            } label: {
                rowLabel(String(localized: "WebDAV Backup"),
                         systemImage: "arrow.triangle.2.circlepath.icloud")
            }
            .accessibilityIdentifier("settingsWebDAV")

            NavigationLink {
                BookSourceListView()
            } label: {
                rowLabel(String(localized: "Book Sources"), systemImage: "books.vertical.fill")
            }
            .accessibilityIdentifier("settingsBookSources")
        } header: {
            sectionHeader("Cloud & Sync")
        }
        .listRowBackground(DSColor.surface)
    }

    // MARK: - Reading

    /// Reading-feature destinations, with the assistant's settings among them as upstream.
    var readingSection: some View {
        Section {
            NavigationLink {
                ReplacementRulesView()
            } label: {
                rowLabel(String(localized: "Replacement Rules"), systemImage: "text.magnifyingglass")
            }
            .accessibilityIdentifier("settingsReplacementRules")

            NavigationLink {
                HTTPTTSSettingsView()
            } label: {
                rowLabel(String(localized: "HTTP TTS"), systemImage: "waveform")
            }
            .accessibilityIdentifier("settingsHTTPTTS")

            NavigationLink {
                NavonSettingsDestination(requiresConsent: false)
            } label: {
                rowLabel(String(localized: "AI Assistant Settings"), systemImage: "sparkles")
            }
            .accessibilityIdentifier("navonSettings")

            NavigationLink {
                NavonConsentSettingsView()
            } label: {
                rowLabel(String(localized: "AI Data Sharing"), systemImage: "hand.raised")
            }
            .accessibilityIdentifier("settingsAIConsent")

            NavigationLink {
                NookReaderUI.ArticleReaderSettingsView()
            } label: {
                rowLabel(ArticleReaderSettingsView.localizedTitle, systemImage: "newspaper")
            }
            .accessibilityIdentifier("settingsArticleReading")
        } header: {
            sectionHeader("Reading")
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
            sectionHeader("Support")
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

    private func sectionHeader(_ title: LocalizedStringKey) -> some View {
        Text(title).foregroundStyle(DSColor.textSecondary)
    }
}
