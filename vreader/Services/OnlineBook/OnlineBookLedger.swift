// Purpose: An online book's chapters, each with a place in the book that never changes.
//
// Key decisions:
// - The reader's notes, positions and links are offsets into the whole text. An online book's
//   whole text is never at hand, so every chapter owns a fixed stretch of offsets instead:
//   offset = place × span + offset in the chapter. Reading, or not reading, other chapters
//   cannot move it.
// - Places belong to chapter addresses, not to their order. They are handed out with gaps, so
//   chapters a site inserts later fit between old ones and nothing already noted moves.
// - A chapter that disappears keeps its place in reserve and gets it back if it returns.
//
// @coordinates-with: OnlineBookStore.swift, OnlineBookTXTService.swift

import Foundation

struct OnlineBookLedger: Codable, Equatable, Sendable {
    struct Chapter: Codable, Equatable, Sendable {
        /// The chapter's absolute address: its identity.
        let url: String
        var name: String
        let place: Int

        var startUTF16: Int { place * OnlineBookLedger.span }
    }

    /// The offsets a chapter owns, and so the most text it can have.
    static let span = 1 << 20
    static let gap = 1 << 10

    var chapters: [Chapter] = []
    /// Places of chapters the site no longer lists, by address.
    var reserved: [String: Int] = [:]
    var updatedAt: Date?

    /// Takes the site's list, in its order. Returns whether the chapters changed.
    @discardableResult
    mutating func merge(_ listed: [(url: String, name: String)]) -> Bool {
        let fetched = Self.withoutRepeats(listed)
        guard !fetched.isEmpty else { return false }
        let before = chapters

        var known = reserved
        for chapter in chapters { known[chapter.url] = chapter.place }
        if !fetched.contains(where: { known[$0.url] != nil }) {
            // The site moved: every address is new. A name that is one chapter's in both lists
            // still says which it is.
            let old = Dictionary(grouping: chapters, by: \.name).compactMapValues { $0.count == 1 ? $0[0].place : nil }
            let new = Dictionary(grouping: fetched, by: \.name)
            for (name, place) in old where new[name]?.count == 1 { known[new[name]![0].url] = place }
        }

        // Old places stay where they still follow the list's order; the longest such run wins.
        let kept = Self.longestIncreasing(fetched.map { known[$0.url] })
        var taken = Set(known.values)
        var result: [Chapter] = []
        var previous = 0
        var index = 0
        while index < fetched.count {
            if let place = kept[index] {
                result.append(Chapter(url: fetched[index].url, name: fetched[index].name, place: place))
                previous = place
                index += 1
                continue
            }
            var end = index
            while end < fetched.count, kept[end] == nil { end += 1 }
            let run = fetched[index..<end]
            let places = end < fetched.count
                ? Self.places(run.count, between: previous, and: kept[end]!, avoiding: taken)
                : Self.places(run.count, after: max(previous, taken.max() ?? 0))
            // More chapters squeezed between two old ones than there is room for: the rest wait.
            for (chapter, place) in zip(run, places) {
                result.append(Chapter(url: chapter.url, name: chapter.name, place: place))
                taken.insert(place)
                previous = place
            }
            index = end
        }

        chapters = result
        let current = Set(result.map(\.url))
        reserved = known.filter { !current.contains($0.key) }
        return chapters != before
    }

    /// The chapter at `offset`, or the one whose text it follows.
    func index(containing offset: Int) -> Int? {
        guard !chapters.isEmpty else { return nil }
        let place = max(0, offset) / Self.span
        return max(0, (chapters.firstIndex { $0.place > place } ?? chapters.count) - 1)
    }

    /// A position in a chapter, as the reader saves it; nil when the book has no such chapter.
    func locator(url: String, offset: Int, of book: OnlineBookIdentity) -> Locator? {
        guard let index = chapters.firstIndex(where: { $0.url == url }) else { return nil }
        let local = min(max(0, offset), Self.span - 1)
        return Locator.validated(
            bookFingerprint: book.fingerprint, href: OnlineChapterReference.href(url: url, offset: local),
            totalProgression: Double(index) / Double(chapters.count),
            charOffsetUTF16: chapters[index].startUTF16 + local)
    }

