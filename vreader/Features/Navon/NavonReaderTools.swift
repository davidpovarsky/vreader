import AI_Hanlin
import Foundation
import SwiftData
import HanlinHostContracts
import HanlinPlatformContracts

/// One contribution per original SDK session. The association is a local
/// navigation hint only. The actual live reader lease is issued by NavonOwner.
@MainActor
final class NavonReaderTools: HanlinApplicationReadDeliveryAuthority {
    static func association(_ token: UUID) -> Data {
        Data(("asufa.reader.v1." + token.uuidString).utf8)
    }

    static func preparation(appID: String) throws -> HanlinApplicationToolPreparation {
        let declarations = try NavonReadAction.allCases.map { action -> HanlinHostTool in
            let alias = action.rawValue
            let (en, he) = action.titles
            let schema = action.schema
            let id = try HanlinLogicalToolID(providerInstanceID: .init(validating: "asufa.reader"),
                                             localToolID: .init(validating: alias))
            let revision = try HanlinDescriptorRevision(1)
            let descriptor = try HanlinToolDescriptor(
                logicalID: id, descriptorRevision: revision, owner: .app(.init(validating: appID)),
                title: .init(["en": en, "he": he]), summary: .init(["en": en, "he": he]),
                inputSchema: HanlinJSONSchemaDocument.decodeCanonicalJSON(schema, defaultDialect: .draft2020_12),
                risk: .sensitiveRead, presentation: .init()
            )
            return .init(route: .init(alias: alias, logicalToolID: id, descriptorRevision: revision),
                         descriptor: descriptor, writeGuarantee: .readOnly, originalInputSchemaJSON: schema)
        }
        return try HanlinApplicationToolPreparation(declarations: declarations)
    }

    private let library: PersistenceActor?
    private let session: HanlinHostSession
    private let declarations: [HanlinHostTool]
    private weak var lifetime: HanlinConversationLifetime?
    private weak var reader: ReaderAICoordinator?
    private weak var provider: (any AIDocumentProvider)?
    private let document: AIDocumentSessionID?
    private let allowsRead: @MainActor () -> Bool
    private var noteHistoryReader: PersistenceActor.NavonHistoryReader?
    private var citations: [UUID: Locator] = [:]
    private var citationSnapshot: AIDocumentSnapshot?

    /// Opaque anchors only. A successful lookup is never permission to navigate.
    func citation(_ id: UUID, for requesting: HanlinHostSession) async throws -> Locator {
        guard requesting == session, let expected = citationSnapshot, let anchor = citations[id],
              let provider else { throw HanlinHostError.staleContext }
        _ = try liveReader()
        guard try await provider.snapshot() == expected else { throw HanlinHostError.staleContext }
        _ = try liveReader()
        let preferences = await AIAgentPreferencesStore.shared.load()
        _ = try liveReader()
        guard preferences.decision(for: .readCurrentBook) == .allow,
              NavonReadAction.passage.allowsPublication(library: library != nil, reader: true),
              citationSnapshot == expected, citations[id] == anchor,
              anchor.bookFingerprint == provider.bookFingerprint else { throw HanlinHostError.staleContext }
        return anchor
    }

    init(session: HanlinHostSession, declarations: [HanlinHostTool],
         lifetime: HanlinConversationLifetime?, reader: ReaderAICoordinator?, library: PersistenceActor?,
         allowsRead: @escaping @MainActor () -> Bool) {
        self.library = library
        self.session = session
        self.declarations = declarations
        self.lifetime = lifetime
        self.reader = reader
        self.document = reader?.documentSessionID
        self.provider = reader.flatMap { $0.documentProviderResolver.resolve(session: $0.documentSessionID) }
        self.allowsRead = allowsRead
    }

    private func liveReader() throws -> ReaderAICoordinator {
        try Task.checkCancellation()
        guard let lifetime, let reader, let provider, let document,
              lifetime.executionSceneID == session.context.sceneID,
              lifetime.conversationID == session.conversationID,
              reader.documentSessionID == document,
              provider.bookFingerprint.canonicalKey == document.fingerprintKey,
              reader.documentProviderResolver.resolve(session: document) === provider,
              try lifetime.context.conversationSourceAssociation(session.conversationID)
                == Self.association(document.readerToken)
        else { throw HanlinHostError.staleContext }
        try lifetime.validateMountedSource()
        guard NavonOwner.authorized, FeatureFlags.shared.agenticTools, allowsRead(),
              reader.bookFormat == .pdf || reader.bookFormat == .epub else { throw HanlinHostError.denied }
        return reader
    }

