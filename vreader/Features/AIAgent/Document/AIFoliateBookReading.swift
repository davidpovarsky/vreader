// Purpose: What a live Kindle page script can supply beyond the section on screen: the text of
// other sections, and the exact place (CFI) of a quotation anywhere in the book.

import Foundation

struct AIFoliateSectionText: Sendable, Equatable {
    let index: Int
    let cfi: String
    let text: String
}

struct AIFoliateMatch: Sendable, Equatable {
    let sectionIndex: Int
    let cfi: String
    let before: String
    let match: String
    let after: String
}

/// Implemented by the reader that owns the page; the provider holds it weakly.
@MainActor
protocol AIFoliateBookReading: AnyObject {
    func sectionTexts(_ indexes: [Int]) async throws -> [AIFoliateSectionText]
    /// Matches in reading order. `exact` compares letters and marks as written; otherwise case
    /// and vowel points are ignored. White space always counts as one space.
    /// `lastSection` nil searches the whole book.
    func matches(_ query: String, exact: Bool, lastSection: Int?, limit: Int) async throws -> [AIFoliateMatch]
}
