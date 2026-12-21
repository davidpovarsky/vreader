// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc.
// Modules/Features/RSS/RSSListView.swift (sheets) — ReaderStore owns all data and extraction in this host.
import NookKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct RSSOPMLImportSheet: View {
    @Binding var isPresented: Bool
    let onFileCompletion: (Result<[URL], Error>) -> Void
    let onDataImport: (Data) -> Void

    @State private var showFileImporter = false
    @State private var urlString = ""
    @State private var isLoading = false
    @State private var message = ""
    @State private var showMessage = false

    private var opmlContentTypes: [UTType] {
        var contentTypes: [UTType] = []
        if let opmlByExtension = UTType(filenameExtension: "opml") {
            contentTypes.append(opmlByExtension)
        }
        if let registeredOPML = UTType("org.opml.opml") {
            contentTypes.append(registeredOPML)
        }
        contentTypes.append(.xml)
        return contentTypes
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(String(localized: "OPML Address", bundle: .module)).foregroundStyle(DSColor.textSecondary)) {
                    TextField(text: $urlString) { Text(verbatim: "https://example.com/subscriptions.opml") }
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button {
                        Task { await importFromURL() }
                    } label: {
                        Label(String(localized: "Import OPML from Address", bundle: .module), systemImage: "link.badge.plus")
                    }
                    .disabled(urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
                }
                .interfaceSectionSurface()

                Section(header: Text(String(localized: "File on This Device", bundle: .module)).foregroundStyle(DSColor.textSecondary)) {
                    Button {
                        showFileImporter = true
                    } label: {
                        Label(String(localized: "Choose an OPML File", bundle: .module), systemImage: "doc.badge.plus")
                    }
                }
                .interfaceSectionSurface()

            }
            .softScrollEdges()
                .navigationTitle(String(localized: "Import OPML", bundle: .module))
                .toolbarTitleDisplayMode(.inline)
                .themedAppSurface()
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            isPresented = false
                        } label: {
                            Label(String(localized: "Close", bundle: .module), systemImage: "xmark")
                                .labelStyle(.iconOnly)
                        }
                    }
                }
                .alert(String(localized: "Import OPML", bundle: .module), isPresented: $showMessage) {
                    Button(String(localized: "OK", bundle: .module), role: .cancel) {}
                } message: {
                    Text(message)
                }
            .disabled(isLoading)
            .overlay {
                if isLoading {
                    ProgressView(String(localized: "Importing, please wait…", bundle: .module))
                        .padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: opmlContentTypes,
                allowsMultipleSelection: false
            ) { result in
                onFileCompletion(result)
            }
        }
    }

    @MainActor
    private func importFromURL() async {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), url.host() != nil,
              url.user == nil, url.password == nil else {
            message = String(localized: "This is not a valid web address.", bundle: .module)
            showMessage = true
            return
        }

        isLoading = true
        defer { isLoading = false }

        // Host: nothing of this visit is kept, and a stalled server cannot hold the sheet.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 60
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        do {
            let (data, response) = try await session.data(from: url)
            if let httpResponse = response as? HTTPURLResponse,
               !(200...299).contains(httpResponse.statusCode) {
                throw URLError(.badServerResponse)
            }

            onDataImport(data)
        } catch {
            message = String(format: String(localized: "OPML import failed: %@", bundle: .module), error.localizedDescription)
            showMessage = true
        }
    }
}

struct AddRSSSourceSheet: View {
    private static let rootFolderID = "__rss_root_folder__"

    @Binding var isPresented: Bool
    let store: ReaderStore
    let folders: [String]

