#if canImport(UIKit)
import CoreGraphics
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
    @ObservationIgnored private var originalSource: CGPDFDocument?
    @ObservationIgnored private var didOpenOriginalSource = false
    private(set) var generation: UInt64 = 0
    private(set) var documentIdentity: UUID?
    private var capabilitySnapshot = ReadrPDFCapabilities.unavailable
    @ObservationIgnored private var keyboardRegionExpansionSnapshot = false

    var capabilities: ReadrPDFCapabilities {
        _ = generation
        guard let view = attachedView, let document = view.document,
              document === attachedDocument else { return .unavailable }
        return capabilitySnapshot
    }

    /// A document-level policy, never a claim about the current first responder.
    /// Unknown or stale connections keep SwiftUI's original keyboard avoidance.
    var permitsKeyboardRegionExpansion: Bool {
        _ = generation
        guard let view = attachedView, let document = view.document,
              document === attachedDocument, !document.isLocked else { return false }
        return keyboardRegionExpansionSnapshot
    }

    /// Inspect only the public catalog, once per document or lock transition.
    /// Any form entry is conservative: even an empty, read-only, or malformed one.
    private static func hasNonFormCatalog(_ document: PDFDocument) -> Bool {
        guard !document.isLocked, let reference = document.documentRef,
              !reference.isEncrypted || reference.isUnlocked,
              let catalog = reference.catalog else { return false }
        var typeName: UnsafePointer<CChar>?
        guard CGPDFDictionaryGetName(catalog, "Type", &typeName),
              let typeName, String(cString: typeName) == "Catalog" else { return false }

        // Enumerate exposed keys instead of requiring a typed form dictionary.
        // Present wrong-typed keys still block; PDF null entries may normalize away.
        // XFA normally lives in AcroForm;
        // an unexpected catalog-level XFA entry also keeps the conservative policy.
        var hasFormEntry = false
        withUnsafeMutablePointer(to: &hasFormEntry) { state in
            CGPDFDictionaryApplyFunction(catalog, { key, _, context in
                guard let context else { return }
                let name = String(cString: key)
                if name == "AcroForm" || name == "XFA" {
                    context.assumingMemoryBound(to: Bool.self).pointee = true
                }
            }, state)
        }
        return !hasFormEntry
    }

#if DEBUG
    /// Observe before the witness's validating handle reads PDFKit's document.
    /// Use the existing weak reference; no extra PDFKit getter is evaluated.
    func recordNativeWitnessPrelude() {
        guard ReadrPDFViewportDiagnostic.isEnabled else { return }
        (attachedView as? ReadrPDFViewportView)?.recordViewportDiagnostic("witness.capture.enter")
    }
#endif

    var pdfView: PDFView? {
        _ = generation
        guard let view = attachedView,
              let document = view.document,
              document === attachedDocument,
              !document.isLocked else { return nil }
        return view
    }

    func originalPageReference(at pageIndex: Int) -> CGPDFPage? {
        guard let document = pdfView?.document, pageIndex >= 0, pageIndex < document.pageCount else { return nil }
        guard document.documentURL != nil else { return document.page(at: pageIndex)?.pageRef }
        return openOriginalSource(for: document)?.page(at: pageIndex + 1)
    }

    private func openOriginalSource(for document: PDFDocument) -> CGPDFDocument? {
        if !didOpenOriginalSource {
            didOpenOriginalSource = true
            originalSource = document.documentURL.flatMap { CGPDFDocument($0 as CFURL) }
        }
        return originalSource
    }

    private func clearOriginalSource() {
        originalSource = nil
        didOpenOriginalSource = false
    }

    func connect(_ view: PDFView, unlockOriginalWith password: String? = nil) {
        guard let document = view.document else {
            if attachedView != nil || attachedDocument != nil {
                attachedView = nil
                attachedDocument = nil
                clearOriginalSource()
                documentIdentity = nil
                capabilitySnapshot = .unavailable
                keyboardRegionExpansionSnapshot = false
                generation &+= 1
            }
            return
        }
        let capabilities = ReadrPDFCapabilities(isAvailable: true, isLocked: document.isLocked,
            allowsCopying: document.allowsCopying,
            allowsContentAccessibility: document.allowsContentAccessibility,
            allowsCommenting: document.allowsCommenting)
        guard attachedView !== view || attachedDocument !== document || capabilities != capabilitySnapshot else { return }
        if attachedDocument !== document || capabilities.isLocked != capabilitySnapshot.isLocked {
            keyboardRegionExpansionSnapshot = Self.hasNonFormCatalog(document)
        }
        if attachedDocument !== document {
            documentIdentity = UUID()
            clearOriginalSource()
        }
        if let password, !document.isLocked,
           let original = openOriginalSource(for: document), original.isEncrypted, !original.isUnlocked {
            _ = password.withCString { original.unlockWithPassword($0) }
        }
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
        clearOriginalSource()
        documentIdentity = nil
        capabilitySnapshot = .unavailable
        keyboardRegionExpansionSnapshot = false
        generation &+= 1
    }
}
#endif
