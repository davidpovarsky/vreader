// Purpose: Immutable data structures for TXT chapter indexing.
// A chapter is defined by byte offset range in the file, enabling lazy content loading.
//
// Key decisions:
// - Byte offsets (Int64) instead of character offsets — format-agnostic, works with any encoding.
// - Codable for JSON persistence (WI-3).
// - Sendable for safe cross-actor use.
// - UTF-16 fields (-1 default) populated lazily by WI-4 offset translation layer.
//
// @coordinates-with: TXTChapterIndexBuilder.swift, TXTService.swift

import Foundation

/// A chapter discovered by streaming the file.
struct TXTChapter: Codable, Sendable, Equatable {
    /// Zero-based chapter index.
    let index: Int
    /// Chapter title (trimmed match text or synthetic "Chapter N").
    let title: String
    /// Inclusive start byte offset in the file.
    let startByte: Int64
    /// Exclusive end byte offset in the file.
    let endByte: Int64
    /// Cumulative UTF-16 offset of this chapter's start. -1 until populated.
    var globalStartUTF16: Int = -1
    /// UTF-16 length of this chapter's decoded text. -1 until populated.
    var textLengthUTF16: Int = -1
    /// Set on the first chapter by the index builders: true when they inserted
    /// it for the text before the first detected heading. nil in indexes saved
    /// before this flag existed.
    var isInsertedPreface: Bool? = nil
    /// true when the builders split a text without headings and made up the
    /// title. nil for detected headings and in indexes saved before this flag.
    var isGeneratedTitle: Bool? = nil

    /// Raw title stored for an inserted preface. It is a stable marker in saved
    /// indexes, never display text; show `displayTitle` instead.
    static let prefaceMarker = "前言"

    /// Whether this chapter is the inserted preface, including saved indexes
    /// that only have the marker title.
    var isPreface: Bool {
        isInsertedPreface ?? (index == 0 && title == Self.prefaceMarker)
    }

    /// Raw title stored for a generated chapter. Never display text.
    static func generatedTitle(at index: Int) -> String { "Chapter \(index + 1)" }

    /// Title for the interface. A detected heading is shown as written.
    var displayTitle: String {
        if isPreface { return String(localized: "Preface") }
        if isGeneratedTitle == true { return localizedGeneratedTitle }
        return title
    }

    /// Title for the interface when the chapter's own text is at hand. It
    /// settles chapters without flags: a detected heading always opens its
    /// chapter, a made-up title does not.
    func displayTitle(bodyStart: String?) -> String {
        guard isInsertedPreface == nil, isGeneratedTitle == nil, let bodyStart else {
            return displayTitle
        }
        let ignored = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FEFF}"))
        if bodyStart.trimmingCharacters(in: ignored).hasPrefix(title) { return title }
        return title == Self.generatedTitle(at: index) ? localizedGeneratedTitle : displayTitle
    }

    private var localizedGeneratedTitle: String {
        String(localized: "Chapter \(String(index + 1))")
    }
}

/// Immutable chapter index for a TXT file.
struct TXTChapterIndex: Codable, Sendable, Equatable {
    /// Ordered list of chapters covering the entire file.
    let chapters: [TXTChapter]
    /// Total file size in bytes.
    let totalBytes: Int64
    /// Detected encoding name (e.g. "UTF-8", "GBK").
    let detectedEncoding: String
    /// Total UTF-16 code unit count of the full file text. 0 until populated.
    var totalTextLengthUTF16: Int = 0

    /// Whether the index has no chapters.
    var isEmpty: Bool { chapters.isEmpty }
    /// Number of chapters.
    var count: Int { chapters.count }

    /// Returns the title at the given index, or nil if out of bounds.
    func title(at index: Int) -> String? {
        guard index >= 0, index < chapters.count else { return nil }
        return chapters[index].title
    }
}