    @State private var name = ""
    @State private var url = ""
    @State private var selectedFolderID = Self.rootFolderID
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(String(localized: "Name (Optional)", bundle: .module)).foregroundStyle(DSColor.textSecondary)) {
                    TextField(String(localized: "Leave empty to use the feed’s own name", bundle: .module), text: $name)
                }
                .interfaceSectionSurface()
                Section(header: Text(String(localized: "RSS Address", bundle: .module)).foregroundStyle(DSColor.textSecondary)) {
                    TextField(text: $url) { Text(verbatim: "https://") }
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .onChange(of: url) { _, _ in errorMessage = nil }
                        .accessibilityIdentifier("yueduRSSAddURL")
                }
                .interfaceSectionSurface()
                Section(header: Text(String(localized: "Folder", bundle: .module)).foregroundStyle(DSColor.textSecondary)) {
                    Picker(String(localized: "Folder", bundle: .module), selection: $selectedFolderID) {
                        Text(String(localized: "No Folder", bundle: .module)).tag(Self.rootFolderID)
                        ForEach(folders, id: \.self) { folder in
                            Text(folder).tag(folder)
                        }
                    }
                }
                .interfaceSectionSurface()

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("yueduRSSAddError")
                    }
                    .interfaceSectionSurface()
                }
            }
            .disabled(isLoading)
            .interactiveDismissDisabled(isLoading)
            .softScrollEdges()
            .navigationTitle(String(localized: "Add RSS Feed", bundle: .module))
            .toolbarTitleDisplayMode(.inline)
            .themedAppSurface()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        isPresented = false
                    } label: {
                        Label(String(localized: "Cancel", bundle: .module), systemImage: "xmark")
                            .labelStyle(.iconOnly)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await addSource() }
                    } label: {
                        Label(String(localized: "Add", bundle: .module), systemImage: "checkmark")
                            .labelStyle(.iconOnly)
                    }
                    .disabled(url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
                    .accessibilityIdentifier("yueduRSSAddSubmit")
                }
            }
            .overlay {
                if isLoading {
                    ProgressView(String(localized: "Checking the feed…", bundle: .module))
                        .padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    /// ReaderStore validates and fetches the address before it keeps the feed, so a
    /// failure is shown here (as the edit sheet does) and nothing is added.
    @MainActor
    private func addSource() async {
        let trimmedURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty else { return }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let folder = folders.first { $0 == selectedFolderID }
        do {
            try await store.addFeed(urlString: trimmedURL, toFolder: folder ?? "")
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty, let added = store.feedSelection.first {
            store.renameFeed(added, to: trimmedName)
        }
        // Adding a feed selects its first article; nobody opened it here.
        store.selectedArticleID = nil
        isPresented = false
    }
}

struct AddRSSFolderSheet: View {
    @Binding var isPresented: Bool
    let store: ReaderStore

    @State private var name = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(String(localized: "Folder Name", bundle: .module)).foregroundStyle(DSColor.textSecondary)) {
                    TextField(String(localized: "Folder Name", bundle: .module), text: $name)
                }
                .interfaceSectionSurface()
            }
            .softScrollEdges()
            .navigationTitle(String(localized: "New Folder", bundle: .module))
            .toolbarTitleDisplayMode(.inline)
            .themedAppSurface()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        isPresented = false
                    } label: {
                        Label(String(localized: "Cancel", bundle: .module), systemImage: "xmark")
                            .labelStyle(.iconOnly)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        addFolder()
                    } label: {
                        Label(String(localized: "Add", bundle: .module), systemImage: "checkmark")
                            .labelStyle(.iconOnly)
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func addFolder() {
        store.createFolder(name)
        isPresented = false
    }
}

struct RenameRSSFolderSheet: View {
    let folder: String
    let store: ReaderStore
    @Environment(\.dismiss) private var dismiss

    @State private var name: String

    init(folder: String, store: ReaderStore) {
        self.folder = folder
        self.store = store
        _name = State(initialValue: folder)
    }

    /// Host: a folder is its name, so a name another folder has cannot be saved.
    private var canSave: Bool {
        let updated = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !updated.isEmpty && (updated == folder || !store.feedFolders.contains(updated))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(String(localized: "Folder Name", bundle: .module)).foregroundStyle(DSColor.textSecondary)) {
                    TextField(String(localized: "Folder Name", bundle: .module), text: $name)
                }
                .interfaceSectionSurface()
            }
            .softScrollEdges()
            .navigationTitle(String(localized: "Rename", bundle: .module))
            .toolbarTitleDisplayMode(.inline)
            .themedAppSurface()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Label(String(localized: "Cancel", bundle: .module), systemImage: "xmark")
                            .labelStyle(.iconOnly)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        let updated = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.renameFolder(folder, to: updated)
                        RSSFeedOrder.shared.renameFolder(folder, to: updated)
                        dismiss()
                    } label: {
                        Label(String(localized: "Save", bundle: .module), systemImage: "checkmark")
                            .labelStyle(.iconOnly)
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}

struct RSSSourceInfoSheet: View {
    let source: Feed
    let store: ReaderStore
    @Environment(\.dismiss) private var dismiss

    private var currentSource: Feed {
        store.feed(for: source.id) ?? source
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(String(localized: "Basic Information", bundle: .module)).foregroundStyle(DSColor.textSecondary)) {
                    ThemedLabeledContent(String(localized: "Name", bundle: .module), value: currentSource.displayTitle)
                    ThemedLabeledContent(String(localized: "RSS Address", bundle: .module), value: currentSource.feedURL.absoluteString)
                    if InAppWebURL(currentSource.siteURL) != nil {
                        ThemedLabeledContent(String(localized: "Home Page", bundle: .module), value: currentSource.siteURL.absoluteString)
                    }
                    if !currentSource.folderName.isEmpty {
                        ThemedLabeledContent(String(localized: "Folder", bundle: .module), value: currentSource.folderName)
                    }
                }
                .interfaceSectionSurface()

                Section {
                    Button {
                        UIPasteboard.general.string = currentSource.feedURL.absoluteString
                    } label: {
                        Label(String(localized: "Copy Feed URL", bundle: .module), systemImage: "doc.on.doc")
                    }

                    if let url = InAppWebURL(currentSource.siteURL)?.url {
                        Button {
                            UIApplication.shared.open(url)
                        } label: {
                            Label(String(localized: "Open Home Page", bundle: .module), systemImage: "safari")
                        }
                    }
                }
                .interfaceSectionSurface()
            }
            .softScrollEdges()
            .navigationTitle(String(localized: "Get Info", bundle: .module))
            .toolbarTitleDisplayMode(.inline)
            .themedAppSurface()
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Label(String(localized: "Done", bundle: .module), systemImage: "checkmark")
                            .labelStyle(.iconOnly)
                    }
                    .accessibilityLabel(String(localized: "Done", bundle: .module))
                    .foregroundColor(DSColor.accent)
                }
            }
        }
    }
}
