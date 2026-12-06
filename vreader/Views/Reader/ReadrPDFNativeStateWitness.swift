// DEBUG-only, read-only evidence for the actual mounted PDFKit surface.
// There is no navigation, zoom, document replacement or fixture command here.
#if canImport(UIKit) && DEBUG
import PDFKit
import SwiftUI

struct ReadrPDFNativeState: Codable, Equatable {
    struct Link: Codable, Equatable {
        let destinationPageIndex: Int
        let frameInWindow: CGRect
    }
    let viewIdentity: String
    let documentIdentity: String
    let pageIndex: Int
    let pageCount: Int
    let nativeCharacterCount: Int?
    let scaleFactor: Double
    let autoScales: Bool
    let minScaleFactor: Double
    let maxScaleFactor: Double
    let bounds: CGRect
    let frameInWindow: CGRect
    let links: [Link]

    @MainActor
    static func capture(_ connection: ReadrPDFViewConnection) -> Self? {
        guard let view = connection.pdfView, let document = view.document,
              let page = view.currentPage else { return nil }
        let index = document.index(for: page)
        guard index != NSNotFound, index >= 0, index < document.pageCount else { return nil }
        let links = page.annotations.compactMap { annotation -> Link? in
            guard annotation.type == "Link",
                  let destination = (annotation.action as? PDFActionGoTo)?.destination ?? annotation.destination,
                  let target = destination.page, target.document === document else { return nil }
            let targetIndex = document.index(for: target)
            guard targetIndex != NSNotFound, targetIndex >= 0, targetIndex < document.pageCount else { return nil }
            let rect = view.convert(annotation.bounds, from: page)
            return Link(destinationPageIndex: targetIndex,
                frameInWindow: view.convert(rect, to: view.window))
        }
        return Self(viewIdentity: String(describing: ObjectIdentifier(view)),
            documentIdentity: String(describing: ObjectIdentifier(document)),
            pageIndex: index, pageCount: document.pageCount,
            nativeCharacterCount: document.allowsCopying || document.allowsContentAccessibility
                ? page.numberOfCharacters : nil,
            scaleFactor: Double(view.scaleFactor), autoScales: view.autoScales,
            minScaleFactor: Double(view.minScaleFactor), maxScaleFactor: Double(view.maxScaleFactor),
            bounds: view.bounds, frameInWindow: view.convert(view.bounds, to: view.window), links: links)
    }
}

/// An undrawn, noninteractive accessibility witness. Values are sampled from
/// PDFKit at the instant the native test reads them; no cached expected values.
struct ReadrPDFNativeStateWitness: UIViewRepresentable {
    let connection: ReadrPDFViewConnection
    func makeUIView(context: Context) -> WitnessView {
        let view = WitnessView()
        view.connection = connection
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = true
        view.accessibilityLabel = "PDF rendering state"
        view.accessibilityIdentifier = "readrPDFNativeStateWitness"
        return view
    }
    func updateUIView(_ view: WitnessView, context: Context) { view.connection = connection }
    static func dismantleUIView(_ view: WitnessView, coordinator: ()) { view.connection = nil }

    final class WitnessView: UIView {
        weak var connection: ReadrPDFViewConnection?
        override var accessibilityValue: String? {
            get {
                guard let connection, let snapshot = ReadrPDFNativeState.capture(connection),
                      let data = try? JSONEncoder().encode(snapshot) else { return nil }
                return String(data: data, encoding: .utf8)
            }
            set { }
        }
    }
}
#endif
