#if canImport(UIKit)
import Foundation

/// Read-only adapter over the legacy host's already-open parser. Its canonical
/// speech text retains real href identity, never a fabricated DOM UTF16 offset.
@MainActor
final class ReadrLegacyEPUBDocumentProvider: AIDocumentProvider {
    let bookFingerprint: DocumentFingerprint
    private let parser: any EPUBParserProtocol
    private let spineItems: [EPUBSpineItem]
    private let currentLocator: @MainActor () -> Locator?
    private var textByHref: [String: String] = [:]
    private var active = true
    var deliveryLocator: Locator? { active ? currentLocator() : nil }

    init(fingerprint: DocumentFingerprint, parser: any EPUBParserProtocol,
         spineItems: [EPUBSpineItem], currentLocator: @escaping @MainActor () -> Locator?) {
        bookFingerprint = fingerprint
        self.parser = parser
        self.spineItems = spineItems
        self.currentLocator = currentLocator
    }

    func chunks() async throws -> [AIDocumentChunk] {
        guard active else { throw ReadrNarrationSourceError.documentUnavailable }
        var chunks: [AIDocumentChunk] = []
        for item in spineItems { chunks.append(try await chunk(item)) }
        return chunks
    }

    func snapshot() async throws -> AIDocumentSnapshot {
        guard active else { throw ReadrNarrationSourceError.documentUnavailable }
        guard let locator = currentLocator(), locator.bookFingerprint == bookFingerprint,
              let item = spineItems.first(where: { $0.href == locator.href }) else {
            throw ReadrNarrationSourceError.currentPositionUnavailable
        }
        let current = try await chunk(item)
        return AIDocumentSnapshot(bookFingerprint: bookFingerprint, format: .epub,
            currentLocator: locator, currentSourceUnitID: current.sourceUnitID,
            currentSectionChunks: [current], visibleChunks: [current], currentChapterLabel: item.title,
            currentChapterBounds: nil, tocSummary: [], readSoFarBoundary: .init(locator: locator,
                sourceUnitID: current.sourceUnitID, sourceUnitIndex: item.index, localOffsetUTF16: nil),
            exactMappingAvailable: false)
    }

    func detach() { active = false; textByHref.removeAll() }

    private func chunk(_ item: EPUBSpineItem) async throws -> AIDocumentChunk {
        try Task.checkCancellation()
        guard active else { throw ReadrNarrationSourceError.documentUnavailable }
        let text: String
        if let cached = textByHref[item.href] { text = cached }
        else {
            let html = try await parser.contentForSpineItem(href: item.href)
            try Task.checkCancellation()
            guard active else { throw ReadrNarrationSourceError.documentUnavailable }
            text = EPUBTextExtractor.stripHTML(html).trimmingCharacters(in: .whitespacesAndNewlines)
            textByHref[item.href] = text
        }
        let sourceID = "epub:\(item.href)"
        return AIDocumentChunk(id: AIDocumentChunkFactory.stableID(fingerprint: bookFingerprint,
            sourceUnitID: sourceID, localStartUTF16: 0), bookFingerprintKey: bookFingerprint.canonicalKey,
            sourceUnitID: sourceID, sourceUnitIndex: item.index, text: text,
            locator: .init(bookFingerprint: bookFingerprint, href: item.href), sourceLabel: item.title,
            chapterTitle: item.title, pageIndex: nil, href: item.href, localStartUTF16: 0,
            localEndUTF16: text.utf16.count, globalStartUTF16: nil, globalEndUTF16: nil, isOCRDerived: false)
    }
}
#endif
