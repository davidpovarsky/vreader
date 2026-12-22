import Foundation

struct ReadrNarrationChapter: Equatable, Sendable {
    let title: String
    /// Actual chapter bounds in the exact text supplied to startSpeaking.
    let rangeUTF16: Range<Int>
}

struct ReadrNarrationNavigationSpan: Equatable, Sendable {
    let rangeUTF16: Range<Int>
    let locator: Locator
    /// Legacy renderers may navigate only to the real resource boundary.
    var supportsTextQuote = true
}

struct ReadrNarrationSourceContext: Equatable, Sendable {
    var bookKey: String? = nil
    var title: String? = nil
    /// Book-global origin of the supplied text, only when the engine knows it.
    /// Nil means text-only selection; zero is not a substitute for unknown.
    var documentOffsetUTF16: Int? = nil
    var chapters: [ReadrNarrationChapter] = []
    var isSelection = false
    var navigationSpans: [ReadrNarrationNavigationSpan] = []
    var positionNotice: String? = nil
    var initialLocator: Locator? = nil

    static let unlocated = ReadrNarrationSourceContext()
}

enum ReadrNarrationSleepMode: Equatable, Sendable {
    case off
    case after(minutes: Int)
    case endOfChapter

    static let minuteOptions = [5, 10, 15, 30, 45, 60]
}

/// A narration that read its text to the end: which book, and where in it the text ended.
struct ReadrNarrationEnd: Equatable, Sendable {
    let bookKey: String?
    let title: String?
    /// Nil for text without a place in its book, as a selection.
    let documentEndUTF16: Int?
    /// Tells two ends at the same place apart.
    let serial: Int
}
