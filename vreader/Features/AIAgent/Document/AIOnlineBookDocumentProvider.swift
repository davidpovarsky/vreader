// Purpose: An online book for the assistant: the chapter on screen and the chapters stored on
// this device, each at its own place in the book. An online book has no text of the whole.
//
// Chapters after the one being read are left out unless the reader allowed reading ahead, so
// no tool can see them; the reading boundary still applies to what remains.
//
// @coordinates-with: OnlineBookText.swift, AITextDocumentRegistration.swift,
//   AIDocumentProviderRegistry.swift

import Foundation

@MainActor
final class AIOnlineBookDocumentProvider: AIDocumentProvider {
    typealias Current = @MainActor () -> (chapter: OnlineBookChapterText, localOffsetUTF16: Int)?

    let bookFingerprint: DocumentFingerprint
    private let current: Current
    private let stored: @Sendable () async -> [OnlineBookChapterText]
    private let readsAhead: @MainActor () -> Bool
    private(set) var deliveryRevision: UInt64 = 0
    /// The reader's place as it last reported it. Any move withdraws reads begun before it.
    private(set) var deliveryLocator: Locator?

    init(fingerprint: DocumentFingerprint, current: @escaping Current,
         stored: @escaping @Sendable () async -> [OnlineBookChapterText],
         readsAhead: @escaping @MainActor () -> Bool = {
             AIAgentPreferencesStore.current()?.readAheadMode == .wholeBookAllowed
         }) {
        bookFingerprint = fingerprint
        self.current = current
        self.stored = stored
        self.readsAhead = readsAhead
    }

    /// The chapter on screen from the reading place, for listening.
    var chapterOnScreen: OnlineNarrationChapters.Chapter? {
        current().map {
            .init(text: $0.chapter.text, title: $0.chapter.title, url: $0.chapter.url,
                  startUTF16: $0.chapter.startUTF16, localOffsetUTF16: $0.localOffsetUTF16)
        }
    }

    func updateCurrentLocator(_ locator: Locator) {
        guard locator != deliveryLocator else { return }
        deliveryLocator = locator
        deliveryRevision &+= 1
    }

    func chunks() async throws -> [AIDocumentChunk] {
        try Task.checkCancellation()
        guard let now = current() else { return [] }
        let saved = await stored()
        try Task.checkCancellation()
        guard let still = current(), still.chapter == now.chapter else { throw AIDocumentProviderError.invalidCurrentLocation }
        let ahead = readsAhead()
        var byStart = Dictionary(saved.map { ($0.startUTF16, $0) }, uniquingKeysWith: { first, _ in first })
        byStart[now.chapter.startUTF16] = now.chapter
        return byStart.values
            .filter { ahead || $0.startUTF16 <= now.chapter.startUTF16 }
            .sorted { $0.startUTF16 < $1.startUTF16 }
            .compactMap(chunk)
    }

    func snapshot() async throws -> AIDocumentSnapshot {
        try Task.checkCancellation()
        guard let now = current(), let section = chunk(now.chapter) else { throw AIDocumentProviderError.documentUnavailable }
        let local = min(max(0, now.localOffsetUTF16), (now.chapter.text as NSString).length)
        let start = now.chapter.startUTF16
        guard let place = Locator.validated(bookFingerprint: bookFingerprint, charOffsetUTF16: start + local) else {
            throw AIDocumentProviderError.invalidCurrentLocation
        }
        return AIDocumentSnapshot(
            bookFingerprint: bookFingerprint, format: bookFingerprint.format, currentLocator: place,
            currentSourceUnitID: section.sourceUnitID, currentSectionChunks: [section], visibleChunks: [section],
            currentChapterLabel: now.chapter.title,
            currentChapterBounds: ChapterBounds(startUTF16: start, endUTF16: start + (now.chapter.text as NSString).length),
            tocSummary: [],
            readSoFarBoundary: AIReadSoFarBoundary(
                locator: place, sourceUnitID: section.sourceUnitID, sourceUnitIndex: start,
                localOffsetUTF16: local, globalOffsetUTF16: start + local),
            exactMappingAvailable: true)
    }

    /// Only stored chapters are known: the rest of the book stays on the site.
    func wholeBookManifest() async throws -> AIWholeBookSourceManifest {
        let chunks = try await chunks()
        return AIWholeBookSourceManifest(
            fingerprintKey: bookFingerprint.canonicalKey, enumerationCompleteness: .boundedUnknownRemainder,
            units: chunks.map { .init(sourceUnitID: $0.sourceUnitID, sourceUnitIndex: $0.sourceUnitIndex,
                                     availability: .available, chunk: $0) })
    }

    /// One chapter, at its place among the book's offsets. Its start orders it.
    private func chunk(_ chapter: OnlineBookChapterText) -> AIDocumentChunk? {
        guard !chapter.text.isEmpty,
              let locator = Locator.validated(bookFingerprint: bookFingerprint, charOffsetUTF16: chapter.startUTF16)
        else { return nil }
        let unit = "online:chapter:\(chapter.startUTF16)"
        let length = (chapter.text as NSString).length
        return AIDocumentChunk(
            id: AIDocumentChunkFactory.stableID(fingerprint: bookFingerprint, sourceUnitID: unit, localStartUTF16: 0),
            bookFingerprintKey: bookFingerprint.canonicalKey, sourceUnitID: unit, sourceUnitIndex: chapter.startUTF16,
            text: chapter.text, locator: locator, sourceLabel: chapter.title, chapterTitle: chapter.title,
            pageIndex: nil, href: nil, localStartUTF16: 0, localEndUTF16: length,
            globalStartUTF16: chapter.startUTF16, globalEndUTF16: chapter.startUTF16 + length, isOCRDerived: false)
    }
}
