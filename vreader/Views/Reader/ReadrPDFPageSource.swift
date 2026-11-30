#if canImport(UIKit)
import Foundation
import PDFKit

/// One original PDF page, without whitespace rewriting or a synthetic flat
/// document offset. This value is also the text renderer's selection identity.
struct ReadrPDFPageSource: Identifiable, Sendable, Equatable {
    let documentIdentity: UUID
    let pageIndex: Int
    let text: String
    let textSHA256: String
    var id: String { "\(documentIdentity):\(pageIndex):\(textSHA256)" }
    var lengthUTF16: Int { (text as NSString).length }
    var hasReadableText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    init(documentIdentity: UUID, pageIndex: Int, text: String) {
        self.documentIdentity = documentIdentity
        self.pageIndex = pageIndex
        self.text = text
        self.textSHA256 = ReadrPDFSourceDigest.sha256(text)
    }

    @MainActor
    static func capture(pageIndex: Int, connection: ReadrPDFViewConnection) -> Self? {
        guard connection.capabilities.canReadText, let identity = connection.documentIdentity,
              let document = connection.pdfView?.document,
              pageIndex >= 0, pageIndex < document.pageCount,
              let page = document.page(at: pageIndex) else { return nil }
        return Self(documentIdentity: identity, pageIndex: pageIndex, text: page.string ?? "")
    }

    func target(for range: NSRange) -> ReadrPDFTextTarget? {
        guard range.location != NSNotFound, range.location >= 0, range.length > 0,
              range.location < lengthUTF16, range.length <= lengthUTF16 - range.location else { return nil }
        return ReadrPDFTextTarget(pageIndex: pageIndex,
            range: UTF16Range(startUTF16: range.location, endUTF16: range.location + range.length),
            expectedText: (text as NSString).substring(with: range), pageTextSHA256: textSHA256)
    }

    @MainActor
    func livePage(in connection: ReadrPDFViewConnection) -> PDFPage? {
        guard connection.capabilities.canReadText, connection.documentIdentity == documentIdentity,
              let document = connection.pdfView?.document, pageIndex >= 0, pageIndex < document.pageCount,
              let page = document.page(at: pageIndex),
              ReadrPDFSourceDigest.sha256(page.string ?? "") == textSHA256 else { return nil }
        return page
    }

    /// A nearest-character answer is insufficient. The destination must fall
    /// inside a real glyph whose native selection has the same raw source text.
    @MainActor
    func offset(at point: CGPoint, connection: ReadrPDFViewConnection) -> Int? {
        guard point.x.isFinite, point.y.isFinite, let page = livePage(in: connection) else { return nil }
        let index = page.characterIndex(at: point)
        guard index >= 0, index < lengthUTF16, index < page.numberOfCharacters else { return nil }
        let bounds = page.characterBounds(at: index)
        guard !bounds.isEmpty, !bounds.isNull, bounds.contains(point) else { return nil }
        let range = (text as NSString).rangeOfComposedCharacterSequence(at: index)
        guard range.length > 0, range.location < page.numberOfCharacters,
              range.length <= page.numberOfCharacters - range.location,
              let selection = page.selection(for: range), let native = selection.string,
              native.utf16.elementsEqual((text as NSString).substring(with: range).utf16) else { return nil }
        return range.location
    }

    @MainActor
    func destination(offsetUTF16: Int, zoom: CGFloat, connection: ReadrPDFViewConnection) -> PDFDestination? {
        guard offsetUTF16 >= 0, offsetUTF16 <= lengthUTF16, lengthUTF16 > 0,
              zoom.isFinite, zoom >= 0, let page = livePage(in: connection) else { return nil }
        let index = min(offsetUTF16, lengthUTF16 - 1)
        guard index < page.numberOfCharacters else { return nil }
        let range = (text as NSString).rangeOfComposedCharacterSequence(at: index)
        guard range.length > 0, range.location < page.numberOfCharacters,
              range.length <= page.numberOfCharacters - range.location,
              let native = page.selection(for: range)?.string,
              native.utf16.elementsEqual((text as NSString).substring(with: range).utf16) else { return nil }
        let bounds = page.characterBounds(at: index)
        guard !bounds.isNull, !bounds.isEmpty, bounds.origin.x.isFinite, bounds.origin.y.isFinite else { return nil }
        let destination = PDFDestination(page: page, at: CGPoint(x: bounds.minX, y: bounds.maxY))
        destination.zoom = zoom
        return destination
    }
}
#endif