    private func checkScope() throws {
        try Task.checkCancellation()
        if document != nil {
            _ = try liveReader()
            return
        }
        guard let lifetime, library != nil, reader == nil, allowsRead(),
              NavonOwner.authorized, FeatureFlags.shared.agenticTools,
              lifetime.executionSceneID == session.context.sceneID,
              lifetime.conversationID == session.conversationID,
              try lifetime.context.conversationSourceAssociation(session.conversationID) == nil
        else { throw HanlinHostError.staleContext }
        try lifetime.validateMountedSource()
    }

    func tools(for context: HanlinHostContext, alongside original: [HanlinHostTool]) async throws -> [HanlinHostTool] {
        try Task.checkCancellation()
        guard context == session.context else { throw HanlinHostError.staleContext }
        guard (try? checkScope()) != nil else { return [] }
        if document != nil, noteHistoryReader == nil, let library {
            noteHistoryReader = await library.navonHistoryReader()
        }
        let preferences = await AIAgentPreferencesStore.shared.load()
        try Task.checkCancellation()
        guard (try? checkScope()) != nil else { return [] }
        let noteHistory = document != nil && noteHistoryReader?.revision() != nil
        return declarations.filter { declaration in
            guard let action = NavonReadAction(rawValue: declaration.route.alias) else { return false }
            return action.hasDeliveryAuthority(noteHistory: noteHistory) && action.allowed(preferences, library: library != nil, reader: document != nil)
        }
    }

    // The SDK asks before its first suspension and invokes this same closure
    // synchronously after its final reservation check. Never retain a mount.
    func readDeliveryCheck(for invocation: HanlinHostInvocation) throws
        -> @MainActor @Sendable () throws -> Void {
        guard recognizes(invocation), invocation.writeGuarantee == .readOnly,
              let action = NavonReadAction(rawValue: invocation.request.aliasUsed),
              let deadline = invocation.request.deadline
        else { throw HanlinHostError.denied }
        let history = action.needsNoteHistory ? noteHistoryReader : nil
        let revision = history?.revision()
        guard action.hasDeliveryAuthority(noteHistory: revision != nil) else { throw HanlinHostError.denied }
        let mounted = try liveReader()
        guard let lifetime, let provider else { throw HanlinHostError.staleContext }
        let heldSession = session
        let consent = AIConsentManager().consentDate
        let flags = FeatureFlags.shared.aiReadRevision
        let permission = AIAgentPreferencesStore.shared.currentBookRevision
        guard permission.isMultiple(of: 2) else { throw HanlinHostError.denied }
        guard deadline > Date() else { throw HanlinHostError.deadlineExceeded }
        let check: @MainActor @Sendable () throws -> Void
        do {
            check = try AIDocumentProviderRegistry.readerDeliveryCheck(reader: mounted, provider: provider) {
                [weak self, weak lifetime, weak mounted] in
                guard let self, let lifetime, let mounted, self.lifetime === lifetime,
                      self.session == heldSession, try self.liveReader() === mounted else {
                    throw HanlinHostError.staleContext
                }
                guard AIConsentManager().consentDate == consent,
                      FeatureFlags.shared.aiReadRevision == flags,
                      action.allowsPublication(library: self.library != nil, reader: true),
                      AIAgentPreferencesStore.shared.currentBookRevision == permission else {
                    throw HanlinHostError.denied
                }
            }
        } catch { throw HanlinHostError.staleContext }
        let validate: @MainActor @Sendable () throws -> Void = {
            guard deadline > Date() else { throw HanlinHostError.deadlineExceeded }
            do { try check() }
            catch is AIDocumentProviderError { throw HanlinHostError.staleContext }
            if let revision {
                guard history?.revision() == revision else { throw HanlinHostError.staleContext }
                guard deadline > Date() else { throw HanlinHostError.deadlineExceeded }
            }
        }
        try validate()
        return validate
    }

