#if canImport(UIKit)
import PDFKit

/// Resolves evidence against the live document using public PDFKit APIs only.
@MainActor
enum ReadrPDFNavigationResolver {
    static func selection(for target: ReadrPDFTextTarget, in connection: ReadrPDFViewConnection) -> PDFSelection? {
        guard connection.capabilities.canSelectText,
              let document = connection.pdfView?.document,
              target.pageIndex >= 0, target.pageIndex < document.pageCount,
              let page = document.page(at: target.pageIndex), let text = page.string,
              let range = target.validatedRange(in: text),
              range.location < page.numberOfCharacters,
              range.length <= page.numberOfCharacters - range.location else { return nil }
        // PDFPage.selection(for:) raises an Objective-C exception for a zero
        // or out-of-bounds range; every bound has been checked above.
        guard let selection = page.selection(for: range),
              selection.string?.utf16.elementsEqual(target.expectedText.utf16) == true else { return nil }
        return selection
    }

    static func destination(for target: ReadrPDFDestinationTarget,
                            in connection: ReadrPDFViewConnection) -> PDFDestination? {
        guard connection.documentIdentity == target.documentIdentity,
              let document = connection.pdfView?.document,
              target.pageIndex >= 0, target.pageIndex < document.pageCount,
              let page = document.page(at: target.pageIndex),
              target.point.x.isFinite, target.point.y.isFinite,
              target.zoom.isFinite, target.zoom >= 0 else { return nil }
        let destination = PDFDestination(page: page, at: target.point)
        // Native zero means preserve the existing zoom, not an invalid target.
        destination.zoom = target.zoom
        return destination
    }
}
#endif
