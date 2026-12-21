// Purpose: Remembers which books were only opened from a catalog and never saved, and removes
// the ones a crash left behind.
//
// Key decisions:
// - The registry is in UserDefaults, so it survives the process being killed with a reader open.
// - A mark names the process that made it. Only marks of earlier processes are ever cleaned up,
//   so a book open in any window of this one is out of reach.
// - The cleanup runs once, at launch. The library's first load and every import wait for it: no
//   card can be tapped, and no file imported into the same record, while it works.
// - When in doubt the book stays. A favourite, a book in a collection or with any mark of the
//   reader's is kept and its mark dropped, and so is every book marked before marks had a
//   version: no cleanup ran in those builds, so such a book may have been in use since.
//
// @coordinates-with: CatalogTransientReaderView.swift, CatalogActionModel.swift,
//   BookImporter.swift, VReaderApp.swift, LibraryView.swift

import Foundation
import SwiftData

enum CatalogTransientStore {
    static let defaultsKey = "catalog.transientFingerprintSessions"

    private static let markVersion = "2:"
    /// Stable for the lifetime of this process, and new after a relaunch.
    private static let currentMark = markVersion + UUID().uuidString

    // MARK: Marks

    static func isMarked(_ fingerprintKey: String, in defaults: UserDefaults = .standard) -> Bool {
        marks(in: defaults)[fingerprintKey] != nil
    }

    static func mark(_ fingerprintKey: String, in defaults: UserDefaults = .standard) {
        change(defaults) { $0[fingerprintKey] = currentMark }
    }

    static func unmark(_ fingerprintKey: String, in defaults: UserDefaults = .standard) {
        change(defaults) { $0[fingerprintKey] = nil }
    }

    // MARK: Launch

    @MainActor private static var launchCleanup: Task<Void, Never>?

    /// Starts the cleanup, once per process.
    @MainActor static func cleanUpAtLaunch(using persistence: PersistenceActor) {
        guard launchCleanup == nil else { return }
        launchCleanup = Task { await cleanupStale(using: persistence) }
    }

    /// Returns when the launch's cleanup is over; at once when none was started.
    @MainActor static func waitForLaunchCleanup() async {
        await launchCleanup?.value
    }

    static func cleanupStale(using persistence: PersistenceActor, defaults: UserDefaults = .standard) async {
        for (key, mark) in marks(in: defaults) where mark != currentMark {
            guard mark.hasPrefix(markVersion) else {
                unmark(key, in: defaults)
                continue
            }
            let standing: PersistenceActor.TransientStanding
            do {
                standing = try await persistence.transientStanding(fingerprintKey: key)
            } catch {
                // Unknown: nothing is deleted, and the next launch asks again.
                continue
            }
            switch standing {
            case .missing, .kept:
                unmark(key, in: defaults)
            case .untouched(let format):
                // Saved, or opened again by this process, since the marks were read.
                guard marks(in: defaults)[key] == mark else { continue }
                await remove(fingerprintKey: key, format: format, using: persistence, defaults: defaults)
            }
        }
    }

    // MARK: Removal

    static func removeTransientBook(_ book: LibraryBookItem, using persistence: PersistenceActor?) async {
        guard let persistence else { return }
        await remove(fingerprintKey: book.fingerprintKey, format: book.format, using: persistence, defaults: .standard)
    }

    private static func remove(fingerprintKey: String, format: String, using persistence: PersistenceActor,
                               defaults: UserDefaults) async {
        let fileURL = ImportedBookFileURL.resolveExisting(fingerprintKey: fingerprintKey, format: format)
        // EPUB imports may already have a persistent extraction cache. Resolve it before
        // deleting the file, because the cache key reads the file's attributes.
        let epubCacheURL = format.lowercased() == "epub" ? try? EPUBPreExtractor.cacheDirectory(for: fileURL) : nil

        do {
            try await persistence.deleteBook(fingerprintKey: fingerprintKey)
        } catch {
            // The record is still there and needs its file. Its mark stays for the next launch.
            return
        }
        try? FileManager.default.removeItem(at: fileURL)
        if let epubCacheURL { try? FileManager.default.removeItem(at: epubCacheURL) }
        unmark(fingerprintKey, in: defaults)

        // The library takes bookDidImport as "read the books again".
        await MainActor.run {
            NotificationCenter.default.post(name: .bookDidImport, object: nil,
                                            userInfo: ["fingerprintKey": fingerprintKey])
        }
    }

    // MARK: Storage

    private static let lock = NSLock()

    static func marks(in defaults: UserDefaults) -> [String: String] {
        defaults.dictionary(forKey: defaultsKey) as? [String: String] ?? [:]
    }

    /// Reading and writing back is one step: an import and a cleanup can both be at it.
    private static func change(_ defaults: UserDefaults, _ edit: (inout [String: String]) -> Void) {
        lock.withLock {
            var current = marks(in: defaults)
            edit(&current)
            defaults.set(current, forKey: defaultsKey)
        }
    }
}

extension PersistenceActor {
    /// What became of a book that was opened without being saved.
    enum TransientStanding: Equatable, Sendable {
        case missing
        /// Something about it says the reader means to have it.
        case kept
        case untouched(format: String)
    }

    func transientStanding(fingerprintKey: String) throws -> TransientStanding {
        let context = ModelContext(modelContainer)
        var descriptor = FetchDescriptor<Book>(predicate: #Predicate { $0.fingerprintKey == fingerprintKey })
        descriptor.fetchLimit = 1
        guard let book = try context.fetch(descriptor).first else { return .missing }
        let isKept = book.isFavorite || !book.tags.isEmpty || book.seriesName != nil || book.blobPath != nil
            || !book.bookCollections.isEmpty || !book.bookmarks.isEmpty || !book.highlights.isEmpty
            || !book.annotations.isEmpty || !book.chatSessions.isEmpty
            // Brought in by the reader, by a backup or from another device.
            || book.provenance.source != .localCopy
        return isKept ? .kept : .untouched(format: book.format)
    }
}
