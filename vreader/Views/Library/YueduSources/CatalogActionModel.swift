// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/Bookshelf/
// RemoteLibraryActionModel.swift. Reading and saving go through the host's importer and its
// transient-book registry (CatalogTransientStore).

import Combine
import SwiftUI
import UIKit

/// A book of a catalog open in the app's reader. A transient one leaves the library again when
/// its reader closes, unless it was saved there.
struct CatalogReading: Identifiable, Hashable {
    let book: LibraryBookItem
    let isTransient: Bool

    var id: String { book.fingerprintKey }
}

/// Reading or saving one remote item, with its progress, its outcome and its cancellation. The
/// feeds, the detail pages and a book source's chapters all act through it.
@MainActor
final class CatalogActionModel: ObservableObject {
    enum Action: Equatable {
        case read, addToLibrary

        var progressTitle: String {
            switch self {
            case .read: sourcesText("Opening the book…")
            case .addToLibrary: sourcesText("Adding to the library…")
            }
        }
    }

    @Published private(set) var action: Action?
    /// What the running action is for: a row shows its progress there.
    @Published private(set) var activeItemID: String?
    @Published private(set) var message: String?
    @Published private(set) var failed = false
    /// The items known to be in the library, by the id they were begun with.
    @Published private(set) var savedItemIDs: Set<String> = []
    /// The reader to push.
    @Published var reading: CatalogReading?

    private var task: Task<Void, Never>?
    private var openedKeys: [String: String] = [:]

    /// Starts `action` unless one is running. `download` returns a temporary file this model
    /// deletes; its extension names the format. `prepare` runs on the library's record of it,
    /// before the reader opens.
    func begin(_ action: Action, itemID: String, title: String,
               importer: (any BookImporting)?, persistence: PersistenceActor?,
               prepare: (@Sendable (LibraryBookItem, PersistenceActor) async throws -> Void)? = nil,
               download: @escaping @Sendable () async throws -> URL) {
        guard self.action == nil else { return }
        guard let importer, let persistence else {
            failed = true
            message = String(localized: "The book importer is unavailable.")
            return
        }
        self.action = action
        activeItemID = itemID
        message = nil
        failed = false
        task = Task {
            var file: URL?
            do {
                let url = try await download()
                file = url
                try Task.checkCancellation()
                let result = try await importer.importFile(at: url, source: .localCopy, titleOverride: title)
                guard let book = try await persistence.fetchAllLibraryBooks()
                    .first(where: { $0.fingerprintKey == result.fingerprintKey }) else {
                    throw CatalogActionError.importedBookNotFound
                }
                openedKeys[itemID] = book.fingerprintKey
                if !Task.isCancelled { try await prepare?(book, persistence) }
                switch action {
                case .read:
                    if Task.isCancelled {
                        // Imported while it was being cancelled: nobody asked to keep it.
                        if !result.isDuplicate {
                            await CatalogTransientStore.removeTransientBook(book, using: persistence)
                        }
                        throw CancellationError()
                    }
                    if result.isDuplicate {
                        savedItemIDs.insert(itemID)
                    } else {
                        CatalogTransientStore.mark(book.fingerprintKey)
                    }
                    reading = CatalogReading(book: book, isTransient: !result.isDuplicate)
                case .addToLibrary:
                    CatalogTransientStore.unmark(book.fingerprintKey)
                    NotificationCenter.default.post(name: .bookDidImport, object: nil,
                                                    userInfo: ["fingerprintKey": book.fingerprintKey])
                    savedItemIDs.insert(itemID)
                    message = sourcesText("Added to the library")
                }
            } catch {
                if Task.isCancelled {
                    message = sourcesText("Cancelled")
                } else {
                    failed = true
                    message = Self.text(of: error)
                }
            }
            if let file { try? FileManager.default.removeItem(at: file) }
            self.action = nil
            activeItemID = nil
            if let message { UIAccessibility.post(notification: .announcement, argument: message) }
        }
    }

    func cancel() {
        guard action != nil else { return }
        task?.cancel()
        // Nothing else starts until the cancelled work has cleaned up after itself.
        message = sourcesText("Cancelling…")
    }

    /// The page is gone. A book being opened has nowhere left to open; one being added to the
    /// library was asked for, and is still added.
    func cancelForDisappearance() {
        if action == .read { task?.cancel() }
    }

    func clearMessage() {
        message = nil
        failed = false
    }

    /// Saved from the open reader's own control.
    func noteSaved(fingerprintKey: String) {
        for (itemID, key) in openedKeys where key == fingerprintKey { savedItemIDs.insert(itemID) }
    }

    private static func text(of error: Error) -> String {
        (error as? ImportError)?.userMessage ?? (error as? PipelineError).map(BookSourceErrorText.text(for:))
            ?? error.localizedDescription
    }
}

private enum CatalogActionError: LocalizedError {
    case importedBookNotFound

    var errorDescription: String? {
        String(localized: "The book downloaded successfully but could not be opened.")
    }
}

extension View {
    /// Opens what `model` reads in the app's reader, on the stack of the page.
    func catalogReader(_ model: CatalogActionModel) -> some View {
        modifier(CatalogReaderDestination(model: model))
    }
}

private struct CatalogReaderDestination: ViewModifier {
    @ObservedObject var model: CatalogActionModel

    func body(content: Content) -> some View {
        content
            .navigationDestination(item: $model.reading) { reading in
                CatalogTransientReaderView(book: reading.book, isTransient: reading.isTransient)
                    // The reader keeps the ink it has from the library's own route.
                    .tint(ReadrDesign.ink)
                    .hidesRootTabBar()
                    .keepsRootTabSidebarAway()
            }
            .onReceive(NotificationCenter.default.publisher(for: .catalogBookSavedToLibrary)) { note in
                guard let key = note.userInfo?["fingerprintKey"] as? String else { return }
                model.noteSaved(fingerprintKey: key)
            }
    }
}
