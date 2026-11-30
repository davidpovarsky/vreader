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
                viewModel.retriggerIfNeeded()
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

    private static func unavailableReason(_ connection: ReadrPDFViewConnection?) -> String? {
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