    func recognizes(_ invocation: HanlinHostInvocation) -> Bool {
        invocation.session == session && declarations.contains {
            $0.route.alias == invocation.request.aliasUsed &&
            $0.route.logicalToolID == invocation.request.logicalToolID &&
            $0.route.descriptorRevision == invocation.request.descriptorRevision
        }
    }

    func execute(_ invocation: HanlinHostInvocation, progress: @escaping HanlinHostProgressHandler,
                 validateCurrent: @escaping @MainActor @Sendable () async throws -> Void)
        async throws -> HanlinHostExecutionResult {
        guard recognizes(invocation), invocation.writeGuarantee == .readOnly,
              invocation.expectedRevision == nil, let raw = invocation.originalArgumentsJSON,
              try HanlinJSONValue.decodeCanonicalJSON(raw) == invocation.request.arguments,
              let action = NavonReadAction(rawValue: invocation.request.aliasUsed)
        else { throw HanlinHostError.invalidArguments }
        guard action.hasDeliveryAuthority(noteHistory: action.needsNoteHistory && noteHistoryReader?.revision() != nil) else { throw HanlinHostError.denied }
        let query = try action.query(invocation.request.arguments)
        if action.isLibrary {
            guard let library, document == nil else { throw HanlinHostError.denied }
            let output = try await action.libraryResult(library, query: query) {
                try self.checkScope()
                try await validateCurrent()
                try self.checkScope()
                let preferences = await AIAgentPreferencesStore.shared.load()
                try self.checkScope()
                guard action.allowed(preferences, library: true, reader: false) else { throw HanlinHostError.denied }
                guard let deadline = invocation.request.deadline, deadline > Date() else {
                    throw HanlinHostError.deadlineExceeded
                }
            }
            try checkScope()
            guard action.allowsPublication(library: true, reader: false) else { throw HanlinHostError.denied }
            return try receipt(output, invocation: invocation)
        }
        let reader = try liveReader()
        guard let provider else { throw HanlinHostError.staleContext }
        let generation = reader.structuredRefreshGeneration
        let location = reader.currentLocator
        let toc = reader.tocEntries
        func check() throws {
            _ = try liveReader()
            guard reader.structuredRefreshGeneration == generation, reader.currentLocator == location,
                  reader.tocEntries == toc else { throw HanlinHostError.staleContext }
            guard let deadline = invocation.request.deadline, deadline > Date() else {
                throw HanlinHostError.deadlineExceeded
            }
        }
        func authorize() async throws {
            try check()
            try await validateCurrent()
            try check()
            let preferences = await AIAgentPreferencesStore.shared.load()
            try check()
            guard action.allowed(preferences, library: library != nil, reader: true) else { throw HanlinHostError.denied }
        }
        try await authorize()
        let snapshot = try await provider.snapshot()
        try await authorize()
        guard snapshot.bookFingerprint == provider.bookFingerprint, snapshot.format == reader.bookFormat,
              snapshot.exactMappingAvailable, snapshot.readSoFarBoundary.locator.bookFingerprint == snapshot.bookFingerprint,
              snapshot.readSoFarBoundary.locator.validate() == nil else { throw HanlinHostError.staleContext }
        let chunks = try await provider.chunks()
        try await authorize()
        let result = AIDocumentContextResolver().resolve(
            snapshot: snapshot, orderedChunks: chunks, scope: .bookSoFar, maxUTF16: AIContextBudget.sectionMaxUTF16
        )
        guard !result.text.isEmpty, !result.sourceChunks.isEmpty,
              result.sourceChunks.allSatisfy({ !$0.isOCRDerived && $0.locator.validate() == nil })
        else { throw HanlinHostError.denied }
        var references: [UUID: Locator] = [:]
        func reference(_ locator: Locator) -> String {
            let id = UUID()
            references[id] = locator
            return id.uuidString
        }
        let output: String
        if action == .notes || action == .searchNotes {
            guard let library else { throw HanlinHostError.denied }
            let key = snapshot.bookFingerprint.canonicalKey
            let records = try await library.fetchAnnotations(forBookWithKey: key)
            try await authorize()
            let safe = Set(result.sourceChunks.map(\.locator))
            let matches = records.filter { note in
                safe.contains(note.locator) && note.locator.bookFingerprint == snapshot.bookFingerprint &&
                (query.map { note.content.localizedCaseInsensitiveContains($0) } ?? true)
            }.sorted { $0.updatedAt > $1.updatedAt }
            let rows = matches.prefix(20).map { note in
                ["note": ToolResultText.oneLine(note.content, maxChars: 256), "citation": reference(note.locator)]
            }
            output = try AIReaderToolOutput.encode(rows)
            guard try await library.fetchAnnotations(forBookWithKey: key) == records else {
                throw HanlinHostError.staleContext
            }
            try await authorize()
        } else if action == .toc {
            let allowed = Set(result.sourceChunks.map(\.locator))
            let rows = toc.filter { allowed.contains($0.locator) }.prefix(100).map {
                ["title": $0.title, "citation": reference($0.locator)]
            }
            output = try AIReaderToolOutput.encode(rows)
        } else {
            output = try AIReaderToolOutput.encode([
                "passage": result.text, "citations": result.sourceChunks.map { reference($0.locator) }.joined(separator: ",")
            ])
        }
        try await authorize()
        guard try await provider.snapshot() == snapshot else { throw HanlinHostError.staleContext }
        try await authorize()
        // Authorization can suspend while the reader's position changes, including for notes.
        guard try await provider.snapshot() == snapshot else { throw HanlinHostError.staleContext }
        try check()
        guard action.allowsPublication(library: library != nil, reader: true) else {
            throw HanlinHostError.denied
        }
        let response = try receipt(output, invocation: invocation)
        citationSnapshot = snapshot
        citations = references
        return response
    }

