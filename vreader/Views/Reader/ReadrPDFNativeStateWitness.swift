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
    struct VisiblePageFrame: Codable, Equatable {
        let pageIndex: Int
        let boundsInPage: CGRect
        let frameInWindow: CGRect
    }

    // The cross-page selection test needs the actual laid-out frames, including
    // the page break. Ordinary witness consumers keep their existing reads.
    private static let reportsVisiblePageFrames = ProcessInfo.processInfo.arguments
        .contains("--readr-pdf-visible-page-frames")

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
    let layoutGeometry: ReadrPDFLayoutGeometrySnapshot?
    let visiblePageFrames: [VisiblePageFrame]?

    @MainActor
    static func capture(_ connection: ReadrPDFViewConnection,
                        routeGeometry: ReadrPDFLayoutGeometrySnapshot.Route? = nil,
                        safeAreaRegionProbe: ReadrPDFLayoutGeometrySnapshot.RegionProbe? = nil) -> Self? {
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
            viewportDiagnostics: diagnosticView?.viewportDiagnosticSnapshot,
            layoutGeometry: routeGeometry.map {
                ReadrPDFLayoutGeometrySnapshot.capture(from: view, route: $0,
                    safeAreaRegionProbe: safeAreaRegionProbe)
            },
            visiblePageFrames: reportsVisiblePageFrames ? pageFrames(in: view, document: document) : nil)
    }

    @MainActor
    private static func pageFrames(in view: PDFView, document: PDFDocument) -> [VisiblePageFrame] {
        guard let window = view.window else { return [] }
        return view.visiblePages.compactMap { page in
            let index = document.index(for: page)
            guard index >= 0, index < document.pageCount else { return nil }
            let bounds = page.bounds(for: view.displayBox)
            let frame = view.convert(view.convert(bounds, from: page), to: window)
            let scalars = [bounds.minX, bounds.minY, bounds.width, bounds.height,
                           frame.minX, frame.minY, frame.width, frame.height]
            guard !bounds.isEmpty, !frame.isEmpty, scalars.allSatisfy(\.isFinite) else { return nil }
            return VisiblePageFrame(pageIndex: index, boundsInPage: bounds, frameInWindow: frame)
        }.sorted { $0.pageIndex < $1.pageIndex }
    }
}

/// An undrawn, noninteractive accessibility witness. Values are sampled from
/// PDFKit at the instant the native test reads them; no cached expected values.
struct ReadrPDFNativeStateWitness: UIViewRepresentable {
    let connection: ReadrPDFViewConnection
    let routeGeometry: ReadrPDFLayoutGeometrySnapshot.Route?
    let safeAreaRegionProbe: ReadrPDFLayoutGeometrySnapshot.RegionProbe?

    init(connection: ReadrPDFViewConnection,
         routeGeometry: ReadrPDFLayoutGeometrySnapshot.Route? = nil,
         safeAreaRegionProbe: ReadrPDFLayoutGeometrySnapshot.RegionProbe? = nil) {
        self.connection = connection
        self.routeGeometry = routeGeometry
        self.safeAreaRegionProbe = safeAreaRegionProbe
    }

    func makeUIView(context: Context) -> WitnessView {
        let view = WitnessView()
        view.connection = connection
        view.routeGeometry = routeGeometry
        view.safeAreaRegionProbe = safeAreaRegionProbe
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = true
        view.accessibilityLabel = "PDF rendering state"
        view.accessibilityIdentifier = "readrPDFNativeStateWitness"
        return view
    }
    func updateUIView(_ view: WitnessView, context: Context) {
        view.connection = connection
        view.routeGeometry = routeGeometry
        view.safeAreaRegionProbe = safeAreaRegionProbe
    }
    static func dismantleUIView(_ view: WitnessView, coordinator: ()) {
        view.connection = nil
        view.routeGeometry = nil
        view.safeAreaRegionProbe = nil
    }

    final class WitnessView: UIView {
        weak var connection: ReadrPDFViewConnection?
        var routeGeometry: ReadrPDFLayoutGeometrySnapshot.Route?
        var safeAreaRegionProbe: ReadrPDFLayoutGeometrySnapshot.RegionProbe?
        override var accessibilityValue: String? {
            get {
                guard let connection, let snapshot = ReadrPDFNativeState.capture(
                    connection, routeGeometry: routeGeometry,
                    safeAreaRegionProbe: safeAreaRegionProbe),
                      let data = try? JSONEncoder().encode(snapshot) else { return nil }
                return String(data: data, encoding: .utf8)
            }
            set { }
        }
    }
}

/// DEBUG-only scalar evidence. The route is the latest SwiftUI evaluation;
/// UIKit values are read sequentially after the original native witness fields.
/// No layout is requested, and no PDFKit descendants are inspected.
struct ReadrPDFLayoutGeometrySnapshot: Codable, Equatable {
    struct Scalars: Codable, Equatable {
        let values: [String: Double]
        let omittedNonFiniteKeys: [String]

        init(_ values: [String: Double]) {
            self.values = values.filter { $0.value.isFinite }
            omittedNonFiniteKeys = values.filter { !$0.value.isFinite }.keys.sorted()
        }

