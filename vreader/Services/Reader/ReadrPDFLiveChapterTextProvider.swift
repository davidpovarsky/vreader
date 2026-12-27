#if canImport(UIKit)
import Foundation
import PDFKit

/// The bilingual source is the already-open PDF, including its actual unlock
/// and permission state. It never reopens a URL or caches source text. The
/// original document identity is fixed so a late task cannot read another PDF.
@MainActor
final class ReadrPDFLiveChapterTextProvider: ChapterTextProviding {
    private let fingerprintKey: String
    private let documentIdentity: UUID?
    private weak var connection: ReadrPDFViewConnection?
    private var isInvalidated = false

    init(fingerprint: DocumentFingerprint, connection: ReadrPDFViewConnection) {
        fingerprintKey = fingerprint.canonicalKey
        documentIdentity = connection.documentIdentity
        self.connection = connection
    }

    var isAvailable: Bool { liveDocument != nil }

    /// Teardown stops extraction even while PDFKit is finishing deferred work.
    func invalidate() { isInvalidated = true }

    func translationUnits() async throws -> [TranslationUnitID] {
        try Task.checkCancellation()
        guard let document = liveDocument else { return [] }
        return (0..<document.pageCount).map(Self.unit)
    }

    func sourceText(for unit: TranslationUnitID) async throws -> String {
        try Task.checkCancellation()
        guard let index = Self.pageIndex(unit) else { throw ChapterTextProviderError.unknownUnit(unit) }
        guard let document = liveDocument else { throw ChapterTextProviderError.sourceUnavailable(unit) }
        guard index < document.pageCount else {
            throw ChapterTextProviderError.unknownUnit(unit)
        }
        return try await ReadrPDFPageGeometry.text(in: document, at: index) { self.liveDocument === document }
    }

    func unit(containing locator: Locator) async -> TranslationUnitID? {
        guard !Task.isCancelled, locator.bookFingerprint.canonicalKey == fingerprintKey,
              let index = locator.page, index >= 0,
              let document = liveDocument, document.pageCount > 0 else { return nil }
        return Self.unit(min(index, document.pageCount - 1))
    }

    func unit(after unit: TranslationUnitID) async -> TranslationUnitID? {
        guard !Task.isCancelled, let index = Self.pageIndex(unit),
              let document = liveDocument, index < document.pageCount - 1 else { return nil }
        return Self.unit(index + 1)
    }

    static func unavailableReason(connection: ReadrPDFViewConnection) -> String? {
        let capabilities = connection.capabilities
        if !capabilities.isAvailable { return String(localized: "Open this PDF to use bilingual reading.") }
        if capabilities.isLocked { return String(localized: "Unlock this PDF to use bilingual reading.") }
        if !capabilities.canSelectText { return String(localized: "This PDF does not allow text extraction for translation.") }
        return nil
    }

    private var liveDocument: PDFDocument? {
        guard !isInvalidated, let documentIdentity, let connection,
              connection.documentIdentity == documentIdentity,
              connection.capabilities.canSelectText,
              let document = connection.pdfView?.document,
              !document.isLocked, document.allowsCopying else { return nil }
        return document
    }

    private static func unit(_ index: Int) -> TranslationUnitID {
        TranslationUnitID(kind: .pdfPageRange, value: "\(index)-\(index)")
    }

    private static func pageIndex(_ unit: TranslationUnitID) -> Int? {
        guard unit.kind == .pdfPageRange else { return nil }
        let parts = unit.value.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, let start = Int(parts[0]), let end = Int(parts[1]),
              start >= 0, start == end else { return nil }
        return start
    }
}
#endif
