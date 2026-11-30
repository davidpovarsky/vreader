import Foundation
import Testing
@testable import vreader

@Suite("PDF AI extraction checks live rights before and after each source read")
@MainActor
struct ReadrPDFAIExtractionPermissionTests {
    enum ReadKind: CaseIterable, Sendable { case snapshot, chunks, manifest }
    private let reason = "This PDF does not allow text extraction for AI."

    @Test(arguments: ReadKind.allCases)
    func deniedSourceNeverExtractsOrBuildsStructuredText(kind: ReadKind) async throws {
        let facade = PermissionFacade(reason: reason, denyInitially: true)
        let provider = makeProvider(facade)
        await #expect(throws: AIPDFTextExtractionError.unavailable(reason)) {
            try await read(provider, kind: kind)
        }
        #expect(facade.readPages.isEmpty)
    }

    @Test(arguments: ReadKind.allCases)
    func permissionRevocationDuringReadCannotPublishTextOrAnAccessibleManifest(kind: ReadKind) async throws {
        let facade = PermissionFacade(reason: reason, denyInitially: false)
        let provider = makeProvider(facade)
        await #expect(throws: AIPDFTextExtractionError.unavailable(reason)) {
            try await read(provider, kind: kind)
        }
        #expect(facade.readPages == [0])
    }

    private func makeProvider(_ facade: PermissionFacade) -> AIPDFDocumentProvider {
        AIPDFDocumentProvider(fingerprint: DocumentFingerprint(
            contentSHA256: String(repeating: "9", count: 64), fileByteCount: 90, format: .pdf), facade: facade)
    }

    private func read(_ provider: AIPDFDocumentProvider, kind: ReadKind) async throws {
        switch kind {
        case .snapshot: _ = try await provider.snapshot()
        case .chunks: _ = try await provider.chunks()
        case .manifest: _ = try await provider.wholeBookManifest()
        }
    }
}

@MainActor
private final class PermissionFacade: AIPDFDocumentFacading {
    let pageCount = 2
    let currentPageIndex: Int? = 0
    private let reason: String
    private var denied: Bool
    private(set) var readPages: [Int] = []
    var textExtractionUnavailableReason: String? { denied ? reason : nil }

    init(reason: String, denyInitially: Bool) {
        self.reason = reason
        denied = denyInitially
    }

    func text(forPage index: Int) async throws -> String {
        readPages.append(index)
        denied = true
        return "Source that must not leave the extraction boundary after revocation"
    }
}
