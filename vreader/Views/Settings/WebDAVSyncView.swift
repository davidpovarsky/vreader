// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Features/Settings/WebDAVSyncView.swift.
// Host changes: the app keeps several servers, so the server section shows the one in use and
// leads to the list (`WebDAVServerProfileListView`); the password is never read back into a
// field. The backups on the server, selective restore, deletion and the Wi-Fi rule for book
// downloads are the host's, in sections after upstream's actions (WebDAVSyncView+Backups.swift).
import SwiftUI

struct WebDAVSyncView: View {
    static var title: String { homeText("WebDAV Sync") }

    @Bindable var profiles: WebDAVProfileListViewModel

    @Environment(\.persistenceActor) var persistence
    @Environment(\.bookImporter) private var bookImporter
    @Environment(\.webDAVNetworkPolicy) var networkPolicy

    @State var backupVM: BackupViewModel?
    /// Whether the server in use has every field and a saved password a backup needs.
    @State var isReady = false
    @State private var hasPassword = false
    @State private var isTesting = false
    @State var alert: WebDAVSyncAlert?
    @State var restoreCandidate: BackupMetadata?
    @State var deleteCandidate: BackupMetadata?
    @State var pickerCandidate: BackupMetadata?

    var active: WebDAVServerProfile? {
        profiles.profiles.first { $0.id == profiles.activeID }
    }

    // MARK: - Body

    var body: some View {
        backupDialogs(page)
    }

    private var page: some View {
        Form {
            serverSection
            actionsSection
            backupsSection
            networkSection
            statusSection
        }
        .yueduSettingsSurface()
        .navigationTitle(Self.title)
        .toolbarTitleDisplayMode(.inline)
        .disabled(isWorking)
        .overlay {
            if isWorking { syncingOverlay }
        }
        .task { await reload() }
        // The server in use was added, edited or switched.
        .onReceive(NotificationCenter.default.publisher(for: .webdavProfilesDidChange)) { _ in
            Task { await reload() }
        }
        .alert(alert?.title ?? "", isPresented: Binding(get: { alert != nil }, set: { if !$0 { alert = nil } }),
               presenting: alert) { _ in
            Button("OK", role: .cancel) {}
        } message: { alert in
            Text(alert.message)
        }
        .accessibilityIdentifier("webdavSyncView")
    }

    var isWorking: Bool { backupVM?.isBackingUp == true || backupVM?.isRestoring == true || isTesting }

    // MARK: - Sections

    private var serverSection: some View {
        Section {
            if let active {
                row(homeText("Server"), value: active.displayName)
                row(homeText("URL"), value: active.serverURL)
                row(homeText("Account"), value: active.username)
                // Whether one is saved; never the password itself.
                row(homeText("Password"), value: hasPassword ? homeText("Saved") : homeText("Not saved"))
            }
            NavigationLink {
                WebDAVServerProfileListView(viewModel: profiles)
            } label: {
                LabeledContent(WebDAVServerProfileListView.title) {
                    Text(profiles.profiles.isEmpty ? homeText("None") : profiles.profiles.count.formatted())
                }
                .foregroundStyle(DSColor.textPrimary)
            }
            .accessibilityIdentifier("webdavServersNavLink")
        } header: {
            Text(homeText("Server Settings")).foregroundStyle(DSColor.textSecondary)
        } footer: {
            if active == nil {
                Text(homeText("Add a server to back up and restore your library."))
                    .yueduSettingsFooter()
            }
        }
        .listRowBackground(DSColor.surface)
    }

