// Purpose: One open reader's identity, position and contents for the Hanlin conversation.
// The conversation, its model and its history belong to Hanlin; this holds no book text and no engine.
//
// @coordinates-with ReaderContainerView.swift, NavonDestinations.swift, NavonReaderTools.swift,
//   AIDocumentProviderRegistry.swift

import Foundation

@Observable
@MainActor
final class ReaderAICoordinator {
    /// Changes with every position or contents change, including a change and its reversal.
    @ObservationIgnored private(set) var deliveryRevision: UInt64 = 0

    /// Current reading position, updated by `.readerPositionDidChange`.
    var currentLocator: Locator? {
        didSet { if oldValue != currentLocator { deliveryRevision &+= 1 } }
    }

    var tocEntries: [TOCEntry] = [] {
        didSet { if oldValue != tocEntries { deliveryRevision &+= 1 } }
    }

    var isAIAvailable: Bool { NavonOwner.authorized }

    /// The open reader's own listening and appearance objects, for the actions the user approves.
    struct Controls {
        let settings: ReaderSettingsStore
        let speech: TTSService
        let preparation: ReadrNarrationStartCoordinator
    }
    @ObservationIgnored var controls: Controls?

    let fallbackTitle: String
    let bookFormat: BookFormat
    let fingerprintKey: String
    let readerToken: UUID
    let documentProviderResolver: any AIDocumentProviderResolving
    var documentSessionID: AIDocumentSessionID {
        AIDocumentSessionID(fingerprintKey: fingerprintKey, readerToken: readerToken)
    }
    @ObservationIgnored private(set) var structuredRefreshGeneration: UInt = 0
    /// Removal is thread-safe: one actor-isolated install, one nonisolated deinit read.
    nonisolated(unsafe) private var documentRegistryObserver: NSObjectProtocol?

    init(
        fallbackTitle: String,
        bookFormat: BookFormat,
        fingerprintKey: String,
        readerToken: UUID = UUID(),
        documentProviderResolver: any AIDocumentProviderResolving = AIDocumentProviderRegistry.shared
    ) {
        self.fallbackTitle = fallbackTitle
        self.bookFormat = bookFormat
        self.fingerprintKey = fingerprintKey
        self.readerToken = readerToken
        self.documentProviderResolver = documentProviderResolver
    }

    deinit {
        if let documentRegistryObserver {
            NotificationCenter.default.removeObserver(documentRegistryObserver)
        }
    }

    /// A read that started before this call can no longer be released to the conversation.
    func invalidateStructuredContext() { structuredRefreshGeneration &+= 1 }

    /// Follows the live document from the moment the conversation may read it.
    func setupIfNeeded() {
        guard isAIAvailable, documentRegistryObserver == nil else { return }
        documentRegistryObserver = NotificationCenter.default.addObserver(
            forName: .aiDocumentRegistryDidChange, object: nil, queue: .main
        ) { [weak self] notification in
            guard let change = notification.object as? AIDocumentRegistryChange else { return }
            Task { @MainActor [weak self] in
                guard let self, change.session == self.documentSessionID else { return }
                self.invalidateStructuredContext()
            }
        }
    }
}
