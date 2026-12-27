#if canImport(PDFKit)
import Foundation
import PDFKit
import os

/// Adapted from Readr (MIT), acfa21a0, PDFReaderController.search.
/// Literal and normalized matches share the logical page's UTF-16 offsets.
/// Native find still owns its notification lifetime and native-only fallback.
@MainActor
enum ReadrPDFNativeFind {
    struct Hit: Sendable {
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
        guard mode != .indexed else { return [] }
        // Keep the native find lifetime and fallback for pages with no
        // representable source ranges. A native hit list cannot discover
        // phrases split across reversed runs, so scan every logical page.
        let native = mode == .literal
            ? try await ReadrPDFLiteralFind.selections(document: document, query: needle, isCurrent: isCurrent)
            : []
        let pages = ReadrPDFSearchPages(document: document, isCurrent: isCurrent)
        let hits = try await ReadrPDFPageScan().matches(count: document.pageCount, pages: pages,
            needle: needle, mode: mode, native: native)
        try Task.checkCancellation()
        guard pages.isValid else { throw CancellationError() }
        return hits
    }
}

@MainActor
private final class ReadrPDFSearchPages {
    let document: PDFDocument
    let isCurrent: @MainActor () -> Bool
    let count: Int

    init(document: PDFDocument, isCurrent: @escaping @MainActor () -> Bool) {
        self.document = document
        self.isCurrent = isCurrent
        count = document.pageCount
    }

    var isValid: Bool {
        isCurrent() && !document.isLocked && document.allowsCopying && document.pageCount == count
    }

    func content(_ index: Int) async throws -> ReadrPDFPageContent {
        try await ReadrPDFPageGeometry.content(in: document, at: index) { self.isValid }
    }
}

private extension ReadrPDFPageScan {
    typealias Hit = ReadrPDFNativeFind.Hit

    func matches(count: Int, pages: ReadrPDFSearchPages, needle: String, mode: ReadrPDFSearchMode,
                 native: [ReadrPDFLiteralSelection]) async throws -> [Hit] {
        let byPage = Dictionary(grouping: native, by: \.pageIndex)
        let hits = try await reduce(count: count, into: [Hit](), read: { try await pages.content($0) }) {
            hits, index, content in
            let text = content.text
            let strict = ReadrPDFSearchRanges.ranges(of: needle, in: text, normalized: mode != .literal,
                                                     sectionBreaks: content.sectionBreaks)
            let exact = Set(strict)
            let additional = mode == .hebrewSpacing
                ? ReadrPDFSearchRanges.ranges(of: needle, in: text, normalized: true,
                    recoverHebrewSpacing: true, sectionBreaks: content.sectionBreaks).filter { !exact.contains($0) } : []
            for range in strict + additional {
                try Task.checkCancellation()
                hits.append(Hit(pageIndex: index, range: range,
                    rawText: (text as NSString).substring(with: range),
                    snippet: ReadrPDFSearchRanges.snippet(in: text, range: range, sectionBreaks: content.sectionBreaks),
                    pageText: text, isPossiblePDFSpacingMatch: !exact.contains(range)))
            }
            // A native-only match has no proven occurrence in logical text.
            // Never use its (sometimes overlong) native offset as a model offset.
            if strict.isEmpty && content.sectionBreaks.isEmpty && !ReadrPDFPageText.needsOrdering(text) {
                for match in byPage[index] ?? [] {
                    let raw = match.string ?? needle
                    let snippet = (match.extendedString ?? raw).split(whereSeparator: \.isWhitespace)
                        .joined(separator: " ")
                    hits.append(Hit(pageIndex: index, range: nil, rawText: raw, snippet: snippet, pageText: text))
                }
            }
        }
        if mode != .hebrewSpacing { return hits }
        return hits.filter { !$0.isPossiblePDFSpacingMatch } + hits.filter { $0.isPossiblePDFSpacingMatch }
    }
}

/// One PDFKit find owns a document until its end notification. Notification
/// registrations identify only our lifetime; PDFKit supplies no query ID.
private struct ReadrPDFLiteralSelection: Sendable {
    let pageIndex: Int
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
                            let extended = (selection.copy() as? PDFSelection) ?? selection
                            if extended !== selection {
                                extended.extend(atStart: 24)
                                extended.extend(atEnd: 32)
                            }
                            value = ReadrPDFLiteralSelection(pageIndex: pageIndex,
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

/// PDFKit remains on the main actor. Only immutable text and UTF-16 section starts leave it for SQLite.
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
        let pages = ReadrPDFSearchPages(document: document) {
            connection.generation == generation && connection.documentIdentity == identity
                && connection.capabilities.canSearchText && connection.pdfView?.document === document
        }
        let snapshot = try await ReadrPDFPageScan().snapshot(count: document.pageCount, pages: pages)
        try Task.checkCancellation()
        guard pages.isValid else { throw CancellationError() }
        return snapshot
    }
}

private extension ReadrPDFPageScan {
    func snapshot(count: Int, pages: ReadrPDFSearchPages) async throws -> ReadrPDFSearchSnapshot {
        let result = try await reduce(count: count, into: (units: [TextUnit](), hashes: [String]()),
            read: { try await pages.content($0) }) { result, index, content in
            result.units.append(TextUnit(sourceUnitId: "pdf:page:\(index)", text: content.text,
                                         sectionBreaks: content.sectionBreaks))
            let breaks = content.sectionBreaks.map(String.init).joined(separator: ",")
            result.hashes.append("\(index):\(ReadrPDFSourceDigest.sha256(content.text)):\(breaks)")
        }
        let digest = ReadrPDFSourceDigest.sha256(result.hashes.joined(separator: "\n"))
        return ReadrPDFSearchSnapshot(units: result.units, digest: "readr-pdf-v2:" + digest)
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
            let rows = await ReadrPDFPageScan().rows(matches, fingerprint: fingerprint)
            guard revision == request, isCurrent(), !Task.isCancelled else { throw CancellationError() }
            results = rows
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

private extension ReadrPDFPageScan {
    func rows(_ matches: [ReadrPDFNativeFind.Hit], fingerprint: DocumentFingerprint) -> [SearchResult] {
        var digests: [Int: String] = [:]
        return matches.enumerated().compactMap { index, hit in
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
    }
}
#endif
