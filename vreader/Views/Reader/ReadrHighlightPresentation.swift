import Foundation

/// A repeated tap on the same unchanged highlight is a fresh presentation.
struct ReadrHighlightLookupSnapshot: Equatable {
    let content: HighlightPopoverContent?
    let revision: UInt64
}

struct ReadrHighlightSheetPresentation: Identifiable {
    let id: UUID
    let content: HighlightPopoverContent
    let lookupRevision: UInt64
}
