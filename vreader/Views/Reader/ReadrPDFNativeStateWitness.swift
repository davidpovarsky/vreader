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
    let viewportDiagnostics: ReadrPDFViewportDiagnosticSnapshot?

    @MainActor
    static func capture(_ connection: ReadrPDFViewConnection) -> Self? {
        guard let view = connection.pdfView, let document = view.document,
              let page = view.currentPage else { return nil }
        let index = document.index(for: page)
        guard index != NSNotFound, index >= 0, index < document.pageCount else { return nil }
        let diagnosticView = view as? ReadrPDFViewportView
        diagnosticView?.recordViewportDiagnostic("witness.links.begin")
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
        diagnosticView?.recordViewportDiagnostic("witness.links.end")
        return Self(viewIdentity: String(describing: ObjectIdentifier(view)),
            documentIdentity: String(describing: ObjectIdentifier(document)),
            pageIndex: index, pageCount: document.pageCount,
            nativeCharacterCount: document.allowsCopying || document.allowsContentAccessibility
                ? page.numberOfCharacters : nil,
            scaleFactor: Double(view.scaleFactor), autoScales: view.autoScales,
            minScaleFactor: Double(view.minScaleFactor), maxScaleFactor: Double(view.maxScaleFactor),
            bounds: view.bounds, frameInWindow: view.convert(view.bounds, to: view.window), links: links,
            viewportDiagnostics: diagnosticView?.viewportDiagnosticSnapshot)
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

#if DEBUG
/// Opt-in lifecycle evidence only. UIKit scalar reads cannot request PDFKit
/// page conversion/navigation. The actual rendering witness keeps its existing
/// getters; these records identify when that witness is sampling.
struct ReadrPDFViewportDiagnosticSnapshot: Codable, Equatable {
    struct Event: Codable, Equatable {
        let sequence: Int
        let event: String
        let uptime: Double
        let windowAttached: Bool
        let scrollIdentity: String?
        let documentViewIdentity: String?
        let values: [String: Double]
    }
    let capacity: Int
    let droppedEvents: Int
    let events: [Event]
}

@MainActor
final class ReadrPDFViewportDiagnostic {
    static let isEnabled = ProcessInfo.processInfo.arguments.contains("--uitesting")
        && ProcessInfo.processInfo.environment["READR_PDF_VIEWPORT_TRACE"] == "1"
    private weak var scroll: UIScrollView?
    private weak var documentView: UIView?
    private var events: [ReadrPDFViewportDiagnosticSnapshot.Event] = []
    private var sequence = 0
    private var droppedEvents = 0
    private let capacity = 128

    static func makeIfEnabled() -> ReadrPDFViewportDiagnostic? {
        isEnabled ? ReadrPDFViewportDiagnostic() : nil
    }

    func remember(documentView: UIView, scroll: UIScrollView) {
        self.documentView = documentView
        self.scroll = scroll
    }

    var snapshot: ReadrPDFViewportDiagnosticSnapshot {
        .init(capacity: capacity, droppedEvents: droppedEvents, events: events)
    }

    func record(_ event: String, view: UIView, measurements: [String: Double] = [:]) {
        var values = measurements.filter { $0.value.isFinite }
        Self.rect(view.frame, prefix: "pdf.frame", into: &values)
        Self.rect(view.bounds, prefix: "pdf.bounds", into: &values)
        if let scroll {
            Self.rect(scroll.frame, prefix: "scroll.frame", into: &values)
            Self.rect(scroll.bounds, prefix: "scroll.bounds", into: &values)
            values["scroll.offset.x"] = Double(scroll.contentOffset.x)
            values["scroll.offset.y"] = Double(scroll.contentOffset.y)
            values["scroll.content.width"] = Double(scroll.contentSize.width)
            values["scroll.content.height"] = Double(scroll.contentSize.height)
            let inset = scroll.adjustedContentInset
            values["scroll.inset.left"] = Double(inset.left)
            values["scroll.inset.right"] = Double(inset.right)
            values["scroll.inset.top"] = Double(inset.top)
            values["scroll.inset.bottom"] = Double(inset.bottom)
            values["scroll.zoomScale"] = Double(scroll.zoomScale)
            values["scroll.tracking"] = scroll.isTracking ? 1 : 0
            values["scroll.dragging"] = scroll.isDragging ? 1 : 0
            values["scroll.decelerating"] = scroll.isDecelerating ? 1 : 0
            if #available(iOS 17.4, *) {
                values["scroll.animating"] = scroll.isScrollAnimating ? 1 : 0
            }
        }
        if let documentView {
            Self.rect(documentView.frame, prefix: "documentView.frame", into: &values)
            Self.rect(documentView.bounds, prefix: "documentView.bounds", into: &values)
            let transform = documentView.transform
            values["documentView.transform.a"] = Double(transform.a)
            values["documentView.transform.b"] = Double(transform.b)
            values["documentView.transform.c"] = Double(transform.c)
            values["documentView.transform.d"] = Double(transform.d)
            values["documentView.transform.tx"] = Double(transform.tx)
            values["documentView.transform.ty"] = Double(transform.ty)
        }
        sequence += 1
        events.append(.init(sequence: sequence, event: event,
            uptime: ProcessInfo.processInfo.systemUptime, windowAttached: view.window != nil,
            scrollIdentity: scroll.map { String(describing: ObjectIdentifier($0)) },
            documentViewIdentity: documentView.map { String(describing: ObjectIdentifier($0)) },
            values: values.filter { $0.value.isFinite }))
        if events.count > capacity {
            events.removeFirst(events.count - capacity)
            droppedEvents += 1
        }
    }

    private static func rect(_ rect: CGRect, prefix: String, into values: inout [String: Double]) {
        values[prefix + ".x"] = Double(rect.origin.x)
        values[prefix + ".y"] = Double(rect.origin.y)
        values[prefix + ".width"] = Double(rect.size.width)
        values[prefix + ".height"] = Double(rect.size.height)
    }
}
#endif

#endif
