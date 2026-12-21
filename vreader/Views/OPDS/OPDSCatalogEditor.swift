// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/Bookshelf/
// OPDSImportView.swift (RemoteLibraryConnectionEditor). Left out: the WebDAV index and Calibre
// progress switches, whose libraries the host does not have.

import SwiftUI
import UIKit

/// Adds or edits a catalog. It holds a draft: the back button leaves without saving.
struct OPDSCatalogEditor: View {
    let catalog: OPDSSavedCatalog?
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var url: String
    @State private var username: String
    @State private var password: String
    @State private var isTesting = false
    @State private var testResult: String?
    @State private var testTask: Task<Void, Never>?

    init(catalog: OPDSSavedCatalog? = nil) {
        self.catalog = catalog
        _name = State(initialValue: catalog?.name ?? "")
        _url = State(initialValue: catalog?.url ?? "")
        _username = State(initialValue: catalog?.username ?? "")
        _password = State(initialValue: catalog?.password ?? "")
    }

    private var normalizedURL: URL? { OPDSCatalogStore.normalizedURL(url) }

    var body: some View {
        Form {
            Section {
                TextField(sourcesText("Name (optional)"), text: $name)
                    .accessibilityIdentifier("opdsCatalogNameField")
                TextField(sourcesText("Server address"), text: $url)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .accessibilityIdentifier("opdsCatalogURLField")
            } header: {
                Text("Catalog Info")
                    .foregroundStyle(DSColor.textSecondary)
            }
            .sourcesSectionSurface()
            Section("Authentication (Optional)") {
                TextField("Username", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("opdsCatalogUsernameField")
                SecureField("Password", text: $password)
                    .accessibilityIdentifier("opdsCatalogPasswordField")
            }
            .sourcesSectionSurface()
            Section {
                Button(action: testConnection) {
                    HStack {
                        Text(sourcesText("Test connection"))
                        Spacer()
                        if isTesting { ProgressView() }
                    }
                }
                .disabled(normalizedURL == nil || isTesting)
                .accessibilityIdentifier("opdsCatalogTestButton")
                if let testResult {
                    Text(testResult)
                        .foregroundStyle(DSColor.textSecondary)
                        .accessibilityIdentifier("opdsCatalogTestResult")
                }
            }
            .sourcesSectionSurface()
        }
        .sourcesPageSurface()
        .navigationTitle(catalog == nil ? Text("Add Catalog") : Text("Edit Catalog"))
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: save) {
                    Label("Save", systemImage: "checkmark").labelStyle(.iconOnly)
                }
                .disabled(normalizedURL == nil)
                .accessibilityIdentifier("opdsCatalogSaveButton")
            }
        }
        .onDisappear { testTask?.cancel() }
        .onChange(of: url) { forgetTest() }
        .onChange(of: username) { forgetTest() }
        .onChange(of: password) { forgetTest() }
    }

    private func forgetTest() {
        testTask?.cancel()
        isTesting = false
        testResult = nil
    }

    private func save() {
        guard let address = normalizedURL else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        OPDSCatalogStore.shared.save(OPDSSavedCatalog(
            id: catalog?.id ?? UUID(),
            name: trimmedName.isEmpty ? (address.host() ?? address.absoluteString) : trimmedName,
            url: address.absoluteString,
            username: username.isEmpty ? nil : username,
            password: password.isEmpty ? nil : password
        ))
        dismiss()
    }

    /// Asks the server for the feed itself, with what is typed here: a success means the address
    /// answered with a catalog the app can read, not only that a server is there.
    private func testConnection() {
        guard let address = normalizedURL else { return }
        isTesting = true
        testResult = nil
        // As browsing sends them (`HomeCatalogStore.credentials`): both, or neither.
        let credentials = username.isEmpty || password.isEmpty ? nil : OPDSCredentials(username: username, password: password, catalogURL: address)
        testTask = Task {
            let result: String
            do {
                _ = try await OPDSClient().fetchFeed(url: address, credentials: credentials)
                result = sourcesText("Connection succeeded")
            } catch {
                result = error.localizedDescription
            }
            guard !Task.isCancelled else { return }
            testResult = result
            isTesting = false
            UIAccessibility.post(notification: .announcement, argument: result)
        }
    }
}
