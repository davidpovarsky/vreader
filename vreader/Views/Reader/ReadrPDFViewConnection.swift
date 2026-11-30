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
    private(set) var generation: UInt64 = 0
    private(set) var documentIdentity: UUID?
    private var capabilitySnapshot = ReadrPDFCapabilities.unavailable

    var capabilities: ReadrPDFCapabilities {
        _ = generation
        guard let view = attachedView, let document = view.document,
              document === attachedDocument else { return .unavailable }
        return capabilitySnapshot
    }

    var pdfView: PDFView? {
        _ = generation
        guard let view = attachedView,
              let document = view.document,
              document === attachedDocument,
              !document.isLocked else { return nil }
        return view
    }

    func connect(_ view: PDFView) {
        guard let document = view.document else {
            if attachedView != nil || attachedDocument != nil {
                attachedView = nil
                attachedDocument = nil
                documentIdentity = nil
                capabilitySnapshot = .unavailable
                generation &+= 1
            }
            return
        }
        let capabilities = ReadrPDFCapabilities(isAvailable: true, isLocked: document.isLocked,
            allowsCopying: document.allowsCopying,
            allowsContentAccessibility: document.allowsContentAccessibility,
            allowsCommenting: document.allowsCommenting)
        guard attachedView !== view || attachedDocument !== document || capabilities != capabilitySnapshot else { return }
        if attachedDocument !== document { documentIdentity = UUID() }
        attachedView = view
        attachedDocument = document
        capabilitySnapshot = capabilities
        generation &+= 1
    }

    /// A late teardown from an old bridge cannot detach a newer reader.
    func disconnect(_ view: PDFView) {
        guard attachedView === view else { return }
        attachedView = nil
        attachedDocument = nil
        documentIdentity = nil
        capabilitySnapshot = .unavailable
        generation &+= 1
    }
}
#endif
