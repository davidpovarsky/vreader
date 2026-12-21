#if canImport(PDFKit)
import Foundation
import PDFKit
import os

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
                        isCurrent: @escaping @MainActor () -> Bool = { true }) async throws -> [Hit] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        guard !document.isLocked, document.allowsCopying else { throw CancellationError() }
        var hits: [Hit] = []
        if mode == .literal {
            // The same PDFKit literal/case-insensitive engine, without a hit cap.
            // Own one asynchronous find per exact document until its end; a
            // cancelled or superseded request can never publish partial rows.
            let matches = try await ReadrPDFLiteralFind.selections(document: document,
                query: needle, isCurrent: isCurrent)
            var pageTexts: [Int: String] = [:]
            for (index, match) in matches.enumerated() {
                try Task.checkCancellation()
                guard isCurrent() else { throw CancellationError() }
                let pageIndex = match.pageIndex
                guard pageIndex >= 0, pageIndex < document.pageCount,
                      let page = document.page(at: pageIndex) else { continue }
                let pageText = pageTexts[pageIndex] ?? page.string ?? ""
                pageTexts[pageIndex] = pageText
                let range: NSRange?
                if let location = match.rangeLocation, let length = match.rangeLength {
                    let candidate = NSRange(location: location, length: length)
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
                    snippet = (match.extendedString ?? match.string ?? raw)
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
/// One PDFKit find owns a document until its end notification. Notification
/// registrations identify only our lifetime; PDFKit supplies no query ID.
private struct ReadrPDFLiteralSelection: Sendable {
    let pageIndex: Int
    let rangeLocation: Int?
    let rangeLength: Int?
    let string: String?
    let extendedString: String?
}

private struct ReadrPDFLiteralSignals: Sendable {
    var cancelled = false
    var invalidCallback = false
}

private enum ReadrPDFLiteralEvent: Sendable {
    case began(ObjectIdentifier)
    case match(ObjectIdentifier, ReadrPDFLiteralSelection?)
    case ended(ObjectIdentifier, finding: Bool)
    case invalid(ObjectIdentifier)
}

@MainActor
private final class ReadrPDFLiteralFind {
    @MainActor
    private final class Request {
        nonisolated let id = UUID()
        nonisolated let signals = OSAllocatedUnfairLock(initialState: ReadrPDFLiteralSignals())
        let document: PDFDocument
        let query: String
        var isCurrent: (@MainActor () -> Bool)?
        var continuation: CheckedContinuation<[ReadrPDFLiteralSelection], any Error>?
        var selections: [ReadrPDFLiteralSelection] = []
        var sawBegin = false
        var sawEnd = false
        var beginInProgress = false
        var cancelSent = false
        var cancellationDrainDeadline: ContinuousClock.Instant?

        init(document: PDFDocument, query: String,
             isCurrent: @escaping @MainActor () -> Bool) {
            self.document = document
            self.query = query
            self.isCurrent = isCurrent
        }

        var isValid: Bool {
            let flags = signals.withLock { $0 }
            return !flags.cancelled && !flags.invalidCallback
                && isCurrent?() == true
                && !document.isLocked && document.allowsCopying
        }

        func fail() {
            let pending = continuation
            continuation = nil
            isCurrent = nil
            selections.removeAll()
            pending?.resume(throwing: CancellationError())
        }

        func succeed() {
            let pending = continuation
            continuation = nil
            isCurrent = nil
            let result = selections
            selections.removeAll()
            pending?.resume(returning: result)
        }
    }

    private static var owners: [ObjectIdentifier: ReadrPDFLiteralFind] = [:]
    private weak var document: PDFDocument?
    private let identity: ObjectIdentifier
    private var queue: [Request] = []
    private var active: Request?
    private var observers: [any NSObjectProtocol] = []
    private var monitor: Task<Void, Never>?
    private var startScheduled = false
    private var quarantined = false

    private init(document: PDFDocument) {
        self.document = document
        identity = ObjectIdentifier(document)
    }

    static func selections(document: PDFDocument, query: String,
                           isCurrent: @escaping @MainActor () -> Bool) async throws
        -> [ReadrPDFLiteralSelection] {
        try Task.checkCancellation()
        guard isCurrent(), !document.isLocked, document.allowsCopying else {
            throw CancellationError()
        }
        // An empty document has no source matches. Do not depend on PDFKit
        // producing an asynchronous begin/end pair for this boundary. The
        // cancellation, source and permission guards above still apply.
        guard document.pageCount > 0 else { return [] }
        owners = owners.filter { $0.value.document != nil }
        let identity = ObjectIdentifier(document)
        let owner: ReadrPDFLiteralFind
        if let current = owners[identity], current.document === document {
            owner = current
        } else {
            owner = ReadrPDFLiteralFind(document: document)
            owners[identity] = owner
        }
        defer { owner.retireIfIdle() }
        let request = Request(document: document, query: query, isCurrent: isCurrent)
        let result = try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<[ReadrPDFLiteralSelection], any Error>) in
                request.continuation = continuation
                owner.enqueue(request)
            }
        } onCancel: {
            // Record cancellation immediately, even if MainActor is currently
            // in an inline PDFKit notification. Cleanup runs on MainActor.
            request.signals.withLock { $0.cancelled = true }
            Task { @MainActor in owner.cancel(request.id) }
        }
        try Task.checkCancellation()
        guard isCurrent(), !document.isLocked, document.allowsCopying else {
            throw CancellationError()
        }
        return result
    }

    private func enqueue(_ request: Request) {
        guard !quarantined, request.isValid else {
            request.fail()
            retireIfIdle()
            return
        }
        queue.append(request)
        scheduleStart()
    }

    private func scheduleStart() {
        guard active == nil, !queue.isEmpty, !startScheduled, !quarantined else {
            retireIfIdle()
            return
        }
        startScheduled = true
        Task { @MainActor [weak self] in
            // Do not start a successor inside the preceding end callback.
            await Task.yield()
            guard let self else { return }
            self.startScheduled = false
            self.startNext()
        }
    }

    private func startNext() {
        guard active == nil, !quarantined else { return }
        while !queue.isEmpty {
            let request = queue.removeFirst()
            guard request.isValid, document === request.document else {
                request.fail()
                continue
            }
            // An already-running, unowned search is never cancelled or adopted.
            guard !request.document.isFinding else {
                request.fail()
                continue
            }
            active = request
            installObservers(for: request)
            guard request.isValid else {
                request.fail()
                finishOwnedLifetime()
                return
            }
            // All state and observers exist before begin: begin and even end
            // notifications may be delivered before this call returns.
            request.beginInProgress = true
            request.document.beginFindString(request.query, withOptions: .caseInsensitive)
            request.beginInProgress = false
            if active === request {
                if request.sawEnd { completeEnded(request) }
                else { startMonitor() }
            }
            return
        }
        retireIfIdle()
    }

    private func installObservers(for request: Request) {
        let id = request.id
        let signals = request.signals
        for name in [Notification.Name.PDFDocumentDidBeginFind,
                     .PDFDocumentDidFindMatch, .PDFDocumentDidEndFind] {
            let token = NotificationCenter.default.addObserver(
                forName: name, object: request.document, queue: nil
            ) { [weak self, id, signals] note in
                guard Thread.isMainThread else {
                    // Do not touch PDFKit or move Notification/PDFSelection
                    // across an actor boundary. This flag prevents success
                    // before the actor can process the fault.
                    signals.withLock { $0.invalidCallback = true }
                    Task { @MainActor [weak self] in self?.quarantine(id) }
                    return
                }
                guard let document = note.object as? PDFDocument else { return }
                let identity = ObjectIdentifier(document)
                let accepted = MainActor.assumeIsolated { [weak self, id, identity] in
                    self?.accepts(id, document: identity) == true
                }
                guard accepted else { return }
                let event: ReadrPDFLiteralEvent
                if note.name == .PDFDocumentDidBeginFind {
                    event = .began(identity)
                } else if note.name == .PDFDocumentDidEndFind {
                    event = .ended(identity, finding: document.isFinding)
                } else {
                    var value: ReadrPDFLiteralSelection?
                    guard let selection = note.userInfo?["PDFDocumentFoundSelection"] as? PDFSelection else {
                        MainActor.assumeIsolated { [weak self, id, identity] in
                            self?.receive(.invalid(identity), request: id)
                        }
                        return
                    }
                    if let page = selection.pages.first {
                        let pageIndex = document.index(for: page)
                        if pageIndex >= 0, pageIndex < document.pageCount {
                            let range = selection.numberOfTextRanges(on: page) == 1
                                ? selection.range(at: 0, on: page) : nil
                            let extended = (selection.copy() as? PDFSelection) ?? selection
                            if extended !== selection {
                                extended.extend(atStart: 24)
                                extended.extend(atEnd: 32)
                            }
                            value = ReadrPDFLiteralSelection(pageIndex: pageIndex,
                                rangeLocation: range?.location, rangeLength: range?.length,
                                string: selection.string, extendedString: extended.string)
                        }
                    }
                    event = .match(identity, value)
                }
                // Only immutable Sendable values enter the synchronous actor
                // journal. Native selections stay on their posting thread.
                MainActor.assumeIsolated { [weak self, id, event] in
                    self?.receive(event, request: id)
                }
            }
            observers.append(token)
        }
    }

    private func accepts(_ id: UUID, document: ObjectIdentifier) -> Bool {
        !quarantined && active?.id == id && identity == document
    }

    private func receive(_ event: ReadrPDFLiteralEvent, request id: UUID) {
        guard let request = active, request.id == id, !quarantined else { return }
        if request.signals.withLock({ $0.invalidCallback }) {
            quarantine(id)
            return
        }
        switch event {
        case .invalid:
            quarantine(id)
        case .began(let document):
            guard document == identity, !request.sawBegin else {
                // A second begin is an ownership conflict, not our next query.
                // Never cancel whatever that other caller has started.
                quarantine(id)
                return
            }
            request.sawBegin = true
        case .match(let document, let value):
            guard document == identity, request.sawBegin, !request.sawEnd else {
                quarantine(id)
                return
            }
            guard request.isValid else {
                request.signals.withLock { $0.cancelled = true }
                Task { @MainActor [weak self] in self?.cancel(id) }
                return
            }
            if let value { request.selections.append(value) }
        case .ended(let document, let finding):
            guard document == identity, request.sawBegin, !request.sawEnd, !finding else {
                quarantine(id)
                return
            }
            request.sawEnd = true
            if !request.beginInProgress { completeEnded(request) }
        }
    }

    private func completeEnded(_ request: Request) {
        guard active === request, request.sawEnd else { return }
        if request.isValid { request.succeed() } else { request.fail() }
        finishOwnedLifetime()
    }

    private func cancel(_ id: UUID) {
        if let index = queue.firstIndex(where: { $0.id == id }) {
            let request = queue.remove(at: index)
            request.signals.withLock { $0.cancelled = true }
            request.fail()
            retireIfIdle()
            return
        }
        guard let request = active, request.id == id, !quarantined else { return }
        if request.signals.withLock({ $0.invalidCallback }) {
            quarantine(id)
            return
        }
        request.signals.withLock { $0.cancelled = true }
        request.fail()
        guard !request.cancelSent else { return }
        request.cancelSent = true
        request.cancellationDrainDeadline = ContinuousClock.now.advanced(by: .seconds(2))
        // The lane stays occupied until its real end notification. A cancelled
        // caller can return without letting another query overlap this find.
        if request.document.isFinding { request.document.cancelFindString() }
        if active === request { startMonitor() }
    }

    private func startMonitor() {
        guard monitor == nil else { return }
        monitor = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 20_000_000) }
                catch { return }
                guard self?.checkValidity() == true else { return }
            }
        }
    }

    private func checkValidity() -> Bool {
        for request in queue where !request.isValid {
            request.fail()
        }
        queue.removeAll { $0.continuation == nil }
        guard let request = active else {
            monitor = nil
            scheduleStart()
            return false
        }
        if request.signals.withLock({ $0.invalidCallback }) {
            quarantine(request.id)
            return false
        }
        if let deadline = request.cancellationDrainDeadline,
           ContinuousClock.now >= deadline {
            // Absence of the required end is never a success/idle barrier.
            // Release retained callers/observers, but refuse reuse of this
            // exact document instead of guessing that old callbacks drained.
            quarantine(request.id)
            return false
        }
        if !request.isValid { cancel(request.id) }
        return active != nil
    }

    private func finishOwnedLifetime() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        monitor?.cancel()
        monitor = nil
        active = nil
        scheduleStart()
        retireIfIdle()
    }

    private func quarantine(_ id: UUID) {
        guard active?.id == id else { return }
        quarantined = true
        active?.fail()
        queue.forEach { $0.fail() }
        queue.removeAll()
        finishOwnedLifetime()
        // The registry holds only this lane and a weak document. A replacement
        // PDFDocument gets a fresh lane; a foreign operation is left untouched.
    }

    private func retireIfIdle() {
        guard active == nil, queue.isEmpty, !quarantined else { return }
        if Self.owners[identity] === self { Self.owners.removeValue(forKey: identity) }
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
        viewModel.setSourceUnavailableReason(String(localized: "Preparing PDF search…"))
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
                    ?? String(localized: "PDF search could not be prepared. Try again.")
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
        guard let connection, connection.capabilities.isAvailable else { return String(localized: "Open this PDF to search.") }
        if connection.capabilities.isLocked { return String(localized: "Unlock this PDF to search.") }
        if !connection.capabilities.canSearchText { return String(localized: "This PDF does not permit text search.") }
        return connection.pdfView == nil ? String(localized: "Open this PDF to search.") : nil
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
                    snippet: hit.snippet, locator: locator, sourceContext: String(localized: "Page \(String(hit.pageIndex + 1))"),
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
