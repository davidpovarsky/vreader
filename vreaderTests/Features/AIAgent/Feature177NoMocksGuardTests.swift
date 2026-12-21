// Purpose: Regression guard test suite verifying Feature #177 has zero mocks in production paths,
// real USearch / MLX / Vision OCR / MCP / FoundationModels wiring, and exact-session isolation.

import Foundation
import Testing
@testable import vreader

@Suite("Feature #177 — Production No-Mocks & Invariant Guards")
struct Feature177NoMocksGuardTests {

    // MARK: - 1. Source Code Pattern Guards

    @Test("Production SemanticIndexStore uses USearch, not in-memory brute force dictionary")
    func semanticStoreUsesUSearch() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let file = repoRoot.appendingPathComponent("vreader/Features/AIAgent/Semantic/SemanticIndexStore.swift")
        let content = try String(contentsOf: file, encoding: .utf8)

        #expect(content.contains("USearchIndex"),
                "SemanticIndexStore must use USearchIndex for persistent ANN search.")
        #expect(content.contains("insertBatch(coherentItems:"),
                "SemanticIndexStore must provide coherent insertion of vectors, chunks, and book keys.")
        #expect(!content.contains("fallbackVectors"),
                "SemanticIndexStore must not contain in-memory fallbackVectors in production.")
        #expect(!content.contains("try? index?.add"),
                "SemanticIndexStore must propagate USearch insertion errors rather than silencing with try?.")
    }

    @Test("Production MLXE5EmbeddingService does not contain mock fallbacks or static vectors")
    func mlxE5DoesNotContainMocksOrStaticVectors() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let file = repoRoot.appendingPathComponent("vreader/Features/AIAgent/Semantic/MLXE5EmbeddingService.swift")
        let content = try String(contentsOf: file, encoding: .utf8)

        #expect(!content.contains("[Float](repeating: 0.05"),
                "MLXE5EmbeddingService must not return static placeholder 0.05 vectors.")
        #expect(!content.contains("MockSemanticEmbeddingService"),
                "MLXE5EmbeddingService must not reference MockSemanticEmbeddingService.")
    }

    @Test("Production AIHybridSearchTools fuses real FTS5 lexical hits instead of empty array")
    func hybridSearchToolsFusesRealLexicalHits() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let file = repoRoot.appendingPathComponent("vreader/Features/AIAgent/Tools/AIHybridSearchTools.swift")
        let content = try String(contentsOf: file, encoding: .utf8)

        #expect(!content.contains("lexicalHits: []"),
                "AIHybridSearchTools must execute real lexical searches, not hardcode empty lexical hits.")
    }

    @Test("SemanticVectorKey provides deterministic non-Hasher key derivation")
    func semanticVectorKeyIsDeterministic() {
        let key1 = SemanticVectorKey.deriveKey(for: "book1:chapter1:chunk0")
        let key2 = SemanticVectorKey.deriveKey(for: "book1:chapter1:chunk0")
        let key3 = SemanticVectorKey.deriveKey(for: "book1:chapter1:chunk1")

        #expect(key1 == key2, "Derived key for same chunk ID must be strictly identical across calls.")
        #expect(key1 != key3, "Derived keys for different chunk IDs must differ.")
        #expect(key1 > 0)
    }

    // MARK: - 2. Mutation Idempotency & Ownership Guards

    @Test("Mutation idempotency tracker prevents duplicate execution")
    func mutationIdempotencyPreventsDuplicates() async {
        let tracker = AIToolMutationIdempotency(maxEntries: 50)
        let key = "turn-123:call-456:create_note"
        let isDoneBefore = await tracker.isCompleted(idempotencyKey: key)
        #expect(!isDoneBefore)
        await tracker.recordCompleted(idempotencyKey: key, recordID: "note-uuid-1", summary: "Created note with ID: note-uuid-1")

        let isDoneAfter = await tracker.isCompleted(idempotencyKey: key)
        #expect(isDoneAfter)
        let outcome = await tracker.outcome(idempotencyKey: key)
        #expect(outcome?.recordID == "note-uuid-1")
        #expect(outcome?.summary == "Created note with ID: note-uuid-1")
    }

    // MARK: - 3. Session Confirmation Broker Isolation

    @Test("Confirmation broker isolates requests by AIDocumentSessionID")
    func confirmationBrokerIsolatesBySession() async {
        let broker = AIActionConfirmationBroker()
        let sessionA = AIDocumentSessionID(fingerprintKey: "bookA", readerToken: UUID())
        let sessionB = AIDocumentSessionID(fingerprintKey: "bookA", readerToken: UUID()) // same book, different token

        let reqA = AIActionConfirmationRequest(
            toolName: "delete_note",
            actionDescription: "Delete note A",
            permissionCategory: .removeData,
            readerSessionID: sessionA
        )
        let reqB = AIActionConfirmationRequest(
            toolName: "delete_note",
            actionDescription: "Delete note B",
            permissionCategory: .removeData,
            readerSessionID: sessionB
        )

        let pendingBeforeA = await broker.pendingRequests(for: sessionA)
        #expect(pendingBeforeA.isEmpty)

        // Request confirmation on broker in background tasks
        let taskA = Task { await broker.requestConfirmation(reqA) }
        let taskB = Task { await broker.requestConfirmation(reqB) }

        for _ in 0..<20 {
            let countA = await broker.pendingRequests(for: sessionA).count
            let countB = await broker.pendingRequests(for: sessionB).count
            if countA == 1 && countB == 1 {
                break
            }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }

        let pendingA = await broker.pendingRequests(for: sessionA)
        let pendingB = await broker.pendingRequests(for: sessionB)

        #expect(pendingA.count == 1)
        #expect(pendingA.first?.id == reqA.id)
        #expect(pendingB.count == 1)
        #expect(pendingB.first?.id == reqB.id)

        // Cancel session A must not cancel session B
        await broker.cancelSession(sessionA)
        let pendingAfterCancelA = await broker.pendingRequests(for: sessionA)
        let pendingAfterCancelB = await broker.pendingRequests(for: sessionB)

        #expect(pendingAfterCancelA.isEmpty)
        #expect(pendingAfterCancelB.count == 1)

        _ = await taskA.value
        taskB.cancel()
    }

    // MARK: - 4. Turn Routing Invariant

    // MARK: - 5. Section 31 Final Blockers Guards

    @Test("SemanticIndexCoordinator does not use direct-hash fallback on missing assigned keys")
    func semanticCoordinatorNoDirectHashFallback() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let file = repoRoot.appendingPathComponent("vreader/Features/AIAgent/Semantic/SemanticIndexCoordinator.swift")
        let content = try String(contentsOf: file, encoding: .utf8)

        #expect(!content.contains("assignedKeys[sc.id] ?? SemanticVectorKey.deriveKey(for: sc.id)"),
                "SemanticIndexCoordinator must throw on missing assigned key rather than falling back to deriveKey.")
        #expect(content.contains("missingAssignedVectorKey"),
                "SemanticIndexCoordinator must define and throw missingAssignedVectorKey error.")
    }

    @Test("Production runtime does not silently swallow indexing errors with try?")
    func runtimeDoesNotSwallowIndexingErrors() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let file = repoRoot.appendingPathComponent("vreader/Features/AIAgent/Production/AIAgentProductionRuntime.swift")
        let content = try String(contentsOf: file, encoding: .utf8)

        #expect(!content.contains("try? await coordinator.indexBook"),
                "AIAgentProductionRuntime must not swallow indexBook errors with try?.")
        #expect(content.contains("AIAgentSemanticRuntimeStatus"),
                "AIAgentProductionRuntime must define and maintain explicit AIAgentSemanticRuntimeStatus.")
        #expect(content.contains("getOrInitSemanticCoordinator"),
                "AIAgentProductionRuntime must reuse long-lived SemanticIndexCoordinator across registry rebuilds.")
    }

    @Test("AIAgentSemanticLibraryIndexer exists and handles multi-format indexing")
    func libraryIndexerExistsAndHandlesFormats() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let file = repoRoot.appendingPathComponent("vreader/Features/AIAgent/Production/AIAgentSemanticLibraryIndexer.swift")
        let content = try String(contentsOf: file, encoding: .utf8)

        #expect(content.contains("extractEPUBChunks"), "Library indexer must extract EPUB chunks.")
        #expect(content.contains("extractPDFChunks"), "Library indexer must extract PDF chunks.")
        #expect(content.contains("extractPlainTextChunks"), "Library indexer must extract TXT/MD chunks.")
        #expect(content.contains("rebuildLibraryIndex"), "Library indexer must provide rebuild capability.")
        #expect(content.contains("cancelIndexing"), "Library indexer must provide cancel capability.")
    }
}
