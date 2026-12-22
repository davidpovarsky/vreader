// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Services/Online/SearchAggregator.swift
// (asking every enabled source at once with a cap and a time limit each, merging what they find
// by work, its three-tier order, pause and resume over the sources not yet answered) and
// Modules/Services/Works/WorkMatchKey.swift (how titles and authors are compared).
// Host: the search asks page 1 of each source only, results are published as each source answers,
// and there is no automatic pause; Stop is the host's (the query changed, or the user stopped).

import Foundation

/// A book one source found.
struct SourceSearchOrigin: Sendable, Equatable {
    let source: BookSourceSnapshot
    /// Absolute: what the book's page is opened with.
    let bookURL: String
    let result: BookSearchResult

    static func == (a: Self, b: Self) -> Bool {
        a.source.sourceURL == b.source.sourceURL && a.bookURL == b.bookURL && a.result == b.result
    }
}

/// One work: what the sources found under one title and compatible authors.
struct SourceSearchRow: Identifiable, Sendable, Equatable {
    let id: String
    let name: String
    let author: String
    var origins: [SourceSearchOrigin]
    fileprivate let titleKey: String
    fileprivate let authorKey: String
    fileprivate let order: Int

    /// The cover the first source that has one gives.
    var coverURL: URL? {
        origins.lazy.compactMap { origin in
            origin.result.coverUrl.flatMap { $0.isEmpty ? nil : origin.source.address($0) }
        }.first
    }
}

/// Upstream WorkMatchKey: titles and authors as they are compared, never as they are shown.
enum SourceSearchMatchKey {
    /// Compatibility forms, lower case, Traditional as Simplified, katakana as hiragana, without
    /// spaces, punctuation and symbols. Digits stay: a sequel is another work.
    static func fold(_ raw: String) -> String {
        let compatible = raw.precomposedStringWithCompatibilityMapping.lowercased()
        let folded = compatible.applyingTransform(
            StringTransform("Traditional-Simplified; Katakana-Hiragana"), reverse: false) ?? compatible
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: folded.unicodeScalars.filter { !isDropped($0) })
        return String(scalars)
    }

    /// Equal, or one contains the other and has at least two characters.
    static func compatible(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        if a.count >= 2, b.contains(a) { return true }
        if b.count >= 2, a.contains(b) { return true }
        return false
    }

    private static func isDropped(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .spaceSeparator, .lineSeparator, .paragraphSeparator, .control, .format,
             .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation,
             .initialPunctuation, .finalPunctuation, .otherPunctuation,
             .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol:
            return true
        default:
            return false
        }
    }
}

/// What the sources found for one query, merged as upstream's search merges it.
struct SourceSearchResults: Sendable, Equatable {
    private(set) var rows: [SourceSearchRow] = []
    private let queryKey: String
    private var added = 0

    init(query: String) {
        queryKey = SourceSearchMatchKey.fold(query)
    }

