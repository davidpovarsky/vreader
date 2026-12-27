// Purpose: Feature #85 WI-1 — resolve a saved reading position's href to a
// legacy continuous-scroll spine anchor index, tolerant of container-relative
// vs OPF-relative href forms. With approach C the SAME book uses Readium
// (paged) and the legacy #71 stitch (scroll); a Readium session may persist a
// container-relative href (e.g. "OEBPS/ch1.html") while the legacy spine items
// are OPF-relative ("ch1.html"). An exact-match-only lookup would miss and
// restart scroll mode at the book top (Gate-2 High). This resolver matches
// exactly first, then by the longest whole-component suffix in either direction.
//
// @coordinates-with: EPUBReaderContainerView.swift (buildContinuousScrollConfig),
//   EPUBFileLoader.swift (restorePosition — Bug #349)

import Foundation

enum EPUBScrollAnchorResolver {

    /// The spine index to anchor the continuous-scroll window on for a saved
    /// position href, or `0` when the href is missing or unmatched.
    ///
    /// - Parameters:
    ///   - storedHref: the saved position's href (may be container- or
    ///     OPF-relative, depending on which engine wrote it).
    ///   - spineHrefs: the legacy parser's spine hrefs, in reading order.
    static func anchorIndex(forStoredHref storedHref: String?, spineHrefs: [String]) -> Int {
        matchIndex(forStoredHref: storedHref, spineHrefs: spineHrefs) ?? 0
    }

    /// Bug #349: the nil-on-miss variant — `EPUBFileLoader.restorePosition`
    /// needs to DISTINGUISH "no match" (fall back to the first spine item)
    /// from "matched spine 0", which the 0-default conflates.
    static func matchIndex(forStoredHref storedHref: String?, spineHrefs: [String]) -> Int? {
        guard var href = storedHref, !href.isEmpty else { return nil }
        // Bug #349 (audit r1): the saved href may carry a FRAGMENT
        // ("ch1.xhtml#p12" — the Readium dual-write stores the locator href
        // verbatim); spine hrefs never do. Match fragment-insensitively.
        if let hash = href.firstIndex(of: "#") { href = String(href[..<hash]) }
        guard !href.isEmpty else { return nil }
        // Prefer the original spelling before decoding either path.
        if let i = spineHrefs.firstIndex(of: href) { return i }
        // A decoded exact path also outranks a suffix. Distinct paths can
        // collapse on decoding (e.g. "a%2Fb.xhtml" and "a/b.xhtml").
        let raw = longestSuffix(href, in: spineHrefs, requireUnique: false)
        guard href.contains("%") || spineHrefs.contains(where: { $0.contains("%") }) else {
            return raw
        }
        let decoded = href.removingPercentEncoding ?? href
        let decodedSpine = spineHrefs.map { $0.removingPercentEncoding ?? $0 }
        let exact = decodedSpine.indices.filter { decodedSpine[$0] == decoded }
        if !exact.isEmpty { return exact.count == 1 ? exact[0] : raw }
        return longestSuffix(decoded, in: decodedSpine, requireUnique: true) ?? raw
    }

    // A short saved name gives every matching volume the same score. Keep the
    // first raw match so an immediate save cannot replace it with the cover.
    private static func longestSuffix(_ href: String, in spine: [String], requireUnique: Bool) -> Int? {
        var best: Int?
        var longest = 0
        for (index, item) in spine.enumerated() where !item.isEmpty {
            let suffix: String
            if href.hasSuffix("/" + item) {
                suffix = item
            } else if item.hasSuffix("/" + href) {
                suffix = href
            } else {
                continue
            }
            let length = suffix.count
            if length > longest {
                longest = length
                best = index
            } else if requireUnique && length == longest {
                best = nil
            }
        }
        return best
    }
}
