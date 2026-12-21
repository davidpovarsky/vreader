// Adapted from NookiOS/SettingsView.swift, 8-258 at 29def665f25b265ea896926a4702b9120540e5c8.
// MIT, see Vendor/NookKit/LICENSE.
import NookKit
import SwiftUI

/// Host: General (language, badge), Publishing, Experimental (translation engine, reset),
/// About, the tutorial and the sync folder belong to the standalone app or to features
/// this app does not have. Their rows are left out.
///
/// iOS settings. Mirrors the macOS Settings tabs (General, Reading, Reader,
/// Feeds, About) as a navigation drill-down — the idiomatic iOS equivalent of
/// macOS's tab bar. Reuses the same @AppStorage keys as the macOS app so
/// preferences stay consistent. Sparkle updates and the Dock badge are
/// macOS-only and intentionally omitted.
struct SettingsView: View {
    @Bindable var store: ReaderStore
    /// True when hosted as the iPhone Settings tab (no "Done" button, and the
    /// OPML import/export + sync-folder actions the sidebar owns on iPad move
    /// into a "Data" section here). Defaults to sheet presentation (iPad),
    /// leaving that path unchanged.
    var isTab: Bool = false
    /// Navigation state for the iPhone shell's custom tab bar. Reporting the
    /// stack's path depth (instead of view appear/disappear callbacks) makes a
    /// cancelled interactive pop settle back to the correct hidden state.
    var onNavigationEvent: ((NavigationEvent) -> Void)? = nil
    /// Host: the way back to the app, on the tab only.
    var onExitToLibrary: (() -> Void)? = nil

    enum NavigationEvent {
        case depthChanged(Int)
    }
    private enum Destination: Hashable {
        case reading
        case reader
        case feeds
        case articleRules
        case filters
        case offline
        case articleReading
    }
    @Environment(\.dismiss) private var dismiss
    @State private var isImporting = false
    @State private var isExportingOPML = false
    @State private var navigationPath: [Destination] = []

    var body: some View {
        NavigationStack(path: $navigationPath) {
            List {
                Section {
                    NavigationLink(value: Destination.reading) {
                        Label(String(localized: "Reading", bundle: .module), systemImage: "book")
                    }
                    NavigationLink(value: Destination.reader) {
                        Label(String(localized: "Reader", bundle: .module), systemImage: "textformat")
                    }
                    NavigationLink(value: Destination.feeds) {
                        Label(String(localized: "Feeds", bundle: .module), systemImage: "dot.radiowaves.up.forward")
                    }
                    NavigationLink(value: Destination.articleRules) {
                        Label(String(localized: "Article Rules", bundle: .module), systemImage: "tag")
                    }
                    NavigationLink(value: Destination.filters) {
                        Label(String(localized: "Filters", bundle: .module), systemImage: "line.3.horizontal.decrease.circle")
                    }
                    NavigationLink(value: Destination.offline) {
                        Label(String(localized: "Offline", bundle: .module), systemImage: "arrow.down.circle")
                    }
                    // Host: which article interface and extraction the app uses.
                    NavigationLink(value: Destination.articleReading) {
                        Label(String(localized: "Article reading", bundle: .module), systemImage: "newspaper")
                    }
                    .accessibilityIdentifier("nookSettingsArticleReading")
                }
                .warmRows()

                if isTab {
                    Section(String(localized: "Data", bundle: .module)) {
                        Button {
                            isImporting = true
                        } label: {
                            Label(String(localized: "Import OPML", bundle: .module), systemImage: "square.and.arrow.down")
                        }
                        .accessibilityIdentifier("nookImportOPML")
                        Button {
                            isExportingOPML = true
                        } label: {
                            Label(String(localized: "Export OPML", bundle: .module), systemImage: "square.and.arrow.up")
                        }
                        .disabled(store.feeds.isEmpty)
                    }
                    .warmRows()
                }
            }
            .warmListBackground()
            // Keep the last section above the floating tab bar (iPhone tab only).
            .modifier(TabBarInset(enabled: isTab))
            .navigationTitle(String(localized: "Settings", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let onExitToLibrary {
                    LibraryExitItem(action: onExitToLibrary)
                }
                if !isTab {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(localized: "Done", bundle: .module)) { dismiss() }
                    }
                }
            }
            .modifier(DataActionsModifier(
                isTab: isTab,
                store: store,
                isImporting: $isImporting,
                isExportingOPML: $isExportingOPML
            ))
            .navigationDestination(for: Destination.self) { destination in
                destinationView(destination)
            }
        }
        .onAppear {
            onNavigationEvent?(.depthChanged(navigationPath.count))
        }
        .onChange(of: navigationPath) { _, path in
            onNavigationEvent?(.depthChanged(path.count))
        }
    }

    @ViewBuilder
    private func destinationView(_ destination: Destination) -> some View {
        switch destination {
        case .reading:
            ReadingSettingsScreen()
        case .reader:
            ReaderSettingsScreen()
        case .feeds:
            FeedsSettingsScreen(store: store)
        case .articleRules:
            ArticleRulesSettingsScreen(store: store)
        case .filters:
            FiltersSettingsScreen(store: store)
        case .offline:
            OfflineSettingsScreen(store: store)
        case .articleReading:
            ArticleReaderSettingsView()
        }
    }
}

/// Attaches the OPML importer and exporter — but only when Settings is hosted as
/// the iPhone tab. On iPad (sheet) this adds nothing: the sidebar owns them there.
private struct DataActionsModifier: ViewModifier {
    let isTab: Bool
    let store: ReaderStore
    @Binding var isImporting: Bool
    @Binding var isExportingOPML: Bool

    func body(content: Content) -> some View {
        if isTab {
            content
                .modifier(OPMLImporter(store: store, importing: $isImporting))
                .modifier(OPMLExporter(store: store, exporting: $isExportingOPML))
        } else {
            content
        }
    }
}
