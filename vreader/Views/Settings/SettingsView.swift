// Derived from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
// Adapted from Modules/Features/Settings/ProfileView.swift: a grouped form of sections, with
// the tab root's large leading title. Hanlin owns AI settings.

import SwiftUI
import SwiftData
import Core

/// App settings, both a root tab and a sheet.
struct SettingsView: View {
    @Environment(DiagnosticsPrivacy.self) var diagnosticsPrivacy
    @State var showFeedback = false
    /// Non-nil marks the tab root, which like upstream's has no Done button: the tab bar
    /// leaves it. The sheet passes nil and keeps Done.
    var onRootDone: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.persistenceActor) private var persistenceActor
    @Environment(\.modelContext) var modelContext

    @State private var headerViewModel = SettingsHeaderViewModel()

    /// The Stats-dashboard sheet's state machine — owns the
    /// `isShowing` flag and the current `ReadingDashboardViewModel`.
    /// Production opens supply `makeProductionStatsViewModel()` as
    /// the per-open builder; tests substitute a stub builder.
    @State var statsPresenter = SettingsStatsPresenter()

    /// The statistics views still take a reader theme; system colours draw everything here.
    @Environment(\.colorScheme) private var colorScheme
    var theme: ReaderThemeV2 { colorScheme == .dark ? .dark : .paper }

    /// The section labels this view declares *directly*, in render
    /// order — exposed for the WI-10 composition test. The design
    /// `SettingsSheet` shows four groups; this sheet renders the
    /// Cloud & Sync / Reading / About groups itself and delegates the
    /// "AI" group to the established feature-#50 `AISettingsSection`
    /// composite.
    var sectionsForTesting: [String] {
        ["Cloud & Sync", "Reading", "Support"]
    }

    /// The `SettingsRowPalette` spec keys for each row this view
    /// directly renders, in render order — exposed for the feature #67
    /// WI-4 composition test. The AI group's keys (WI-5) are owned by
    /// `AISettingsSection.rowPaletteKeysForTesting`.
    var rowPaletteKeysForTesting: [String] {
        [
            SettingsRowPalette.webDAVBackup.paletteKey,
            SettingsRowPalette.bookSources.paletteKey,
            SettingsRowPalette.replacementRules.paletteKey,
            SettingsRowPalette.httpTTS.paletteKey,
            SettingsRowPalette.diagnostics.paletteKey,
            SettingsRowPalette.helpFeedback.paletteKey,
            SettingsRowPalette.version.paletteKey
        ]
    }

    /// The mounted profile card — exposed for the WI-4 composition test.
    /// Constructed lazily off `headerViewModel`'s observable state so
    /// the test reads the same shape the body renders.
    var profileCardForTesting: SettingsProfileCard {
        SettingsProfileCard(
            theme: theme,
            bookCount: headerViewModel.bookCount,
            monthReadingSeconds: headerViewModel.monthReadingSeconds,
            onOpenStats: statsHandoffActionForTesting
        )
    }

    /// The closure wired to the profile card's `onOpenStats` — posts
    /// `Notification.Name.openReadingStatsRequested` (no `userInfo`).
    /// Exposed for the WI-4 `SettingsViewStatsHandoffTests`.
    var statsHandoffActionForTesting: () -> Void {
        {
            NotificationCenter.default.post(
                name: .openReadingStatsRequested,
                object: nil
            )
        }
    }

    var body: some View {
        NavigationStack {
            if onRootDone != nil {
                settingsForm
                    .modifier(YueduSettingsRootTitle(title: String(localized: "Settings")))
            } else {
                settingsForm
                    .navigationTitle("Settings")
                    .toolbarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { doneButton }
                    }
            }
        }
        .tint(DSColor.accent)
        // Give the sheet its own identity without replacing the Done action's
        // identifier. This matches the reader settings and annotations sheets.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settingsView")
        .task {
            await headerViewModel.load(persistence: persistenceActor)
        }
        .onReceive(NotificationCenter.default.publisher(for: .openReadingStatsRequested)) { _ in
            statsPresenter.present(build: makeProductionStatsViewModel)
        }
        .sheet(
            isPresented: $statsPresenter.isShowing,
            onDismiss: {
                // Clear the VM on swipe-dismiss so the next open
                // allocates a fresh presenter. The dashboard's own close
                // button clears too, but `.sheet`'s native swipe-down
                // bypasses that closure — this `onDismiss:` covers it.
                statsPresenter.handleSheetOnDismiss()
            }
        ) {
            statsSheetContent
        }
    }

    // MARK: - Settings body

    private var doneButton: some View {
        Button { dismiss() } label: {
            Text("Done")
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("settingsDoneButton")
    }

    private var settingsForm: some View {
        Form {
            Section { profileCardForTesting }
                .listRowBackground(DSColor.surface)
            cloudAndSyncSection
            readingSection
            supportSection
        }
        .yueduSettingsSurface()
        .sheet(isPresented: $showFeedback) { feedbackSheetContent }
    }

    // MARK: - Private

    static var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? version : "\(version) (\(build))"
    }
}

