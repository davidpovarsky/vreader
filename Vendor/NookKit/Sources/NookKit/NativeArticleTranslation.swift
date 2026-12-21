import Foundation
import Observation

/// A stable observation boundary for one translated paragraph. Updating its
/// text must not invalidate the document, header, or unrelated paragraph views.
@MainActor @Observable
final class NativeTranslationBlock {
    private(set) var block: HTMLContentBlock?

    func update(_ value: HTMLContentBlock?) {
        if block != value { block = value }
    }
}

/// Translates HTML fragments while preserving inline markup, the native-view
/// counterpart to the web view's DOM engine. There is no live DOM here, so it
/// serializes a fragment's inline tags into `⟦n⟧…⟦/n⟧` markers (opaque/void tags
/// as `⟦=n⟧`), keeping the original tag strings — including attributes like
/// `href` — indexed. After the model translates the marked text it rebuilds the
/// fragment by mapping markers back to the original tags. Strict validation
/// guarantees a broken marker set can never produce corrupt markup: it falls
/// back to plain translated text instead.
enum InlineMarkupTranslator {
    struct Entry: Equatable {
        let raw: String   // the original opening (or void) tag, verbatim
        let name: String  // lowercased tag name, for the closing tag
        let opaque: Bool  // void/self-closing: preserved, never translated into
    }

    private static let openMarker = "\u{27E6}"   // ⟦
    private static let closeMarker = "\u{27E7}"   // ⟧
    private static let tagRegex = try! NSRegularExpression(pattern: "<[^>]+>")
    private static let markerRegex = try! NSRegularExpression(pattern: "\u{27E6}(=|/)?([0-9]+)\u{27E7}")
    // The small model sometimes rewrites the ⟦…⟧ delimiters into braces or CJK
    // brackets (e.g. "{1}", "{=0}", "【/2】"). Recover those to the canonical form
    // before rebuilding/stripping so a mangled marker restores (or is removed)
    // instead of leaking into the text.
    // Braces, CJK brackets, and the not-sign the model substitutes for ⟦/⟧ —
    // not "[1]", which is a legitimate citation.
    private static let mangledMarkerRegex = try! NSRegularExpression(
        pattern: "[{【〔\u{00AC}]\\s*(=|/)?\\s*([0-9]+)\\s*[}】〕\u{00AC}]"
    )
    // Any residual marker-delimiter character that never belongs in translated
    // prose, left over after a marker was mangled beyond recovery.
    private static let strayMarkerChars = "[\u{27E6}\u{27E7}\u{00AC}]"

    /// Canonicalizes marker delimiters the model may have altered back to ⟦…⟧.
    static func normalizeMarkers(_ s: String) -> String {
        let ns = s as NSString
        return mangledMarkerRegex.stringByReplacingMatches(
            in: s, range: NSRange(location: 0, length: ns.length), withTemplate: "\u{27E6}$1$2\u{27E7}"
        )
    }

    /// Final safety net: removes any leftover marker-delimiter characters (⟦ ⟧ ¬)
    /// that survived rebuild — so a marker the model mangled beyond recovery never
    /// shows in the reader.
    static func sanitizeResidualMarkers(_ s: String) -> String {
        s.replacingOccurrences(of: strayMarkerChars, with: "", options: .regularExpression)
    }
    private static let voidTags: Set<String> = [
        "br", "wbr", "img", "hr", "source", "col", "area", "input",
        "meta", "link", "base", "embed", "param", "track",
    ]

