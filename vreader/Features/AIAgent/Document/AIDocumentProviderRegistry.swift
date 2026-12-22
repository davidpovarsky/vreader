// Purpose: Main-actor live-document registry keyed by reader session identity.
// Generation-bearing registrations prevent stale teardown from unregistering a
// newer mount that reused the same reader token.

import Foundation

struct AIDocumentSessionID: Hashable, Sendable, Codable {
    let fingerprintKey: String
    let readerToken: UUID
}

struct AIDocumentRegistration: Hashable, Sendable {
    fileprivate let sessionID: AIDocumentSessionID
    fileprivate let generation: UUID
}

enum AIDocumentRegistryChangeKind: Sendable, Equatable {
    case attached
    case detached
}

struct AIDocumentRegistryChange: Sendable, Equatable {
    let session: AIDocumentSessionID
    let kind: AIDocumentRegistryChangeKind
}

extension Notification.Name {
    static let aiDocumentRegistryDidChange = Notification.Name(
        "vreader.aiDocumentRegistryDidChange"
    )
}

@MainActor
protocol AIDocumentProviderResolving: AnyObject {
    func resolve(session: AIDocumentSessionID) -> (any AIDocumentProvider)?
    func resolveUnique(fingerprintKey: String) -> (any AIDocumentProvider)?
}

@MainActor
final class AIDocumentProviderRegistry: AIDocumentProviderResolving {
    static let shared = AIDocumentProviderRegistry()

    private struct Entry {
        let generation: UUID
        let provider: any AIDocumentProvider
    }

    private var entries: [AIDocumentSessionID: Entry] = [:]
    private let notificationCenter: NotificationCenter

    init(notificationCenter: NotificationCenter = .default) {
        self.notificationCenter = notificationCenter
    }

    @discardableResult
    func attach(
        _ provider: any AIDocumentProvider,
        for session: AIDocumentSessionID
    ) -> AIDocumentRegistration {
        precondition(
            provider.bookFingerprint.canonicalKey == session.fingerprintKey,
            "A document provider cannot register under another book fingerprint"
        )
        let generation = UUID()
        entries[session] = Entry(generation: generation, provider: provider)
        notificationCenter.post(
            name: .aiDocumentRegistryDidChange,
            object: AIDocumentRegistryChange(session: session, kind: .attached)
        )
        return AIDocumentRegistration(sessionID: session, generation: generation)
    }

    func currentRegistration(for session: AIDocumentSessionID) -> AIDocumentRegistration? {
        entries[session].map { AIDocumentRegistration(sessionID: session, generation: $0.generation) }
    }

    func detach(_ registration: AIDocumentRegistration) {
        guard entries[registration.sessionID]?.generation == registration.generation else {
            return
        }
        entries.removeValue(forKey: registration.sessionID)
        notificationCenter.post(
            name: .aiDocumentRegistryDidChange,
            object: AIDocumentRegistryChange(
                session: registration.sessionID,
                kind: .detached
            )
        )
    }

    func resolve(session: AIDocumentSessionID) -> (any AIDocumentProvider)? {
        entries[session]?.provider
    }

    /// Fingerprint-only fallback is deliberately fail-closed when two mounted
    /// readers show the same book. WI-4 can always resolve by exact session.
    func resolveUnique(fingerprintKey: String) -> (any AIDocumentProvider)? {
        let matches = entries.compactMap { key, entry in
            key.fingerprintKey == fingerprintKey ? entry.provider : nil
        }
        guard matches.count == 1 else { return nil }
        return matches[0]
    }
}

// A read witness uses the same registration and original provider throughout.
extension AIDocumentProviderRegistry {
    static func readerDeliveryCheck(
        reader: ReaderAICoordinator, provider: any AIDocumentProvider,
        validate: @escaping @MainActor @Sendable () throws -> Void
    ) throws -> @MainActor @Sendable () throws -> Void {
        let session = reader.documentSessionID
        let fingerprint = provider.bookFingerprint
        guard let registry = reader.documentProviderResolver as? AIDocumentProviderRegistry,
              let registration = registry.currentRegistration(for: session),
              registry.resolve(session: session) === provider,
              fingerprint.canonicalKey == session.fingerprintKey, provider.format == reader.bookFormat
        else { throw AIDocumentProviderError.documentUnavailable }
        let generation = reader.structuredRefreshGeneration
        let revision = reader.deliveryRevision
        let location = reader.currentLocator
        let toc = reader.tocEntries
        let position = try positionCheck(provider)
        return { [weak reader, weak provider, weak registry] in
            try Task.checkCancellation()
            try validate()
            guard let reader, let provider, let registry,
                  reader.documentSessionID == session,
                  registry.currentRegistration(for: session) == registration,
                  registry.resolve(session: session) === provider,
                  provider.bookFingerprint == fingerprint, provider.format == reader.bookFormat,
                  reader.structuredRefreshGeneration == generation,
                  reader.deliveryRevision == revision, reader.currentLocator == location,
                  reader.tocEntries == toc, position() else { throw AIDocumentProviderError.documentUnavailable }
        }
    }

    private static func positionCheck(_ provider: any AIDocumentProvider) throws
        -> @MainActor @Sendable () -> Bool {
        if let pdf = provider as? AIPDFDocumentProvider, let page = pdf.facade.currentPageIndex {
            let count = pdf.facade.pageCount
            guard (0..<count).contains(page), pdf.facade.textExtractionUnavailableReason == nil
            else { throw AIDocumentProviderError.documentUnavailable }
            return { [weak pdf] in
                guard let pdf else { return false }
                return pdf.facade.currentPageIndex == page && pdf.facade.pageCount == count
                    && pdf.facade.textExtractionUnavailableReason == nil
            }
        }
        #if canImport(ReadiumShared)
        if let epub = provider as? AIReadiumDocumentProvider,
           let facade = epub.deliveryFacade, let location = facade.currentLocator {
            let revision = facade.deliveryRevision
            return { [weak facade] in facade?.deliveryRevision == revision && facade?.currentLocator == location }
        }
        #endif
        if let text = provider as? AITXTDocumentProvider {
            let revision = text.deliveryRevision
            return { [weak text] in text?.deliveryRevision == revision }
        }
        if let markdown = provider as? AIMarkdownDocumentProvider {
            let revision = markdown.deliveryRevision
            return { [weak markdown] in markdown?.deliveryRevision == revision }
        }
        if let online = provider as? AIOnlineBookDocumentProvider, let location = online.deliveryLocator {
            let revision = online.deliveryRevision
            return { [weak online] in online?.deliveryRevision == revision && online?.deliveryLocator == location }
        }
        if let legacy = provider as? AILegacyDocumentProvider, let location = legacy.deliveryLocator {
            let revision = legacy.deliveryRevision
            return { [weak legacy] in legacy?.deliveryRevision == revision && legacy?.deliveryLocator == location }
        }
        #if canImport(UIKit)
        if let epub = provider as? ReadrLegacyEPUBDocumentProvider, let location = epub.deliveryLocator {
            return { [weak epub] in epub?.deliveryLocator == location }
        }
        #endif
        throw AIDocumentProviderError.documentUnavailable
    }
}
