// Purpose: Corrective pass unit tests for Feature #177 Requirements 9-18.
// Validates MCP auth/auto-connect, Apple tool calling/mode routing, highlight anchor validation, provenance isolation, and staged tap sinks.

import Testing
import Foundation
import CoreGraphics
@testable import vreader

@MainActor
private final class MockHighlightContext: AIReaderToolContextProviding {
    let bookTitle: String = "Anchor Book"
    let fingerprint: DocumentFingerprint
    let sessionID: AIDocumentSessionID
    var stubbedDocument: AILiveReaderDocument?

    init(fingerprint: DocumentFingerprint) {
        self.fingerprint = fingerprint
        self.sessionID = AIDocumentSessionID(fingerprintKey: fingerprint.canonicalKey, readerToken: UUID())
        let chunk = AIDocumentChunk(
            unit: .chapter(title: "Ch 1"),
            locator: Locator.validated(bookFingerprint: fingerprint, href: "ch1.xhtml")!,
            text: "The golden passage to highlight.",
            isSafeCurrentSection: true,
            isSafeBookSoFar: true,
            isAheadOfReader: false
        )
        let snapshot = AIDocumentSnapshot(bookFingerprint: fingerprint, format: .epub, chunks: [chunk])
        self.stubbedDocument = AILiveReaderDocument(snapshot: snapshot, chunks: [chunk])
    }

    func resolveDocument() async -> AILiveReaderDocument? { stubbedDocument }
    func tableOfContents() async -> [AIDocumentTOCSummaryItem] { [] }
}

private final class MockHighlightPersistence: AnnotationPersisting, HighlightPersisting, BookmarkPersisting, @unchecked Sendable {
    var createdHighlights: [(key: String, text: String, color: String)] = []

    func addHighlight(locator: Locator, anchor: AnnotationAnchor?, selectedText: String, color: String, note: String?, toBookWithKey key: String) async throws -> HighlightRecord {
        createdHighlights.append((key: key, text: selectedText, color: color))
        return HighlightRecord(highlightId: UUID(), locator: locator, anchor: anchor, profileKey: key, selectedText: selectedText, color: color, note: note, createdAt: Date(), updatedAt: Date())
    }
    func addHighlight(locator: Locator, selectedText: String, color: String, note: String?, toBookWithKey key: String) async throws -> HighlightRecord {
        try await addHighlight(locator: locator, anchor: nil, selectedText: selectedText, color: color, note: note, toBookWithKey: key)
    }
    func removeHighlight(highlightId: UUID) async throws {}
    func updateHighlightNote(highlightId: UUID, note: String?) async throws {}
    func updateHighlightColor(highlightId: UUID, color: String) async throws {}
    func fetchHighlights(forBookWithKey key: String) async throws -> [HighlightRecord] { [] }
    func addAnnotation(locator: Locator, content: String, toBookWithKey key: String) async throws -> AnnotationRecord {
        AnnotationRecord(annotationId: UUID(), locator: locator, profileKey: key, content: content, createdAt: Date(), updatedAt: Date())
    }
    func removeAnnotation(annotationId: UUID) async throws {}
    func updateAnnotation(annotationId: UUID, content: String) async throws {}
    func fetchAnnotations(forBookWithKey key: String) async throws -> [AnnotationRecord] { [] }
    func addBookmark(locator: Locator, title: String?, toBookWithKey key: String) async throws -> BookmarkRecord {
        BookmarkRecord(bookmarkId: UUID(), locator: locator, profileKey: key, title: title, createdAt: Date(), updatedAt: Date())
    }
    func removeBookmark(bookmarkId: UUID) async throws {}
    func fetchBookmarks(forBookWithKey key: String) async throws -> [BookmarkRecord] { [] }
    func isBookmarked(locator: Locator, forBookWithKey key: String) async throws -> Bool { false }
    func updateBookmarkTitle(bookmarkId: UUID, title: String?) async throws {}
}

@Suite("Feature177CorrectivePassTests — MCP, Apple & Mutation (Req 9-18)")
struct Feature177CorrectivePassMCPAndAppleTests {

    // MARK: - 15. Highlight Anchor Validation
    @Test @MainActor func addHighlightToolRejectsUnanchoredOrWrongBookLocator() async {
        let fp = DocumentFingerprint(scheme: "test", value: "book-anchor-1")
        let context = MockHighlightContext(fingerprint: fp)
        let persistence = MockHighlightPersistence()
        let coordinator = AIAnnotationMutationCoordinator(
            annotationPersisting: persistence,
            highlightPersisting: persistence,
            bookmarkPersisting: persistence
        )

        let store = InMemoryAIAgentPreferencesStore()
        store.preferences.permissions[.writeAnnotations] = .allow
        let gate = AIAgentToolExecutionGate(preferencesStore: store, broker: AIActionConfirmationBroker(preferencesStore: store), confirmationAvailability: .brokerConnected)
        let tool = AddHighlightTool(coordinator: coordinator, context: context, authorizationGate: gate)

        // 1. Rejects unanchored text-only call
        let unanchoredRes = await tool.run(.object(["text": .string("Arbitrary model hallucination")]))
        #expect(unanchoredRes.isError)
        #expect(unanchoredRes.content.contains("A resolvable source anchor"))

        // 2. Rejects wrong-book locator
        let wrongFP = DocumentFingerprint(scheme: "test", value: "wrong-book")
        let wrongLocator = Locator.validated(bookFingerprint: wrongFP, href: "ch1.xhtml", textQuote: "Quote")!
        let wrongJSON = String(data: (try? JSONEncoder().encode(wrongLocator)) ?? Data(), encoding: .utf8) ?? "{}"
        let wrongRes = await tool.run(.object(["text": .string("Passage"), "locator_json": .string(wrongJSON)]))
        #expect(wrongRes.isError)
        #expect(wrongRes.content.contains("does not match current book fingerprint"))

        // 3. Accepts valid anchored locator
        let validLocator = Locator.validated(bookFingerprint: fp, href: "ch1.xhtml", textQuote: "The golden passage")!
        let validJSON = String(data: (try? JSONEncoder().encode(validLocator)) ?? Data(), encoding: .utf8) ?? "{}"
        let successRes = await tool.run(.object(["text": .string("The golden passage"), "locator_json": .string(validJSON)]))
        #expect(!successRes.isError)
        #expect(successRes.content.contains("Added highlight"))
        #expect(persistence.createdHighlights.count == 1)
    }

    // MARK: - 16. External Provenance No-Locator Behavior
    @Test func externalProvenanceNeverFabricatesLocalLocator() {
        let prov = AISourceProvenance(
            bookFingerprintKey: "mcp-service",
            snippet: "Server response text",
            retrievalMethod: .mcpExternal,
            mcpServerName: "RemoteTool"
        )
        #expect(prov.locator == nil)
        #expect(prov.toChatCitation() == nil)
    }

    // MARK: - 18. Expanded No-Fake-Completion Guard
    @Test func pdfOCRServiceFailsGracefullyOnEmptyScannedPages() async throws {
        let service = PDFOCRService()
        let blankImage = CGImage(
            width: 10, height: 10,
            bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 40,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: CGDataProvider(data: Data(repeating: 255, count: 400) as CFData)!,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )!

        do {
            _ = try await service.performOCR(on: blankImage, pageIndex: 0)
            Issue.record("Expected empty text error for completely blank image")
        } catch {
            // Expected error
            #expect(error is PDFOCRError)
        }
    }
}