    private func receipt(_ output: String, invocation: HanlinHostInvocation) throws -> HanlinHostExecutionResult {
        try Task.checkCancellation()
        guard let deadline = invocation.request.deadline, deadline > Date() else {
            throw HanlinHostError.deadlineExceeded
        }
        guard output.utf8.count <= min(12000, invocation.request.limits.maximumOutputBytes) else {
            throw HanlinHostError.outputLimitExceeded
        }
        return .init(result: .init(invocationID: invocation.request.id,
            logicalToolID: invocation.request.logicalToolID, outcome: .completed([.text(output)]),
            completedAt: .now), effectState: .confirmedNoEffect, context: session.context)
    }
}

// Observe the original store at both ends of the SDK read. NotificationCenter
// is asynchronous and backup restoration can save without posting a change.
// Fail closed for a missing history head or replacement of the backing file.
extension PersistenceActor {
    struct NavonStoreRevision: Equatable, Sendable {
        let device: UInt64
        let inode: UInt64
        let store: String
        let transaction: Int64
    }

    func navonHistoryReader() -> NavonHistoryReader {
        NavonHistoryReader(modelContainer: modelContainer)
    }

    struct NavonHistoryReader: Sendable {
        fileprivate let modelContainer: ModelContainer
        func revision() -> NavonStoreRevision? {
            let configs = modelContainer.configurations
            guard configs.count == 1, let config = configs.first, !config.isStoredInMemoryOnly,
                  config.url.isFileURL else { return nil }
            func identity() throws -> (UInt64, UInt64)? {
                let attrs = try FileManager.default.attributesOfItem(atPath: config.url.path)
                guard attrs[.type] as? FileAttributeType == .typeRegular,
                      let device = attrs[.systemNumber] as? NSNumber,
                      let inode = attrs[.systemFileNumber] as? NSNumber else { return nil }
                return (device.uint64Value, inode.uint64Value)
            }
            do {
                guard let before = try identity() else { return nil }
                var history = HistoryDescriptor<DefaultHistoryTransaction>(
                    sortBy: [SortDescriptor(\.transactionIdentifier, order: .reverse)])
                history.fetchLimit = 1
                guard let row = try ModelContext(modelContainer).fetchHistory(history).first,
                      !row.storeIdentifier.isEmpty,
                      row.token.tokenValue == [row.storeIdentifier: row.transactionIdentifier],
                      let after = try identity(), before == after else { return nil }
                return NavonStoreRevision(device: before.0, inode: before.1,
                    store: row.storeIdentifier, transaction: row.transactionIdentifier)
            } catch { return nil }
        }
    }
}
