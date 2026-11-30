#if canImport(UIKit)
import Observation
import PDFKit

/// A weak, observable handle to the bridge's live, unlocked PDF view.
/// It owns neither the document nor a second rendering surface. The revision
/// makes connection changes observable while retaining the native view weakly.
@MainActor
@Observable
final class ReadrPDFViewConnection {
    @ObservationIgnored private weak var attachedView: PDFView?
    @ObservationIgnored private weak var attachedDocument: PDFDocument?
    private var revision: UInt64 = 0

    var pdfView: PDFView? {
        _ = revision
        guard let view = attachedView,
              let document = view.document,
              document === attachedDocument,
              !document.isLocked else { return nil }
        return view
    }

    func connect(_ view: PDFView) {
        guard let document = view.document, !document.isLocked else {
            if attachedView != nil || attachedDocument != nil {
                attachedView = nil
                attachedDocument = nil
                revision &+= 1
            }
            return
        }
        guard attachedView !== view || attachedDocument !== document else { return }
        attachedView = view
        attachedDocument = document
        revision &+= 1
    }

    /// A late teardown from an old bridge cannot detach a newer reader.
    func disconnect(_ view: PDFView) {
        guard attachedView === view else { return }
        attachedView = nil
        attachedDocument = nil
        revision &+= 1
    }
}
#endif
