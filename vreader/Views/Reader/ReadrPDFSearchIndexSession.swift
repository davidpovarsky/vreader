#if canImport(PDFKit)
import Foundation
import PDFKit

/// Adapted from Readr (MIT), acfa21a0, PDFReaderController.search.
/// Native PDFKit literal find has substring semantics. The normalized mode
/// scans the native page text with a reversible UTF-16 normalization map.
@MainActor
enum ReadrPDFNativeFind {
    struct Hit {
        let pageIndex: Int
        let range: NSRange?
        let rawText: String
        let snippet: String
        let pageText: String
        var isPossiblePDFSpacingMatch = false
    }

    static func matches(document: PDFDocument, query: String,
                        mode: ReadrPDFSearchMode,
                        isCurrent: @MainActor () -> Bool = { true }) async throws -> [Hit] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        guard !document.isLocked, document.allowsCopying else { throw CancellationError() }
        var hits: [Hit] = []
        if mode == .literal {
            // Same literal find primitive as Readr, without its 200-hit cap.
            // PDFKit's synchronous native call cannot be interrupted in flight;
            // generation guards below reject stale results before publication.
            let matches = document.findString(needle, withOptions: .caseInsensitive)
            var pageTexts: [Int: String] = [:]
            for (index, match) in matches.enumerated() {
                try Task.checkCancellation()
                guard isCurrent() else { throw CancellationError() }
                guard let page = match.pages.first else { continue }
                let pageIndex = document.index(for: page)
                guard pageIndex >= 0, pageIndex < document.pageCount else { continue }
                let pageText = pageTexts[pageIndex] ?? page.string ?? ""
                pageTexts[pageIndex] = pageText
                let range: NSRange?
                if match.numberOfTextRanges(on: page) == 1 {
                    let candidate = match.range(at: 0, on: page)
                    let source = pageText as NSString
                    range = candidate.location >= 0 && candidate.location < source.length
                        && candidate.length > 0 && candidate.length <= source.length - candidate.location
                        ? candidate : nil
                } else { range = nil }
                let raw = range.map { (pageText as NSString).substring(with: $0) } ?? (match.string ?? needle)
                let snippet: String
                if let range {
                    // Display context uses the same verified page-text range as navigation.
                    snippet = ReadrPDFSearchRanges.snippet(in: pageText, range: range)
                } else {
                    // Retain Readr's native fallback when PDFKit cannot supply one source range.
                    let extended = (match.copy() as? PDFSelection) ?? match
                    if extended !== match {
                        extended.extend(atStart: 24)
                        extended.extend(atEnd: 32)
                    }
                    snippet = (extended.string ?? match.string ?? raw)
                        .split(whereSeparator: \.isWhitespace).joined(separator: " ")
                }
                hits.append(Hit(pageIndex: pageIndex, range: range, rawText: raw,
                    snippet: snippet, pageText: pageText))
                if index.isMultiple(of: 32) { await Task.yield() }
            }
        } else if mode == .normalized || mode == .hebrewSpacing {
            for index in 0..<document.pageCount {
                try Task.checkCancellation()
                guard isCurrent() else { throw CancellationError() }
                if let text = document.page(at: index)?.string {
                    let exact = ReadrPDFSearchRanges.ranges(of: needle, in: text, normalized: true)
                    let strictRanges = Set(exact)
                    let recovered = mode == .hebrewSpacing
                        ? ReadrPDFSearchRanges.ranges(of: needle, in: text,
                            normalized: true, recoverHebrewSpacing: true) : []
                    // Keep every strict match even if the flexible pass
                    // introduces overlapping candidates. Never duplicate one
                    // exact raw range, and never claim an approximate hit is exact.
                    let ranges = (exact + recovered.filter { !strictRanges.contains($0) })
                        .sorted { ($0.location, $0.length) < ($1.location, $1.length) }
                    for range in ranges {
                        hits.append(Hit(pageIndex: index, range: range,
                            rawText: (text as NSString).substring(with: range),
                            snippet: ReadrPDFSearchRanges.snippet(in: text, range: range),
                            pageText: text, isPossiblePDFSpacingMatch: !strictRanges.contains(range)))
                    }
                }
                if index.isMultiple(of: 8) { await Task.yield() }
            }
        }
        if mode == .hebrewSpacing {
            hits = hits.filter { !$0.isPossiblePDFSpacingMatch } + hits.filter { $0.isPossiblePDFSpacingMatch }
        }
        try Task.checkCancellation()
        guard isCurrent(), !document.isLocked, document.allowsCopying else { throw CancellationError() }
        return hits
    }
}
#endif