    /// Turns an HTML fragment into a translatable template (decoded text plus
    /// inline markers) and the ordered table of original tags to restore.
    static func markify(_ html: String) -> (template: String, entries: [Entry]) {
        let ns = html as NSString
        var template = ""
        var entries: [Entry] = []
        var stack: [(index: Int, name: String)] = []
        var cursor = 0
        for match in tagRegex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let range = match.range
            if range.location > cursor {
                template += HTMLContentParser.decodeEntities(
                    ns.substring(with: NSRange(location: cursor, length: range.location - cursor))
                )
            }
            cursor = range.location + range.length
            let tag = ns.substring(with: range)
            let name = tagName(tag)
            guard !name.isEmpty else { continue }
            if tag.hasPrefix("</") {
                // Only honor a close that matches the current open; drop strays.
                if let top = stack.last, top.name == name {
                    stack.removeLast()
                    template += "\(openMarker)/\(top.index)\(closeMarker)"
                }
            } else if tag.hasSuffix("/>") || voidTags.contains(name) {
                let index = entries.count
                entries.append(Entry(raw: tag, name: name, opaque: true))
                template += "\(openMarker)=\(index)\(closeMarker)"
            } else {
                let index = entries.count
                entries.append(Entry(raw: tag, name: name, opaque: false))
                stack.append((index, name))
                template += "\(openMarker)\(index)\(closeMarker)"
            }
        }
        if cursor < ns.length {
            template += HTMLContentParser.decodeEntities(ns.substring(from: cursor))
        }
        // Auto-close any unclosed opens so the template stays balanced.
        while let top = stack.popLast() {
            template += "\(openMarker)/\(top.index)\(closeMarker)"
        }
        return (template, entries)
    }

    /// Rebuilds an HTML fragment from a translated template, restoring the
    /// original tags by index. Returns `nil` if the markers are inconsistent
    /// (dropped, duplicated, mis-nested, or out of range) so the caller can fall
    /// back to plain text rather than emit broken markup.
    static func rebuild(_ template: String, entries: [Entry]) -> String? {
        // Recover any marker delimiters the model rewrote (e.g. "{1}" → "⟦1⟧") so
        // a lightly-mangled result still rebuilds instead of leaking braces.
        let template = normalizeMarkers(template)
        let ns = template as NSString
        let matches = markerRegex.matches(in: template, range: NSRange(location: 0, length: ns.length))

        // Validate first.
        var stack: [Int] = []
        var seen = Set<Int>()
        for match in matches {
            let kind = match.range(at: 1).location == NSNotFound ? "" : ns.substring(with: match.range(at: 1))
            guard let index = Int(ns.substring(with: match.range(at: 2))), index >= 0, index < entries.count else {
                return nil
            }
            switch kind {
            case "=":
                if seen.contains(index) || !entries[index].opaque { return nil }
                seen.insert(index)
            case "/":
                if stack.popLast() != index { return nil }
            default:
                if seen.contains(index) || entries[index].opaque { return nil }
                seen.insert(index)
                stack.append(index)
            }
        }
        guard stack.isEmpty, seen.count == entries.count else { return nil }

        // Emit. Validation guarantees balanced/nested markers, so a linear pass
        // reproduces the correct structure.
        var out = ""
        var cursor = 0
        for match in matches {
            let range = match.range
            if range.location > cursor {
                out += escape(ns.substring(with: NSRange(location: cursor, length: range.location - cursor)))
            }
            cursor = range.location + range.length
            let kind = match.range(at: 1).location == NSNotFound ? "" : ns.substring(with: match.range(at: 1))
            let index = Int(ns.substring(with: match.range(at: 2)))!
            switch kind {
            case "/": out += "</\(entries[index].name)>"
            default: out += entries[index].raw   // open or opaque: original tag verbatim
            }
        }
        if cursor < ns.length { out += escape(ns.substring(from: cursor)) }
        return out
    }

    /// Plain translated text (markers stripped, HTML-escaped) for the fallback
    /// path — safe to render, just without inline styling.
    static func plainFallback(_ template: String) -> String {
        escape(stripMarkers(template))
    }

    static func stripMarkers(_ template: String) -> String {
        // Well-formed markers first, then any corrupted leftovers: the model can
        // mangle a marker (e.g. ⟦=5⟧ → "⟦5⟦3"), and since ⟦/⟧ never occur in real
        // text, remove any opener with its index digits even when the closer is
        // missing/misplaced, plus any stray delimiter — so nothing leaks into the
        // displayed text or the plain fallback.
        return normalizeMarkers(template)
            .replacingOccurrences(of: "\u{27E6}[=/]?[0-9]+\u{27E7}", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\u{27E6}[=/]?[0-9]*\u{27E7}?", with: "", options: .regularExpression)
            .replacingOccurrences(of: strayMarkerChars, with: "", options: .regularExpression)
    }

    /// Approximate upper bound on the characters of a marked template sent to the
    /// on-device model in one call. A longer fragment silently fails to translate
    /// (the model's context is bounded), leaving the original text in place, so
    /// long fragments are split into chunks near this size — see `chunk`.
    static let maxChunkChars = 600

    /// Splits a marked template into sequential chunks no larger than ~`maxChars`,
    /// cutting only at sentence boundaries where the inline-marker depth is 0 — so
    /// every chunk carries balanced markers and the concatenated translations
    /// still rebuild. Falls back to depth-0 word breaks for a single over-long
    /// sentence, and to the whole remainder when there is no boundary at all.
    static func chunk(_ template: String, maxChars: Int = maxChunkChars) -> [String] {
        let ns = template as NSString
        guard ns.length > maxChars else { return [template] }

        var markerByStart: [Int: NSTextCheckingResult] = [:]
        for m in markerRegex.matches(in: template, range: NSRange(location: 0, length: ns.length)) {
            markerByStart[m.range.location] = m
        }

        // Single scan tracking marker depth: record cut points (right after a
        // boundary) only at depth 0. `hard` follows sentence enders; `soft`
        // follows any whitespace, used only when no sentence boundary fits.
        let enders: Set<Unicode.Scalar> = Set(".!?。！？…".unicodeScalars)
        var hardCuts: [Int] = []
        var softCuts: [Int] = []
        var depth = 0
        var i = 0
        while i < ns.length {
            if let m = markerByStart[i] {
                let kind = m.range(at: 1).location == NSNotFound ? "" : ns.substring(with: m.range(at: 1))
                switch kind {
                case "/": depth = max(0, depth - 1)
                case "=": break
                default: depth += 1
                }
                i = m.range.location + m.range.length
                continue
            }
            if depth == 0, let scalar = Unicode.Scalar(ns.character(at: i)) {
                if CharacterSet.whitespacesAndNewlines.contains(scalar), i > 0 {
                    softCuts.append(i + 1)
                    if let prev = Unicode.Scalar(ns.character(at: i - 1)), enders.contains(prev) {
                        hardCuts.append(i + 1)
                    }
                } else if enders.contains(scalar) {
                    // CJK enders often have no trailing space.
                    hardCuts.append(i + 1)
                }
            }
            i += 1
        }

        // Greedily pack: from each start, prefer the furthest hard cut within
        // budget, then the furthest soft cut, then the nearest cut beyond budget.
        var chunks: [String] = []
        var start = 0
        while start < ns.length {
            if ns.length - start <= maxChars {
                chunks.append(ns.substring(from: start))
                break
            }
            let limit = start + maxChars
            let cut = hardCuts.last(where: { $0 > start && $0 <= limit })
                ?? softCuts.last(where: { $0 > start && $0 <= limit })
                ?? hardCuts.first(where: { $0 > start })
                ?? softCuts.first(where: { $0 > start })
                ?? ns.length
            chunks.append(ns.substring(with: NSRange(location: start, length: cut - start)))
            start = cut
        }
        return chunks
    }

    /// Re-expresses a marker-balanced chunk of a template as a self-contained
    /// template with its own 0-based marker indices, paired with the matching
    /// subset of `entries`. This lets each chunk be rebuilt independently, so one
    /// chunk mangling its markers degrades only that chunk to plain text instead
    /// of stripping styles (links, emphasis, strikethrough) from the whole
    /// paragraph. Chunks from `chunk` are always depth-0 balanced, so every
    /// close's open — and thus its local index — is present in the same chunk.
    static func localize(_ chunk: String, entries: [Entry]) -> (template: String, entries: [Entry]) {
        let ns = chunk as NSString
        let matches = markerRegex.matches(in: chunk, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return (chunk, []) }

        var globalToLocal: [Int: Int] = [:]
        var localEntries: [Entry] = []
        for m in matches {
            guard let g = Int(ns.substring(with: m.range(at: 2))), g >= 0, g < entries.count else { continue }
            if globalToLocal[g] == nil {
                globalToLocal[g] = localEntries.count
                localEntries.append(entries[g])
            }
        }
        var out = ""
        var cursor = 0
        for m in matches {
            let range = m.range
            if range.location > cursor {
                out += ns.substring(with: NSRange(location: cursor, length: range.location - cursor))
            }
            cursor = range.location + range.length
            let kind = m.range(at: 1).location == NSNotFound ? "" : ns.substring(with: m.range(at: 1))
            if let g = Int(ns.substring(with: m.range(at: 2))), let l = globalToLocal[g] {
                out += "\u{27E6}\(kind)\(l)\u{27E7}"
            } else {
                out += ns.substring(with: range)
            }
        }
        if cursor < ns.length { out += ns.substring(from: cursor) }
        return (out, localEntries)
    }

    /// One translatable unit of a `.text` block. Paragraph-level so a long body
    /// (which the parser keeps as one `.text` block) is translated and streamed
    /// paragraph by paragraph instead of in a single oversized model call.
    struct Segment: Equatable {
        let raw: String        // the original slice, shown until translated
        let translatable: Bool // false for tag-only/whitespace gaps (e.g. <ul>)
        let open: String       // wrapping open tag (e.g. "<p>"), "" for loose text
        let inner: String      // content to translate
        let close: String      // wrapping close tag (e.g. "</p>"), "" for loose text
    }

    private static let paragraphRegex = try! NSRegularExpression(
        pattern: "<(p|li|h[1-6]|figcaption|dt|dd|caption)\\b[^>]*>(.*?)</\\1\\s*>",
        options: [.caseInsensitive, .dotMatchesLineSeparators]
    )

    /// Splits a `.text` fragment into paragraph-level segments in document order.
    static func segments(_ html: String) -> [Segment] {
        let ns = html as NSString
        let matches = paragraphRegex.matches(in: html, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else {
            // No paragraph structure: translate the whole fragment as one unit.
            return [Segment(raw: html, translatable: true, open: "", inner: html, close: "")]
        }
        var segments: [Segment] = []
        var cursor = 0
        for match in matches {
            let full = match.range
            if full.location > cursor {
                appendGap(ns.substring(with: NSRange(location: cursor, length: full.location - cursor)), to: &segments)
            }
            cursor = full.location + full.length
            let innerRange = match.range(at: 2)
            let open = ns.substring(with: NSRange(location: full.location, length: innerRange.location - full.location))
            let inner = ns.substring(with: innerRange)
            let closeStart = innerRange.location + innerRange.length
            let close = ns.substring(with: NSRange(location: closeStart, length: (full.location + full.length) - closeStart))
            segments.append(Segment(raw: ns.substring(with: full), translatable: true, open: open, inner: inner, close: close))
        }
        if cursor < ns.length {
            appendGap(ns.substring(from: cursor), to: &segments)
        }
        return segments
    }

    private static func appendGap(_ gap: String, to segments: inout [Segment]) {
        guard !gap.isEmpty else { return }
        let text = HTMLContentParser.decodeEntities(
            gap.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            segments.append(Segment(raw: gap, translatable: false, open: "", inner: "", close: ""))
        } else {
            segments.append(Segment(raw: gap, translatable: true, open: "", inner: gap, close: ""))
        }
    }

    private static func tagName(_ tag: String) -> String {
        var scalarsView = Substring(tag.dropFirst())   // drop '<'
        if scalarsView.hasPrefix("/") { scalarsView = scalarsView.dropFirst() }
        var name = ""
        for ch in scalarsView {
            if ch == " " || ch == ">" || ch == "/" || ch == "\t" || ch == "\n" { break }
            name.append(ch)
        }
        return name.lowercased()
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}

/// Drives streaming, in-place translation of the native reader's content: the
/// article goes to the model as one Markdown document, and the answer replaces
/// the blocks `HTMLContentView` renders while it streams in.
@MainActor
@Observable
public final class NativeArticleTranslator {
    public private(set) var isActive = false
    public private(set) var isTranslating = false
    public private(set) var translatedTitle: String?
    public private(set) var isTitleTranslating = false
    /// The validated Markdown currently displayed by the native reader. Exposed
    /// so Copy/Save as Markdown follows what the user is actually reading.
    public private(set) var translatedMarkdown: String?

    @ObservationIgnored private var blockStates: [Int: NativeTranslationBlock] = [:]
    /// Only document structure is observed by the block list. Text changes are
    /// published by the individual states and read inside their leaf row views.
    private(set) var markdownBodyRows: [NativeTranslationBlock]?
    /// The optional standfirst is translated as the first paragraph of the same
    /// document, then routed back to the header instead of duplicated in the body.
    private var hasSummary = false
    private var documentPlayback: MarkdownTranslationPlayback?
    private var task: Task<Void, Never>?
    private var generation = 0

    public init() {}

    /// The translated replacement for the top-level block at `index`, or nil to
    /// render the original (not yet translated, or not translatable). Internal:
    /// only the block list (same module) consults it.
    func translatedBlock(at index: Int) -> HTMLContentBlock? {
        isActive ? bodyState(at: index).block : nil
    }

    func bodyState(at index: Int) -> NativeTranslationBlock {
        state(at: index + (hasSummary ? 1 : 0))
    }

    private func state(at index: Int) -> NativeTranslationBlock {
        if let existing = blockStates[index] { return existing }
        let created = NativeTranslationBlock()
        blockStates[index] = created
        return created
    }

    private func installMarkdown(_ blocks: [HTMLContentBlock]) {
        for (index, block) in blocks.enumerated() { state(at: index).update(block) }
        for (index, state) in blockStates where index >= blocks.count { state.update(nil) }
        let offset = hasSummary ? 1 : 0
        let rows = (min(offset, blocks.count)..<blocks.count).map { state(at: $0) }
        if markdownBodyRows?.count != rows.count ||
            zip(markdownBodyRows ?? [], rows).contains(where: { $0 !== $1 }) {
            markdownBodyRows = rows
        }
    }

    /// Snapshot for export/tests. Views observe the stable rows instead; mapping
    /// their values here inside a view body would subscribe to the whole document.
    func completedMarkdownBlocks() -> [HTMLContentBlock]? {
        guard isActive, let markdownBodyRows else { return nil }
        return markdownBodyRows.compactMap(\.block)
    }

    func translatedSummaryBlock() -> HTMLContentBlock? {
        guard isActive, hasSummary else { return nil }
        return state(at: 0).block
    }

    static func summaryBlock(_ summary: String?) -> HTMLContentBlock? {
        guard let summary, !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let html = plainBodyHTML([summary]) else { return nil }
        return .text(html)
    }

    /// Begins (or restarts) translation of `html` into `languageName`. `title`
    /// is translated first to seed context and exposed via `translatedTitle`.
    public func start(html: String, baseURL: URL?, title: String, summary: String? = nil, into languageName: String) {
        stop()
        isActive = true
        isTranslating = true
        isTitleTranslating = true
        generation += 1
        run = generation
        let token = generation
        let summaryBlock = Self.summaryBlock(summary)
        hasSummary = summaryBlock != nil
        let blocks = (summaryBlock.map { [$0] } ?? []) + HTMLContentParser.parse(html, baseURL: baseURL)
        task = Task { [weak self] in
            guard let self else { return }
            let template = MarkdownTranslationTemplate(
                title: title,
                blocks: blocks,
                baseURL: baseURL,
                separateLeadingParagraph: hasSummary
            )
            await runMarkdown(template: template, language: languageName, token: token)
        }
    }

    // MARK: - Comments

    /// Translated comment bodies, keyed by the comment's position in the thread.
    ///
    /// Separate from `overrides`, which addresses the *article's* top-level blocks by
    /// index. A comment is its own little document with its own block numbering, so
    /// handing the article's overrides to a comment would put the article's first
    /// paragraph where the comment's first paragraph belongs.
    public private(set) var translatedComments: [Int: String] = [:]
    /// Bumped on every `start`, so a view can tell one run's requests from the next's
    /// and ask again after the reader switched articles or turned translation off and
    /// on.
    public private(set) var run = 0

    private var commentQueue: [ReaderComment] = []
    private var commentsRequested: Set<Int> = []
    private var commentWorker: Task<Void, Never>?
    /// Which worker owns the queue, so one that finishes late cannot clear its
    /// successor's handle — which would let a third request start a second worker
    /// draining the same queue beside it.
    private var commentWorkerID: Int?
    private var commentWorkersStarted = 0
    private var commentLanguage = ""

    /// The translated body for a comment, or nil to render the original.
    func translatedComment(id: Int) -> String? {
        isActive ? translatedComments[id] : nil
    }

    /// Asks for one comment to be translated, the same way and by the same backend as
    /// the article.
    ///
    /// Idempotent, and driven by the reader as comments come into view: a front-page
    /// thread runs to hundreds of replies, and translating the ones nobody has revealed
    /// would spend a model call — or a network request — on each of them.
    ///
    /// The work queues rather than running immediately, and the queue waits for the
    /// article to finish. That order is the point: the article pass is what builds the
    /// glossary, the keep-verbatim terms and the subject domain, and a reply translated
    /// without them renders the same proper noun a different way than the passage it
    /// replies to.
    public func requestCommentTranslation(_ comment: ReaderComment, into languageName: String) {
        guard isActive, !languageName.isEmpty, comment.renderableHTML != nil else { return }
        guard translatedComments[comment.id] == nil, commentsRequested.insert(comment.id).inserted
        else { return }
        commentLanguage = languageName
        commentQueue.append(comment)
        guard commentWorkerID == nil else { return }
        commentWorkersStarted += 1
        let worker = commentWorkersStarted
        commentWorkerID = worker
        let token = generation
        let article = task
        commentWorker = Task { [weak self] in
            await article?.value
            await self?.drainComments(token: token, worker: worker)
        }
    }

    private func drainComments(token: Int, worker: Int) async {
        defer {
            if commentWorkerID == worker {
                commentWorkerID = nil
                commentWorker = nil
            }
        }
        while token == generation, commentWorkerID == worker, !commentQueue.isEmpty {
            let comment = commentQueue.removeFirst()
            guard let html = comment.renderableHTML else { continue }
            // The same fragment path the article uses for a table cell or a quote:
            // inline markup serialized to markers, translated, rebuilt, and dropped to
            // plain text rather than corrupt markup if the markers come back broken.
            guard let (translated, _) = await translateFragment(
                html, language: commentLanguage, context: "", token: token)
            else { continue }
            guard token == generation else { return }
            translatedComments[comment.id] = translated
        }
    }

    private func stopComments() {
        commentWorker?.cancel()
        commentWorker = nil
        commentWorkerID = nil
        commentQueue = []
        commentsRequested = []
        commentLanguage = ""
        // Guarded for the same reason as `stop()`: this is on every article open, and
        // an empty dictionary assigned over an empty dictionary still invalidates
        // every comment row that read it.
        if !translatedComments.isEmpty { translatedComments = [:] }
    }

    #if DEBUG
    /// Marks a run active without a model, so tests can hold translated state.
    func _activateForTesting() {
        isActive = true
    }

    func _installContentForTesting(summary: String?, blocks: [HTMLContentBlock], markdown: Bool) {
        if !isActive { isActive = true }
        let includesSummary = Self.summaryBlock(summary) != nil
        if hasSummary != includesSummary { hasSummary = includesSummary }
        if markdown { installMarkdown(blocks) }
        else { for (index, block) in blocks.enumerated() { state(at: index).update(block) } }
    }
    #endif

    /// Turns translation off and reverts to the original content.
    public func stop() {
        task?.cancel()
        task = nil
        // Invalidate any in-flight work immediately: a cancelled block that returns
        // still checks `token == generation`, so bump it here (not only in `start`)
        // so stopping/switching an article can't let a stale task keep running or
        // rewrite overrides.
        generation += 1
        // Guarded, because Observation publishes on every *set* and not only on a
        // change. Every article open calls this before it starts, and on an article
        // nobody asked to translate it was assigning six observable properties that
        // were already at their resting value — six invalidations of the reader, and
        // of every comment row under it, on the frame that presents the article.
        if isActive { isActive = false }
        if isTranslating { isTranslating = false }
        if isTitleTranslating { isTitleTranslating = false }
        documentPlayback?.cancel()
        documentPlayback = nil
        for state in blockStates.values { state.update(nil) }
        if markdownBodyRows != nil { markdownBodyRows = nil }
        if translatedTitle != nil { translatedTitle = nil }
        if translatedMarkdown != nil { translatedMarkdown = nil }
        if hasSummary { hasSummary = false }
        stopComments()
    }

    /// One ordinary Markdown stream for the article, with no custom block
    /// markers. A retry may restart the stream, but the reader
    /// keeps its already-stable prefix so completed prose never types twice.
    private func runMarkdown(
        template: MarkdownTranslationTemplate,
        language: String,
        token: Int
    ) async {
        let originals = MarkdownNativeParser.blocks(
            from: ArticleMarkdown.render(template.originalBlocks, baseURL: template.baseURL),
            baseURL: template.baseURL, protectedBlocks: [:], separateLeadingParagraph: template.separateLeadingParagraph,
            coalesceParagraphs: false
        ) ?? template.originalBlocks
        let playback = MarkdownTranslationPlayback(originals: originals, baseURL: template.baseURL,
            isCurrent: { [weak self] in self?.generation == token && self?.isActive == true },
            emitTitle: { [weak self] text, complete in
                guard let self, generation == token else { return }
                translatedTitle = text.isEmpty ? nil : text
                isTitleTranslating = !complete
            },
            emitDocument: { [weak self] blocks in
                guard let self, generation == token else { return }
                installMarkdown(blocks)
            })
        documentPlayback = playback

        do {
            let result = try await MarkdownArticleTranslator.translate(
                template: template,
                language: language,
                isCurrent: { [weak self] in
                    guard let self else { return false }
                    return token == generation && isActive && !Task.isCancelled
                },
                onDocumentPartial: { [weak self] title, bodyMarkdown, blocks in
                    guard let self, token == generation else { return }
                    playback.receive(title: title, blocks: blocks)
                }
            )
            guard token == generation, isActive else { return }
            // Cache hits already have a validated full document. Live requests
            // drain their presentation before installing that same final result.
            if !result.cacheHit {
                await playback.finish(title: result.title, blocks: result.blocks)
            }
            guard token == generation, isActive else { return }
            playback.cancel()
            documentPlayback = nil
            translatedTitle = result.title
            isTitleTranslating = false
            translatedMarkdown = hasSummary
                ? ArticleMarkdown.render(Array(result.blocks.dropFirst()), baseURL: template.baseURL)
                : result.markdown
            installMarkdown(result.blocks)
            isTranslating = false
        } catch is CancellationError {
            return
        } catch {
            guard token == generation, isActive else { return }
            // Freeze the trustworthy visible prefix without a caret, then leave
            // the untouched suffix in its source language. Never discard content
            // that the reader has already shown as translated.
            await playback.finishPartial()
            guard token == generation, isActive else { return }
            playback.cancel()
            documentPlayback = nil
            isTitleTranslating = false
            isTranslating = false
        }
    }

    /// Plain RSS bodies use the same streaming native reader path as rich feeds.
    public static func plainBodyHTML(_ paragraphs: [String]) -> String? {
        guard !paragraphs.isEmpty else { return nil }
        return paragraphs.map { paragraph in
            let safe = paragraph.replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\n", with: "<br>")
            return "<p>\(safe)</p>"
        }.joined()
    }

    /// Translates one chunk and rebuilds it **independently**: the chunk is
    /// re-numbered to self-contained local markers, translated, then rebuilt on
    /// its own. So a chunk that mangles its markers degrades only itself to plain
    /// text, while sibling chunks keep their links/emphasis/strikethrough — rather
    /// than one bad chunk stripping styles from the whole paragraph. Returns the
    /// rebuilt HTML piece to concatenate and its marker-stripped text for the live
    /// display.
    private func translateChunk(
        _ chunk: String, entries: [InlineMarkupTranslator.Entry], language: String, token: Int,
        onPartial: @escaping (String) -> Void
    ) async -> (html: String, stripped: String) {
        let (local, localEntries) = InlineMarkupTranslator.localize(chunk, entries: entries)
        let translated = await escalateTranslate(local, language: language, token: token, onPartial: onPartial)
        // Rebuild this chunk alone; on marker failure fall back to plain text for
        // just this chunk. When we gave up (translated == local, the untranslated
        // original), rebuild restores the original tags around the original text —
        // so a failed chunk still shows its source styling rather than raw markers.
        // A valid rebuild leaves no markers, but a stray delimiter the model
        // emitted as text (e.g. a lone "¬") can still slip through — clean it.
        let html = InlineMarkupTranslator.sanitizeResidualMarkers(
            InlineMarkupTranslator.rebuild(translated, entries: localEntries)
                ?? InlineMarkupTranslator.plainFallback(translated)
        )
        return (html, InlineMarkupTranslator.stripMarkers(translated))
    }

    /// The escalation ladder for one localized chunk, returning a marker-bearing
    /// translation (or plain text, or the original) so the caller can rebuild it:
    /// guided streaming → a fresh guided attempt (both preserve inline markers) →
    /// a plain, non-guided translation (markers dropped; the chunk rebuilds to
    /// plain text) → the original chunk as a last resort (styles preserved, text
    /// untranslated).
    private func escalateTranslate(
        _ template: String, language: String, token: Int,
        onPartial: @escaping (String) -> Void
    ) async -> String {
        // 1) Guided streaming — markers preserved, streams token by token.
        if let result = try? await NaturalTranslator.streamTranslateBlock(
            template, into: language,
            onPartial: { partial in onPartial(InlineMarkupTranslator.stripMarkers(partial)) }
        ) {
            return result.translation
        }
        guard token == generation else { return template }
        // 2) Plain, non-guided translation — recovers from the echo failure mode
        // guided decoding falls into, at the cost of this chunk's inline markup.
        if let plain = await NaturalTranslator.translatePlainFallback(
            InlineMarkupTranslator.stripMarkers(template), into: language
        ) {
            onPartial(plain)
            return plain
        }
        // 3) Give up on this chunk; keep the original so the rest still translates.
        return template
    }

    /// Translates one inline fragment, preserving markup, with a plain-text
    /// fallback if the model garbled the markers. Returns nil when there's
    /// nothing translatable.
    private func translateFragment(
        _ html: String, language: String, context: String, token: Int
    ) async -> (String, String)? {
        let (template, entries) = InlineMarkupTranslator.markify(html)
        guard !InlineMarkupTranslator.stripMarkers(template).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        // Same chunking + per-chunk rebuild as the streaming path (no live
        // callback) so long cells/quotes don't overflow or echo, and one bad chunk
        // doesn't strip styles from the whole cell/quote.
        let chunks = [template]
        var htmlParts: [String] = []
        for chunk in chunks {
            guard token == generation else { return nil }
            let (chunkHTML, _) = await translateChunk(chunk, entries: entries, language: language, token: token, onPartial: { _ in })
            htmlParts.append(chunkHTML)
        }
        guard token == generation else { return nil }
        return (htmlParts.joined(), "")
    }
}
