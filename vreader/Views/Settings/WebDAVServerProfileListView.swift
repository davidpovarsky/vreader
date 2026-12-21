// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Purpose: SwiftUI list of saved WebDAV server profiles with active
// selection, swipe-to-delete, pencil-edit, and Add toolbar button.
// Drawn as Yuedu-reader cba03375 draws a list to choose from
// (Modules/Features/Explore/Home/HomeConfigurationsPage.swift): a row each, a check mark on the
// one in use, swipes to edit and delete, and new ones from a row under the list. Upstream keeps
// one WebDAV server; the host keeps several.
// Feature #52 WI-4a — list UI + reachable stub editor. WI-4b adds the
// real editor form behind the same `.sheet(item:)` binding.
//
// Mirrors `AIProviderListView` (Feature #50 WI-6a + bug #174 fix)
// exactly:
// - `@Bindable` ViewModel so SwiftUI re-renders when the underlying
//   `profiles` / `activeID` mutate.
// - `WebDAVEditorContext` Identifiable wrapper drives `.sheet(item:)`
//   so add-vs-edit presentation is atomic (no separate state pair
//   like the pre-bug-174 split that could race).
// - Two-button row pattern (radio + pencil) — `.buttonStyle(.borderless)`
//   on each so SwiftUI keeps them as distinct hit areas instead of
//   merging into one row-wide tap that would steal the pencil.
// - Empty state with globe icon + Add CTA, mirroring `OPDSCatalogListView`
//   precedent (a project convention).
// - Resync via `webdavProfilesDidChange` notification when an external
//   path mutates the store (e.g. WI-4b's editor sheet, or WI-2's
//   migrator running mid-presentation).
//
// @coordinates-with: WebDAVProfileListViewModel.swift,
//   WebDAVServerProfile.swift, WebDAVServerProfileStore.swift,
//   WebDAVServerProfileEditSheet.swift, WebDAVSyncView.swift

import SwiftUI

/// One-shot wrapper that drives `.sheet(item:)` for the editor sheet.
/// Same race-fix rationale as `AIEditorContext` (bug #174): folding
/// "what to edit" + "is the sheet up" into one `Identifiable` value
/// makes presentation atomic and replaces the pre-bug-174 split
/// `editingProfile + showEditor` state pair.
///
/// `id` is the profile UUID string for edit-mode, or `"new"` for
/// add-mode, so SwiftUI re-creates the sheet body on target change.
struct WebDAVEditorContext: Identifiable, Equatable, Sendable {
    /// Non-nil = edit-mode; nil = add-new.
    let profile: WebDAVServerProfile?

    var id: String {
        profile?.id.uuidString ?? "new"
    }

    static func add() -> WebDAVEditorContext {
        WebDAVEditorContext(profile: nil)
    }

    static func edit(_ profile: WebDAVServerProfile) -> WebDAVEditorContext {
        WebDAVEditorContext(profile: profile)
    }
}

/// Unified alert state for the list view. Codex round-2 Medium fix:
/// SwiftUI honors only one `.alert(...)` per view branch in practice,
/// so the previous dual-alert (`listError` + delete-confirm) had one
/// of the two paths becoming unreachable depending on system version.
/// Folding both into a single `@State alertItem` + one `.alert(...)`
/// guarantees mutually-exclusive presentation.
enum WebDAVListAlertItem: Identifiable {
    case listError(message: String)
    case confirmDeleteActive(profile: WebDAVServerProfile)

    var id: String {
        switch self {
        case .listError: return "listError"
        case .confirmDeleteActive(let p): return "confirmDelete-\(p.id.uuidString)"
        }
    }
}

/// List of saved WebDAV server profiles with active selection.
struct WebDAVServerProfileListView: View {
    /// The page's title, and the row's that opens it.
    static var title: String { homeText("Servers") }

    @Bindable var viewModel: WebDAVProfileListViewModel

    /// Single `Identifiable` state field that drives the editor sheet
    /// (`.sheet(item:)`). Nil = no sheet; non-nil = present for the
    /// wrapped target. See `WebDAVEditorContext` for the race rationale.
    @State private var editorContext: WebDAVEditorContext? = nil