#if canImport(UIKit)
import Foundation
import PDFKit

/// Serializes this reader's live-source indexing. Persisted rows stay inaccessible
/// until the current unlocked PDF has supplied and validated their exact source.
@MainActor
final class ReadrPDFSearchIndexSession {
    private struct Key: Equatable, Sendable {
        let fingerprint: String
        let document: UUID
        let connectionGeneration: UInt64
    }
    private var generation: UInt64 = 0
    private var readyKey: Key?
    private var pendingKey: Key?
    private var pending: Task<Void, Never>?

    func prepare(fingerprint: DocumentFingerprint, connection: ReadrPDFViewConnection?,
                 service: SearchService, store: SearchIndexStore, viewModel: SearchViewModel) async {
        guard !Task.isCancelled else { return }
        if let reason = Self.unavailableReason(connection) {
            generation &+= 1
            pending?.cancel()
            pendingKey = nil
            readyKey = nil
            viewModel.setSourceUnavailableReason(reason)
            return
        }
        guard let connection, let identity = connection.documentIdentity else { return }
        let key = Key(fingerprint: fingerprint.canonicalKey, document: identity,
                      connectionGeneration: connection.generation)
        if readyKey == key { return }
        if pendingKey == key, let pending {
            await pending.value
            return
        }

        let previous = pending
        previous?.cancel()
        generation &+= 1
        let request = generation
        pendingKey = key
        readyKey = nil
        viewModel.setSourceUnavailableReason("Preparing PDF search…")
        let task = Task { @MainActor [weak self] in
            // SQLite writes already underway may not observe cancellation.
            // Await their completion before another source may replace the index.
            await previous?.value
            guard let self, self.generation == request, !Task.isCancelled else { return }
            do {
                let snapshot = try await ReadrPDFSearchSnapshot.capture(connection: connection)
                guard self.matches(key, connection: connection), self.generation == request else { return }
                let work = Task.detached(priority: .userInitiated) {
                    try Task.checkCancellation()
                    if store.isBookIndexed(fingerprintKey: key.fingerprint),
                       !store.requiresNormalizationReindex(fingerprintKey: key.fingerprint),
                       store.contentHashMatches(fingerprintKey: key.fingerprint, contentHash: snapshot.digest) {
                        service.markPersistentlyIndexed(fingerprint: fingerprint)
                    } else {
                        try await service.indexBook(fingerprint: fingerprint,
                            textUnits: snapshot.units, segmentBaseOffsets: nil)
                        store.setContentHash(fingerprintKey: key.fingerprint, contentHash: snapshot.digest)
                    }
                }
                try await withTaskCancellationHandler {
                    try await work.value
                } onCancel: { work.cancel() }
                guard !Task.isCancelled, self.generation == request,
                      self.matches(key, connection: connection) else { return }
                self.readyKey = key
                viewModel.setSourceUnavailableReason(nil)
                if !viewModel.supportsPDFSearchModes || viewModel.pdfSearchMode == .indexed {
                    viewModel.retriggerIfNeeded()
                }
            } catch {
                guard self.generation == request, !Task.isCancelled else { return }
                let reason = Self.unavailableReason(connection)
                    ?? "PDF search could not be prepared. Try again."
                viewModel.setSourceUnavailableReason(reason)
            }
        }
        pending = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: { task.cancel() }
        if generation == request {
            pending = nil
            pendingKey = nil
        }
    }

    private func matches(_ key: Key, connection: ReadrPDFViewConnection) -> Bool {
        connection.documentIdentity == key.document
            && connection.generation == key.connectionGeneration
            && connection.capabilities.canSearchText && connection.pdfView != nil
    }

    static func unavailableReason(_ connection: ReadrPDFViewConnection?) -> String? {
        guard let connection, connection.capabilities.isAvailable else { return "Open this PDF to search." }
        if connection.capabilities.isLocked { return "Unlock this PDF to search." }
        if !connection.capabilities.canSearchText { return "This PDF does not permit text search." }
        return connection.pdfView == nil ? "Open this PDF to search." : nil
    }
}

/// PDFKit remains on the main actor. Only immutable strings leave it for SQLite.
private struct ReadrPDFSearchSnapshot: Sendable {
    let units: [TextUnit]
    let digest: String

