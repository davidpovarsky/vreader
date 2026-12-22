// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Purpose: Picker view for the selective-restore flow (#47 WI-6).
// Upstream has no selective restore. Its rows and bottom bar are those of Yuedu-reader
// cba03375's voice-source list (Modules/Features/Settings/TTSSettingsView.swift: sourceRowContent,
// bottomToolbar): a check box before each book, and select all with its count under the list.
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
        .yueduSettingsSurface()
        .navigationTitle(homeText("Choose Books to Restore"))
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .accessibilityLabel("Cancel")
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
        VStack(spacing: 0) {
            List {
                Section {
                    ForEach(manifest, id: \.fingerprintKey) { entry in
                        row(entry: entry)
                    }
                } footer: {
                    Text(homeText("Checked books download now. The others appear in the library and download when you open them."))
                        .yueduSettingsFooter()
                }
                .listRowBackground(DSColor.surface)
            }
            Divider()
            bottomBar(manifest)
        }
    }

    private func bottomBar(_ manifest: [BackupLibraryEntry]) -> some View {
        let all = Set(manifest.map(\.fingerprintKey))
        let isAll = !all.isEmpty && selectedKeys == all
        return HStack(spacing: DSSpacing.md) {
            Button {
                selectedKeys = isAll ? [] : all
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isAll ? "checkmark.square.fill" : "square")
                        .foregroundStyle(isAll ? DSColor.accent : DSColor.textSecondary)
                        .accessibilityHidden(true)
                    Text(homeText("Select All (\(selectedKeys.count)/\(manifest.count))"))
                        .font(DSFont.footnote)
                        .foregroundStyle(DSColor.textPrimary)
                }
                .frame(minHeight: DSLayout.minimumTapTarget)
            }
            .buttonStyle(.plain)
            .accessibilityValue("\(selectedKeys.count)/\(manifest.count)")
            .accessibilityIdentifier("selectiveRestoreSelectAll")
            Spacer()
            Button(homeText("Invert Selection")) { selectedKeys = all.subtracting(selectedKeys) }
                .font(DSFont.footnote)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("selectiveRestoreInvert")
        }
        .padding(.horizontal, DSSpacing.lg)
        .padding(.vertical, DSSpacing.sm)
        .background(.bar)
    }

    private func row(entry: BackupLibraryEntry) -> some View {
        let isOn = selectedKeys.contains(entry.fingerprintKey)
        return Button {
            if isOn { selectedKeys.remove(entry.fingerprintKey) } else { selectedKeys.insert(entry.fingerprintKey) }
        } label: {
            HStack(spacing: DSSpacing.sm) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(DSFont.fixed(size: 20))
                    .foregroundStyle(isOn ? DSColor.accent : DSColor.textSecondary)
                    .frame(minWidth: DSLayout.minimumTapTarget, minHeight: DSLayout.minimumTapTarget)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title ?? String(localized: "Untitled"))
                        .font(DSFont.body)
                        .foregroundStyle(DSColor.textPrimary)
                        .lineLimit(1)
                    Text([entry.author, "\(entry.format.uppercased()) · \(byteCountFormatter.string(fromByteCount: entry.byteCount))"]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(DSFont.caption)
                        .foregroundStyle(DSColor.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("selectiveRestoreRow_\(entry.fingerprintKey)")
    }

    private var restoreOverlay: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView(value: viewModel.restoreProgress)
                    .frame(width: 220)
                Text("Restoring \(selectedKeys.count) book(s) and \((viewModel.loadedManifest?.count ?? 0) - selectedKeys.count) row(s) marked for later…")
                    .font(DSFont.caption)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            .padding(DSSpacing.xl)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DSRadius.xl))
        }
    }

    private var byteCountFormatter: ByteCountFormatter {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useKB, .useMB]
        f.countStyle = .file
        return f
    }
}
