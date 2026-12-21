// Purpose: Section text and quotation places from the open Kindle book, by the same off-screen
// section documents and CFIs that foliate-js uses for its own search.
//
// @coordinates-with: AIFoliateBookReading.swift, AILegacyDocumentProvider.swift, foliate-host.js

#if canImport(UIKit)
import Foundation
import WebKit

extension FoliateSpikeView.Coordinator: AIFoliateBookReading {
    enum BookReadingError: Error { case notReady, invalidResponse }

    func sectionTexts(_ indexes: [Int]) async throws -> [AIFoliateSectionText] {
        let rows = try await call(FoliateBookReadingJS.sections, ["indexes": indexes])
        return try rows.map { row in
            guard let index = row["index"] as? Int, let cfi = row["cfi"] as? String,
                  let text = row["text"] as? String else { throw BookReadingError.invalidResponse }
            return AIFoliateSectionText(index: index, cfi: cfi, text: text)
        }
    }

    func matches(_ query: String, exact: Bool, lastSection: Int?, limit: Int) async throws -> [AIFoliateMatch] {
        let rows = try await call(FoliateBookReadingJS.matches, [
            "query": query, "exact": exact, "last": lastSection ?? -1, "limit": limit,
        ])
        return try rows.map { row in
            guard let index = row["index"] as? Int, let cfi = row["cfi"] as? String, !cfi.isEmpty,
                  let before = row["before"] as? String, let match = row["match"] as? String,
                  let after = row["after"] as? String else { throw BookReadingError.invalidResponse }
            return AIFoliateMatch(sectionIndex: index, cfi: cfi, before: before, match: match, after: after)
        }
    }

    /// Values reach the script as arguments, never as source text.
    private func call(_ script: String, _ arguments: [String: Any]) async throws -> [[String: Any]] {
        try Task.checkCancellation()
        guard isBookReady, let webView else { throw BookReadingError.notReady }
        let raw = try await webView.callAsyncJavaScript(script, arguments: arguments, in: nil, contentWorld: .page)
        try Task.checkCancellation()
        guard isBookReady, self.webView === webView, let rows = raw as? [[String: Any]] else {
            throw BookReadingError.notReady
        }
        return rows
    }
}
#endif

enum FoliateBookReadingJS {
    /// Shared by both calls: the live book, and the text nodes of one of its sections.
    private static let prelude = """
    const view = document.querySelector('foliate-view')
    const sections = view?.book?.sections
    if (!sections) return null
    const load = async index => {
        const section = sections[index]
        if (typeof section?.createDocument !== 'function') return null
        const doc = await section.createDocument()
        const root = doc?.body ?? doc?.documentElement
        if (!root || doc.querySelector('parsererror')) return null
        const walker = doc.createTreeWalker(root, 4, { acceptNode: node =>
            node.parentElement?.closest('script, style') ? 2 : 1 })
        const nodes = []
        for (let node = walker.nextNode(); node; node = walker.nextNode()) nodes.push(node)
        return { doc, nodes }
    }

    """

    static let sections = prelude + """
    const out = []
    for (const index of indexes) {
        const section = await load(index)
        if (!section) continue
        const text = section.nodes.map(node => node.data).join('')
            .replace(/[ \\t\\u00a0]+/g, ' ').replace(/\\s*\\n\\s*/g, '\\n').trim()
        out.push({ index, cfi: view.getCFI(index), text })
    }
    return out
    """

    static let matches = prelude + """
    // Each kept character remembers the node and offset it came from.
    const fold = (nodes, exact) => {
        let text = ''
        const from = []
        nodes.forEach((node, n) => {
            for (let i = 0; i < node.data.length; i++) {
                let c = node.data[i]
                if (/\\s/.test(c)) { if (!text || text.endsWith(' ')) continue; c = ' ' }
                else if (!exact) {
                    if (/\\p{M}/u.test(c)) continue
                    const lower = c.toLowerCase()
                    if (lower.length === 1) c = lower
                }
                text += c
                from.push([n, i])
            }
        })
        return { text, from }
    }
    const needle = fold([{ data: query }], exact).text.trim()
    if (!needle) return []
    const end = last < 0 ? sections.length - 1 : Math.min(last, sections.length - 1)
    const out = []
    for (let index = 0; index <= end && out.length < limit; index++) {
        const section = await load(index)
        if (!section) continue
        const { text, from } = fold(section.nodes, exact)
        for (let at = text.indexOf(needle); at >= 0 && out.length < limit; at = text.indexOf(needle, at + needle.length)) {
            const [startNode, start] = from[at]
            let [endNode, stop] = from[at + needle.length - 1]
            // The last letter's own vowel points belong to the match.
            while (/\\p{M}/u.test(section.nodes[endNode].data[stop + 1] ?? '')) stop++
            const range = (a, i, b, j) => {
                const r = section.doc.createRange()
                r.setStart(section.nodes[a], i)
                r.setEnd(section.nodes[b], j)
                return r
            }
            const [beforeNode, before] = from[Math.max(0, at - 120)]
            const [afterNode, after] = from[Math.min(from.length - 1, at + needle.length + 119)]
            const found = range(startNode, start, endNode, stop + 1)
            out.push({ index, cfi: view.getCFI(index, found), match: found.toString(),
                before: range(beforeNode, before, startNode, start).toString(),
                after: range(endNode, stop + 1, afterNode, after + 1).toString() })
        }
    }
    return out
    """
}
