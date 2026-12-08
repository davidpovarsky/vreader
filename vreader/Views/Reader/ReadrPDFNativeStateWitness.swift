// DEBUG-only, read-only evidence for the actual mounted PDFKit surface.
// There is no navigation, zoom, document replacement or fixture command here.
#if canImport(UIKit) && DEBUG
import Foundation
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
        connection.recordNativeWitnessPrelude()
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
    /// The stack belongs to the first recorded observation of a changed offset,
    /// not necessarily to the call that assigned it.
    struct OffsetChangeStack: Codable, Equatable {
        let sequence: Int
        let event: String
        let phase: Int
        let uptime: Double
        let previousSequence: Int
        let previousEvent: String
        let previousUptime: Double
        let scrollIdentity: String
        let documentViewIdentity: String?
        let oldOffset: CGPoint
        let newOffset: CGPoint
        let isMainThread: Bool
        let symbols: [String]
    }
    let capacity: Int
    let droppedEvents: Int
    let events: [Event]
    let offsetStackPhase: Int
    let offsetStackPerPhaseLimit: Int
    let offsetStackGlobalLimit: Int
    let offsetStacksCapturedInPhase: Int
    let offsetStackDroppedChanges: Int
    let offsetChangeStacks: [OffsetChangeStack]
    let nativeOffsetKVO: ReadrPDFNativeOffsetObserver.Snapshot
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
    private var offsetStackPhase = 0
    private var offsetStacksCapturedInPhase = 0
    private var offsetStackDroppedChanges = 0
    private var offsetChangeStacks: [ReadrPDFViewportDiagnosticSnapshot.OffsetChangeStack] = []
    private let offsetStackPerPhaseLimit = 4
    private let offsetStackGlobalLimit = 12
    private let nativeOffsetObserver = ReadrPDFNativeOffsetObserver()

    static func makeIfEnabled() -> ReadrPDFViewportDiagnostic? {
        isEnabled ? ReadrPDFViewportDiagnostic() : nil
    }

    func remember(documentView: UIView, scroll: UIScrollView) {
        self.documentView = documentView
        self.scroll = scroll
        nativeOffsetObserver.remember(scroll: scroll,
            documentViewIdentity: String(describing: ObjectIdentifier(documentView)))
    }

    func invalidateNativeOffsetObservation() { nativeOffsetObserver.invalidate() }

    var snapshot: ReadrPDFViewportDiagnosticSnapshot {
        .init(capacity: capacity, droppedEvents: droppedEvents, events: events,
            offsetStackPhase: offsetStackPhase,
            offsetStackPerPhaseLimit: offsetStackPerPhaseLimit,
            offsetStackGlobalLimit: offsetStackGlobalLimit,
            offsetStacksCapturedInPhase: offsetStacksCapturedInPhase,
            offsetStackDroppedChanges: offsetStackDroppedChanges,
            offsetChangeStacks: offsetChangeStacks, nativeOffsetKVO: nativeOffsetObserver.snapshot)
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
        let recordedEvent = ReadrPDFViewportDiagnosticSnapshot.Event(
            sequence: sequence, event: event,
            uptime: ProcessInfo.processInfo.systemUptime, windowAttached: view.window != nil,
            scrollIdentity: scroll.map { String(describing: ObjectIdentifier($0)) },
            documentViewIdentity: documentView.map { String(describing: ObjectIdentifier($0)) },
            values: values.filter { $0.value.isFinite })
        captureOffsetChange(previous: events.last, current: recordedEvent)
        nativeOffsetObserver.updateContext(sequence: recordedEvent.sequence, event: event, phase: offsetStackPhase)
        events.append(recordedEvent)
        if events.count > capacity {
            events.removeFirst(events.count - capacity)
            droppedEvents += 1
        }
    }

    private func captureOffsetChange(
        previous: ReadrPDFViewportDiagnosticSnapshot.Event?,
        current: ReadrPDFViewportDiagnosticSnapshot.Event
    ) {
        if Self.beginsOffsetStackPhase(current) {
            offsetStackPhase += 1
            offsetStacksCapturedInPhase = 0
            return
        }
        guard offsetStackPhase > 0, let previous,
              let scrollIdentity = current.scrollIdentity,
              previous.scrollIdentity == scrollIdentity,
              let oldX = previous.values["scroll.offset.x"],
              let oldY = previous.values["scroll.offset.y"],
              let newX = current.values["scroll.offset.x"],
              let newY = current.values["scroll.offset.y"],
              oldX != newX || oldY != newY else { return }
        guard offsetStacksCapturedInPhase < offsetStackPerPhaseLimit,
              offsetChangeStacks.count < offsetStackGlobalLimit else {
            offsetStackDroppedChanges += 1
            return
        }
        offsetStacksCapturedInPhase += 1
        // Separate from the 128-event ring so later witness reads cannot evict
        // a captured stack. No view, document, observer or closure is retained.
        let symbols = Thread.callStackSymbols.prefix(32).map { String($0.prefix(512)) }
        offsetChangeStacks.append(.init(
            sequence: current.sequence, event: current.event, phase: offsetStackPhase,
            uptime: current.uptime, previousSequence: previous.sequence,
            previousEvent: previous.event, previousUptime: previous.uptime,
            scrollIdentity: scrollIdentity,
            documentViewIdentity: current.documentViewIdentity,
            oldOffset: CGPoint(x: oldX, y: oldY), newOffset: CGPoint(x: newX, y: newY),
            isMainThread: Thread.isMainThread, symbols: symbols))
    }

    // A real outer resize needs its own bounded diagnostic budget. The KVO
    // observer stays disarmed until the next existing thumbnail.layout.exit,
    // so pre-layout capture/getter notifications do not spend prior slots.
    private static func beginsOffsetStackPhase(_ event: ReadrPDFViewportDiagnosticSnapshot.Event) -> Bool {
        if event.event == "attachment.scope.before-change" { return true }
        guard event.event == "geometry.begin", event.values["depth"] == 0,
              event.values["preserving"] == 0,
              let oldWidth = event.values["old.width"], oldWidth.isFinite, oldWidth > 0,
              let oldHeight = event.values["old.height"], oldHeight.isFinite, oldHeight > 0,
              let newWidth = event.values["new.width"], newWidth.isFinite, newWidth > 0,
              let newHeight = event.values["new.height"], newHeight.isFinite, newHeight > 0 else { return false }
        return oldWidth != newWidth || oldHeight != newHeight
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
