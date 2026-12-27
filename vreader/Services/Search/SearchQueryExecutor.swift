// Purpose: Query execution logic for the FTS5 search index. Handles FTS5 query
// building, result mapping, per-occurrence snippet extraction, and span map lookups.
//
// Key decisions:
// - All queries go through SearchIndexCore.query() — no raw pointer access.
// - Lock scope managed by core.withLock() for multi-step operations.
// - extractSnippet is static (pure function) for testability.
// - Extracted from SearchIndexStore in WI-007.
//
// @coordinates-with: SearchIndexCore.swift, SearchIndexStore.swift,
//   SearchTextNormalizer.swift, SearchTokenizer.swift

import Foundation

/// Executes search queries against a SearchIndexCore.
final class SearchQueryExecutor: @unchecked Sendable {

    private let core: SearchIndexCore

    init(core: SearchIndexCore) {
        self.core = core
    }

    // MARK: - Public API

    /// Searches the FTS5 index for the given query within a specific book.
    func search(query: String, bookFingerprintKey: String, limit: Int = 50) throws -> [SearchHit] {
        guard !query.isEmpty, limit > 0 else { return [] }
        let safeLimit = limit
        let normalized = SearchTextNormalizer.normalize(query)
        let normalizedQuery = SearchTextNormalizer.segmentCJK(normalized)
        guard !normalizedQuery.isEmpty else { return [] }

        let groups = SearchTokenizer.queryTokenGroups(normalizedQuery)
        let escapedQuery = SearchTokenizer.escapeFTS5Query(groups)
        guard !escapedQuery.isEmpty else { return [] }

        return try core.withLock {
            let sql = """
                SELECT fingerprint_key, source_unit_id
                FROM search_index WHERE search_index MATCH ? AND fingerprint_key = ?
            """
            let ftsQuery = "content : \(escapedQuery)"

            let ftsRows = try core.query(sql, params: [ftsQuery, bookFingerprintKey]) { row in
                (fpKey: row.text(0), unitId: row.text(1))
            }

            var results: [SearchHit] = []
            for row in ftsRows {
                let allOffsets = try findAllMatchOffsetsUnlocked(
                    fingerprintKey: row.fpKey,
                    sourceUnitId: row.unitId,
                    queryGroups: groups
                )
                let source = try fetchSourceTextUnlocked(
                    fingerprintKey: row.fpKey,
                    sourceUnitId: row.unitId
                )
                let originalText = source?.text
                let breaks = source?.sectionBreaks ?? []
                let sourceDigest = row.unitId.hasPrefix("pdf:page:")
                    ? originalText.map(ReadrPDFSourceDigest.sha256) : nil

                for offsets in allOffsets {
                    // FTS treats a paragraph separator as token whitespace. Only
                    // publish PDF phrases whose entire token span is one section.
                    if sourceDigest != nil, let originalText,
                       !ReadrPDFSearchRanges.isWithinSection(originalText, start: offsets.start, end: offsets.end,
                                                             sectionBreaks: breaks) {
                        continue
                    }
                    let snippet = Self.extractSnippet(
                        from: originalText,
                        matchStart: offsets.start,
                        matchEnd: offsets.end,
                        contextChars: 40, isPDF: sourceDigest != nil, sectionBreaks: breaks
                    )
                    results.append(SearchHit(
                        fingerprintKey: row.fpKey,
                        sourceUnitId: row.unitId,
                        snippet: snippet,
                        matchStartOffsetUTF16: offsets.start,
                        matchEndOffsetUTF16: offsets.end,
                        matchedText: sourceDigest == nil ? nil : Self.literalMatch(
                            in: originalText, start: offsets.start, end: offsets.end),
                        sourceTextSHA256: sourceDigest
                    ))
                    if results.count >= safeLimit { break }
                }
                if results.count >= safeLimit { break }
            }
            return results
        }
    }

    /// Retrieves token spans for a specific source unit and optional token filter.
    func tokenSpans(fingerprintKey: String, sourceUnitId: String, normalizedToken: String? = nil) throws -> [TokenSpan] {
        try core.withLock {
            try tokenSpansUnlocked(
                fingerprintKey: fingerprintKey,
                sourceUnitId: sourceUnitId,
                normalizedToken: normalizedToken
            )
        }
    }

    // MARK: - Snippet Extraction (Static)

    /// Read directly from the stored original text, never from snippet markup
    /// or the normalised query. This distinguishes repeated/diacritic matches.
    private static func literalMatch(in text: String?, start: Int, end: Int) -> String? {
        guard let text, start >= 0, end > start, end <= (text as NSString).length else { return nil }
        return (text as NSString).substring(with: NSRange(location: start, length: end - start))
    }

