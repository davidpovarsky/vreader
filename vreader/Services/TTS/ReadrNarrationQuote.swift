import Foundation

enum ReadrNarrationQuote {
    /// Exact quote plus optional native context; multiple surviving matches
    /// remain ambiguous. Never turn a repeated phrase into a guessed offset.
    static func uniqueOffset(_ quote: String, in text: String, before: String?, after: String?) -> Int? {
        guard !quote.isEmpty else { return nil }
        let source = text as NSString
        var search = NSRange(location: 0, length: source.length)
        var found: Int?
        while search.length > 0 {
            let match = source.range(of: quote, options: .literal, range: search)
            guard match.location != NSNotFound else { break }
            let beforeMatches = before.map { context in
                let count = context.utf16.count
                return match.location >= count && source.compare(context, options: .literal,
                    range: NSRange(location: match.location - count, length: count)) == .orderedSame
            } ?? true
            let afterMatches = after.map { context in
                let count = context.utf16.count
                return NSMaxRange(match) <= source.length - count
                    && source.compare(context, options: .literal,
                        range: NSRange(location: NSMaxRange(match), length: count)) == .orderedSame
            } ?? true
            if beforeMatches && afterMatches {
                guard found == nil else { return nil }
                found = match.location
            }
            let next = match.location + 1
            search = NSRange(location: next, length: source.length - next)
        }
        return found
    }
}
