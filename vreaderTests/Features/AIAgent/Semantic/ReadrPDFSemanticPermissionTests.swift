// Exercises the public library indexing job with real, empty-user-password PDFs.
// Accessibility permission is sufficient for Listen, but never for semantic export.
import CryptoKit
import Foundation
import PDFKit
import Testing
import UIKit
@testable import vreader

@Suite("ReadrPDFSemanticPermissionTests")
struct ReadrPDFSemanticPermissionTests {
    @Test(arguments: [true, false])
    func deniedPDFNeverReachesEmbeddingOrOCR(accessibility: Bool) async throws {
        let fixture = try await Fixture.make(copying: false, accessibility: accessibility)
        defer { fixture.remove() }
        let harness = Harness(book: fixture.book)
        defer { harness.remove() }

        await harness.indexer.startIndexing()
        try await expectCompleted(harness.indexer, count: 0)
        #expect(await harness.embedder.passageCount == 0)
        #expect(await harness.ocr.pages.isEmpty)
        #expect(await harness.metadata.fetchMetadata(forBook: fixture.key) == nil)
        #expect(await harness.metadata.allChunks(for: fixture.key).isEmpty)
        #expect(await harness.vectors.count() == 0)
    }

    @Test(arguments: [true, false])
    func deniedPDFPurgesCompatibleMetadataAndVectorsBeforeCacheReuse(accessibility: Bool) async throws {
        let fixture = try await Fixture.make(copying: false, accessibility: accessibility)
        defer { fixture.remove() }
        let harness = Harness(book: fixture.book)
        defer { harness.remove() }

        // This represents an index persisted by an older release. Its version and
        // canonical locator are deliberately valid, so the old fast path reused it.
        try await harness.coordinator.indexBook(
            fingerprintKey: fixture.key,
            bookTitle: fixture.book.title,
            chunks: [try fixture.legacyChunk()]
        )
        let before = try #require(await harness.metadata.fetchMetadata(forBook: fixture.key))
        #expect(before.isCompatible(withActiveModel: AISemanticModelManager.modelIdentifier, dimension: 384))
        let oldChunks = await harness.metadata.allChunks(for: fixture.key)
        #expect(!oldChunks.isEmpty && oldChunks.allSatisfy(\.hasValidCanonicalLocator))
        #expect(await harness.vectors.count() > 0)
        let embeddingCallsBefore = await harness.embedder.passageCount

        await harness.indexer.startIndexing(forceRebuild: false)
        try await expectCompleted(harness.indexer, count: 0)
        #expect(await harness.embedder.passageCount == embeddingCallsBefore)
        #expect(await harness.ocr.pages.isEmpty)
        #expect(await harness.metadata.fetchMetadata(forBook: fixture.key) == nil)
        #expect(await harness.metadata.allChunks(for: fixture.key).isEmpty)
        #expect(await harness.vectors.count() == 0)

        // Removal must reach disk; an app restart must not resurrect protected snippets.
        let reopenedMetadata = SemanticIndexMetadataStore(storageDirectory: harness.metadataURL)
        let reopenedVectors = SemanticIndexStore(dimension: 384, indexDirectory: harness.vectorsURL)
        #expect(await reopenedMetadata.fetchMetadata(forBook: fixture.key) == nil)
        #expect(await reopenedMetadata.allChunks(for: fixture.key).isEmpty)
        #expect(await reopenedVectors.count() == 0)
    }

    @Test
    func copyingAllowedPDFKeepsNativeExtractionOCRAndCompatibleCache() async throws {
        let fixture = try await Fixture.make(copying: true, accessibility: true)
        defer { fixture.remove() }
        let harness = Harness(book: fixture.book)
        defer { harness.remove() }

        await harness.indexer.startIndexing()
        try await expectCompleted(harness.indexer, count: 1)
        let chunks = await harness.metadata.allChunks(for: fixture.key)
        #expect(chunks.count == 2)
        #expect(chunks.contains { $0.pageIndex == 0 && !$0.isOCRDerived && $0.snippet.contains("Semantic rights native source") })
        #expect(chunks.contains { $0.pageIndex == 1 && $0.isOCRDerived && $0.snippet == "Synthetic OCR source for the blank fixture page." })
        #expect(await harness.ocr.pages == [1])
        #expect(await harness.ocr.renderedPages == [1])
        let embeddingCallsBefore = await harness.embedder.passageCount
        #expect(embeddingCallsBefore == 2)

        let restartedIndexer = harness.makeIndexer(book: fixture.book)
        await restartedIndexer.startIndexing(forceRebuild: false)
        try await expectCompleted(restartedIndexer, count: 1)
        #expect(await harness.embedder.passageCount == embeddingCallsBefore)
        #expect(await harness.ocr.pages == [1])
        #expect(await harness.vectors.count() == 2)
    }