        static func rect(_ value: CGRect, prefix: String) -> [String: Double] {
            [prefix + ".x": Double(value.origin.x), prefix + ".y": Double(value.origin.y),
             prefix + ".width": Double(value.size.width), prefix + ".height": Double(value.size.height)]
        }
    }

    struct Route: Codable, Equatable {
        let samplingBasis: String
        let geometry: Scalars
        let layout: Scalars

        init(size: CGSize, safeAreaInsets: EdgeInsets, frameInGlobal: CGRect,
             pdfFrame: CGRect, footerHeight: CGFloat, thumbnailHeight: CGFloat) {
            samplingBasis = "latest SwiftUI GeometryReader evaluation, not an atomic UIKit sample"
            var values = Scalars.rect(frameInGlobal, prefix: "frameInGlobal")
            values["size.width"] = Double(size.width)
            values["size.height"] = Double(size.height)
            values["safeAreaInsets.top"] = Double(safeAreaInsets.top)
            values["safeAreaInsets.leading"] = Double(safeAreaInsets.leading)
            values["safeAreaInsets.bottom"] = Double(safeAreaInsets.bottom)
            values["safeAreaInsets.trailing"] = Double(safeAreaInsets.trailing)
            geometry = Scalars(values)
            var reserve = Scalars.rect(pdfFrame, prefix: "pdfFrame")
            reserve["footerHeight"] = Double(footerHeight)
            reserve["thumbnailHeight"] = Double(thumbnailHeight)
            layout = Scalars(reserve)
        }
    }

    /// Counterfactual geometry belongs only to the undrawn secondary overlay.
    /// The third sample is nested under the keyboard-filtered probe and removes
    /// all remaining bottom regions. It is a positive control, not product layout.
    struct RegionProbe: Codable, Equatable {
        let samplingBasis: String
        let evaluationUptime: Double?
        let unfiltered: Scalars
        let keyboardBottomIgnored: Scalars
        let allBottomIgnored: Scalars

        @MainActor
        init(unfiltered: GeometryProxy, keyboardBottomIgnored: GeometryProxy,
             allBottomIgnored: GeometryProxy) {
            samplingBasis = "latest secondary-overlay SwiftUI geometry; not an atomic UIKit sample"
            let uptime = ProcessInfo.processInfo.systemUptime
            evaluationUptime = uptime.isFinite ? uptime : nil
            self.unfiltered = Self.geometry(unfiltered)
            self.keyboardBottomIgnored = Self.geometry(keyboardBottomIgnored)
            self.allBottomIgnored = Self.geometry(allBottomIgnored)
        }

        @MainActor
        private static func geometry(_ proxy: GeometryProxy) -> Scalars {
            var values = Scalars.rect(proxy.frame(in: .global), prefix: "frameInGlobal")
            values["size.width"] = Double(proxy.size.width)
            values["size.height"] = Double(proxy.size.height)
            let insets = proxy.safeAreaInsets
            values["safeAreaInsets.top"] = Double(insets.top)
            values["safeAreaInsets.leading"] = Double(insets.leading)
            values["safeAreaInsets.bottom"] = Double(insets.bottom)
            values["safeAreaInsets.trailing"] = Double(insets.trailing)
            return Scalars(values)
        }
    }

    struct NativeView: Codable, Equatable {
        let identity: String
        let runtimeType: String
        let depthFromPDF: Int?
        let isOwnedSurface: Bool
        let isWindow: Bool
        let windowIdentity: String?
        let geometry: Scalars

        @MainActor
        init(_ view: UIView, depthFromPDF: Int?) {
            identity = String(describing: ObjectIdentifier(view))
            runtimeType = String(describing: type(of: view))
            self.depthFromPDF = depthFromPDF
            isOwnedSurface = view is ReadrPDFNativeSurfaceView
            isWindow = view is UIWindow
            let frame = view.frame
            let bounds = view.bounds
            let insets = view.safeAreaInsets
            let transform = view.transform
            let window = view.window
            windowIdentity = window.map { String(describing: ObjectIdentifier($0)) }
            var values = Scalars.rect(frame, prefix: "frameInSuperview")
            values.merge(Scalars.rect(bounds, prefix: "bounds")) { _, new in new }
            values["safeAreaInsets.top"] = Double(insets.top)
            values["safeAreaInsets.left"] = Double(insets.left)
            values["safeAreaInsets.bottom"] = Double(insets.bottom)
            values["safeAreaInsets.right"] = Double(insets.right)
            values["transform.a"] = Double(transform.a)
            values["transform.b"] = Double(transform.b)
            values["transform.c"] = Double(transform.c)
            values["transform.d"] = Double(transform.d)
            values["transform.tx"] = Double(transform.tx)
            values["transform.ty"] = Double(transform.ty)
            if let window {
                values.merge(Scalars.rect(view.convert(bounds, to: window), prefix: "frameInWindow")) {
                    _, new in new
                }
            }
            geometry = Scalars(values)
        }
    }

