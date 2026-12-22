// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// The host's sections of the WebDAV page, which upstream has no counterpart for: the backups on
// the server, what can be done with each, and the Wi-Fi rule for book downloads. Drawn in the
// page's own rows and sections (WebDAVSyncView.swift).
import SwiftUI

extension WebDAVSyncView {
    // MARK: - Backups

    @ViewBuilder
    var backupsSection: some View {
        if isReady {
            Section {
                if backupVM?.isLoading == true {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if backupVM?.backups.isEmpty != false {
                    Text(homeText("No backups yet"))
                        .foregroundStyle(DSColor.textSecondary)
                } else if let backups = backupVM?.backups {
                    ForEach(backups, id: \.id) { backupRow($0) }
                }
                Button {
                    Task { await backupVM?.loadBackups() }
                } label: {
                    Label(homeText("Refresh List"), systemImage: "arrow.clockwise")
                        .foregroundStyle(DSColor.accent)
                }
                .disabled(backupVM?.isLoading == true)
                .accessibilityIdentifier("webdavRefreshBackupsButton")
            } header: {
                Text(homeText("Backups on the Server")).foregroundStyle(DSColor.textSecondary)
            } footer: {
                Text(homeText("Tap a backup to restore it, choose its books, or delete it."))
                    .yueduSettingsFooter()
            }
            .listRowBackground(DSColor.surface)
        }
    }

    /// The backup's actions in a menu on its row, as upstream's rows offer theirs.
    private func backupRow(_ backup: BackupMetadata) -> some View {
        Menu {
            Button("Restore", systemImage: "icloud.and.arrow.down") { restoreCandidate = backup }
                .accessibilityIdentifier("webdavRestoreButton-\(backup.id.uuidString)")
            Button(homeText("Choose Books to Restore…"), systemImage: "checklist") { pickerCandidate = backup }
                .accessibilityIdentifier("webdavSelectivePickerButton-\(backup.id.uuidString)")
            Button("Delete", systemImage: "trash", role: .destructive) { deleteCandidate = backup }
                .accessibilityIdentifier("webdavDeleteBackupButton-\(backup.id.uuidString)")
        } label: {
            HStack(spacing: DSSpacing.md) {
                Image(systemName: "archivebox")
                    .foregroundStyle(DSColor.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(backup.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .foregroundStyle(DSColor.textPrimary)
                    Text([backup.deviceName, "v\(backup.appVersion)", String(localized: "\(backup.bookCount) books"),
                          ByteCountFormatter.string(fromByteCount: backup.totalSizeBytes, countStyle: .file)]
                        .joined(separator: " · "))
                        .font(DSFont.caption)
                        .foregroundStyle(DSColor.textSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(DSColor.textSecondary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .disabled(backupVM?.isRestoring == true || backupVM?.isBackingUp == true)
        .accessibilityIdentifier("webdavBackupRow-\(backup.id.uuidString)")
    }

    // MARK: - Network

    @ViewBuilder
    var networkSection: some View {
        if let networkPolicy {
            Section {
                Toggle(isOn: Binding(get: { networkPolicy.wifiOnly }, set: { networkPolicy.wifiOnly = $0 })) {
                    Text("Wi-Fi only for book downloads")
                }
                .accessibilityIdentifier("webdavWiFiOnlyToggle")
            } header: {
                Text("Network policy").foregroundStyle(DSColor.textSecondary)
            }
            .listRowBackground(DSColor.surface)
        }
    }
}

extension WebDAVSyncView {
    /// Every question the page asks before it changes the library or the server.
    func backupDialogs(_ content: some View) -> some View {
        content
            .confirmationDialog("Restore from this backup?", isPresented: present($restoreCandidate),
                                titleVisibility: .visible, presenting: restoreCandidate) { backup in
                Button("Restore", role: .destructive) {
                    Task { await backupVM?.performRestore(backupId: backup.id) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { backup in
                Text("This merges backup data for \(backup.bookCount) books into your library. Annotations and bookmarks dedupe by ID and reader location; existing matches will be overwritten with the backup's values. Reading positions and settings are replaced. Book files themselves are not restored.")
            }
            .confirmationDialog("Delete this backup?", isPresented: present($deleteCandidate),
                                titleVisibility: .visible, presenting: deleteCandidate) { backup in
                Button("Delete", role: .destructive) {
                    Task { await backupVM?.deleteBackup(id: backup.id) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("This permanently removes the backup from the server.")
            }
            .sheet(item: $pickerCandidate) { backup in
                // A sheet of its own for each backup, so its book list loads afresh.
                NavigationStack {
                    if let backupVM, let persistence {
                        SelectiveRestorePicker(backup: backup, viewModel: backupVM, persistence: persistence,
                                               dismiss: { pickerCandidate = nil })
                    } else {
                        ProgressView("Loading backup details…").padding()
                    }
                }
            }
    }

    private func present(_ item: Binding<BackupMetadata?>) -> Binding<Bool> {
        Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
    }
}
