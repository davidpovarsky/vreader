// Purpose: Long-lived owner of the on-device semantic library search that the
// Hanlin conversation tools use. Hanlin owns the model, the tool loop and MCP.

import Foundation
import OSLog

enum AIAgentSemanticRuntimeStatus: Sendable, Equatable {
    case disabled
    case modelMissing
    case loadingModel
    case indexing(bookKey: String, progress: Double)
    case ready
    case failed(String)

    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }
}

@MainActor
final class AIAgentProductionRuntime {
    private static let log = Logger(subsystem: "com.vreader.app", category: "AIAgentProductionRuntime")

    static let shared = AIAgentProductionRuntime()

    private let capabilityStore: AIAgentCapabilityPreferencesStore
    private let semanticModelManager: AISemanticModelManager

    // Shared persistent stores for semantic indexing & ANN search
    private let sharedIndexStore = SemanticIndexStore()
    private let sharedMetadataStore = SemanticIndexMetadataStore()
    private var semanticIndexCoordinator: SemanticIndexCoordinator?
    private var activeSemanticSearchService: SemanticSearchService?
    private(set) var libraryIndexer: AIAgentSemanticLibraryIndexer?
    private(set) var semanticRuntimeStatus: AIAgentSemanticRuntimeStatus = .disabled
    private var deletionObserverTask: Task<Void, Never>?

    init(
        capabilityStore: AIAgentCapabilityPreferencesStore = .shared,
        semanticModelManager: AISemanticModelManager = .shared
    ) {
        self.capabilityStore = capabilityStore
        self.semanticModelManager = semanticModelManager

        let notifications = NotificationCenter.default.notifications(named: .libraryBookDidDelete)
        self.deletionObserverTask = Task { @MainActor [weak self] in
            for await note in notifications {
                guard let self else { break }
                let key = (note.userInfo?["fingerprintKey"] as? String) ?? (note.object as? String)
                if let key, !key.isEmpty {
                    await self.handleBookDeleted(fingerprintKey: key)
                }
            }
        }
    }

    deinit {
        deletionObserverTask?.cancel()
    }

    /// Removes semantic index vectors and metadata when a book is deleted from the library.
    func handleBookDeleted(fingerprintKey: String) async {
        if let indexer = libraryIndexer {
            try? await indexer.deleteIndex(forBookKey: fingerprintKey)
        } else if let coordinator = semanticIndexCoordinator {
            try? await coordinator.removeBookIndex(fingerprintKey: fingerprintKey)
        } else {
            try? await sharedMetadataStore.remove(forBook: fingerprintKey)
            try? await sharedIndexStore.delete(bookFingerprintKey: fingerprintKey)
        }
    }

    /// Returns the long-lived coordinator or initializes it once.
    func getOrInitSemanticCoordinator(embeddingService: any SemanticEmbeddingProviding) -> SemanticIndexCoordinator {
        if let existing = self.semanticIndexCoordinator {
            return existing
        }
        let coordinator = SemanticIndexCoordinator(
            embeddingService: embeddingService,
            metadataStore: self.sharedMetadataStore,
            indexStore: self.sharedIndexStore
        )
        self.semanticIndexCoordinator = coordinator
        return coordinator
    }

    /// True once the on-device model is installed and the reader turned the search on.
    func isSemanticSearchAvailable() async -> Bool {
        let isEnabled = await capabilityStore.load().isSemanticSearchEnabled
        let isInstalled = await semanticModelManager.state.isInstalled
        return isEnabled && isInstalled
    }

    /// The long-lived semantic search over the library, or nil while it is not set up.
    /// The first call starts the library indexer, which covers the open book too.
    func semanticSearch(library: any LibraryPersisting) async -> SemanticSearchService? {
        guard await isSemanticSearchAvailable() else {
            semanticRuntimeStatus = .disabled
            return nil
        }
        if await !semanticModelManager.state.isReady {
            semanticRuntimeStatus = .loadingModel
            do {
                try await semanticModelManager.ensureLoaded()
            } catch {
                semanticRuntimeStatus = .failed(String(localized: "Failed to load model: \(error.localizedDescription)"))
                Self.log.error("Failed to load semantic model: \(error.localizedDescription)")
                return nil
            }
        }
        guard let embeddingService = await semanticModelManager.loadedEmbeddingService else {
            semanticRuntimeStatus = .modelMissing
            return nil
        }
        let service = activeSemanticSearchService ?? SemanticSearchService(
            embeddingService: embeddingService, metadataStore: sharedMetadataStore, indexStore: sharedIndexStore)
        activeSemanticSearchService = service
        if libraryIndexer == nil {
            let usesOCR = await capabilityStore.load().isOCREnabled
            let indexer = AIAgentSemanticLibraryIndexer(
                library: library,
                coordinator: getOrInitSemanticCoordinator(embeddingService: embeddingService),
                metadataStore: sharedMetadataStore, indexStore: sharedIndexStore,
                embeddingService: embeddingService, ocrService: usesOCR ? PDFOCRService() : nil)
            libraryIndexer = indexer
            Task { await indexer.startIndexing(forceRebuild: false) }
        }
        semanticRuntimeStatus = .ready
        return service
    }
}
