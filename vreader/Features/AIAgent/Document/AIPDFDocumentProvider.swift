// Purpose: Page-authoritative PDF provider. The facade keeps PDFKit objects on
// the main actor while only strings and structured locator values leave it.

import Foundation
import CoreGraphics

@MainActor
protocol AIPDFDocumentFacading: AnyObject, Sendable {
    var pageCount: Int { get }
    var currentPageIndex: Int? { get }
    /// Copy/export permission is distinct from accessibility narration.
    var textExtractionUnavailableReason: String? { get }
    func text(forPage index: Int) async throws -> String
    func renderPageForOCR(index: Int, maxDimension: CGFloat) async throws -> CGImage?
    /// The highlight geometry of a range in this page's text.
    func highlightAnchor(page index: Int, range: NSRange) -> AnnotationAnchor?
}

extension AIPDFDocumentFacading {
    var textExtractionUnavailableReason: String? { nil }
    func renderPageForOCR(index: Int, maxDimension: CGFloat) async throws -> CGImage? {
        nil
    }
    func highlightAnchor(page index: Int, range: NSRange) -> AnnotationAnchor? { nil }
}

enum AIPDFTextExtractionError: Error, LocalizedError, Equatable, Sendable {
    case unavailable(String)
    var errorDescription: String? {
        switch self { case .unavailable(let reason): reason }
    }
}

@MainActor
protocol AIPDFOCRSourceProviding: AnyObject, Sendable {
    var ocrFacade: any AIPDFDocumentFacading { get }
}

@MainActor
final class AIPDFDocumentProvider: AIDocumentProvider, AIPDFOCRSourceProviding {
    let bookFingerprint: DocumentFingerprint
    let facade: any AIPDFDocumentFacading

    var ocrFacade: any AIPDFDocumentFacading { facade }

    init(
        fingerprint: DocumentFingerprint,
        facade: any AIPDFDocumentFacading
    ) {
        bookFingerprint = fingerprint
        self.facade = facade
    }

    func chunks() async throws -> [AIDocumentChunk] {
        try requireTextExtraction()
        let count = max(0, facade.pageCount)
        var result: [AIDocumentChunk] = []
        result.reserveCapacity(count)
        for index in 0..<count {
            try requireTextExtraction()
            let text = try await facade.text(forPage: index)
            try requireTextExtraction()
            result.append(makeChunk(pageIndex: index, text: text))
        }
        return result
    }

    func snapshot() async throws -> AIDocumentSnapshot {
        try requireTextExtraction()
        let count = max(0, facade.pageCount)
        let pageIndex: Int?
        if count > 0 {
            pageIndex = min(max(facade.currentPageIndex ?? 0, 0), count - 1)
        } else {
            pageIndex = nil
        }

        let currentChunk: AIDocumentChunk?
        if let pageIndex {
            let text = try await facade.text(forPage: pageIndex)
            try requireTextExtraction()
            currentChunk = makeChunk(pageIndex: pageIndex, text: text)
        } else {
            currentChunk = nil
        }

        let locator = Locator.validated(
            bookFingerprint: bookFingerprint,
            totalProgression: pageIndex.flatMap { index in
                count > 1 ? Double(index) / Double(count - 1) : 0
            },
            page: pageIndex ?? 0
        )!
        let sourceUnitID = currentChunk?.sourceUnitID ?? "pdf:page:0"
        let sectionChunks = currentChunk.map { [$0] } ?? []

        return AIDocumentSnapshot(
            bookFingerprint: bookFingerprint,
            format: .pdf,
            currentLocator: locator,
            currentSourceUnitID: currentChunk?.sourceUnitID,
            currentSectionChunks: sectionChunks,
            visibleChunks: sectionChunks,
            currentChapterLabel: nil,
            currentChapterBounds: nil,
            tocSummary: [],
            readSoFarBoundary: AIReadSoFarBoundary(
                locator: locator,
                sourceUnitID: sourceUnitID,
                sourceUnitIndex: pageIndex,
                localOffsetUTF16: currentChunk?.text.utf16.count
            ),
            exactMappingAvailable: pageIndex != nil
        )
    }

    func wholeBookManifest() async throws -> AIWholeBookSourceManifest {
        try requireTextExtraction()
        let count = max(0, facade.pageCount)
        var units: [AIWholeBookSourceUnit] = []
        units.reserveCapacity(count)
        for index in 0..<count {
            try requireTextExtraction()
            let id = "pdf:page:\(index)"
            do {
                let text = try await facade.text(forPage: index)
                try requireTextExtraction()
                units.append(AIWholeBookSourceUnit(
                    sourceUnitID: id, sourceUnitIndex: index,
                    availability: .available,
                    chunk: makeChunk(pageIndex: index, text: text)
                ))
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as AIPDFTextExtractionError {
                throw error
            } catch {
                units.append(AIWholeBookSourceUnit(
                    sourceUnitID: id, sourceUnitIndex: index,
                    availability: .inaccessible, chunk: nil
                ))
            }
        }
        return AIWholeBookSourceManifest(
            fingerprintKey: bookFingerprint.canonicalKey,
            enumerationCompleteness: .complete,
            units: units
        )
    }

    private func requireTextExtraction() throws {
        try Task.checkCancellation()
        if let reason = facade.textExtractionUnavailableReason {
            throw AIPDFTextExtractionError.unavailable(reason)
        }
    }

    private func makeChunk(pageIndex: Int, text: String) -> AIDocumentChunk {
        let sourceUnitID = "pdf:page:\(pageIndex)"
        let locator = Locator.validated(
            bookFingerprint: bookFingerprint,
            page: pageIndex
        )!
        return AIDocumentChunk(
            id: AIDocumentChunkFactory.stableID(
                fingerprint: bookFingerprint,
                sourceUnitID: sourceUnitID,
                localStartUTF16: 0
            ),
            bookFingerprintKey: bookFingerprint.canonicalKey,
            sourceUnitID: sourceUnitID,
            sourceUnitIndex: pageIndex,
            text: text,
            locator: locator,
            sourceLabel: "Page \(pageIndex + 1)",
            chapterTitle: nil,
            pageIndex: pageIndex,
            href: nil,
            localStartUTF16: 0,
            localEndUTF16: text.utf16.count,
            globalStartUTF16: nil,
            globalEndUTF16: nil,
            isOCRDerived: false
        )
    }
}