    /// Unified alert state. Nil = no alert; non-nil = present the
    /// indicated alert (list error or active-delete confirmation).
    @State private var alertItem: WebDAVListAlertItem? = nil

    var body: some View {
        Group {
            if viewModel.profiles.isEmpty {
                emptyState
            } else {
                profileList
            }
        }
        .yueduSettingsSurface()
        .navigationTitle(Self.title)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editorContext = .add()
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityIdentifier("addWebDAVProfileButton")
                .accessibilityLabel("Add server")
            }
        }
        .task {
            await viewModel.loadProfiles()
        }
        // Resync when external mutation lands (WI-2 migrator OR future
        // WI-4b editor upserts) while we're presented.
        .onReceive(NotificationCenter.default.publisher(for: .webdavProfilesDidChange)) { _ in
            Task { await viewModel.loadProfiles() }
        }
        .sheet(item: $editorContext) { context in
            WebDAVServerProfileEditSheet(
                viewModel: viewModel,
                existing: context.profile
            )
        }
        // Codex round-2 Medium fix: single `.alert(...)` driven by an
        // Identifiable enum. The previous dual-alert (listError + delete-
        // confirm) hit SwiftUI's "one alert per branch" limitation and
        // could leave one path silently unreachable depending on system
        // version.
        .onChange(of: viewModel.listError) { _, newValue in
            if let msg = newValue {
                // Only promote into the unified slot if no higher-priority
                // alert is already on screen. The delete-confirm prompt
                // is the user-blocking path; the listError is informational.
                if alertItem == nil {
                    alertItem = .listError(message: msg)
                }
            }
        }
        .alert(
            alertTitle(for: alertItem),
            isPresented: alertIsPresentedBinding,
            presenting: alertItem
        ) { item in
            alertButtons(for: item)
        } message: { item in
            Text(alertMessageText(for: item))
        }
    }

    // MARK: - Unified alert plumbing

    private var alertIsPresentedBinding: Binding<Bool> {
        Binding(
            get: { alertItem != nil },
            set: { presented in
                if !presented {
                    // Mirror dismissal back into the source state so the
                    // listError doesn't re-prompt immediately on the
                    // next re-render.
                    if case .listError = alertItem {
                        viewModel.listError = nil
                    }
                    alertItem = nil
                }
            }
        )
    }

    private func alertTitle(for item: WebDAVListAlertItem?) -> String {
        switch item {
        case .listError: return String(localized: "Profile Error")
        case .confirmDeleteActive: return String(localized: "Delete active server?")
        case .none: return ""
        }
    }

    @ViewBuilder
    private func alertButtons(for item: WebDAVListAlertItem) -> some View {
        switch item {
        case .listError:
            Button("OK", role: .cancel) {
                // Codex round-3 Medium fix: clear BOTH the local alert
                // slot and the underlying viewModel.listError. Direct
                // button taps don't drive the `alertIsPresentedBinding`
                // setter, so a setter-only clear would leave the VM
                // state stale (later same-message errors would silently
                // re-promote, or fail to re-trigger `.onChange`).
                viewModel.listError = nil
                alertItem = nil
            }
            .accessibilityIdentifier("listErrorOKButton")
        case .confirmDeleteActive(let target):
            Button("Delete", role: .destructive) {
                let id = target.id
                alertItem = nil
                Task { await viewModel.deleteProfile(id) }
                // Codex round-3 Medium fix: if a list error queued up
                // while the confirm was on screen, surface it now.
                promoteDeferredListErrorIfAny()
            }
            .accessibilityIdentifier("confirmDeleteActiveWebDAVProfile")
            Button("Cancel", role: .cancel) {
                alertItem = nil
                promoteDeferredListErrorIfAny()
            }
            .accessibilityIdentifier("cancelDeleteActiveWebDAVProfile")
        }
    }

    /// Promote a deferred `viewModel.listError` into the unified alert
    /// slot if one was queued while a higher-priority alert was on
    /// screen. The `.onChange(of: viewModel.listError)` watcher skips
    /// promotion when `alertItem != nil`; this helper covers the tail
    /// case of "confirm-alert dismissed but listError still non-nil".
    private func promoteDeferredListErrorIfAny() {
        if alertItem == nil, let msg = viewModel.listError {
            alertItem = .listError(message: msg)
        }
    }

    private func alertMessageText(for item: WebDAVListAlertItem) -> String {
        switch item {
        case .listError(let message):
            return message
        case .confirmDeleteActive(let target):
            return String(localized: "\"\(target.displayName)\" is currently the active backup server. Deleting it leaves no active server until you switch to another or add one.")
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        ContentUnavailableView {
            Label(homeText("No Servers"), systemImage: "externaldrive.connected.to.line.below")
        } description: {
            Text(homeText("Add a WebDAV server to back up and restore your library. You can keep several and switch between them."))
        } actions: {
            Button(homeText("Add Server")) { editorContext = .add() }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("emptyAddWebDAVServerButton")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("webdavServersEmptyState")
    }

    // MARK: - Profile List

    private var profileList: some View {
        Form {
            Section {
                ForEach(viewModel.profiles) { profile in
                    profileRow(profile)
                }
            } footer: {
                Text(homeText("Tap a server to back up to it. Swipe to edit or delete."))
                    .yueduSettingsFooter()
            }
            .listRowBackground(DSColor.surface)
            Section {
                Button {
                    editorContext = .add()
                } label: {
                    Label(homeText("Add Server"), systemImage: "plus")
                }
                .accessibilityIdentifier("addWebDAVServerRow")
            }
            .listRowBackground(DSColor.surface)
        }
        .accessibilityIdentifier("webdavServersList")
    }

    @ViewBuilder
    private func profileRow(_ profile: WebDAVServerProfile) -> some View {
        let isActive = viewModel.activeID == profile.id
        HStack(spacing: DSSpacing.md) {
            Button {
                Task { await viewModel.setActive(profile.id) }
            } label: {
                HStack(spacing: DSSpacing.md) {
                    VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                        Text(profile.displayName)
                            .font(DSFont.body)
                            .foregroundStyle(DSColor.textPrimary)
                        Text([profile.username, profile.serverURL].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(DSFont.subheadline)
                            .foregroundStyle(DSColor.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                    if isActive {
                        Image(systemName: "checkmark")
                            .font(DSFont.body.weight(.semibold))
                            .foregroundStyle(DSColor.accent)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("webdavProfileRow_\(profile.id.uuidString)")
            .accessibilityLabel(rowAccessibilityLabel(for: profile))
            .accessibilityValue(isActive ? "Active" : "Not active")
            .accessibilityAddTraits(isActive ? [.isSelected, .isButton] : .isButton)
            .accessibilityHint(isActive ? "" : "Double-tap to make active.")

            Button {
                editorContext = .edit(profile)
            } label: {
                Image(systemName: "info.circle")
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.accent)
                    .frame(width: DSLayout.minimumTapTarget, height: DSLayout.minimumTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("editWebDAVProfileButton_\(profile.id.uuidString)")
            .accessibilityLabel("Edit \(profile.displayName)")
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // No destructive role: that takes the row away before the dialog has asked.
            Button {
                if isActive {
                    alertItem = .confirmDeleteActive(profile: profile)
                } else {
                    Task { await viewModel.deleteProfile(profile.id) }
                }
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(DSColor.destructive)
            .accessibilityIdentifier("deleteWebDAVProfile_\(profile.id.uuidString)")
            Button {
                editorContext = .edit(profile)
            } label: {
                Label(homeText("Edit"), systemImage: "pencil")
            }
            .accessibilityIdentifier("editWebDAVProfile_\(profile.id.uuidString)")
        }
    }

    // MARK: - Accessibility helpers

    /// Builds a VoiceOver label that disambiguates duplicate display
    /// names by appending username + host. Two profiles with identical
    /// names but different credentials would otherwise sound identical
    /// to non-visual users.
    private func rowAccessibilityLabel(for profile: WebDAVServerProfile) -> String {
        var parts: [String] = [profile.displayName]
        if !profile.username.isEmpty {
            parts.append(profile.username)
        }
        if let host = URL(string: profile.serverURL)?.host, !host.isEmpty {
            parts.append(host)
        }
        return parts.joined(separator: ", ")
    }
}
