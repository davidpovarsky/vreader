// Existing VReader actions, shared by every Readr library destination.
// The shell change does not replace import, download, AI, collection or reader logic.
import SwiftUI
import OSLog

private let log = Logger(subsystem: "com.vreader.app", category: "LibraryView")

extension LibraryView {
    // MARK: - Collections

    /// Loads tags / series / collections, then presents the sidebar.
    func openCollections() {
        Task {
            let persistence = PersistenceActor(modelContainer: modelContext.container)
            collectionRecords = (try? await persistence.fetchAllCollections()) ?? []
            allTags = (try? await persistence.fetchAllTags()) ?? []
            allSeries = (try? await persistence.fetchAllSeriesNames()) ?? []
            isShowingCollections = true
        }
    }

    // MARK: - AI Chat

    /// Always offered: the destination itself asks for consent and never opens without it.
    var isAIChatAvailable: Bool { true }

    // MARK: - Update Checker (D07a)

    /// Checks enabled BookSources for new chapters on tracked books.
    func checkForBookSourceUpdates() async {
        // TODO: Wire up once books track their source URL and chapter count.
        // For now this is a no-op infrastructure hook for pull-to-refresh.
    }

    // MARK: - Navigation (bug #72)

    /// Hides the library chrome before pushing to the reader. Feature
    /// #47 WI-5 gate: only `.local` rows open the reader; tapping a
    /// non-`.local` row posts a notification the observer listens for.
    /// Not `private` — `LibraryView+Body.swift`'s grid/list buttons call it.
    func openBook(_ book: LibraryBookItem) {
        log.info("openBook: \(book.fingerprintKey, privacy: .public) fileState=\(book.fileState.rawValue, privacy: .public) isReadable=\(book.isReadable, privacy: .public)")
        guard book.isReadable else {
            log.info("openBook: posting libraryRowTappedWhileNotLocal for \(book.fingerprintKey, privacy: .public)")
            NotificationCenter.default.post(
                name: .libraryRowTappedWhileNotLocal,
                object: nil,
                userInfo: [
                    "fingerprintKey": book.fingerprintKey,
                    "fileState": book.fileState.rawValue
                ]
            )
            return
        }
        isPushingReader = true
        navigationPath.append(book)
    }
}
