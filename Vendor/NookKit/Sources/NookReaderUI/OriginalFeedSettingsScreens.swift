// Adapted from NookiOS/SettingsView.swift, 639-928 at 29def665f25b265ea896926a4702b9120540e5c8.
// MIT, see Vendor/NookKit/LICENSE.
// Background notifications, the refresh interval that only they used, and the sync folder are left out.
import NookKit
import SwiftUI

// MARK: - Feeds

struct FeedsSettingsScreen: View {
    @Bindable var store: ReaderStore
    @AppStorage("autoRefreshEnabled") private var autoRefreshEnabled = false
    @AppStorage(ReaderStore.resolveMissingDatesKey) private var resolveMissingDates = true
    private var sortedFeeds: [Feed] {
        store.feeds.sorted { $0.displayTitle.localizedCaseInsensitiveCompare($1.displayTitle) == .orderedAscending }
    }

    var body: some View {
        List {
            Section {
                Toggle(String(localized: "Refresh feeds automatically", bundle: .module), isOn: $autoRefreshEnabled)
                Toggle(String(localized: "Fill in missing article dates", bundle: .module), isOn: $resolveMissingDates)
            } header: {
                Text("Feeds", bundle: .module)
            } footer: {
                Text("Some feeds omit each article's date. When enabled, \(NookHostApp.displayName) reads the real date from the article's page (once per article).", bundle: .module)
            }
            .warmRows()

            Section {
                if sortedFeeds.isEmpty {
                    Text("No feeds yet.", bundle: .module)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(sortedFeeds) { feed in
                        Picker(selection: viewModeBinding(for: feed)) {
                            Text("Default", bundle: .module).tag(ReaderViewMode?.none)
                            Text(ReaderViewMode.reader.label).tag(ReaderViewMode?.some(.reader))
                            Text(ReaderViewMode.original.label).tag(ReaderViewMode?.some(.original))
                        } label: {
                            Text(feed.displayTitle).lineLimit(1)
                        }
                    }
                }
            } header: {
                Text("Reading View", bundle: .module)
            } footer: {
                Text("Choose how each feed's articles open in the web view. “Default” follows the In-App Browser setting above.", bundle: .module)
            }
            .warmRows()

        }
        .warmListBackground()
        .navigationTitle(String(localized: "Feeds", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func viewModeBinding(for feed: Feed) -> Binding<ReaderViewMode?> {
        Binding(
            get: { store.feed(for: feed.id)?.preferredViewMode },
            set: { store.setPreferredViewMode($0, feedIDs: [feed.id]) }
        )
    }
}

struct ArticleRulesSettingsScreen: View {
    let store: ReaderStore

    var body: some View {
        List {
            Section(String(localized: "Article Rules", bundle: .module)) {
                ArticleRulesSettingsContent(store: store)
            }
            .warmRows()
        }
        .warmListBackground()
        .navigationTitle(String(localized: "Article Rules", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct OfflineSettingsScreen: View {
    let store: ReaderStore

    var body: some View {
        List {
            Section(String(localized: "Offline Reading", bundle: .module)) {
                OfflineSettingsContent(store: store)
            }
            .warmRows()
        }
        .warmListBackground()
        .navigationTitle(String(localized: "Offline", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct FiltersSettingsScreen: View {
    let store: ReaderStore
    @AppStorage(ReaderStore.filterGuideSeenKey) private var filterGuideSeen = false
    @State private var showGuide = false

    var body: some View {
        List {
            Section(String(localized: "Filters", bundle: .module)) {
                FilterSettingsContent(store: store, onShowGuide: { showGuide = true })
            }
            .warmRows()
        }
        .warmListBackground()
        .navigationTitle(String(localized: "Filters", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showGuide) {
            FilterGuideView(onDone: { showGuide = false })
                .presentationDragIndicator(.visible)
        }
        // Show the tutorial once, the first time the user opens Filters settings.
        .task {
            guard !filterGuideSeen else { return }
            filterGuideSeen = true
            showGuide = true
        }
    }
}