    /// Extracts a context snippet around match offsets in the original text.
    /// Returns `...prefix<b>match</b>suffix...` with ~contextChars on each side.
    static func extractSnippet(from text: String?, matchStart: Int, matchEnd: Int, contextChars: Int,
                               isPDF: Bool = false, sectionBreaks: [Int] = []) -> String {
        guard let text, !text.isEmpty else { return "" }
        let utf16 = text.utf16
        let totalLen = utf16.count
        guard matchStart >= 0, matchStart < totalLen, matchEnd >= matchStart else { return "" }
        let safeEnd = max(matchStart, min(matchEnd, totalLen))

        let window = isPDF ? ReadrPDFSearchRanges.contextWindow(in: text as NSString,
            match: NSRange(location: matchStart, length: safeEnd - matchStart),
            before: contextChars, after: contextChars, sectionBreaks: sectionBreaks) : nil
        let windowStart = window?.location ?? max(0, matchStart - contextChars)
        let windowEnd = window.map { NSMaxRange($0) } ?? min(totalLen, safeEnd + contextChars)

        let startIdx = String.Index(utf16Offset: windowStart, in: text)
        let matchStartIdx = String.Index(utf16Offset: matchStart, in: text)
        let matchEndIdx = String.Index(utf16Offset: safeEnd, in: text)
        let endIdx = String.Index(utf16Offset: windowEnd, in: text)

        let prefix = windowStart > 0 ? "..." : ""
        let suffix = windowEnd < totalLen ? "..." : ""
        let before = String(text[startIdx..<matchStartIdx])
        let match = String(text[matchStartIdx..<matchEndIdx])
        let after = String(text[matchEndIdx..<endIdx])

        return "\(prefix)\(before)<b>\(match)</b>\(after)\(suffix)"
    }

    // MARK: - Private (Unlocked — must be called within core.withLock)

    private func tokenSpansUnlocked(
        fingerprintKey: String, sourceUnitId: String, normalizedToken: String? = nil
    ) throws -> [TokenSpan] {
        var sql = """
            SELECT fingerprint_key, source_unit_id, normalized_token,
                   start_offset_utf16, end_offset_utf16
            FROM token_spans WHERE fingerprint_key = ? AND source_unit_id = ?
        """
        var params = [fingerprintKey, sourceUnitId]
        if let token = normalizedToken {
            sql += " AND normalized_token = ?"
            params.append(token)
        }
        // Compatibility expansions share source offsets; retain token order.
        sql += " ORDER BY start_offset_utf16 ASC, rowid ASC"

        return try core.query(sql, params: params) { row in
            TokenSpan(
                bookFingerprintKey: row.text(0),
                normalizedToken: row.text(2),
                startOffsetUTF16: Int(row.int64(3)),
                endOffsetUTF16: Int(row.int64(4)),
                sourceUnitId: row.text(1)
            )
        }
    }

    private func findAllMatchOffsetsUnlocked(
        fingerprintKey: String, sourceUnitId: String, queryGroups: [[String]]
    ) throws -> [(start: Int, end: Int)] {
        guard let firstGroup = queryGroups.first, let firstToken = firstGroup.first else { return [] }
        if queryGroups.count == 1, firstGroup.count == 1 {
            return try tokenSpansUnlocked(fingerprintKey: fingerprintKey,
                sourceUnitId: sourceUnitId, normalizedToken: firstToken)
                .map { ($0.startOffsetUTF16, $0.endOffsetUTF16) }
        }

        // FTS5 quotes each group as a phrase. Reconstruct those same adjacent
        // token sequences from the ORIGINAL span map, not merely the next
        // occurrence of each word (which could select an unrelated passage).
        let spans = try tokenSpansUnlocked(fingerprintKey: fingerprintKey, sourceUnitId: sourceUnitId)
        func phraseEnd(_ group: [String], at start: Int) -> Int? {
            guard start >= 0, start + group.count <= spans.count else { return nil }
            for (offset, token) in group.enumerated() {
                guard spans[start + offset].normalizedToken == token else { return nil }
            }
            return start + group.count - 1
        }

        let maxTokenGap = 50
        var results: [(start: Int, end: Int)] = []
        for start in spans.indices where spans[start].normalizedToken == firstToken {
            guard var last = phraseEnd(firstGroup, at: start) else { continue }
            var valid = true
            for group in queryGroups.dropFirst() {
                let previousEnd = spans[last].endOffsetUTF16
                var next: Int?
                var candidate = last + 1
                while candidate < spans.count,
                      spans[candidate].startOffsetUTF16 - previousEnd <= maxTokenGap {
                    if let end = phraseEnd(group, at: candidate) {
                        next = end
                        break
                    }
                    candidate += 1
                }
                guard let next else { valid = false; break }
                last = next
            }
            if valid {
                results.append((spans[start].startOffsetUTF16, spans[last].endOffsetUTF16))
            }
        }
        return results
    }

    private func fetchSourceTextUnlocked(fingerprintKey: String, sourceUnitId: String)
        throws -> (text: String, sectionBreaks: [Int])? {
        let sql = """
            SELECT original_text, section_breaks FROM source_texts
            WHERE fingerprint_key = ? AND source_unit_id = ?
            """
        return try core.query(sql, params: [fingerprintKey, sourceUnitId]) { row in
            (text: row.text(0), sectionBreaks: row.text(1).split(separator: ",").compactMap { Int($0) })
        }.first
    }
}
