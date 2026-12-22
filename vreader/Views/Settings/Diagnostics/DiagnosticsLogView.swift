// Derived from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
// The log viewer pushed from Settings → Support → Diagnostics, adapted from
// Modules/Features/Settings/DiagnosticsView.swift: export row, filters, then the entries.
//
// Capture is always on, so the export section's footer states it rather than offering a
// toggle. Export shares the store's REDACTED text, narrowed to the active filters.

import SwiftUI

struct DiagnosticsLogView: View {
    @State private var viewModel: DiagnosticsLogViewModel
    /// The redacted export file (`<app name>-log-<date>.txt`), prepared off-main
    /// and regenerated when a filter changes so the shared file always matches
    /// what's on screen. `nil` until the first prepare completes.
    @State private var exportURL: URL?

    @MainActor
    init(viewModel: DiagnosticsLogViewModel? = nil) {
        _viewModel = State(initialValue: viewModel ?? DiagnosticsLogViewModel())
    }

    var body: some View {
        Form {
            if viewModel.isLoading || !viewModel.hasLoaded {
                Section {
                    HStack(spacing: DSSpacing.md) {
                        ProgressView()
                        Text("Reading log store…")
                            .font(DSFont.subheadline)
                            .foregroundStyle(DSColor.textSecondary)
                    }
                }
                .listRowBackground(DSColor.surface)
            } else if viewModel.allEntries.isEmpty {
                Section { emptyState }
                    .listRowBackground(DSColor.surface)
            } else {
                exportSection
                filterSection
                if viewModel.filteredEntries.isEmpty {
                    Section { filteredEmptyState }
                        .listRowBackground(DSColor.surface)
                } else {
                    entrySections
                }
            }
        }
        .yueduSettingsSurface()
        .navigationTitle("Diagnostics")
        .toolbarTitleDisplayMode(.inline)
        .task {
            if !viewModel.hasLoaded { await viewModel.load() }
            await prepareExport()
        }
        .onChange(of: viewModel.levelFilter) { Task { await prepareExport() } }
        .onChange(of: viewModel.categoryFilter) { Task { await prepareExport() } }
        .accessibilityIdentifier("diagnosticsLogView")
    }

    // MARK: - Sections

    private var exportSection: some View {
        Section {
            // Native `ShareLink`: an embedded `UIActivityViewController` renders blank
            // from this presentation depth (sheet → push).
            if let exportURL {
                ShareLink(item: exportURL) {
                    Label("Export log", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("diagnosticsShareButton")
            }
        } footer: {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(viewModel.footerScope)
                Text("Capturing")
            }
            .yueduSettingsFooter()
        }
        .listRowBackground(DSColor.surface)
    }

    private var filterSection: some View {
        Section {
            DiagnosticsFilterBar(viewModel: viewModel)
        } header: {
            Text("Filter").foregroundStyle(DSColor.textSecondary)
        }
        .listRowBackground(DSColor.surface)
    }

    private var entrySections: some View {
        ForEach(viewModel.daySections(now: Date())) { section in
            Section {
                ForEach(section.entries) { item in
                    DiagnosticsLogRow(
                        entry: item.entry,
                        isExpanded: viewModel.expandedEntryID == item.id,
                        onTap: { toggle(item.id) },
                        onCopy: { copy(item.entry) }
                    )
                }
            } header: {
                Text(section.header).foregroundStyle(DSColor.textSecondary)
            }
            .listRowBackground(DSColor.surface)
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No log entries yet", systemImage: "text.magnifyingglass")
        } description: {
            Text("\(AppBrand.name) records errors and key events as you read. Entries appear here automatically — nothing to turn on.")
        }
    }

    private var filteredEmptyState: some View {
        ContentUnavailableView {
            Label("No matching entries", systemImage: "text.magnifyingglass")
        } description: {
            Text("Nothing matches the active filters in this session.")
        } actions: {
            Button("Clear filters") {
                viewModel.levelFilter = .all
                viewModel.categoryFilter = nil
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("diagnosticsClearFilters")
        }
    }

    // MARK: - Actions

    private func toggle(_ id: Int) {
        viewModel.expandedEntryID = viewModel.expandedEntryID == id ? nil : id
    }

    private func copy(_ entry: DiagnosticsLogEntry) {
        UIPasteboard.general.string = DiagnosticsRedactor.redact(entry.message)
    }

    /// Builds the redacted, filter-narrowed export and writes it to a temp
    /// `.txt` OFF the main actor (large logs shouldn't hitch the UI), then
    /// publishes the URL for `ShareLink`. Regenerated on appear + on each filter
    /// change so the shared file always matches what's on screen. A write
    /// failure simply leaves the share affordance hidden (best-effort export).
    private func prepareExport() async {
        let text = viewModel.exportText()
        let fileName = viewModel.exportFileName(now: Date())
        if let url = await Self.writeExport(text, fileName: fileName) {
            exportURL = url
        }
    }

    /// Writes the export text to a temp file off-main. `nonisolated` so the
    /// blocking encode + write run off the `@MainActor`. Returns `nil` on
    /// failure (the share affordance then stays hidden).
    private nonisolated static func writeExport(
        _ text: String, fileName: String
    ) async -> URL? {
        await Task.detached(priority: .utility) {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
            return (try? Data(text.utf8).write(to: url, options: .atomic)) != nil ? url : nil
        }.value
    }
}