    @MainActor
    static func capture(connection: ReadrPDFViewConnection) async throws -> Self {
        guard connection.capabilities.canSearchText, let identity = connection.documentIdentity,
              let document = connection.pdfView?.document, document.pageCount > 0 else {
            throw CancellationError()
        }
        let generation = connection.generation
        var units: [TextUnit] = []
        var pageDigests: [String] = []
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            guard connection.generation == generation, connection.documentIdentity == identity,
                  connection.capabilities.canSearchText, connection.pdfView?.document === document,
                  let page = document.page(at: index) else { throw CancellationError() }
            let text = page.string ?? ""
            // Blank/scanned pages retain their real page number; no text or OCR is invented.
            units.append(TextUnit(sourceUnitId: "pdf:page:\(index)", text: text))
            pageDigests.append("\(index):\(ReadrPDFSourceDigest.sha256(text))")
            if index.isMultiple(of: 8) { await Task.yield() }
        }
        try Task.checkCancellation()
        guard connection.generation == generation, connection.documentIdentity == identity,
              connection.capabilities.canSearchText, connection.pdfView?.document === document else {
            throw CancellationError()
        }
        return Self(units: units, digest: "readr-pdf-v1:" + ReadrPDFSourceDigest.sha256(pageDigests.joined(separator: "\n")))
    }
}
#endif


#if canImport(UIKit)
/// Query cache is scoped to this reader and its exact live document generation.
/// The persistent FTS index remains the owner of the indexed-words mode.
@MainActor
final class ReadrPDFLiveFindSession {
    private weak var connection: ReadrPDFViewConnection?
    private struct Key: Equatable {
        let document: UUID
        let generation: UInt64
        let fingerprint: String
        let query: String
        let mode: ReadrPDFSearchMode
    }
    private var key: Key?
    private var results: [SearchResult] = []
    private var revision: UInt64 = 0
    private var configuredDocument: UUID?
    private var configuredGeneration: UInt64?

    func configure(connection: ReadrPDFViewConnection?) {
        if self.connection !== connection || configuredDocument != connection?.documentIdentity
            || configuredGeneration != connection?.generation {
            revision &+= 1
            key = nil
            results = []
        }
        self.connection = connection
        configuredDocument = connection?.documentIdentity
        configuredGeneration = connection?.generation
    }

    func search(query: String, fingerprint: DocumentFingerprint, mode: ReadrPDFSearchMode,
                page: Int, pageSize: Int) async throws -> SearchResultPage {
        guard let connection, let identity = connection.documentIdentity,
              let document = connection.pdfView?.document, connection.capabilities.canSearchText else {
            throw CancellationError()
        }
        let requested = Key(document: identity, generation: connection.generation,
                            fingerprint: fingerprint.canonicalKey, query: query, mode: mode)
        func isCurrent() -> Bool {
            self.connection === connection && connection.documentIdentity == identity
                && connection.generation == requested.generation
                && connection.capabilities.canSearchText && connection.pdfView?.document === document
        }
        if key != requested {
            revision &+= 1
            let request = revision
            let matches = try await ReadrPDFNativeFind.matches(document: document, query: query,
                mode: mode, isCurrent: { self.revision == request && isCurrent() })
            guard revision == request, isCurrent(), !Task.isCancelled else { throw CancellationError() }
            var digests: [Int: String] = [:]
            results = matches.enumerated().compactMap { index, hit in
                guard let locator = LocatorFactory.pdf(fingerprint: fingerprint, page: hit.pageIndex,
                                                        textQuote: hit.rawText) else { return nil }
                let target = hit.range.map { range in
                    let digest = digests[hit.pageIndex] ?? ReadrPDFSourceDigest.sha256(hit.pageText)
                    digests[hit.pageIndex] = digest
                    return ReadrPDFTextTarget(pageIndex: hit.pageIndex,
                        range: UTF16Range(startUTF16: range.location, endUTF16: NSMaxRange(range)),
                        expectedText: hit.rawText, pageTextSHA256: digest)
                }
                return SearchResult(id: "\(fingerprint.canonicalKey):pdf-find:\(hit.pageIndex):\(hit.range?.location ?? -1):\(index)",
                    snippet: hit.snippet, locator: locator, sourceContext: "Page \(hit.pageIndex + 1)",
                    pdfTextTarget: target, isPossiblePDFSpacingMatch: hit.isPossiblePDFSpacingMatch)
            }
            key = requested
        }
        guard isCurrent(), !Task.isCancelled else { throw CancellationError() }
        let size = max(1, pageSize)
        let (offset, overflow) = max(0, page).multipliedReportingOverflow(by: size)
        let start = overflow ? results.count : min(offset, results.count)
        let end = start + min(size, results.count - start)
        return SearchResultPage(results: Array(results[start..<end]), page: page,
                                hasMore: end < results.count, totalEstimate: results.count)
    }
}
#endif
