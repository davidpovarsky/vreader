// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// The server form's sections, in the rows of Yuedu-reader cba03375's
// Modules/Features/Settings/WebDAVSyncView.swift (serverSection, actionsSection): a label in the
// secondary colour beside its field. The name, and saving or deleting the password, are the
// host's: it keeps several servers, and their passwords in the keychain.
//
// @coordinates-with: WebDAVServerProfileEditSheet.swift,
//   WebDAVProfileListViewModel+Editor.swift

import SwiftUI

extension WebDAVServerProfileEditSheet {

    private func field<Field: View>(_ title: String, @ViewBuilder _ content: () -> Field) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(DSColor.textSecondary)
            content()
        }
    }

    // MARK: - Name

    var nameSection: some View {
        Section {
            field(homeText("Name")) {
                TextField(homeText("Optional"), text: $name)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("webdavProfileEditName")
            }
        } footer: {
            Text(homeText("Empty uses the server's address."))
                .yueduSettingsFooter()
        }
        .listRowBackground(DSColor.surface)
    }

    // MARK: - Server settings

    @ViewBuilder
    var endpointSection: some View {
        Section {
            field(homeText("URL")) {
                TextField("https://example.com/dav", text: $serverURL)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .accessibilityIdentifier("webdavProfileEditServerURL")
                    .onChange(of: serverURL) { _, _ in
                        // The validator every path uses: http or https, and a host.
                        let trimmed = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.isEmpty || trimmed == "https://" || trimmed == "http://" {
                            serverURLError = nil
                        } else if WebDAVProfileListViewModel.validatedServerURL(from: trimmed) == nil {
                            serverURLError = Self.invalidServerURLMessage
                        } else {
                            serverURLError = nil
                        }
                    }
            }
            if let error = serverURLError {
                Text(error)
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.destructive)
                    .accessibilityIdentifier("webdavProfileEditServerURLError")
            }
            field(homeText("Account")) {
                TextField(homeText("User Name"), text: $username)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .accessibilityIdentifier("webdavProfileEditUsername")
            }
        } header: {
            Text(homeText("Server Settings")).foregroundStyle(DSColor.textSecondary)
        } footer: {
            // WebDAV accepts http for Tailscale and local network servers.
            Text("HTTPS is recommended. HTTP is accepted for Tailscale and local-network WebDAV servers.")
                .yueduSettingsFooter()
                .accessibilityIdentifier("webdavProfileEditEndpointHint")
        }
        .listRowBackground(DSColor.surface)
    }

    // MARK: - Password

    @ViewBuilder
    var passwordSection: some View {
        Section {
            field(homeText("Password")) {
                // A saved password is never read back into the field.
                SecureField(isPasswordSaved ? homeText("Saved. Enter a new one to replace it") : homeText("Password"),
                            text: $password)
                    .textContentType(.password)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("webdavProfileEditPassword")
            }
            // A new server's password is saved with the server; an existing one's on its own.
            if existing != nil {
                Button(homeText("Save Password")) {
                    Task { await saveKey() }
                }
                .disabled(password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("webdavProfileEditSavePasswordButton")
                if isPasswordSaved {
                    Button(homeText("Delete Password"), role: .destructive) {
                        Task { await deleteKey() }
                    }
                    .accessibilityIdentifier("webdavProfileEditDeletePasswordButton")
                }
            }
        } footer: {
            Text(existing == nil
                 ? homeText("The password is saved in the keychain with the server.")
                 : homeText("The password is kept in the keychain and never shown."))
                .yueduSettingsFooter()
                .accessibilityIdentifier("webdavProfileEditSavePasswordNote")
        }
        .listRowBackground(DSColor.surface)
    }

    // MARK: - Actions

    @ViewBuilder
    var testConnectionSection: some View {
        Section {
            // A new server has no saved password to test with until it is added.
            if existing != nil {
                Button {
                    Task { await runTest() }
                } label: {
                    HStack {
                        Label(homeText("Test Connection"), systemImage: "network")
                            .foregroundStyle(DSColor.accent)
                        if testInFlight {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(testInFlight || (!isPasswordSaved && password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                .accessibilityIdentifier("webdavProfileEditTestConnection")

                if let result = testResultText {
                    Text(result)
                        .font(DSFont.caption)
                        .foregroundStyle(result == Self.testSuccessText ? DSColor.textSecondary : DSColor.destructive)
                        .accessibilityIdentifier("webdavProfileEditTestResult")
                }
            } else {
                Text(homeText("Add the server, then test its connection here."))
                    .font(DSFont.footnote)
                    .foregroundStyle(DSColor.textSecondary)
                    .accessibilityIdentifier("webdavProfileEditTestConnectionNote")
            }
        } header: {
            Text(homeText("Actions")).foregroundStyle(DSColor.textSecondary)
        }
        .listRowBackground(DSColor.surface)
    }
}
