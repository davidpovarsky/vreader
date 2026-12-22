// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Features/Settings/BackupSyncView.swift.
// Host changes: the app syncs through WebDAV alone, so the iCloud row is left out.
import SwiftUI

struct BackupSyncView: View {
    @Environment(\.dismiss) private var dismiss
    /// Kept here, so the server list keeps its rows as this page draws again.
    @State private var profiles = WebDAVProfileListViewModel()

    static var title: String { homeText("Backup and Sync") }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        WebDAVSyncView(profiles: profiles)
                    } label: {
                        syncRow(icon: "icloud.and.arrow.up.fill", title: WebDAVSyncView.title, detail: webDAVDetail)
                    }
                    .accessibilityIdentifier("webdavSyncRow")
                } header: {
                    Text(homeText("Backup and Sync Methods"))
                        .foregroundStyle(DSColor.textSecondary)
                }
                .listRowBackground(DSColor.surface)
            }
            .yueduSettingsSurface()
            .navigationTitle(Self.title)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("backupSyncClose")
                }
            }
            .task { await profiles.loadProfiles() }
            .onReceive(NotificationCenter.default.publisher(for: .webdavProfilesDidChange)) { _ in
                Task { await profiles.loadProfiles() }
            }
        }
        .accessibilityIdentifier("backupSyncView")
    }

    private var webDAVDetail: String {
        guard let active = profiles.profiles.first(where: { $0.id == profiles.activeID }) else {
            return homeText("No server set up yet")
        }
        return active.displayName
    }

    private func syncRow(icon: String, title: String, detail: String) -> some View {
        HStack(spacing: DSSpacing.md) {
            Image(systemName: icon)
                .foregroundStyle(DSColor.accent)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(title)
                    .foregroundStyle(DSColor.textPrimary)
                Text(detail)
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
                    .lineLimit(2)
            }
        }
    }
}
