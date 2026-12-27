#if canImport(UIKit)
import Foundation
import PDFKit

/// TextKit already selected a literal range in the active PDF source text.
/// PDFKit must independently prove any original-page annotation geometry.
@MainActor
struct ReadrPDFReflowSelection {
    let selectedText: String
    let snapshot: ReadrPDFSelectionSnapshot?

    static func capture(
        _ info: TextSelectionInfo, source: ReadrPDFPageSource,
        connection: ReadrPDFViewConnection,
        resolveNative: @MainActor (ReadrPDFTextTarget, ReadrPDFViewConnection) -> PDFSelection?
            = ReadrPDFNavigationResolver.selection
    ) -> Self? {
        guard connection.capabilities.canSelectText,
              let view = connection.pdfView, let document = view.document,
              !document.isLocked, document.allowsCopying,
              source.livePage(in: connection) != nil,
              info.startUTF16 >= 0, info.endUTF16 > info.startUTF16,
              info.endUTF16 <= source.lengthUTF16,
              let target = source.target(for: NSRange(location: info.startUTF16,
                  length: info.endUTF16 - info.startUTF16)),
              info.selectedText.utf16.elementsEqual(target.expectedText.utf16),
              !target.expectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }

        let snapshot = resolveNative(target, connection).flatMap { selection -> ReadrPDFSelectionSnapshot? in
            if let page = source.livePage(in: connection) {
                let model = ReadrPDFPageGeometry.model(for: page)
                if model.isRepaired {
                    guard let range = target.validatedRange(in: model.text),
                          let span = model.span(for: range) else { return nil }
                    return ReadrPDFSelectionSnapshot.capture(span: span, selection: selection, on: page, in: view)
                }
            }
            guard let capture = ReadrPDFSelectionSnapshot.capture(selection: selection, in: view),
                  capture.selectedText.utf16.elementsEqual(target.expectedText.utf16) else { return nil }
            return capture
        }
        return Self(selectedText: target.expectedText, snapshot: snapshot)
    }

    func request(token: UUID, readerToken: UUID?) -> SelectionPopoverRequestPayload {
        .tokenBacked(text: selectedText, requestToken: token, readerToken: readerToken,
                     allowsSourceAnchoredActions: snapshot != nil)
    }
}
#endif
