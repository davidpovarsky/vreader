#if canImport(UIKit)
import Foundation

struct ReadrNarrationNavigationKey: Equatable {
    let spanIndex: Int
    let sentence: NSRange?
}

extension ReadrNarrationCursor {
    func navigationKey(at offset: Int) -> ReadrNarrationNavigationKey? {
        guard let index = context.navigationSpans.firstIndex(where: { $0.rangeUTF16.contains(offset) }) else { return nil }
        let span = context.navigationSpans[index]
        return .init(spanIndex: index, sentence: span.supportsTextQuote && span.locator.page == nil
            ? sentenceRange(at: offset) : nil)
    }

    func navigationLocator(at offset: Int) -> Locator? {
        guard let span = context.navigationSpans.first(where: { $0.rangeUTF16.contains(offset) }),
              span.rangeUTF16.lowerBound >= 0, span.rangeUTF16.upperBound <= lengthUTF16 else { return nil }
        let source = span.locator
        if let page = source.page { return Locator(bookFingerprint: source.bookFingerprint, page: page) }
        guard let href = source.href else { return nil }
        guard span.supportsTextQuote else {
            return Locator.validated(bookFingerprint: source.bookFingerprint, href: href, progression: 0)
        }
        guard let sentence = sentenceRange(at: offset) else { return nil }
        let lower = max(sentence.location, span.rangeUTF16.lowerBound)
        let upper = min(NSMaxRange(sentence), span.rangeUTF16.upperBound)
        guard lower < upper, let quoteRange = Range(NSRange(location: lower, length: upper - lower), in: text),
              let resourceRange = Range(NSRange(location: span.rangeUTF16.lowerBound,
                length: span.rangeUTF16.count), in: text) else { return nil }
        let quote = String(text[quoteRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        let resourceText = String(text[resourceRange])
        let quoteStart = (text as NSString).range(of: quote, options: .literal,
            range: NSRange(location: lower, length: upper - lower)).location
        guard quoteStart != NSNotFound else { return nil }
        let local = quoteStart - span.rangeUTF16.lowerBound
        let localEnd = local + quote.utf16.count
        let sourceText = resourceText as NSString
        let beforeRange = Range(NSRange(location: max(0, local - 64), length: min(64, local)), in: resourceText)
        let afterRange = Range(NSRange(location: localEnd, length: min(64, sourceText.length - localEnd)), in: resourceText)
        let before = beforeRange.map { String(resourceText[$0]) }
        let after = afterRange.map { String(resourceText[$0]) }
        guard ReadrNarrationQuote.uniqueOffset(quote, in: resourceText, before: before, after: after) == local else { return nil }
        return Locator.validated(bookFingerprint: source.bookFingerprint, href: href,
            textQuote: quote, textContextBefore: before, textContextAfter: after)
    }
}
#endif
