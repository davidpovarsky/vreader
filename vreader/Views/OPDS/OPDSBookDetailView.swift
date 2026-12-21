// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375: Modules/Features/Bookshelf/
// RemoteLibraryBookDetailView.swift (the page, its status, its menu, the format's choice and
// preference) and Modules/Features/BookDetail/WorkDetailView.swift (the two actions and the
// source's panel on the hero). Downloading and importing are the host's.

import SwiftUI

/// One downloadable file of an entry.
struct OPDSBookFormat: Identifiable, Hashable, Sendable {
    let id: String
    let url: URL
    let name: String
    let fileExtension: String

    var isSupported: Bool { Self.bookFormat(of: fileExtension) != nil }
    var readingPreference: Int { Self.preference(of: fileExtension) }

    private static func bookFormat(of fileExtension: String) -> BookFormat? {
        BookFormat.importableFormats.first { $0.fileExtensions.contains(fileExtension) }
    }

    /// EPUB first, then PDF, then whatever else can be read, then what cannot.
    static func preference(of fileExtension: String) -> Int {
        switch bookFormat(of: fileExtension) {
        case .epub: 0
        case .pdf: 1
        case .some: 2
        case nil: 9
        }
    }

    /// Fetches the file to a temporary one named for its format, which tells the importer what it is.
    func download(client: OPDSClient, credentials: OPDSCredentials?) -> @Sendable () async throws -> URL {
        { [url, fileExtension] in
            let downloaded = try await client.downloadBook(url: url, credentials: credentials)
            let target = FileManager.default.temporaryDirectory
                .appendingPathComponent("vreader-catalog-\(UUID().uuidString)")
                .appendingPathExtension(fileExtension)
            do {
                try FileManager.default.moveItem(at: downloaded, to: target)
            } catch {
                try? FileManager.default.removeItem(at: downloaded)
                throw error
            }
            return target
        }
    }
}

/// An immutable snapshot of the entry, so the page never re-reads a feed that changes under it.
struct OPDSBookItem: Hashable, Sendable {
    let id: String
    let title: String
    let author: String?
    let summary: String?
    let coverURL: URL?
    let formats: [OPDSBookFormat]

    init(entry: OPDSEntry, baseURL: URL?) {
        id = entry.id
        title = String(entry.title.prefix(500))
        author = entry.author.map { String($0.prefix(500)) }
        summary = entry.summary?.trimmingCharacters(in: .whitespacesAndNewlines)
        coverURL = entry.coverURL(against: baseURL)
        formats = entry.acquisitionLinks.enumerated().compactMap { index, link in
            // A feed is untrusted: a link to a local file or another scheme is no download.
            guard let url = link.resolvedHref(against: baseURL), url.isWebAddress else { return nil }
            let fileExtension = Self.fileExtension(for: link)
            return OPDSBookFormat(id: "\(index)-\(link.href)", url: url,
                                  name: link.formatLabel ?? fileExtension.uppercased(), fileExtension: fileExtension)
        }
        .sorted { $0.readingPreference < $1.readingPreference }
    }

    var preferredFormat: OPDSBookFormat? { formats.first }

    /// The link of the entry's preferred format, before its address is known.
    static func preferredLink(of entry: OPDSEntry) -> OPDSLink? {
        entry.acquisitionLinks.min { OPDSBookFormat.preference(of: fileExtension(for: $0)) < OPDSBookFormat.preference(of: fileExtension(for: $1)) }
    }

    /// The declared type first, then the address. An entry that names neither has always been
    /// taken for an EPUB.
    static func fileExtension(for link: OPDSLink) -> String {
        if let type = link.type?.lowercased() {
            if type.contains("epub") { return "epub" }
            if type.contains("pdf") { return "pdf" }
            if type.contains("mobi") { return "mobi" }
        }
        // An address can end in anything; a file extension is short and plain.
        let fromAddress = URL(string: link.href)?.pathExtension.lowercased() ?? ""
        let isPlain = (1...8).contains(fromAddress.count) && fromAddress.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
        return isPlain ? fromAddress : "epub"
    }
}

extension URL {
    /// Whether the address is one a catalog may send the app to.
    var isWebAddress: Bool {
        guard let scheme = scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }
}