    /// Adds one source's answer. Returns how many books were new.
    @discardableResult
    mutating func merge(_ found: [BookSearchResult], from source: BookSourceSnapshot) -> Int {
        var merged = 0
        for result in found {
            let name = (result.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let author = (result.author ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, let raw = result.bookUrl, let url = source.address(raw), url.isWebAddress else { continue }
            let title = SourceSearchMatchKey.fold(name), writer = SourceSearchMatchKey.fold(author)
            // A source that answers with books unrelated to the words is not listened to for them.
            guard !queryKey.isEmpty, !title.isEmpty,
                  title.contains(queryKey) || writer.contains(queryKey) || queryKey.contains(title) else { continue }
            let origin = SourceSearchOrigin(source: source, bookURL: url.absoluteString, result: result)
            // The same book from the same source, as when a site lists it twice, is not news.
            guard !rows.contains(where: { $0.origins.contains { $0.source.sourceURL == source.sourceURL && $0.bookURL == origin.bookURL } })
            else { continue }
            // One work: the same title, and both name compatible authors. A book without an
            // author is a row of its own.
            if let index = rows.firstIndex(where: {
                $0.titleKey == title && !writer.isEmpty && !$0.authorKey.isEmpty
                    && SourceSearchMatchKey.compatible(writer, $0.authorKey)
            }) {
                rows[index].origins.append(origin)
            } else {
                rows.append(SourceSearchRow(
                    id: source.sourceURL + "\n" + origin.bookURL, name: name, author: author, origins: [origin],
                    titleKey: title, authorKey: writer, order: added))
                added += 1
            }
            merged += 1
        }
        if merged > 0 { sort() }
        return merged
    }

    /// The exact title first, then one that starts with the words, then one that has them; a
    /// shorter title before a longer, a work more sources have before one fewer have.
    private mutating func sort() {
        func score(_ row: SourceSearchRow) -> Int {
            if row.titleKey == queryKey { return 3 }
            if row.titleKey.hasPrefix(queryKey) { return 2 }
            if row.titleKey.contains(queryKey) || queryKey.contains(row.titleKey) { return 1 }
            return 0
        }
        rows = rows.map { (score: score($0), length: $0.name.count, row: $0) }
            .sorted { a, b in
                if a.score != b.score { return a.score > b.score }
                if a.length != b.length { return a.length < b.length }
                if a.row.origins.count != b.row.origins.count { return a.row.origins.count > b.row.origins.count }
                return a.row.order < b.row.order
            }
            .map(\.row)
    }
}

/// Asks the enabled sources for one query, a few at a time, each for a limited time. One that
/// fails or is slow holds up none of the others.
@MainActor
@Observable
final class BookSourceSearchRun {
    typealias Search = @Sendable (BookSourceSnapshot, String) async throws -> [BookSearchResult]

    enum Outcome: Sendable, Equatable {
        case found([BookSearchResult])
        case failed(String)
        case timedOut
    }

    private(set) var results = SourceSearchResults(query: "")
    private(set) var total = 0
    private(set) var completed = 0
    private(set) var failed = 0
    private(set) var timedOut = 0
    /// The sources that failed or ran out of time, with why.
    private(set) var problems: [(name: String, reason: String)] = []
    private(set) var isPaused = false

    var isInProgress: Bool { !pending.isEmpty || !running.isEmpty }

    @ObservationIgnored private var query = ""
    @ObservationIgnored private var pending: [BookSourceSnapshot] = []
    @ObservationIgnored private var running: [String: (source: BookSourceSnapshot, task: Task<Void, Never>)] = [:]
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let concurrency: Int
    @ObservationIgnored private let timeout: Duration
    @ObservationIgnored private let search: Search

    /// Upstream's default is the user's own choice, at most 30; 8 keeps a phone's radio and the
    /// sites at ease. 30 seconds a source, as upstream and Legado give a search.
    init(concurrency: Int = 8, timeout: Duration = .seconds(30),
         search: @escaping Search = { try await BookSourcePipeline.live().search(source: $0, keyword: $1) }) {
        self.concurrency = min(30, max(1, concurrency))
        self.timeout = timeout
        self.search = search
    }

    func start(_ query: String, sources: [BookSourceSnapshot]) {
        stop()
        var seen = Set<String>()
        self.query = query
        results = SourceSearchResults(query: query)
        pending = sources.filter { $0.ruleSearch != nil && !($0.searchURL ?? "").isEmpty && seen.insert($0.sourceURL).inserted }
        total = pending.count
        completed = 0
        failed = 0
        timedOut = 0
        problems = []
        fill()
    }

    /// The sources being asked are asked again on resume; what they found stays.
    func pause() {
        guard isInProgress, !isPaused else { return }
        isPaused = true
        generation += 1
        let interrupted = running.values.map(\.source)
        running.values.forEach { $0.task.cancel() }
        running = [:]
        pending = interrupted + pending
    }

    func resume() {
        guard isPaused else { return }
        isPaused = false
        fill()
    }

    /// Asks no more; what was found stays.
    func stop() {
        generation += 1
        running.values.forEach { $0.task.cancel() }
        running = [:]
        pending = []
        isPaused = false
    }

    func clear() {
        stop()
        results = SourceSearchResults(query: "")
        total = 0
        completed = 0
        failed = 0
        timedOut = 0
        problems = []
    }

    private func fill() {
        while !isPaused, running.count < concurrency, !pending.isEmpty {
            let source = pending.removeFirst()
            let ask = generation
            let (query, search, timeout) = (query, search, timeout)
            running[source.sourceURL] = (source, Task { [weak self] in
                let outcome = await Self.ask(source, for: query, search: search, timeout: timeout)
                guard let outcome else { return }
                self?.answer(outcome, from: source, generation: ask)
            })
        }
    }

    private func answer(_ outcome: Outcome, from source: BookSourceSnapshot, generation ask: Int) {
        guard ask == generation, running[source.sourceURL] != nil else { return }
        running[source.sourceURL] = nil
        completed += 1
        switch outcome {
        case .found(let books):
            results.merge(books, from: source)
        case .failed(let reason):
            failed += 1
            problems.append((source.sourceName, reason))
        case .timedOut:
            timedOut += 1
            problems.append((source.sourceName, sourcesText("The source took too long to answer.")))
        }
        fill()
    }

    /// Nil when the asking was cancelled: the source is not answered yet.
    nonisolated static func ask(
        _ source: BookSourceSnapshot, for query: String, search: @escaping Search, timeout: Duration
    ) async -> Outcome? {
        await withTaskGroup(of: Outcome?.self) { group in
            group.addTask {
                do {
                    return .found(try await search(source, query))
                } catch {
                    if Task.isCancelled || error is CancellationError { return nil }
                    return .failed(BookSourceErrorText.text(for: error))
                }
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return Task.isCancelled ? nil : .timedOut
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return Task.isCancelled ? nil : first
        }
    }
}
