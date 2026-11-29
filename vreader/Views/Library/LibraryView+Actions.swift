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

    /// Whether the AI chat button should be visible in the nav bar.
    var isAIChatAvailable: Bool {
        AIReaderAvailability.isAvailable(
            featureFlags: FeatureFlags.shared,
            keychainService: KeychainService(),
            consentManager: AIConsentManager()
        )
    }

    /// Bug #93: lazily resolves the general-chat VM, caching it in
    /// `@State` so it survives sheet dismiss/re-present.
    var resolvedGeneralChatVM: AIChatViewModel {
        if let existing = generalChatVM { return existing }
        let vm = makeGeneralChatViewModel()
        DispatchQueue.main.async {
            generalChatVM = vm
        }
        return vm
    }

    /// Creates an AIChatViewModel for general (non-book) chat.
    func makeGeneralChatViewModel() -> AIChatViewModel {
        let service = AIService(
            featureFlags: FeatureFlags.shared,
            consentManager: AIConsentManager(),
            keychainService: KeychainService(),
            profileStore: ProviderProfileStore.shared
        )
        let vm = AIChatViewModel(aiService: service, bookFingerprint: nil)
        // Feature #91: when agenticTools is ON, build a library-only agentic registry
        // (no open book → no search_current_book; search_other_books + get_book_content
        // span the whole library) OFF-MAIN, then inject it. nil → non-agentic chat.
        if FeatureFlags.shared.agenticTools {
            let persistence = PersistenceActor(modelContainer: modelContext.container)
            Task { @MainActor [weak vm] in
                let registry = try? await AgenticToolRegistryBuilder.buildLive(
                    currentBook: nil, library: persistence)
                vm?.setAgenticRegistry(registry)
            }
        }
        return vm
    }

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
