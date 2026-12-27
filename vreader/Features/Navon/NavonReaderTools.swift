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
        let reads = try NavonReadAction.allCases.map {
            try declaration(appID: appID, alias: $0.rawValue, titles: $0.titles, schema: $0.schema,
                            risk: .sensitiveRead, approval: nil, guarantee: .readOnly)
        }
        let actions = try NavonAppAction.allCases.map {
            try declaration(appID: appID, alias: $0.rawValue, titles: $0.titles, schema: $0.schema,
                            risk: $0.risk, approval: $0.approval, guarantee: $0.writeGuarantee)
        }
        return try HanlinApplicationToolPreparation(declarations: reads + actions)
    }

    private static func declaration(
        appID: String, alias: String, titles: (String, String), schema: Data, risk: HanlinRiskLevel,
        approval: HanlinToolApprovalDescriptor?, guarantee: HanlinHostWriteGuarantee
    ) throws -> HanlinHostTool {
        let id = try HanlinLogicalToolID(providerInstanceID: .init(validating: "asufa.reader"),
                                         localToolID: .init(validating: alias))
        let revision = try HanlinDescriptorRevision(1)
        let descriptor = try HanlinToolDescriptor(
            logicalID: id, descriptorRevision: revision, owner: .app(.init(validating: appID)),
            title: .init(["en": titles.0, "he": titles.1]), summary: .init(["en": titles.0, "he": titles.1]),
            inputSchema: HanlinJSONSchemaDocument.decodeCanonicalJSON(schema, defaultDialect: .draft2020_12),
            risk: risk, presentation: .init(), approval: approval
        )
        return .init(route: .init(alias: alias, logicalToolID: id, descriptorRevision: revision),
                     descriptor: descriptor, writeGuarantee: guarantee, originalInputSchemaJSON: schema)
    }

    private let library: PersistenceActor?
    private let catalogs = NavonCatalogSession()
    private let session: HanlinHostSession
    private let declarations: [HanlinHostTool]
    private weak var lifetime: HanlinConversationLifetime?
    private weak var reader: ReaderAICoordinator?
    private weak var provider: (any AIDocumentProvider)?
    private let document: AIDocumentSessionID?
    private let allowsRead: @MainActor () -> Bool
    private let libraryAuthority: (@MainActor () throws -> Void)?
    private var storeHistoryReader: PersistenceActor.NavonHistoryReader?
    private var citations: [UUID: Locator] = [:]
    private var citationSnapshot: AIDocumentSnapshot?
    /// Places the model may name again in this conversation, oldest first.
    private var places: [(id: UUID, locator: Locator)] = []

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
         libraryAuthority: (@MainActor () throws -> Void)? = nil,
         allowsRead: @escaping @MainActor () -> Bool) {
        self.libraryAuthority = libraryAuthority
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
        guard NavonOwner.authorized, FeatureFlags.shared.agenticTools, allowsRead() else { throw HanlinHostError.denied }
        return reader
    }

    private func checkScope() throws {
        try Task.checkCancellation()
        if document != nil {
            _ = try liveReader()
            return
        }
        // An app-scoped library grant has no chat. It never grants access to a reader or attachments.
        if let libraryAuthority {
            guard lifetime == nil, reader == nil, library != nil, allowsRead(),
                  NavonOwner.authorized, FeatureFlags.shared.agenticTools else { throw HanlinHostError.denied }
            try libraryAuthority()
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
        if storeHistoryReader == nil, let library {
            storeHistoryReader = await library.navonHistoryReader()
        }
        let preferences = await AIAgentPreferencesStore.shared.load()
        let findsMeaning = await AIAgentProductionRuntime.shared.isSemanticSearchAvailable()
        try Task.checkCancellation()
        guard (try? checkScope()) != nil else { return [] }
        let storeHistory = storeHistoryReader?.revision() != nil
        let hasLibrary = library != nil, hasReader = document != nil
        return declarations.filter { declaration in
            if let action = NavonReadAction(rawValue: declaration.route.alias) {
                return action.hasDeliveryAuthority(storeHistory: storeHistory)
                    && action.allowed(preferences, library: hasLibrary, reader: hasReader)
            }
            guard let action = NavonAppAction(rawValue: declaration.route.alias) else { return false }
            if action == .importAttachment && lifetime == nil { return false }
            let needsMeaning = action == .searchBookMeaning || action == .searchLibraryMeaning
            return action.allowed(preferences, library: hasLibrary, reader: hasReader)
                && action.supports(reader?.bookFormat) && (findsMeaning || !needsMeaning)
        }
    }

    /// What must still hold when a read is released.
    private struct Delivery {
        let needsHistory: Bool
        /// Library reads and navigation have no fixed place in a book to hold on to.
        let holdsPosition: Bool
        let permits: @MainActor @Sendable (_ library: Bool, _ reader: Bool) -> Bool
    }

    private func delivery(for alias: String) throws -> Delivery {
        if let action = NavonReadAction(rawValue: alias) {
            return Delivery(needsHistory: action.needsStoreHistory, holdsPosition: !action.isLibrary) {
                action.allowsPublication(library: $0, reader: $1)
            }
        }
        guard let action = NavonAppAction(rawValue: alias) else { throw HanlinHostError.denied }
        let isRead = action.effect == .read
        let isLibrary = action.isLibrary || (action.isAnywhere && document == nil)
        return Delivery(needsHistory: isLibrary && isRead, holdsPosition: !isLibrary && isRead) {
            action.allowsPublication(library: $0, reader: $1)
        }
    }

    // The SDK asks before its first suspension and invokes this same closure
    // synchronously after its final reservation check. Never retain a mount.
    func readDeliveryCheck(for invocation: HanlinHostInvocation) throws
        -> @MainActor @Sendable () throws -> Void {
        guard recognizes(invocation), invocation.writeGuarantee == .readOnly,
              let deadline = invocation.request.deadline
        else { throw HanlinHostError.denied }
        let delivery = try delivery(for: invocation.request.aliasUsed)
        let history = delivery.needsHistory ? storeHistoryReader : nil
        let revision = history?.revision()
        guard !delivery.needsHistory || revision != nil else { throw HanlinHostError.denied }
        guard lifetime != nil || libraryAuthority != nil else { throw HanlinHostError.staleContext }
        let heldSession = session
        let flags = FeatureFlags.shared.aiReadRevision
        let permission = AIAgentPreferencesStore.shared.currentBookRevision
        let permissions = AIAgentPreferencesStore.shared.permissionRevision
        guard permission.isMultiple(of: 2) else { throw HanlinHostError.denied }
        guard deadline > Date() else { throw HanlinHostError.deadlineExceeded }
        let authority: @MainActor @Sendable () throws -> Void = { [weak self, weak lifetime] in
            guard let self, self.session == heldSession,
                  self.libraryAuthority != nil || (lifetime != nil && self.lifetime === lifetime) else {
                throw HanlinHostError.staleContext
            }
            try self.checkScope()
            guard FeatureFlags.shared.aiReadRevision == flags,
                  delivery.permits(self.library != nil, self.document != nil),
                  AIAgentPreferencesStore.shared.currentBookRevision == permission,
                  AIAgentPreferencesStore.shared.permissionRevision == permissions else {
                throw HanlinHostError.denied
            }
        }
        let check: @MainActor @Sendable () throws -> Void
        if delivery.holdsPosition {
            let mounted = try liveReader()
            guard let provider else { throw HanlinHostError.staleContext }
            do {
                check = try AIDocumentProviderRegistry.readerDeliveryCheck(reader: mounted, provider: provider) {
                    [weak self, weak mounted] in
                    try authority()
                    guard let self, let mounted, try self.liveReader() === mounted else {
                        throw HanlinHostError.staleContext
                    }
                }
            } catch { throw HanlinHostError.staleContext }
        } else {
            check = authority
        }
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
        guard recognizes(invocation), invocation.expectedRevision == nil, let raw = invocation.originalArgumentsJSON,
              try HanlinJSONValue.decodeCanonicalJSON(raw) == invocation.request.arguments
        else { throw HanlinHostError.invalidArguments }
        if let action = NavonAppAction(rawValue: invocation.request.aliasUsed) {
            guard invocation.writeGuarantee == action.writeGuarantee else { throw HanlinHostError.invalidArguments }
            return try await run(action, raw: raw, invocation: invocation, validateCurrent: validateCurrent)
        }
        guard invocation.writeGuarantee == .readOnly,
              let action = NavonReadAction(rawValue: invocation.request.aliasUsed)
        else { throw HanlinHostError.invalidArguments }
        guard action.hasDeliveryAuthority(storeHistory: storeHistoryReader?.revision() != nil) else { throw HanlinHostError.denied }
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
        if action != .passage {
            let tool = try toolRunner.tool(for: action)
            let input: JSONValue = .object(query.map { ["query": .string($0)] } ?? [:])
            let result = await NavonToolRunner.run(tool, input: input, context: .fallback())
            try await authorize()
            guard action.allowsPublication(library: library != nil, reader: true) else { throw HanlinHostError.denied }
            return try answer(result, invocation: invocation)
        }
        let snapshot = try await provider.snapshot()
        try await authorize()
        guard snapshot.bookFingerprint == provider.bookFingerprint, snapshot.format == reader.bookFormat,
              snapshot.readSoFarBoundary.locator.bookFingerprint == snapshot.bookFingerprint,
              snapshot.readSoFarBoundary.locator.validate() == nil else { throw HanlinHostError.staleContext }
        let chunks = try await provider.chunks()
        try await authorize()
        let result: (text: String, sourceChunks: [AIDocumentChunk])
        if provider is AILegacyDocumentProvider {
            // The place inside a Kindle section is approximate, so only finished sections count as read.
            result = Self.finishedSections(chunks, before: snapshot.readSoFarBoundary.sourceUnitIndex,
                                           maxUTF16: AIContextBudget.sectionMaxUTF16)
            guard !result.text.isEmpty else {
                return try answer(ToolResult(toolUseID: "", content: "The reader has not finished a section yet. Read the current section instead.",
                                             isError: true), invocation: invocation)
            }
        } else {
            guard snapshot.exactMappingAvailable else { throw HanlinHostError.staleContext }
            let resolved = AIDocumentContextResolver().resolve(
                snapshot: snapshot, orderedChunks: chunks, scope: .bookSoFar, maxUTF16: AIContextBudget.sectionMaxUTF16
            )
            result = (resolved.text, resolved.sourceChunks)
        }
        guard !result.text.isEmpty, !result.sourceChunks.isEmpty,
              result.sourceChunks.allSatisfy({ !$0.isOCRDerived && $0.locator.validate() == nil })
        else { throw HanlinHostError.denied }
        var references: [UUID: Locator] = [:]
        func reference(_ locator: Locator) -> String {
            let id = UUID()
            references[id] = locator
            return id.uuidString
        }
        let output = try AIReaderToolOutput.encode([
            "passage": result.text, "citations": result.sourceChunks.map { reference($0.locator) }.joined(separator: ",")
        ])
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
        remember(references)
        return response
    }

    /// The end of the text before `index`, and the sections it came from.
    static func finishedSections(_ chunks: [AIDocumentChunk], before index: Int?, maxUTF16: Int)
        -> (text: String, sourceChunks: [AIDocumentChunk]) {
        guard let index else { return ("", []) }
        var parts: [String] = [], sources: [AIDocumentChunk] = [], room = maxUTF16
        for chunk in chunks.reversed() where (chunk.sourceUnitIndex ?? index) < index && room > 0 {
            let body = chunk.text as NSString
            let start = max(0, body.length - room)
            let from = start == 0 ? 0 : body.rangeOfComposedCharacterSequence(at: start).location
            parts.insert(body.substring(from: from), at: 0)
            sources.insert(chunk, at: 0)
            room -= body.length - from
        }
        return (parts.joined(separator: "\n\n"), sources)
    }

    // MARK: App actions

    private var toolRunner: NavonToolRunner {
        NavonToolRunner(reader: reader, provider: provider, library: library, catalogs: catalogs) { [weak lifetime] in
            guard let lifetime else { throw HanlinHostError.staleContext }
            // Reads the saved history only; the original chat remains the one that sends.
            let history = try lifetime.context.conversationController(lifetime.conversationID)
            try history.refreshHistory()
            return history.messages.filter { $0.role == "user" }.flatMap(\.documents)
        }
    }

    /// One path for every existing app tool: Hanlin's approval, then this app's live
    /// scope, consent and permissions, then the tool, then a receipt for what happened.
    private func run(_ action: NavonAppAction, raw: Data, invocation: HanlinHostInvocation,
                     validateCurrent: @escaping @MainActor @Sendable () async throws -> Void)
        async throws -> HanlinHostExecutionResult {
        func authorize() async throws {
            try checkScope()
            try await validateCurrent()
            let preferences = await AIAgentPreferencesStore.shared.load()
            try checkScope()
            guard action.allowed(preferences, library: library != nil, reader: document != nil),
                  action.allowsPublication(library: library != nil, reader: document != nil),
                  action.supports(reader?.bookFormat) else { throw HanlinHostError.denied }
            guard let deadline = invocation.request.deadline, deadline > Date() else {
                throw HanlinHostError.deadlineExceeded
            }
        }
        let input: JSONValue
        do {
            try await authorize()
            input = try resolvingCitation(JSONDecoder().decode(JSONValue.self, from: raw))
        } catch {
            guard action.writeGuarantee != .readOnly else { throw error }
            return refusal(invocation)
        }
        // The same call never writes twice, even when the model or the SDK repeats it.
        let context = AIToolExecutionContext(toolCallID: invocation.providerCallID, turnID: invocation.runID.uuidString,
                                             readerSessionID: document)
        let result: ToolResult
        do {
            result = try await toolRunner.run(action, input: input, context: context)
        } catch NavonToolRunner.Failure.message(let message) {
            return try answer(ToolResult(toolUseID: "", content: message, isError: true), invocation: invocation)
        }
        guard action.writeGuarantee != .readOnly else {
            if action.effect == .read { try await authorize() }
            return try answer(result, invocation: invocation)
        }
        return writeReceipt(result, invocation: invocation)
    }

    /// A write stopped before its tool ran. Throwing here would tell the SDK its outcome is unknown.
    private func refusal(_ invocation: HanlinHostInvocation) -> HanlinHostExecutionResult {
        .init(result: .init(invocationID: invocation.request.id,
            logicalToolID: invocation.request.logicalToolID,
            outcome: .failed(.init(code: .permissionDenied,
                userMessage: "The book, the chat or its permissions changed. Nothing was changed.")),
            completedAt: .now), effectState: .notDispatched, context: session.context)
    }

    /// A committed write is reported even if the chat closed meanwhile.
    private func writeReceipt(_ result: ToolResult, invocation: HanlinHostInvocation) -> HanlinHostExecutionResult {
        // The tools refuse with a reason before touching the store. "Failed to" follows a store error.
        let effect: HanlinHostEffectState = !result.isError ? .confirmedCommitted
            : result.content.hasPrefix("Failed to") ? .uncertain : .confirmedNoEffect
        return .init(result: .init(invocationID: invocation.request.id,
            logicalToolID: invocation.request.logicalToolID,
            outcome: result.isError
                ? .failed(.init(code: .operationUnavailable, userMessage: result.content))
                : .completed([.text(result.content)]),
            completedAt: .now), effectState: effect, context: session.context,
            reconciliationReference: effect == .confirmedNoEffect ? nil : invocation.request.id.rawValue)
    }

    private func answer(_ result: ToolResult, invocation: HanlinHostInvocation) throws -> HanlinHostExecutionResult {
        guard result.isError else { return try receipt(result.content, invocation: invocation) }
        return .init(result: .init(invocationID: invocation.request.id,
            logicalToolID: invocation.request.logicalToolID,
            outcome: .failed(.init(code: .operationUnavailable, userMessage: result.content)),
            completedAt: .now), effectState: .confirmedNoEffect, context: session.context)
    }

    private func remember(_ references: [UUID: Locator]) {
        places.append(contentsOf: references.map { ($0.key, $0.value) })
        places.removeFirst(max(0, places.count - 500))
    }

    /// The model cites opaque IDs from an earlier read. The app supplies the real place.
    private func resolvingCitation(_ input: JSONValue) throws -> JSONValue {
        guard case .object(var fields) = input, let raw = fields.removeValue(forKey: "citation") else { return input }
        guard let id = raw.stringValue.flatMap(UUID.init(uuidString:)),
              let place = places.last(where: { $0.id == id })?.locator else { throw HanlinHostError.invalidArguments }
        fields["locator_json"] = .string(try AIReaderToolOutput.encode(place))
        return .object(fields)
    }

    private func receipt(_ output: String, invocation: HanlinHostInvocation) throws -> HanlinHostExecutionResult {
        try Task.checkCancellation()
        guard let deadline = invocation.request.deadline, deadline > Date() else {
            throw HanlinHostError.deadlineExceeded
        }
        let output = NavonToolRunner.untrustedNotice + output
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