    private func row(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(DSColor.textSecondary)
            Spacer(minLength: DSSpacing.md)
            Text(value)
                .foregroundStyle(DSColor.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .accessibilityElement(children: .combine)
    }

    private var actionsSection: some View {
        Section {
            Button {
                Task { await testConnection() }
            } label: {
                Label(homeText("Test Connection"), systemImage: "network")
                    .foregroundStyle(DSColor.accent)
            }
            .disabled(active == nil)
            .accessibilityIdentifier("webdavTestConnectionButton")

            Button {
                Task { await backUp() }
            } label: {
                Label(homeText("Back Up to the Server"), systemImage: "icloud.and.arrow.up")
                    .foregroundStyle(DSColor.accent)
            }
            .disabled(!isReady)
            .accessibilityIdentifier("webdavBackupNowButton")

            Button {
                restoreCandidate = backupVM?.backups.first
            } label: {
                Label(homeText("Restore from the Server"), systemImage: "icloud.and.arrow.down")
                    .foregroundStyle(DSColor.accent)
            }
            .disabled(backupVM?.backups.isEmpty != false)
            .accessibilityIdentifier("webdavRestoreLatestButton")
        } header: {
            Text(homeText("Actions")).foregroundStyle(DSColor.textSecondary)
        } footer: {
            Text(homeText("Restore uses the newest backup. Choose an older one below."))
                .yueduSettingsFooter()
        }
        .listRowBackground(DSColor.surface)
    }

    private var statusSection: some View {
        Section {
            if let date = backupVM?.backups.map(\.createdAt).max() {
                HStack {
                    Text(homeText("Last Backup"))
                        .foregroundStyle(DSColor.textSecondary)
                    Spacer()
                    Text(date, style: .relative)
                        .foregroundStyle(DSColor.textPrimary)
                }
                .accessibilityElement(children: .combine)
            }
            if let message = backupVM?.errorMessage {
                Text(message)
                    .foregroundStyle(DSColor.destructive)
                    .font(DSFont.footnote)
                    .accessibilityIdentifier("webdavBackupErrorText")
            }
        } header: {
            Text(homeText("Status")).foregroundStyle(DSColor.textSecondary)
        }
        .listRowBackground(DSColor.surface)
    }

    private var syncingOverlay: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
            VStack(spacing: DSSpacing.md) {
                if let progress = progress {
                    ProgressView(value: progress)
                        .frame(width: 160)
                } else {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .scaleEffect(1.4)
                }
                Text(progressText)
                    .foregroundStyle(.white)
                    .font(DSFont.subheadline)
            }
            .padding(DSSpacing.xl)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DSRadius.xl))
        }
        .accessibilityElement(children: .combine)
    }

    private var progress: Double? {
        if backupVM?.isBackingUp == true { return backupVM?.backupProgress }
        if backupVM?.isRestoring == true { return backupVM?.restoreProgress }
        return nil
    }

    private var progressText: String {
        if backupVM?.isBackingUp == true { return homeText("Backing up…") }
        if backupVM?.isRestoring == true { return homeText("Restoring…") }
        return homeText("Connecting…")
    }

    // MARK: - Actions

    private func testConnection() async {
        guard let active else { return }
        isTesting = true
        defer { isTesting = false }
        let password = await profiles.readStoredPassword(for: active.id) ?? ""
        switch await profiles.testConnection(serverURL: active.serverURL, username: active.username, password: password) {
        case .success:
            alert = WebDAVSyncAlert(title: homeText("Connected"), message: homeText("The WebDAV server responded."))
        case .failure(let error):
            alert = WebDAVSyncAlert(title: homeText("Connection Failed"), message: error.localizedDescription)
        }
    }

    private func backUp() async {
        guard let backupVM else { return }
        await backupVM.performBackup()
        if backupVM.lastBackupSucceeded {
            alert = WebDAVSyncAlert(title: homeText("Backup Complete"), message: homeText("Your library was backed up to the server."))
        }
    }

    /// The servers, then the backup model built from the server in use. A server without every
    /// field or without a saved password has no backups to show.
    func reload() async {
        await profiles.loadProfiles()
        if let active {
            hasPassword = !(await profiles.readStoredPassword(for: active.id) ?? "").isEmpty
        } else {
            hasPassword = false
        }
        guard let persistence else {
            backupVM = nil
            isReady = false
            return
        }
        do {
            let provider = try await WebDAVProviderFactory.make(
                persistence: persistence,
                profileStore: WebDAVServerProfileStore.shared,
                bookImporter: bookImporter
            )
            let vm = BackupViewModel(provider: provider)
            backupVM = vm
            isReady = true
            await vm.loadBackups()
        } catch {
            backupVM = nil
            isReady = false
        }
    }
}

struct WebDAVSyncAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}
