// Purpose: Base writing direction for native TXT/Markdown text, taken from the
// CONTENT of each paragraph and never from the interface language.
//
// UIKit resolves `.natural` direction and alignment from the app language, so
// an English book in the Hebrew interface was laid out right-to-left (and a
// Hebrew book in the English interface left-to-right).
//
// Key decisions:
// - The first strong character decides (Unicode bidi rules P2/P3), unless the
//   paragraph is clearly in the other direction: at least twice as many words.
//   A Hebrew sentence may open with "PDF" or a foreign name.
// - A paragraph without a strong character (blank, "* * *", "12") follows the
//   paragraph before it, or the first resolved paragraph at the top of a text.
// - Attributes only. Characters, UTF-16 offsets and line breaks are unchanged,
//   so locators, selections, highlights and pagination stay valid.
// - A style that already names a direction is kept (Markdown code is LTR).
//
// @coordinates-with: TXTAttributedStringBuilder.swift,
//   MDAttributedStringRenderer.swift, BilingualAttributedStringComposer.swift,
//   NativeTextPagedView.swift

#if canImport(UIKit)
import UIKit

enum ReaderParagraphDirection {

    /// Consecutive paragraphs that share one direction (terminators included).
    struct Span: Equatable {
        var range: NSRange
        let direction: NSWritingDirection
    }

    // MARK: - Detection

    /// Direction of one paragraph, or nil when it has no strong character.
    static func direction(of paragraph: String) -> NSWritingDirection? {
        var tally = WordTally()
        for scalar in paragraph.unicodeScalars { tally.add(scalar) }
        return tally.direction
    }

    /// Counts each word once, by its first strong character, so that a long
    /// link or a run of Latin letters does not outweigh the words around it.
    private struct WordTally {
        private var first: NSWritingDirection?
        private var leftToRight = 0
        private var rightToLeft = 0
        private var wordIsCounted = false

        mutating func add(_ scalar: Unicode.Scalar) {
            switch scalar.value {
            case 0x09, 0x20, 0xA0, 0x2028:
                wordIsCounted = false
            default:
                guard !wordIsCounted, let strong = ReaderParagraphDirection.strongDirection(of: scalar) else { return }
                wordIsCounted = true
                if first == nil { first = strong }
                if strong == .rightToLeft { rightToLeft += 1 } else { leftToRight += 1 }
            }
        }

        /// The first strong character decides unless the other direction has at
        /// least twice as many words: "PDF" may open a Hebrew sentence.
        var direction: NSWritingDirection? {
            switch first {
            case .leftToRight? where rightToLeft >= 2 * leftToRight: return .rightToLeft
            case .rightToLeft? where leftToRight >= 2 * rightToLeft: return .leftToRight
            default: return first
            }
        }
    }

    /// Covers the whole text with direction spans, in order. Empty when the
    /// text has no strong character at all.
    static func spans(in text: String) -> [Span] {
        var spans: [Span] = []
        var tally = WordTally()
        var paragraphStart = 0
        var offset = 0

        func extendLast(to end: Int) {
            guard let last = spans.last else { return }
            spans[spans.count - 1].range.length = end - last.range.location
        }

        func closeParagraph() {
            if let direction = tally.direction {
                if spans.last?.direction == direction {
                    extendLast(to: offset)
                } else {
                    // Neutral paragraphs above belong to the previous span, or
                    // to this one at the top of the text.
                    let start = spans.isEmpty ? 0 : paragraphStart
                    extendLast(to: start)
                    spans.append(Span(
                        range: NSRange(location: start, length: offset - start),
                        direction: direction))
                }
            }
            tally = WordTally()
            paragraphStart = offset
        }

        for scalar in text.unicodeScalars {
            offset += scalar.value > 0xFFFF ? 2 : 1
            switch scalar.value {
            case 0x0A, 0x0D, 0x2029:
                closeParagraph()
            default:
                tally.add(scalar)
            }
        }
        closeParagraph()
        extendLast(to: offset)
        return spans
    }

    /// Bidi classes L and R/AL. Digits, punctuation, spaces, symbols and
    /// combining marks are not strong.
    private static func strongDirection(of scalar: Unicode.Scalar) -> NSWritingDirection? {
        switch scalar.value {
        case 0x41...0x5A, 0x61...0x7A, 0x200E:
            return .leftToRight
        case 0x00...0x7F:
            return nil
        case 0x200F, 0x061C:
            return .rightToLeft
        case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF,
             0x10800...0x10FFF, 0x1E800...0x1EFFF:
            return isLetter(scalar) ? .rightToLeft : nil
        default:
            return isLetter(scalar) ? .leftToRight : nil
        }
    }

    private static func isLetter(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter:
            return true
        default:
            return false
        }
    }

    // MARK: - Styling

    /// A copy of `style` with an explicit direction. A one-sided alignment
    /// moves to the reading side; `.justified` and `.center` stay as they are.
    static func style(
        _ style: NSParagraphStyle?, directed direction: NSWritingDirection
    ) -> NSParagraphStyle {
        let result = (style?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        result.baseWritingDirection = direction
        switch result.alignment {
        case .natural, .left, .right:
            result.alignment = direction == .rightToLeft ? .right : .left
        default:
            break
        }
        return result
    }

    /// Gives every paragraph the direction of its own content.
    static func apply(to attributed: NSMutableAttributedString) {
        for span in spans(in: attributed.string) {
            var updates: [(style: NSParagraphStyle, range: NSRange)] = []
            attributed.enumerateAttribute(.paragraphStyle, in: span.range) { value, range, _ in
                let existing = value as? NSParagraphStyle
                if let existing, existing.baseWritingDirection != .natural { return }
                updates.append((style(existing, directed: span.direction), range))
            }
            for update in updates {
                attributed.addAttribute(.paragraphStyle, value: update.style, range: update.range)
            }
        }
    }
}
#endif
