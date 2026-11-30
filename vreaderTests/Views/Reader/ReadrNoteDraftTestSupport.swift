#if canImport(UIKit)
import Foundation
@testable import vreader

enum ReadrNoteTestError: Error { case injected }

actor ReadrNoteAnnotationProbe: AnnotationPersisting {
    let base: any AnnotationPersisting
    private(set) var addCount = 0
    private(set) var updateIDs: [UUID] = []
    private(set) var isHeld = false
    private var holdNext = false
    private var held: CheckedContinuation<Void, Never>?
    private var failAdd = false
    private var failUpdate = false

    init(base: any AnnotationPersisting) { self.base = base }
    func setAddFailure(_ value: Bool) { failAdd = value }
    func setUpdateFailure(_ value: Bool) { failUpdate = value }
    func holdNextAdd() { holdNext = true }
    func release() {
        holdNext = false
        let pending = held
        held = nil
        isHeld = false
        pending?.resume()
    }
    func addAnnotation(locator: Locator, content: String, toBookWithKey key: String) async throws -> AnnotationRecord {
        addCount += 1
        if holdNext {
            holdNext = false
            await withCheckedContinuation { held = $0; isHeld = true }
        }
        if failAdd { throw ReadrNoteTestError.injected }
        return try await base.addAnnotation(locator: locator, content: content, toBookWithKey: key)
    }
    func updateAnnotation(annotationId: UUID, content: String) async throws {
        updateIDs.append(annotationId)
        if failUpdate { throw ReadrNoteTestError.injected }
        try await base.updateAnnotation(annotationId: annotationId, content: content)
    }
    func removeAnnotation(annotationId: UUID) async throws { try await base.removeAnnotation(annotationId: annotationId) }
    func fetchAnnotations(forBookWithKey key: String) async throws -> [AnnotationRecord] {
        try await base.fetchAnnotations(forBookWithKey: key)
    }
}

actor ReadrNoteHighlightProbe: HighlightPersisting {
    let base: any HighlightPersisting
    private(set) var addCount = 0
    private(set) var updateIDs: [UUID] = []
    private(set) var isHeld = false
    private var holdAdd = false
    private var holdUpdate = false
    private var held: CheckedContinuation<Void, Never>?
    private var failAdd = false
    private var failUpdate = false

    init(base: any HighlightPersisting) { self.base = base }
    func holdNextAdd() { holdAdd = true }
    func holdNextUpdate() { holdUpdate = true }
    func release() {
        holdAdd = false
        holdUpdate = false
        let pending = held
        held = nil
        isHeld = false
        pending?.resume()
    }
    private func suspend() async {
        await withCheckedContinuation { held = $0; isHeld = true }
    }
    func setAddFailure(_ value: Bool) { failAdd = value }
    func setUpdateFailure(_ value: Bool) { failUpdate = value }
    func addHighlight(locator: Locator, selectedText: String, color: String, note: String?,
                      toBookWithKey key: String) async throws -> HighlightRecord {
        try await addHighlight(locator: locator, anchor: nil, selectedText: selectedText,
            color: color, note: note, toBookWithKey: key)
    }
    func addHighlight(locator: Locator, anchor: AnnotationAnchor?, selectedText: String,
                      color: String, note: String?, toBookWithKey key: String) async throws -> HighlightRecord {
        addCount += 1
        if holdAdd { holdAdd = false; await suspend() }
        if failAdd { throw ReadrNoteTestError.injected }
        return try await base.addHighlight(locator: locator, anchor: anchor, selectedText: selectedText,
            color: color, note: note, toBookWithKey: key)
    }
    func updateHighlightNote(highlightId: UUID, note: String?) async throws {
        updateIDs.append(highlightId)
        if holdUpdate { holdUpdate = false; await suspend() }
        if failUpdate { throw ReadrNoteTestError.injected }
        try await base.updateHighlightNote(highlightId: highlightId, note: note)
    }
    func updateHighlightColor(highlightId: UUID, color: String) async throws {
        try await base.updateHighlightColor(highlightId: highlightId, color: color)
    }
    func removeHighlight(highlightId: UUID) async throws { try await base.removeHighlight(highlightId: highlightId) }
    func fetchHighlights(forBookWithKey key: String) async throws -> [HighlightRecord] {
        try await base.fetchHighlights(forBookWithKey: key)
    }
}

@MainActor
final class ReadrNoteRendererProbe: HighlightRenderer {
    var applied: [HighlightRecord] = []
    var metadataRefreshes = 0
    func apply(record: HighlightRecord) { applied.append(record) }
    func remove(id: UUID) {}
    func restore(records: [HighlightRecord], forHref: String?, using: ((String) -> Void)?) {}
    func refreshNoteMetadata(records: [HighlightRecord]) { metadataRefreshes += 1 }
}

@MainActor
struct ReadrNoteHarness {
    let fingerprint: DocumentFingerprint
    let readerToken = UUID()
    let annotations = ReadrNoteAnnotationProbe(base: MockAnnotationStore())
    let highlights = ReadrNoteHighlightProbe(base: MockHighlightStore())
    let renderer = ReadrNoteRendererProbe()
    let coordinator: HighlightCoordinator
    var key: String { fingerprint.canonicalKey }

    init(format: BookFormat = .txt) {
        fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "e", count: 64),
                                          fileByteCount: 500, format: format)
        coordinator = HighlightCoordinator(renderer: renderer, persistence: highlights,
                                             bookFingerprintKey: fingerprint.canonicalKey)
    }

    func session(offset: Int = 10, draft: String = "  retained draft  ") -> ReadrNoteDraftSession {
        let result = ReadrNoteDraftSession(locator: Locator.validated(bookFingerprint: fingerprint,
            charRangeStartUTF16: offset, charRangeEndUTF16: offset + 5)!, selectedText: "  exact quote  ",
            readerToken: readerToken, annotationPersistence: annotations, highlightCoordinator: coordinator)
        result.draft = draft
        return result
    }
}
#endif
