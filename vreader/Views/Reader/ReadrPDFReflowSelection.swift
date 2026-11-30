#if canImport(UIKit)
import Foundation

@MainActor
enum ReadrPDFReflowSelection {
    static func capture(_ info: TextSelectionInfo, source: ReadrPDFPageSource,
                        connection: ReadrPDFViewConnection) -> ReadrPDFSelectionSnapshot? {
        guard connection.capabilities.canSelectText,
              source.documentIdentity == connection.documentIdentity,
              info.startUTF16 >= 0, info.endUTF16 > info.startUTF16,
              info.endUTF16 <= source.lengthUTF16,
              let target = source.target(for: NSRange(location: info.startUTF16,
                  length: info.endUTF16 - info.startUTF16)),
              info.selectedText.utf16.elementsEqual(target.expectedText.utf16),
              let native = ReadrPDFNavigationResolver.selection(for: target, in: connection),
              let view = connection.pdfView else { return nil }
        return ReadrPDFSelectionSnapshot.capture(selection: native, in: view)
    }
}
#endif
