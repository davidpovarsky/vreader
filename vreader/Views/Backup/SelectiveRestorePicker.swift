// Purpose: Picker view for the selective-restore flow (#47 WI-6).
// Lists every book in the backup's manifest and lets the user tick
// the subset to materialize immediately. Unticked entries land as
// `.remoteOnly` rows the lazy-download coordinator (#47 WI-3) fetches
// on later tap.
//
// @coordinates-with: BackupViewModel.swift,
//   SelectiveRestoreCoordinator.swift,
//   WebDAVProvider.restoreSelectively (v3.11.29),
//   dev-docs/plans/20260503-feature-47-selective-picker-lazy-load.md

import SwiftUI

struct SelectiveRestorePicker: View {
    let backup: BackupMetadata
    let viewModel: BackupViewModel
    let persistence: PersistenceActor
    let dismiss: () -> Void

    @State private var selectedKeys: Set<String> = []
    @State private var hasLoaded = false
    @State private var submitted = false
    @State private var showingPartialRestore = false

    var body: some View {
        Group {
            if !hasLoaded || viewModel.isLoadingManifest {
                ProgressView("Loading manifest…")
                    .padding()
            } else if let manifest = viewModel.loadedManifest {
                manifestList(manifest: manifest)
            } else if let message = viewModel.errorMessage {
                ContentUnavailableView(
                    "Cannot load picker",
                    systemImage: "exclamationmark.icloud",
                    description: Text(message)
                )
            } else {
                ContentUnavailableView(
                    "No manifest",
                    systemImage: "questionmark.folder",
                    description: Text("This backup doesn't carry a recoverable book list.")
                )
            }
        }
        .modifier(ReadrFormStyle())
        .navigationTitle("Restore Selectively")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
                    .disabled(submitted)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Restore (\(selectedKeys.count))") {
                    guard hasLoaded, !submitted, viewModel.canRestoreManifest(for: backup.id) else { return }
                    submitted = true
                    Task { [requestedKeys = selectedKeys] in
                        await viewModel.performSelectiveRestore(
                            backupId: backup.id,
                            selectedKeys: requestedKeys,
                            persistence: persistence
                        )
                        if let result = viewModel.lastSelectiveRestoreSummary,
                           !result.failedKeys.isEmpty {
                            selectedKeys = result.failedKeys
                            submitted = false
                            showingPartialRestore = true
                        } else {
                            dismiss()
                        }
                    }
                }
                .disabled(submitted || !hasLoaded || !viewModel.canRestoreManifest(for: backup.id))
            }
        }
        .interactiveDismissDisabled(submitted)
        .alert("Some books could not be restored", isPresented: $showingPartialRestore) {
            Button("Review selection") {}
            Button("Done") { dismiss() }
        } message: {
            Text("Books still unavailable: \(selectedKeys.count). Only these books remain selected for another attempt.")
        }
        .task {
            if !hasLoaded {
                await viewModel.loadManifest(for: backup.id)
                hasLoaded = true
            }
        }
        .overlay {
            if viewModel.isRestoringSelectively {
                restoreOverlay
            }
        }
    }

    private func manifestList(manifest: [BackupLibraryEntry]) -> some View {
        List {
            Section {
                HStack {
                    Button("Select All") {
                        selectedKeys = Set(manifest.map(\.fingerprintKey))
                    }
                    Spacer()
                    Button("Clear") {
                        selectedKeys = []
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            Section {
                ForEach(manifest, id: \.fingerprintKey) { entry in
                    row(entry: entry)
                        .listRowBackground(ReadrDesign.paper)
                }
            } header: {
                Text("\(manifest.count) books in backup · ticked = download now, unticked = lazy-load on tap")
                    .font(.caption)
            }
        }
    }

    private func row(entry: BackupLibraryEntry) -> some View {
        let isOn = Binding<Bool>(
            get: { selectedKeys.contains(entry.fingerprintKey) },
            set: { newValue in
                if newValue {
                    selectedKeys.insert(entry.fingerprintKey)
                } else {
                    selectedKeys.remove(entry.fingerprintKey)
                }
            }
        )
        return Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title ?? String(localized: "Untitled"))
                    .font(.body)
                    .lineLimit(1)
                if let author = entry.author {
                    Text(author)
                        .font(.caption)
                        .foregroundStyle(ReadrDesign.muted)
                        .lineLimit(1)
                }
                Text("\(entry.format.uppercased()) · \(byteCountFormatter.string(fromByteCount: entry.byteCount))")
                    .font(.caption2)
                    .foregroundStyle(ReadrDesign.faint)
            }
        }
    }

    private var restoreOverlay: some View {
        ZStack {
            Color.black.opacity(0.3).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView(value: viewModel.restoreProgress)
                    .frame(width: 220)
                Text("Restoring \(selectedKeys.count) book(s) and \((viewModel.loadedManifest?.count ?? 0) - selectedKeys.count) row(s) marked for later…")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            .padding(20)
            .background(ReadrDesign.elevated)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var byteCountFormatter: ByteCountFormatter {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useKB, .useMB]
        f.countStyle = .file
        return f
    }
}
