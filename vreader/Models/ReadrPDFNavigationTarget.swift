import Foundation
import CryptoKit

/// Transient evidence from the existing FTS source page. These offsets never
/// enter Locator's TXT fields or change its canonical hash/schema.
struct ReadrPDFTextTarget: Sendable, Equatable {
    let pageIndex: Int
    let range: UTF16Range
    let expectedText: String
    let pageTextSHA256: String

    func validatedRange(in pageText: String) -> NSRange? {
        guard pageIndex >= 0, range.startUTF16 >= 0, range.endUTF16 > range.startUTF16,
              !expectedText.isEmpty else { return nil }
        let result = NSRange(location: range.startUTF16, length: range.endUTF16 - range.startUTF16)
        guard let literal = ReadrPDFTextSlice.literal(in: pageText, range: result),
              literal.utf16.elementsEqual(expectedText.utf16),
              ReadrPDFSourceDigest.sha256(pageText) == pageTextSHA256 else { return nil }
        return result
    }

    /// Adapt Readr's TextRangeConvert.characterOffset (acfa21a0, MIT) exactly
    /// before returning to VReader's UTF-16 speech-string coordinate space.
    /// An unrepresentable Character boundary is unavailable, never rounded.
    func narrationUTF16Offset(in pageText: String) -> Int? {
        guard let nativeRange = validatedRange(in: pageText),
              let insertion = Range(NSRange(location: nativeRange.location, length: 0), in: pageText) else { return nil }
        let characterOffset = pageText.distance(from: pageText.startIndex, to: insertion.lowerBound)
        guard let index = pageText.index(pageText.startIndex, offsetBy: characterOffset,
                                         limitedBy: pageText.endIndex) else { return nil }
        let offset = index.utf16Offset(in: pageText)
        guard offset == nativeRange.location else { return nil }
        return offset
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.pageIndex == rhs.pageIndex && lhs.range.startUTF16 == rhs.range.startUTF16
            && lhs.range.endUTF16 == rhs.range.endUTF16
            && lhs.expectedText.utf16.elementsEqual(rhs.expectedText.utf16)
            && lhs.pageTextSHA256 == rhs.pageTextSHA256
    }
}

enum ReadrPDFTextSlice {
    /// Accept Unicode scalar boundaries, including boundaries beside niqqud
    /// inside a grapheme. Reject half of a surrogate pair before it can be
    /// repaired to a replacement character and mistaken for literal source.
    static func literal(in text: String, range: NSRange) -> String? {
        let units = text.utf16
        let length = units.count
        guard range.location >= 0, range.location < length, range.length > 0,
              range.length <= length - range.location else { return nil }
        let start = units.index(units.startIndex, offsetBy: range.location)
        let end = units.index(start, offsetBy: range.length)
        return String(units[start..<end])
    }
}

/// PDF page-space values from this reader's actual native document. The
/// ephemeral identity prevents applying an old outline to a replacement PDF.
struct ReadrPDFDestinationTarget: Sendable, Equatable {
    let documentIdentity: UUID
    let pageIndex: Int
    let point: CGPoint
    let zoom: CGFloat
}

/// Saved annotation geometry travels with its original book/page and quote.
/// It is revalidated against the live PDF before becoming a text-range target.
struct ReadrPDFAnnotationTarget: Sendable, Equatable {
    let bookFingerprintKey: String
    let pageIndex: Int
    let anchor: AnnotationAnchor
    let expectedText: String
}

enum ReadrPDFSourceDigest {
    static func sha256(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

enum ReadrPDFNavigationRequest {
    private static let textKey = "readrPDFTextTarget"
    private static let destinationKey = "readrPDFDestinationTarget"
    private static let annotationKey = "readrPDFAnnotationTarget"
    /// Present when the jump came from the search panel, in any format.
    static let searchHitKey = "readrSearchHit"

    static func userInfo(target: ReadrPDFTextTarget?, readerToken: UUID?) -> [AnyHashable: Any] {
        var result: [AnyHashable: Any] = [:]
        if let target { result[textKey] = target }
        if let readerToken { result["readerToken"] = readerToken }
        return result
    }

    static func userInfo(target: ReadrPDFDestinationTarget, readerToken: UUID?) -> [AnyHashable: Any] {
        var result: [AnyHashable: Any] = [destinationKey: target]
        if let readerToken { result["readerToken"] = readerToken }
        return result
    }

    static func userInfo(annotation: HighlightRecord, readerToken: UUID?) -> [AnyHashable: Any] {
        var result = ReadrReaderEventTarget.userInfo(readerToken: readerToken) ?? [:]
        if let anchor = annotation.anchor, let page = annotation.locator.page {
            // Preserve malformed anchors too: an attempted exact request must
            // report page-level fallback instead of silently guessing a quote.
            result[annotationKey] = ReadrPDFAnnotationTarget(
                bookFingerprintKey: annotation.locator.bookFingerprint.canonicalKey,
                pageIndex: page, anchor: anchor, expectedText: annotation.selectedText)
        }
        return result
    }

    static func textTarget(from notification: Notification) -> ReadrPDFTextTarget? {
        notification.userInfo?[textKey] as? ReadrPDFTextTarget
    }

    static func destinationTarget(from notification: Notification) -> ReadrPDFDestinationTarget? {
        notification.userInfo?[destinationKey] as? ReadrPDFDestinationTarget
    }

    static func annotationTarget(from notification: Notification) -> ReadrPDFAnnotationTarget? {
        notification.userInfo?[annotationKey] as? ReadrPDFAnnotationTarget
    }
}
