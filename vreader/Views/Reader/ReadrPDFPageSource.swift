#if canImport(UIKit)
import CoreGraphics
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
        // The mounted PDFKit page can include recognition results. Inspect
        // the original PDF stream before exposing a source-text projection.
        let hasEmbeddedText = connection.originalPageReference(at: pageIndex).map {
            ReadrPDFEmbeddedTextScan()?.containsText(on: $0) ?? false
        } ?? false
        let text = hasEmbeddedText ? page.string ?? "" : ""
        return Self(documentIdentity: identity, pageIndex: pageIndex, text: text)
    }

    func target(for range: NSRange) -> ReadrPDFTextTarget? {
        guard range.location != NSNotFound, range.location >= 0, range.length > 0,
              range.location < lengthUTF16, range.length <= lengthUTF16 - range.location else { return nil }
        return ReadrPDFTextTarget(pageIndex: pageIndex,
            range: UTF16Range(startUTF16: range.location, endUTF16: range.location + range.length),
            expectedText: (text as NSString).substring(with: range), pageTextSHA256: textSHA256)
    }

    @MainActor
    func originalPage(in connection: ReadrPDFViewConnection) -> PDFPage? {
        guard connection.capabilities.canReadText, connection.documentIdentity == documentIdentity,
              let document = connection.pdfView?.document,
              pageIndex >= 0, pageIndex < document.pageCount else { return nil }
        return document.page(at: pageIndex)
    }

    @MainActor
    func livePage(in connection: ReadrPDFViewConnection) -> PDFPage? {
        guard let page = originalPage(in: connection),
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
    func glyphBounds(offsetUTF16: Int, connection: ReadrPDFViewConnection) -> CGRect? {
        guard offsetUTF16 >= 0, offsetUTF16 <= lengthUTF16, lengthUTF16 > 0,
              let page = livePage(in: connection) else { return nil }
        let index = min(offsetUTF16, lengthUTF16 - 1)
        guard index < page.numberOfCharacters else { return nil }
        let range = (text as NSString).rangeOfComposedCharacterSequence(at: index)
        guard range.length > 0, range.location < page.numberOfCharacters,
              range.length <= page.numberOfCharacters - range.location,
              let native = page.selection(for: range)?.string,
              native.utf16.elementsEqual((text as NSString).substring(with: range).utf16) else { return nil }
        let bounds = page.characterBounds(at: index)
        guard !bounds.isNull, !bounds.isEmpty, bounds.origin.x.isFinite, bounds.origin.y.isFinite else { return nil }
        return bounds
    }
}

private final class ReadrPDFEmbeddedTextScan {
    private let operators: CGPDFOperatorTableRef
    private var activeForms = Set<CGPDFStreamRef>()
    private var currentResources: CGPDFDictionaryRef?
    private var foundText = false

    init?() {
        guard let table = CGPDFOperatorTableCreate() else { return nil }
        operators = table
        let showString: CGPDFOperatorCallback = { scanner, info in
            guard let scan = ReadrPDFEmbeddedTextScan.context(info), !scan.foundText else { return }
            var string: CGPDFStringRef?
            if CGPDFScannerPopString(scanner, &string), let string {
                scan.foundText = CGPDFStringGetLength(string) > 0
            }
        }
        CGPDFOperatorTableSetCallback(operators, "Tj", showString)
        CGPDFOperatorTableSetCallback(operators, "'", showString)
        CGPDFOperatorTableSetCallback(operators, "\"", showString)
        CGPDFOperatorTableSetCallback(operators, "TJ") { scanner, info in
            guard let scan = ReadrPDFEmbeddedTextScan.context(info), !scan.foundText else { return }
            var array: CGPDFArrayRef?
            guard CGPDFScannerPopArray(scanner, &array), let array else { return }
            for index in 0..<CGPDFArrayGetCount(array) {
                var string: CGPDFStringRef?
                if CGPDFArrayGetString(array, index, &string), let string, CGPDFStringGetLength(string) > 0 {
                    scan.foundText = true
                    return
                }
            }
        }
        CGPDFOperatorTableSetCallback(operators, "Do") { scanner, info in
            guard let scan = ReadrPDFEmbeddedTextScan.context(info), !scan.foundText else { return }
            var name: UnsafePointer<CChar>?
            guard CGPDFScannerPopName(scanner, &name), let name else { return }
            let parent = CGPDFScannerGetContentStream(scanner)
            guard let object = CGPDFContentStreamGetResource(parent, "XObject", name) else { return }
            var stream: CGPDFStreamRef?
            guard CGPDFObjectGetValue(object, .stream, &stream), let stream else { return }
            scan.scanForm(stream, parent: parent)
        }
    }

    deinit { CGPDFOperatorTableRelease(operators) }

    func containsText(on page: CGPDFPage) -> Bool {
        scan(CGPDFContentStreamCreateWithPage(page), resources: Self.pageResources(page.dictionary))
        return foundText
    }

    private func scanForm(_ stream: CGPDFStreamRef, parent: CGPDFContentStreamRef) {
        guard activeForms.count < 64, let dictionary = CGPDFStreamGetDictionary(stream) else { return }
        var subtype: UnsafePointer<CChar>?
        guard CGPDFDictionaryGetName(dictionary, "Subtype", &subtype), let subtype,
              String(cString: subtype) == "Form", activeForms.insert(stream).inserted else { return }
        defer { activeForms.remove(stream) }
        var resources: CGPDFDictionaryRef?
        CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources)
        guard let effective = resources ?? currentResources else { return }
        scan(CGPDFContentStreamCreateWithStream(stream, effective, parent), resources: effective)
    }

    private func scan(_ stream: CGPDFContentStreamRef, resources: CGPDFDictionaryRef?) {
        let previous = currentResources
        currentResources = resources
        let scanner = CGPDFScannerCreate(stream, operators, Unmanaged.passUnretained(self).toOpaque())
        defer {
            CGPDFScannerRelease(scanner)
            CGPDFContentStreamRelease(stream)
            currentResources = previous
        }
        _ = CGPDFScannerScan(scanner)
    }

    private static func pageResources(_ initialPage: CGPDFDictionaryRef?) -> CGPDFDictionaryRef? {
        var parent = initialPage
        var visited = Set<CGPDFDictionaryRef>()
        while let dictionary = parent, visited.insert(dictionary).inserted {
            var resources: CGPDFDictionaryRef?
            if CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources) { return resources }
            parent = nil
            _ = CGPDFDictionaryGetDictionary(dictionary, "Parent", &parent)
        }
        return nil
    }

    private static func context(_ info: UnsafeMutableRawPointer?) -> ReadrPDFEmbeddedTextScan? {
        info.map { Unmanaged<ReadrPDFEmbeddedTextScan>.fromOpaque($0).takeUnretainedValue() }
    }
}
#endif