    /// The place of each chapter these positions were saved in.
    static func places(in locators: [Locator]) -> [String: Int] {
        var places: [String: Int] = [:]
        var owner: [Int: String] = [:]
        for locator in locators {
            guard let saved = OnlineChapterReference.parse(locator.href), let offset = locator.charOffsetUTF16 else { continue }
            let start = offset - saved.offset
            guard start > 0, start.isMultiple(of: span), saved.offset < span else { continue }
            let place = start / span
            // Two chapters cannot share a place, nor one have two: the first found stands.
            guard places[saved.url] == nil, owner[place] == nil else { continue }
            places[saved.url] = place
            owner[place] = saved.url
        }
        return places
    }

    // MARK: Pieces

    /// Many sites list the newest chapters again above the whole list: the later mention counts.
    private static func withoutRepeats(_ listed: [(url: String, name: String)]) -> [(url: String, name: String)] {
        var seen = Set<String>()
        return listed.reversed().filter { !$0.url.isEmpty && seen.insert($0.url).inserted }.reversed()
    }

    /// The values that stay, by position: a longest strictly increasing run of those present.
    static func longestIncreasing(_ values: [Int?]) -> [Int?] {
        var tails: [Int] = []
        var parent = [Int?](repeating: nil, count: values.count)
        for (index, value) in values.enumerated() {
            guard let value else { continue }
            var low = 0, high = tails.count
            while low < high {
                let middle = (low + high) / 2
                if values[tails[middle]]! < value { low = middle + 1 } else { high = middle }
            }
            parent[index] = low > 0 ? tails[low - 1] : nil
            if low == tails.count { tails.append(index) } else { tails[low] = index }
        }
        var kept = [Int?](repeating: nil, count: values.count)
        var next = tails.last
        while let index = next {
            kept[index] = values[index]
            next = parent[index]
        }
        return kept
    }

    private static func places(_ count: Int, after last: Int) -> [Int] {
        // Back on the grid of whole gaps, so a list built anew hands out the same places.
        let start = (last / gap + 1) * gap
        return (0..<count).map { start + $0 * gap }
    }

    private static func places(_ count: Int, between low: Int, and high: Int, avoiding taken: Set<Int>) -> [Int] {
        let free = (low + 1..<max(high, low + 1)).filter { !taken.contains($0) }
        guard count < free.count else { return Array(free.prefix(count)) }
        return (1...count).map { free[$0 * free.count / (count + 1)] }
    }
}

/// Where a position in an online book is: the chapter's address and the offset in its text.
enum OnlineChapterReference {
    private static let prefix = "onlinechapter:"

    static func href(url: String, offset: Int) -> String { prefix + String(max(0, offset)) + ":" + url }

    static func parse(_ href: String?) -> (url: String, offset: Int)? {
        guard let href, href.hasPrefix(prefix) else { return nil }
        let rest = href.dropFirst(prefix.count)
        guard let colon = rest.firstIndex(of: ":"), let offset = Int(rest[..<colon]) else { return nil }
        return (String(rest[rest.index(after: colon)...]), offset)
    }

    /// `locator`, which starts `offset` into the chapter at `url`, naming both.
    static func naming(url: String, offset: Int, in locator: Locator) -> Locator {
        Locator(bookFingerprint: locator.bookFingerprint, href: href(url: url, offset: offset),
                progression: locator.progression, totalProgression: locator.totalProgression,
                cfi: locator.cfi, page: locator.page, charOffsetUTF16: locator.charOffsetUTF16,
                charRangeStartUTF16: locator.charRangeStartUTF16, charRangeEndUTF16: locator.charRangeEndUTF16,
                textQuote: locator.textQuote, textContextBefore: locator.textContextBefore,
                textContextAfter: locator.textContextAfter)
    }
}
