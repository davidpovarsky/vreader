#if canImport(UIKit)
import Foundation
import CryptoKit

struct ReadrNarrationSourcePlan: Equatable, Sendable {
    let text: String
    let fromOffset: Int
    let context: ReadrNarrationSourceContext
}

enum ReadrNarrationSourceError: Error, Equatable, LocalizedError {
    case documentUnavailable, currentPositionUnavailable, noSelectableText, noRemainingText
    case pdfSelectionPositionUnavailable

    var errorDescription: String? {
        switch self {
        case .documentUnavailable: String(localized: "Read aloud is not ready in this reader. Wait for the book to load, or select text to listen.")
        case .currentPositionUnavailable: String(localized: "The current reading position is unavailable. Move to a page and try again, or select text to listen.")
        case .noSelectableText: String(localized: "This page has no selectable text to read aloud. Image-only pages need text recognition first.")
        case .noRemainingText: String(localized: "There is no text to read from this position. Move earlier in the book or select text to listen.")
        case .pdfSelectionPositionUnavailable: String(localized: "This PDF position could not be resolved. Use Read selected text in the selection menu to listen to the excerpt.")
        }
    }
}

/// Builds one exact speech string with explicit source-unit spans. Only native
/// TXT/Markdown can provide a document-global UTF16 origin.
@MainActor
enum ReadrNarrationSourceBuilder {
    static func build(provider: any AIDocumentProvider, title: String, toc: [TOCEntry]) async throws -> ReadrNarrationSourcePlan {
        try Task.checkCancellation()
        if let txt = provider as? AITXTDocumentProvider {
            return try nativeText(txt.exactText, locator: txt.exactCurrentLocator,
                bounds: txt.exactChapterBounds, title: title, toc: toc)
        }
        if let markdown = provider as? AIMarkdownDocumentProvider {
            return try nativeText(markdown.exactText, locator: markdown.exactCurrentLocator,
                bounds: markdown.exactChapterBounds, title: title, toc: toc)
        }
        if let pdf = provider as? AIPDFDocumentProvider { return try await pdfSource(pdf, title: title, toc: toc) }
        // An online book is a TXT to every reader, but only its chapters are known, so the check
        // below would refuse it and listening would never start.
        if let online = provider as? AIOnlineBookDocumentProvider {
            guard let chapter = online.chapterOnScreen else { throw ReadrNarrationSourceError.documentUnavailable }
            return try onlineChapter(chapter, bookKey: online.bookFingerprint.canonicalKey, title: title)
        }
        guard provider.format == .epub || provider.format == .azw3 else {
            throw ReadrNarrationSourceError.documentUnavailable
        }
        let snapshot = try await provider.snapshot()
        guard let locator = snapshot.currentLocator, let sourceID = snapshot.currentSourceUnitID else {
            throw ReadrNarrationSourceError.currentPositionUnavailable
        }
        let chunks = try await provider.chunks()
        try Task.checkCancellation()
        guard let index = chunks.firstIndex(where: { $0.sourceUnitID == sourceID }) else {
            throw ReadrNarrationSourceError.currentPositionUnavailable
        }
        return try resourceSource(Array(chunks[index...]), current: locator, title: title,
            supportsTextQuote: provider is AIReadiumDocumentProvider)
    }