    private func expectCompleted(_ indexer: AIAgentSemanticLibraryIndexer, count: Int) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while ContinuousClock.now < deadline {
            switch await indexer.state {
            case .completed, .failed, .cancelled:
                #expect(await indexer.state == .completed(totalIndexed: count))
                return
            case .idle, .indexing:
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        #expect(await indexer.state == .completed(totalIndexed: count), "Library indexing did not finish within the bounded wait.")
        await indexer.cancelIndexing()
    }

    private struct Library: LibraryPersisting {
        let book: LibraryBookItem
        func fetchAllLibraryBooks() async throws -> [LibraryBookItem] { [book] }
        func deleteBook(fingerprintKey: String) async throws {}
    }

    private actor EmbeddingSpy: SemanticEmbeddingProviding {
        nonisolated let dimension = 384
        private(set) var passageCount = 0
        func embedPassages(_ texts: [String]) async throws -> [[Float]] {
            passageCount += texts.count
            return texts.map { _ in [1] + [Float](repeating: 0, count: dimension - 1) }
        }
        func embedQuery(_ text: String) async throws -> [Float] {
            [1] + [Float](repeating: 0, count: dimension - 1)
        }
    }

    private actor OCRSpy: PDFOCRServicing {
        private(set) var pages: [Int] = []
        private(set) var renderedPages: [Int] = []
        func extractPageText(bookKey: String, pageIndex: Int, facade: any AIPDFDocumentFacading) async throws -> PDFOCRResult {
            pages.append(pageIndex)
            if try await facade.renderPageForOCR(index: pageIndex, maxDimension: 64) != nil {
                renderedPages.append(pageIndex)
            }
            return PDFOCRResult(
                bookFingerprintKey: bookKey, pageIndex: pageIndex,
                text: "Synthetic OCR source for the blank fixture page.",
                source: .visionOCR, isOCRDerived: true
            )
        }
    }

    private struct Harness {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let metadata: SemanticIndexMetadataStore
        let vectors: SemanticIndexStore
        let embedder = EmbeddingSpy()
        let ocr = OCRSpy()
        let coordinator: SemanticIndexCoordinator
        let indexer: AIAgentSemanticLibraryIndexer
        var metadataURL: URL { root.appendingPathComponent("metadata") }
        var vectorsURL: URL { root.appendingPathComponent("vectors") }

        init(book: LibraryBookItem) {
            metadata = SemanticIndexMetadataStore(storageDirectory: root.appendingPathComponent("metadata"))
            vectors = SemanticIndexStore(dimension: 384, indexDirectory: root.appendingPathComponent("vectors"))
            coordinator = SemanticIndexCoordinator(embeddingService: embedder, metadataStore: metadata, indexStore: vectors)
            indexer = AIAgentSemanticLibraryIndexer(
                library: Library(book: book), coordinator: coordinator,
                metadataStore: metadata, indexStore: vectors,
                embeddingService: embedder, ocrService: ocr
            )
        }
        func makeIndexer(book: LibraryBookItem) -> AIAgentSemanticLibraryIndexer {
            AIAgentSemanticLibraryIndexer(
                library: Library(book: book), coordinator: coordinator,
                metadataStore: metadata, indexStore: vectors,
                embeddingService: embedder, ocrService: ocr
            )
        }
        func remove() { try? FileManager.default.removeItem(at: root) }
    }

    private struct Fixture {
        let url: URL
        let fingerprint: DocumentFingerprint
        var key: String { fingerprint.canonicalKey }
        var book: LibraryBookItem {
            LibraryBookItem(
                fingerprintKey: key, title: "Synthetic PDF rights", author: nil,
                coverImagePath: nil, format: "pdf", fileByteCount: fingerprint.fileByteCount,
                addedAt: Date(), lastOpenedAt: nil, isFavorite: false, totalReadingSeconds: 0,
                averagePagesPerHour: nil, averageWordsPerMinute: nil
            )
        }

        @MainActor
        static func make(copying: Bool, accessibility: Bool) throws -> Fixture {
            let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 400, height: 500)).pdfData { context in
                context.beginPage()
                ("Semantic rights native source with enough text for native extraction. \(UUID().uuidString)" as NSString)
                    .draw(in: CGRect(x: 20, y: 20, width: 360, height: 150), withAttributes: [.font: UIFont.systemFont(ofSize: 14)])
                context.beginPage() // A blank page would take the OCR fallback without the permission gate.
            }
            let original = try #require(PDFDocument(data: data))
            let permissions = copying ? PDFAccessPermissions.allowsContentCopying.rawValue
                : (accessibility ? PDFAccessPermissions.allowsContentAccessibility.rawValue : 0)
            let protected = try #require(original.dataRepresentation(options: [
                PDFDocumentWriteOption.userPasswordOption: "",
                PDFDocumentWriteOption.ownerPasswordOption: "synthetic-owner-\(UUID().uuidString)",
                PDFDocumentWriteOption.accessPermissionsOption: NSNumber(value: permissions)
            ]))
            let fingerprint = DocumentFingerprint(
                contentSHA256: SHA256.hash(data: protected).map { String(format: "%02x", $0) }.joined(),
                fileByteCount: Int64(protected.count), format: .pdf
            )
            let url = ImportedBookFileURL.resolve(fingerprintKey: fingerprint.canonicalKey, format: "pdf")
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try protected.write(to: url, options: .atomic)
            let actual = try #require(PDFDocument(url: url))
            #expect(actual.isEncrypted)
            try #require(!actual.isLocked, "An empty user password must allow normal local open without owner access.")
            try #require(actual.allowsCopying == copying)
            try #require(actual.allowsContentAccessibility == accessibility)
            try #require(actual.pageCount == 2)
            return Fixture(url: url, fingerprint: fingerprint)
        }

        func legacyChunk() throws -> AIDocumentChunk {
            let text = "Previously indexed synthetic PDF source must be retired when copying is denied."
            return AIDocumentChunk(
                id: "\(key):legacy", bookFingerprintKey: key, sourceUnitID: "pdf:page:0",
                sourceUnitIndex: 0, text: text,
                locator: try #require(Locator.validated(bookFingerprint: fingerprint, page: 0)),
                sourceLabel: "Page 1", chapterTitle: nil, pageIndex: 0, href: nil,
                localStartUTF16: 0, localEndUTF16: text.utf16.count,
                globalStartUTF16: nil, globalEndUTF16: nil, isOCRDerived: false
            )
        }
        func remove() { try? FileManager.default.removeItem(at: url) }
    }
}