struct OPDSBookDetailView: View {
    let item: OPDSBookItem
    let catalogID: UUID

    @ObservedObject private var store = OPDSCatalogStore.shared
    @StateObject private var actions = CatalogActionModel()
    @Environment(\.bookImporter) private var bookImporter
    @Environment(\.persistenceActor) private var persistenceActor
    @State private var selectedFormatID: String

    private let client = OPDSClient()

    init(item: OPDSBookItem, catalogID: UUID) {
        self.item = item
        self.catalogID = catalogID
        _selectedFormatID = State(initialValue: item.preferredFormat?.id ?? "")
    }

    private var selectedFormat: OPDSBookFormat? { item.formats.first { $0.id == selectedFormatID } }
    private var canAct: Bool { selectedFormat?.isSupported == true && actions.action == nil }
    /// Each format is a file, and so a book, of its own.
    private var isInLibrary: Bool { actions.savedItemIDs.contains(selectedFormatID) }

    var body: some View {
        BookDetailScaffold(title: item.title, compactAction: readAction) {
            BookDetailHero(
                cover: RemoteBookCover(url: item.coverURL, title: item.title, author: item.author,
                                       credentials: store.credentials(id: catalogID)),
                title: item.title, author: item.author ?? "", meta: "",
                primary: readAction, secondary: libraryAction,
                source: BookDetailHeroSource(name: catalogName, facts: [selectedFormat.map(label)].compactMap { $0 })
            )
        } content: {
            VStack(spacing: DSSpacing.xl) {
                BookDetailActionStatus(actions: actions)
                if let summary = item.summary, !summary.isEmpty {
                    BookDetailIntroSection(text: summary)
                }
                BookDetailInfoSection(items: infoItems)
            }
        } actions: {
            if !item.formats.isEmpty {
                Menu {
                    Picker("Format", selection: $selectedFormatID) {
                        ForEach(item.formats) { Text(label($0)).tag($0.id) }
                    }
                    .disabled(actions.action != nil)
                } label: {
                    BookDetailCardIcon(title: sourcesText("Catalog actions"), systemImage: "ellipsis")
                }
                .accessibilityIdentifier("opdsBookActions")
            }
        }
        .onChange(of: selectedFormatID) { actions.clearMessage() }
        .onDisappear { actions.cancelForDisappearance() }
        .catalogReader(actions)
    }

    private var catalogName: String { store.catalog(id: catalogID)?.name ?? String(localized: "Catalog") }

    private var readAction: BookDetailAction {
        BookDetailAction(title: sourcesText("Start reading"), systemImage: "book", isBusy: actions.action == .read,
                         isEnabled: canAct, identifier: "opdsBookRead", action: { begin(.read) })
    }

    private var libraryAction: BookDetailAction {
        BookDetailAction(title: isInLibrary ? sourcesText("In the library") : sourcesText("Add to library"),
                         systemImage: isInLibrary ? "checkmark" : "plus", isBusy: actions.action == .addToLibrary,
                         isEnabled: canAct && !isInLibrary, identifier: "opdsBookSave", action: { begin(.addToLibrary) })
    }

    private var infoItems: [BookDetailInfoItem] {
        var items = [BookDetailInfoItem(id: "catalog", label: sourcesText("Source"), value: catalogName)]
        if let selectedFormat {
            items.append(BookDetailInfoItem(
                id: "format", label: String(localized: "Format"), value: label(selectedFormat),
                choice: item.formats.count > 1 && actions.action == nil ? BookDetailInfoChoice(
                    options: item.formats.map { .init(id: $0.id, title: label($0)) }, selection: $selectedFormatID) : nil
            ))
        }
        return items
    }

    private func label(_ format: OPDSBookFormat) -> String {
        format.isSupported ? format.name : format.name + " · " + sourcesText("Not supported")
    }

    private func begin(_ action: CatalogActionModel.Action) {
        guard canAct, let format = selectedFormat else { return }
        actions.begin(action, itemID: format.id, title: item.title, importer: bookImporter, persistence: persistenceActor,
                      download: format.download(client: client, credentials: store.credentials(id: catalogID)))
    }
}
