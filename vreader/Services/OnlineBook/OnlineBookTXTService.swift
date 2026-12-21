// Purpose: Gives the TXT reader an online book as it gives it a text file: an index of chapters
// and a loader that fetches each one when it is wanted.
//
// Key decisions:
// - The reader's chapter mode already loads one chapter at a time and the next and previous ones
//   ahead. Only where the text comes from differs.
// - A chapter's stretch of offsets is its whole span until its text is known (OnlineBookLedger).
// - There is no whole text: opening one is refused with the reason the chapters failed.
//
// @coordinates-with: OnlineBookStore.swift, TXTServiceProtocol.swift, TXTReaderViewModel.swift,
//   ReaderFormatHosts.swift, ReaderTOCBuilder.swift

import Foundation

actor OnlineBookTXTService: TXTServiceProtocol {
    private let book: OnlineBookIdentity
    private let store: OnlineBookStore
    private let source: OnlineBookStore.SourceLookup
    private var failure: OnlineBookError?
    private(set) var isOpen = false

    init(book: OnlineBookIdentity, store: OnlineBookStore = .shared, source: @escaping OnlineBookStore.SourceLookup) {
        self.book = book
        self.store = store
        self.source = source
    }

    func openChapterBased(url: URL) async throws -> TXTChapterOpenResult {
        guard !isOpen else { throw TXTServiceError.alreadyOpen }
        failure = nil
        let ledger: OnlineBookLedger
        do {
            ledger = try await store.contents(of: book, source: source)
        } catch {
            throw noted(error)
        }
        isOpen = true
        let chapters = ledger.chapters
        let loader = TXTChapterContentLoader { [weak self, book, store, source] wanted in
            guard chapters.indices.contains(wanted.index) else { throw OnlineBookError.chapterMissing }
            do {
                return try await store.text(of: chapters[wanted.index], in: book, source: source)
            } catch {
                throw await self?.noted(error) ?? error
            }
        }
        return TXTChapterOpenResult(
            chapterIndex: Self.index(of: ledger), contentLoader: loader, fileByteCount: 0,
            detectedEncoding: "UTF-8", onDemandChapterURLs: chapters.map(\.url)
        )
    }

    /// The reader falls back to the whole text when chapters fail. Here that is the end of it.
    func open(url: URL) async throws -> TXTFileMetadata {
        throw failure ?? .noChapters
    }

    func close() async { isOpen = false }

    private func noted(_ error: Error) -> Error {
        if error is CancellationError || Task.isCancelled { return CancellationError() }
        let known = (error as? OnlineBookError) ?? .failed(BookSourceErrorText.text(for: error))
        failure = known
        return known
    }

    static func index(of ledger: OnlineBookLedger) -> TXTChapterIndex {
        let chapters = ledger.chapters.enumerated().map { index, chapter in
            TXTChapter(index: index, title: chapter.name, startByte: 0, endByte: 0,
                       globalStartUTF16: chapter.startUTF16, textLengthUTF16: OnlineBookLedger.span,
                       isInsertedPreface: false, isGeneratedTitle: false)
        }
        return TXTChapterIndex(chapters: chapters, totalBytes: 0, detectedEncoding: "UTF-8",
                               totalTextLengthUTF16: (ledger.chapters.last?.startUTF16 ?? 0) + OnlineBookLedger.span)
    }

    static func tableOfContents(_ ledger: OnlineBookLedger, fingerprint: DocumentFingerprint) -> [TOCEntry] {
        ledger.chapters.enumerated().compactMap { index, chapter in
            Locator.validated(bookFingerprint: fingerprint, charOffsetUTF16: chapter.startUTF16)
                .map { TOCEntry(title: chapter.name, level: 0, locator: $0, sequenceIndex: index) }
        }
    }
}
