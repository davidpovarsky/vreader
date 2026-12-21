// Purpose: The files of online books: each one's ledger and the chapters read so far.
//
// Key decisions:
// - One folder a book under Application Support, named by its fingerprint and left out of
//   device backups: everything in it can be fetched again. Deleting the book deletes the folder.
// - Chapters go through the existing ChapterCache, one per book, so a book cannot push another's
//   chapters out.
// - A chapter asked for twice at once is fetched once. Text is stored as it is shown, so an
//   offset into it means the same thing offline.
//
// @coordinates-with: OnlineBookLedger.swift, OnlineBookTXTService.swift, ChapterCache.swift,
//   BookSourcePipeline.swift, PersistenceActor+Library.swift

import Foundation
import SwiftData

enum OnlineBookError: LocalizedError, Equatable {
    case sourceMissing
    case noChapters
    case chapterMissing
    case noWholeText
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .sourceMissing: sourcesText("The book’s source is no longer in the app. Chapters already read are still here.")
        case .noChapters: sourcesText("The site lists no chapters for this book.")
        case .chapterMissing: sourcesText("The site no longer has this chapter.")
        case .noWholeText: sourcesText("This book is read from its site chapter by chapter.")
        case .failed(let detail): detail
        }
    }
}

actor OnlineBookStore {
    static let shared = OnlineBookStore()

    typealias SourceLookup = @Sendable (String) async -> BookSourceSnapshot?

    private let root: URL
    private let makePipeline: @Sendable () -> BookSourcePipeline
    private var caches: [OnlineBookIdentity: ChapterCache] = [:]
    private var fetches: [OnlineBookIdentity: [String: Task<String, Error>]] = [:]
    private static let maximumBytesPerBook: Int64 = 200 * 1024 * 1024

    init(root: URL = OnlineBookStore.defaultRoot,
         makePipeline: @escaping @Sendable () -> BookSourcePipeline = { .live() }) {
        self.root = root
        self.makePipeline = makePipeline
    }

    // MARK: Contents

    func ledger(_ book: OnlineBookIdentity) -> OnlineBookLedger? {
        guard let data = try? Data(contentsOf: ledgerURL(book)) else { return nil }
        return try? JSONDecoder().decode(OnlineBookLedger.self, from: data)
    }

    /// Takes a list a page of the app has just fetched, and returns the book's own.
    @discardableResult
    func record(_ chapters: [ChapterInfo], of book: OnlineBookIdentity, source: BookSourceSnapshot) throws -> OnlineBookLedger {
        var ledger = ledger(book) ?? OnlineBookLedger()
        ledger.merge(chapters.compactMap { chapter in
            source.address(chapter.url).map { ($0.absoluteString, chapter.name) }
        })
        ledger.updatedAt = Date()
        try write(ledger, for: book)
        return ledger
    }

    /// The stored contents, or the site's when there are none yet: a book from a backup has only
    /// its identity.
    func contents(of book: OnlineBookIdentity, source lookup: SourceLookup) async throws -> OnlineBookLedger {
        if let ledger = ledger(book), !ledger.chapters.isEmpty { return ledger }
        return try await refresh(book, source: lookup)
    }

    /// Asks the site for its list.
    @discardableResult
    func refresh(_ book: OnlineBookIdentity, source lookup: SourceLookup) async throws -> OnlineBookLedger {
        guard let source = await lookup(book.source) else { throw OnlineBookError.sourceMissing }
        let pipeline = makePipeline()
        var contentsURL = book.book
        do {
            let detail = try await pipeline.bookInfo(source: source, bookUrl: book.book)
            if let address = detail.tocUrl, !address.isEmpty { contentsURL = address }
        } catch PipelineError.missingBookInfoRule {
            // The source describes no detail page: the book's own page is its contents.
        }
        let chapters = try await pipeline.chapters(source: source, tocUrl: contentsURL)
        let ledger = try record(chapters, of: book, source: source)
        guard !ledger.chapters.isEmpty else { throw OnlineBookError.noChapters }
        return ledger
    }

    /// Before a book's contents are first listed on this device, as after a restore: its notes and
    /// place say which offsets their chapters had, and those chapters get them back.
    func restorePlaces(of book: OnlineBookIdentity, from container: ModelContainer) throws {
        guard ledger(book) == nil else { return }
        let places = Self.places(of: book, in: container)
        guard !places.isEmpty else { return }
        var ledger = OnlineBookLedger()
        ledger.reserved = places
        try write(ledger, for: book)
    }

    private static func places(of book: OnlineBookIdentity, in container: ModelContainer) -> [String: Int] {
        let key = book.fingerprint.canonicalKey
        let context = ModelContext(container)
        let descriptor = FetchDescriptor<Book>(predicate: #Predicate { $0.fingerprintKey == key })
        guard let record = try? context.fetch(descriptor).first else { return [:] }
        let locators = record.highlights.map(\.locator) + record.annotations.map(\.locator)
            + record.bookmarks.map(\.locator) + [record.readingPosition?.locator].compactMap { $0 }
        return OnlineBookLedger.places(in: locators)
    }

    // MARK: Chapters

    /// A chapter's text, stored or fetched. Never longer than the offsets the chapter owns.
    func text(of chapter: OnlineBookLedger.Chapter, in book: OnlineBookIdentity,
              source lookup: @escaping SourceLookup) async throws -> String {
        if let stored = await storedText(of: chapter, in: book) { return stored }
        if let running = fetches[book]?[chapter.url] { return try await running.value }
        let pipeline = makePipeline()
        let cache = cache(for: book)
        // Not a child of whoever asked first: closing one page must not fail another's request.
        let fetch = Task { () throws -> String in
            guard let source = await lookup(book.source) else { throw OnlineBookError.sourceMissing }
            let raw = try await pipeline.chapterContent(source: source, chapterUrl: chapter.url)
            guard let document = BookSourceChapterFile.document(title: chapter.name, text: raw) else {
                throw PipelineError.emptyContent
            }
            let text = Self.bounded(document)
            // The book may have been deleted meanwhile, with its files.
            if self.ledger(book) != nil {
                await cache.set(sourceURL: book.source, chapterURL: chapter.url, content: text)
            }
            return text
        }
        fetches[book, default: [:]][chapter.url] = fetch
        defer { fetches[book]?[chapter.url] = nil }
        return try await fetch.value
    }

    func storedText(of chapter: OnlineBookLedger.Chapter, in book: OnlineBookIdentity) async -> String? {
        await cache(for: book).get(sourceURL: book.source, chapterURL: chapter.url)
    }

    /// Which of these chapter addresses are at hand without the network.
    func storedURLs(of book: OnlineBookIdentity, among urls: [String]) async -> Set<String> {
        guard FileManager.default.fileExists(atPath: folder(book).path) else { return [] }
        let cache = cache(for: book)
        var found = Set<String>()
        for url in urls where await cache.contains(sourceURL: book.source, chapterURL: url) { found.insert(url) }
        return found
    }

    /// The chapters at hand without the network, in order.
    func storedChapters(of book: OnlineBookIdentity) async -> [(chapter: OnlineBookLedger.Chapter, text: String)] {
        guard let ledger = ledger(book) else { return [] }
        var found: [(chapter: OnlineBookLedger.Chapter, text: String)] = []
        for chapter in ledger.chapters {
            if Task.isCancelled { break }
            if let text = await storedText(of: chapter, in: book) { found.append((chapter, text)) }
        }
        return found
    }

    private static func bounded(_ text: String) -> String {
        guard text.utf16.count >= OnlineBookLedger.span else { return text }
        let units = text as NSString
        let end = units.rangeOfComposedCharacterSequence(at: OnlineBookLedger.span - 1).location
        return units.substring(to: end)
    }

    // MARK: Files

    static var defaultRoot: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OnlineBooks", isDirectory: true)
    }

    nonisolated static func folder(fingerprintKey: String, in root: URL = defaultRoot) -> URL {
        root.appendingPathComponent(fingerprintKey.replacingOccurrences(of: ":", with: "_"), isDirectory: true)
    }

    /// For the library's own deletion. An ordinary book has no such folder.
    nonisolated static func removeFiles(fingerprintKey: String) {
        try? FileManager.default.removeItem(at: folder(fingerprintKey: fingerprintKey))
    }

    private func folder(_ book: OnlineBookIdentity) -> URL {
        Self.folder(fingerprintKey: book.fingerprint.canonicalKey, in: root)
    }

    private func ledgerURL(_ book: OnlineBookIdentity) -> URL {
        folder(book).appendingPathComponent("contents.json")
    }

    private func cache(for book: OnlineBookIdentity) -> ChapterCache {
        // Its index is of what was on disk; a deleted book's folder starts it over.
        if let known = caches[book], FileManager.default.fileExists(atPath: folder(book).path) { return known }
        let cache = ChapterCache(directory: folder(book).appendingPathComponent("chapters", isDirectory: true),
                                 maxSizeBytes: Self.maximumBytesPerBook)
        caches[book] = cache
        return cache
    }

    private func write(_ ledger: OnlineBookLedger, for book: OnlineBookIdentity) throws {
        var folder = folder(book)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        try JSONEncoder().encode(ledger).write(to: ledgerURL(book), options: .atomic)
    }

    // MARK: Sources

    /// Finds a source among the app's own, on or off: a book in the library stays readable.
    nonisolated static func sources(in container: ModelContainer) -> SourceLookup {
        { address in
            let context = ModelContext(container)
            var descriptor = FetchDescriptor<BookSource>(predicate: #Predicate { $0.sourceURL == address })
            descriptor.fetchLimit = 1
            return (try? context.fetch(descriptor))?.first.map(BookSourceSnapshot.init(from:))
        }
    }
}
