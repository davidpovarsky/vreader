// Purpose: Feature #85 WI-1 — resolve a saved reading position's href to a
// legacy continuous-scroll spine anchor index, tolerant of container-relative
// vs OPF-relative href forms. With approach C the SAME book uses Readium
// (paged) and the legacy #71 stitch (scroll); a Readium session may persist a
// container-relative href (e.g. "OEBPS/ch1.html") while the legacy spine items
// are OPF-relative ("ch1.html"). An exact-match-only lookup would miss and
// restart scroll mode at the book top (Gate-2 High). This resolver matches
// exactly first, then by a unique path-component suffix in either direction.
//
// @coordinates-with: EPUBReaderContainerView.swift (buildContinuousScrollConfig),
//   EPUBFileLoader.swift (restorePosition — Bug #349)

import Foundation

enum EPUBScrollAnchorResolver {

    /// The spine index to anchor the continuous-scroll window on for a saved
    /// position href, or `0` when the href is missing, unmatched or ambiguous.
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
        let decoded = href.removingPercentEncoding ?? href
        let decodedSpine = spineHrefs.map { $0.removingPercentEncoding ?? $0 }
        let exact = decodedSpine.indices.filter { decodedSpine[$0] == decoded }
        if !exact.isEmpty { return exact.count == 1 ? exact[0] : nil }

        // Count each spine index once across both spellings. A raw match
        // can otherwise hide an encoded sibling in another volume.
        func matchesSuffix(_ path: String, _ item: String) -> Bool {
            !item.isEmpty && (path.hasSuffix("/" + item) || item.hasSuffix("/" + path))
        }
        let suffix = spineHrefs.indices.filter {
            matchesSuffix(href, spineHrefs[$0]) || matchesSuffix(decoded, decodedSpine[$0])
        }
        return suffix.count == 1 ? suffix[0] : nil
    }
}
