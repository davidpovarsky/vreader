// Readr's single native settings navigation surface, adapted to VReader's
// complete settings routes. The scrolling card column follows
// Readr/App/Settings/ProviderSettingsView.swift. Hanlin owns AI settings.

import SwiftUI
import SwiftData
import Core

/// App settings screen presented as a sheet (feature #60 WI-10 re-skin,
/// feature #67 WI-4 profile card + row restyle).
struct SettingsView: View {
    @Environment(DiagnosticsPrivacy.self) var diagnosticsPrivacy
    @State var showFeedback = false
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

    /// The design theme for this sheet — the Library is not
    /// theme-switchable, so it uses the `.paper` light palette per the
    /// design `SettingsSheet` default.
    @Environment(\.colorScheme) private var colorScheme
    var theme: ReaderThemeV2 { colorScheme == .dark ? .dark : .paper }

    /// The sheet's `.paper` theme — exposed to the
    /// `+StatsSheet.swift` extension so it can render the dashboard
    /// over the same surface without re-declaring the constant.
    var paperTheme: ReaderThemeV2 { theme }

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
            settingsContent
                .navigationTitle("Settings")
                .toolbar {
                    if onRootDone == nil {
                        ToolbarItem(placement: .confirmationAction) {
                            doneButton { dismiss() }
                        }
                    }
                }
        }
        .tint(ReadrDesign.ink)
        .presentationBackground(ReadrDesign.canvas)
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
                // allocates a fresh presenter. The Done button's
                // explicit `.dismiss()` path clears too, but `.sheet`'s
                // native swipe-down bypasses that closure — this
                // `onDismiss:` covers it.
                statsPresenter.handleSheetOnDismiss()
            }
        ) {
            statsSheetContent
        }
    }

    // MARK: - Settings body

    private func doneButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("Done")
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("settingsDoneButton")
    }

    private var settingsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let onRootDone {
                    // The iPad tab strip owns the detail navigation toolbar.
                    HStack {
                        Text("Settings").font(.title2.bold())
                        Spacer()
                        doneButton(onRootDone)
                    }
                }
                profileCardForTesting
                cloudAndSyncSection
                NavigationLink {
                    NavonSettingsDestination()
                } label: {
                    Label("AI Assistant Settings", systemImage: "sparkles")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("navonSettings")
                readingSection
                supportSection
            }
            .padding(20)
            .padding(.bottom, 28)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(ReadrDesign.canvas)
    }

    // MARK: - Private

    static var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? version : "\(version) (\(build))"
    }
}