    /// The live Foliate document adapter owns the generation-checked current
    /// section index. Its canonical locator href is a TOC href, not the numeric
    /// unit ID used by the existing section extractor.
    static func foliateSource(provider: AILegacyDocumentProvider,
                              sections: FoliateChapterTextProvider,
                              current: Locator, bookKey: String,
                              title: String) async throws -> ReadrNarrationSourcePlan {
        try Task.checkCancellation()
        guard provider.bookFingerprint.canonicalKey == bookKey,
              provider.bookFingerprint.format == .azw3,
              current.bookFingerprint == provider.bookFingerprint else {
            throw ReadrNarrationSourceError.currentPositionUnavailable
        }
        let snapshot = try await provider.snapshot()
        try Task.checkCancellation()
        guard snapshot.currentLocator == current,
              snapshot.currentSectionChunks.count == 1,
              let chunk = snapshot.currentSectionChunks.first,
              chunk.locator == current,
              chunk.sourceUnitID == snapshot.currentSourceUnitID,
              let sectionIndex = chunk.sourceUnitIndex, sectionIndex >= 0 else {
            throw ReadrNarrationSourceError.currentPositionUnavailable
        }
        guard !chunk.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ReadrNarrationSourceError.noRemainingText
        }
        let currentUnit = TranslationUnitID(kind: .foliateHref, value: String(sectionIndex))
        let units = try await sections.translationUnits()
        try Task.checkCancellation()
        guard let index = units.firstIndex(of: currentUnit) else {
            throw ReadrNarrationSourceError.currentPositionUnavailable
        }
        var pieces = [chunk.text]
        for unit in units.dropFirst(index + 1) {
            try Task.checkCancellation()
            let result = try await sections.sourceTextResult(for: unit)
            try Task.checkCancellation()
            switch result {
            case .extracted(let text):
                // Skip only an explicitly completed, normalized-empty result.
                // A legacy ambiguous empty value remains unavailable.
                if text.isEmpty { continue }
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw ReadrNarrationSourceError.documentUnavailable
                }
                pieces.append(text)
            case .unavailable(.cancelled):
                throw CancellationError()
            case .unavailable:
                throw ReadrNarrationSourceError.documentUnavailable
            }
        }
        guard try await provider.snapshot() == snapshot else {
            throw ReadrNarrationSourceError.currentPositionUnavailable
        }
        try Task.checkCancellation()
        return .init(text: pieces.joined(separator: "\n\n"), fromOffset: 0,
            context: .init(bookKey: bookKey, title: title,
                positionNotice: String(localized: "Reading from the beginning of this section")))
    }

    /// An online book's chapter on screen, from the reading place on. Its origin is the chapter's
    /// place in the book, so the spoken sentence is followed and highlighted as in any text.
    static func onlineChapter(_ chapter: OnlineNarrationChapters.Chapter, bookKey: String,
                              title: String) throws -> ReadrNarrationSourcePlan {
        let length = chapter.text.utf16.count
        guard !chapter.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              chapter.localOffsetUTF16 < length else { throw ReadrNarrationSourceError.noRemainingText }
        return .init(text: chapter.text, fromOffset: max(0, chapter.localOffsetUTF16), context: .init(
            bookKey: bookKey, title: title, documentOffsetUTF16: chapter.startUTF16,
            chapters: [.init(title: chapter.title, rangeUTF16: 0..<length)]))
        // `onlineChapter` reads one chapter; TXTReaderContainerView+Online turns to the next.
    }

    /// Restore the original local-text fallback without inventing offsets or
    /// reopening protected documents. The text must be exactly the imported
    /// bytes, and the current locator must belong to that same fingerprint.
    static func verifiedTXTFile(url: URL, fingerprint: DocumentFingerprint,
                                locator: Locator, title: String, toc: [TOCEntry]) async throws -> ReadrNarrationSourcePlan {
        guard fingerprint.format == .txt, locator.bookFingerprint == fingerprint,
              url.isFileURL, fingerprint.fileByteCount > 0,
              fingerprint.fileByteCount <= 32 * 1024 * 1024 else {
            throw ReadrNarrationSourceError.documentUnavailable
        }
        let text = try await Task.detached(priority: .userInitiated) {
            let values = try url.resourceValues(forKeys: [.fileSizeKey])
            guard let size = values.fileSize, Int64(size) == fingerprint.fileByteCount else {
                throw ReadrNarrationSourceError.documentUnavailable
            }
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            guard Int64(data.count) == fingerprint.fileByteCount,
                  SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined()
                    == fingerprint.contentSHA256,
                  let (decoded, _) = TXTService.decodeForDisplayAndSearch(data) else {
                throw ReadrNarrationSourceError.documentUnavailable
            }
            return decoded
        }.value
        try Task.checkCancellation()
        return try nativeText(text, locator: locator, bounds: nil, title: title, toc: toc)
    }

    static func selection(_ selection: TextSelectionInfo, format: BookFormat,
                          bookKey: String, title: String) -> ReadrNarrationSourcePlan {
        let isNative = format == .txt || format == .md
        let end = selection.startUTF16.addingReportingOverflow(selection.selectedText.utf16.count)
        var origin: Int?
        if isNative, let captured = selection.documentStartUTF16,
           captured >= 0, captured != NSNotFound,
           !captured.addingReportingOverflow(selection.selectedText.utf16.count).overflow,
           selection.startUTF16 >= 0, selection.startUTF16 != NSNotFound,
           !end.overflow, end.partialValue == selection.endUTF16 {
            origin = captured
        }
        return ReadrNarrationSourcePlan(text: selection.selectedText, fromOffset: 0,
            context: .init(bookKey: bookKey, title: title,
                documentOffsetUTF16: origin, isSelection: true))
    }

    static func resourceSource(_ chunks: [AIDocumentChunk], current: Locator, title: String,
                               supportsTextQuote: Bool) throws -> ReadrNarrationSourcePlan {
        guard let first = chunks.first, !first.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ReadrNarrationSourceError.noRemainingText
        }
        let exact = current.textQuote.flatMap {
            ReadrNarrationQuote.uniqueOffset($0, in: first.text,
                before: current.textContextBefore, after: current.textContextAfter)
        }
        let start: Int
        let notice: String?
        if let exact, supportsTextQuote { start = exact; notice = nil }
        else if let progression = current.progression, progression.isFinite, (0...1).contains(progression) {
            let approximate = min(Int(progression * Double(first.text.utf16.count)), max(first.text.utf16.count - 1, 0))
            start = TTSHighlightCoordinator.tokenizeSentences(in: first.text)
                .last(where: { $0.location <= approximate })?.location ?? 0
            notice = String(localized: "Starting near your current position")
        } else {
            start = 0
            notice = String(localized: "Reading from the beginning of this section")
        }
        var pieces: [String] = []
        var length = 0
        var spans: [ReadrNarrationNavigationSpan] = []
        var chapters: [ReadrNarrationChapter] = []
        for chunk in chunks {
            guard !chunk.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            if !pieces.isEmpty { length += 2 }
            let lower = length
            pieces.append(chunk.text)
            length += chunk.text.utf16.count
            let range = lower..<length
            spans.append(.init(rangeUTF16: range, locator: chunk.locator, supportsTextQuote: supportsTextQuote))
            if let title = chunk.chapterTitle, !title.isEmpty { chapters.append(.init(title: title, rangeUTF16: range)) }
        }
        return .init(text: pieces.joined(separator: "\n\n"), fromOffset: start, context: .init(
            bookKey: current.bookFingerprint.canonicalKey, title: title, chapters: chapters,
            navigationSpans: spans, positionNotice: notice, initialLocator: current))
    }

    private static func nativeText(_ text: String, locator: Locator, bounds: ChapterBounds?,
                                   title: String, toc: [TOCEntry]) throws -> ReadrNarrationSourcePlan {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ReadrNarrationSourceError.noRemainingText }
        guard let offset = locator.charOffsetUTF16, offset >= 0, offset != NSNotFound else {
            throw ReadrNarrationSourceError.currentPositionUnavailable
        }
        guard offset < text.utf16.count else { throw ReadrNarrationSourceError.noRemainingText }
        var chapters = nativeChapters(text: text, fingerprint: locator.bookFingerprint, toc: toc)
        if chapters.isEmpty, let bounds, bounds.startUTF16 < bounds.endUTF16,
           bounds.endUTF16 <= text.utf16.count {
            chapters = [.init(title: String(localized: "Current chapter"), rangeUTF16: bounds.startUTF16..<bounds.endUTF16)]
        }
        return .init(text: text, fromOffset: offset, context: .init(
            bookKey: locator.bookFingerprint.canonicalKey, title: title, documentOffsetUTF16: 0, chapters: chapters))
    }

    private static func nativeChapters(text: String, fingerprint: DocumentFingerprint, toc: [TOCEntry]) -> [ReadrNarrationChapter] {
        let located = toc.filter { entry in
            guard entry.locator.bookFingerprint == fingerprint, let offset = entry.locator.charOffsetUTF16 else { return false }
            return offset >= 0 && offset < text.utf16.count
        }
        guard let level = located.map(\.level).min() else { return [] }
        let entries = located.filter { $0.level == level }.sorted { $0.locator.charOffsetUTF16! < $1.locator.charOffsetUTF16! }
        return entries.enumerated().compactMap { index, entry in
            let lower = entry.locator.charOffsetUTF16!
            let upper = index + 1 < entries.count ? entries[index + 1].locator.charOffsetUTF16! : text.utf16.count
            guard lower < upper, Range(NSRange(location: lower, length: upper - lower), in: text) != nil else { return nil }
            return .init(title: entry.title, rangeUTF16: lower..<upper)
        }
    }

    /// Continue through the existing live PDF provider from a validated page-local anchor.
    static func buildPDF(provider: AIPDFDocumentProvider, from target: ReadrPDFTextTarget,
                         title: String, toc: [TOCEntry]) async throws -> ReadrNarrationSourcePlan {
        try await pdfSource(provider, title: title, toc: toc, start: target)
    }

    private static func pdfSource(_ provider: AIPDFDocumentProvider, title: String, toc: [TOCEntry],
                                  start: ReadrPDFTextTarget? = nil) async throws -> ReadrNarrationSourcePlan {
        let facade = provider.facade
        guard let current = start?.pageIndex ?? facade.currentPageIndex, current >= 0, current < facade.pageCount else {
            throw ReadrNarrationSourceError.currentPositionUnavailable
        }
        var pieces: [String] = []
        var length = 0
        var spans: [ReadrNarrationNavigationSpan] = []
        var fromOffset = 0
        for page in current..<facade.pageCount {
            try Task.checkCancellation()
            let pageText = try await facade.text(forPage: page)
            if page == current, let start {
                guard let offset = start.narrationUTF16Offset(in: pageText) else {
                    throw ReadrNarrationSourceError.pdfSelectionPositionUnavailable
                }
                fromOffset = offset
            }
            if page == current, pageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw ReadrNarrationSourceError.noSelectableText
            }
            guard !pageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            if !pieces.isEmpty { length += 2 }
            let lower = length
            pieces.append(pageText)
            length += pageText.utf16.count
            spans.append(.init(rangeUTF16: lower..<length,
                locator: .init(bookFingerprint: provider.bookFingerprint, page: page), supportsTextQuote: false))
            // PDFKit remains main-actor isolated, but a long document yields
            // between pages so cancellation and reader interaction can run.
            await Task.yield()
        }
        let chapters = pdfChapters(spans: spans, toc: toc, fingerprint: provider.bookFingerprint, length: length)
        return .init(text: pieces.joined(separator: "\n\n"), fromOffset: fromOffset, context: .init(bookKey: provider.bookFingerprint.canonicalKey,
            title: title, chapters: chapters, navigationSpans: spans,
            positionNotice: start == nil ? String(localized: "Reading from the beginning of PDF page \(String(current + 1))") : nil,
            initialLocator: .init(bookFingerprint: provider.bookFingerprint, page: current)))
    }

    private static func pdfChapters(spans: [ReadrNarrationNavigationSpan], toc: [TOCEntry],
                                    fingerprint: DocumentFingerprint, length: Int) -> [ReadrNarrationChapter] {
        let entries = toc.filter { $0.locator.bookFingerprint == fingerprint && $0.locator.page != nil }
        guard let level = entries.map(\.level).min() else { return [] }
        let located = entries.filter { $0.level == level }.sorted { $0.locator.page! < $1.locator.page! }
        return located.enumerated().compactMap { index, entry in
            let page = entry.locator.page!
            let next = index + 1 < located.count ? located[index + 1].locator.page! : Int.max
            guard let first = spans.first(where: { ($0.locator.page ?? -1) >= page && ($0.locator.page ?? -1) < next }) else { return nil }
            let upper = spans.first(where: { ($0.locator.page ?? -1) >= next })?.rangeUTF16.lowerBound ?? length
            guard first.rangeUTF16.lowerBound < upper else { return nil }
            return .init(title: entry.title, rangeUTF16: first.rangeUTF16.lowerBound..<upper)
        }
    }
}
#endif