    let route: Route
    let nativeViewsFromPDF: [NativeView]
    let publicAncestorLimit: Int
    let ancestorChainTruncated: Bool
    let ownedSurface: NativeView?
    let window: NativeView?
    let safeAreaRegionProbe: RegionProbe?

    @MainActor
    static func capture(from pdfView: UIView, route: Route,
                        safeAreaRegionProbe: RegionProbe? = nil) -> Self {
        let limit = 12
        var samples: [NativeView] = []
        var cursor: UIView? = pdfView
        var ownedSurface: NativeView?
        while let view = cursor, samples.count < limit {
            let sample = NativeView(view, depthFromPDF: samples.count)
            samples.append(sample)
            if sample.isOwnedSurface { ownedSurface = sample }
            cursor = view.superview
        }
        return Self(route: route, nativeViewsFromPDF: samples,
            publicAncestorLimit: limit, ancestorChainTruncated: cursor != nil,
            ownedSurface: ownedSurface,
            window: pdfView.window.map { NativeView($0, depthFromPDF: nil) },
            safeAreaRegionProbe: safeAreaRegionProbe)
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
    private var readOrderRecords = 0
    private let readOrderRecordLimit = 12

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
        // Two existing markers only; no extra event, PDF getter or layout request.
        let readOrderRequested = event == "resume.owner.callback-complete"
            || event == "resume.test.sync.checkpoint.public-read.begin"
        let readOrderEnabled = readOrderRequested && readOrderRecords < readOrderRecordLimit
        if readOrderRequested {
            values["readOrder.requested"] = 1
            values["readOrder.limit"] = Double(readOrderRecordLimit)
            values["readOrder.sampled"] = readOrderEnabled ? 1 : 0
        }
        if readOrderEnabled { readOrderRecords += 1 }
        let readOrderIdentity = readOrderEnabled ? scroll.map { ObjectIdentifier($0) } : nil
        if readOrderEnabled {
            values["readOrder.record"] = Double(readOrderRecords)
            sampleCachedOffset("entry", identity: readOrderIdentity, into: &values)
        }
        Self.rect(view.frame, prefix: "pdf.frame", into: &values)
        Self.rect(view.bounds, prefix: "pdf.bounds", into: &values)
        if let scroll {
            Self.rect(scroll.frame, prefix: "scroll.frame", into: &values)
            Self.rect(scroll.bounds, prefix: "scroll.bounds", into: &values)
            values["scroll.offset.x"] = Double(scroll.contentOffset.x)
            values["scroll.offset.y"] = Double(scroll.contentOffset.y)
            values["scroll.content.width"] = Double(scroll.contentSize.width)
            values["scroll.content.height"] = Double(scroll.contentSize.height)
            if readOrderEnabled {
                sampleCachedOffset("beforeInset", identity: readOrderIdentity, into: &values)
            }
            let inset = scroll.adjustedContentInset
            if readOrderEnabled {
                sampleCachedOffset("afterInset", identity: readOrderIdentity, into: &values)
            }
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
        if readOrderEnabled {
            sampleCachedOffset("afterDocumentGeometry", identity: readOrderIdentity, into: &values)
        }
        sequence += 1
        // Keep the original metadata-read order, then sample before bookkeeping.
        let uptime = ProcessInfo.processInfo.systemUptime
        let windowAttached = view.window != nil
        let scrollIdentity = scroll.map { String(describing: ObjectIdentifier($0)) }
        let documentViewIdentity = documentView.map { String(describing: ObjectIdentifier($0)) }
        if readOrderEnabled {
            sampleCachedOffset("afterOriginalReads", identity: readOrderIdentity, into: &values)
        }
        let recordedEvent = ReadrPDFViewportDiagnosticSnapshot.Event(
            sequence: sequence, event: event, uptime: uptime, windowAttached: windowAttached,
            scrollIdentity: scrollIdentity, documentViewIdentity: documentViewIdentity,
            values: values.filter { $0.value.isFinite })
        captureOffsetChange(previous: events.last, current: recordedEvent)
        nativeOffsetObserver.updateContext(sequence: recordedEvent.sequence, event: event, phase: offsetStackPhase)
        events.append(recordedEvent)
        if events.count > capacity {
            events.removeFirst(events.count - capacity)
            droppedEvents += 1
        }
    }

    // Cached weak reference only. Each sample reads contentOffset once and
    // retains no UIKit object after returning; the extra read may still perturb
    // native behavior, so these values bracket observations, not setter stacks.
    private func sampleCachedOffset(
        _ stage: String, identity: ObjectIdentifier?, into values: inout [String: Double]
    ) {
        let prefix = "readOrder." + stage
        guard let scroll else { values[prefix + ".present"] = 0; return }
        let offset = scroll.contentOffset
        values[prefix + ".present"] = 1
        values[prefix + ".sameScroll"] = identity == ObjectIdentifier(scroll) ? 1 : 0
        values[prefix + ".finite"] = offset.x.isFinite && offset.y.isFinite ? 1 : 0
        if offset.x.isFinite && offset.y.isFinite {
            values[prefix + ".x"] = Double(offset.x)
            values[prefix + ".y"] = Double(offset.y)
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
