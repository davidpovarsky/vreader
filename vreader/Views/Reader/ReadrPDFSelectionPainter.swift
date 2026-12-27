#if canImport(UIKit)
import PDFKit
import UIKit

// Purpose: Shows a corrected PDF selection with the system's own highlight
// and handles.
// Key decisions: PDFView keeps the corrected ranges, so Copy is right, but
// UIKit draws everything between the first and the last native character.
// The system views stay in use, wrapped, and only receive other positions.
// Without a correction the wrappers pass UIKit's values through unchanged.
// @coordinates-with PDFViewBridge.swift, ReadrPDFSelectionPaint.swift
@MainActor
final class ReadrPDFSelectionPainter {
    struct Grip {
        let page: PDFPage
        /// The end that stays in place, in page coordinates.
        let fixed: CGPoint
        /// From the finger to the text beside the handle, in view coordinates.
        let offset: CGVector
    }

    private weak var view: PDFView?
    private weak var page: PDFPage?
    private weak var display: UITextSelectionDisplayInteraction?
    private(set) var paint: ReadrPDFSelectionPaint?
    private var model: ReadrPDFPageText?
    private var preparation: Task<Void, Never>?

    var isShowing: Bool { paint != nil }

    func show(_ paint: ReadrPDFSelectionPaint, on page: PDFPage, in view: PDFView) {
        guard let display = Self.activeDisplay(in: view), install(on: display) else { clear(); return }
        self.view = view
        self.page = page
        self.display = display
        self.paint = paint
        refresh()
    }

    func clear() {
        endFollowing()
        guard paint != nil else { return }
        paint = nil
        refresh()
    }

    /// Keeps the drawing right while the finger is still down.
    func follow(from start: CGPoint, to end: CGPoint, on page: PDFPage, in view: PDFView) {
        guard let model else {
            guard preparation == nil, ReadrPDFPageText.needsOrdering(page.string ?? "") else { return }
            preparation = Task { @MainActor [weak self, weak view] in
                let ready = try? await ReadrPDFPageGeometry.prepare(page, isCurrent: {
                    !Task.isCancelled && view?.document != nil && view?.document === page.document
                })
                guard !Task.isCancelled else { return }
                self?.model = ready
            }
            return
        }
        guard let span = model.selection(from: start, to: end),
              let next = ReadrPDFSelectionPaint(span, in: model) else { return }
        if next != paint { show(next, on: page, in: view) }
    }

    func endFollowing() {
        preparation?.cancel()
        preparation = nil
        model = nil
    }

    /// The handle under the finger, if a corrected selection is on screen.
    func grip(at location: CGPoint) -> Grip? {
        guard let view, let page, let paint, let display, display.isActivated else { return nil }
        let ends = [(paint.start, paint.end), (paint.end, paint.start)]
        let found = zip(display.handleViews, ends).compactMap { handle, ends -> (CGFloat, Grip)? in
            let frame = handle.convert(handle.bounds, to: view)
            let target = frame.insetBy(dx: min(0, (frame.width - 44) / 2), dy: min(0, (frame.height - 44) / 2))
            guard handle.window != nil, target.contains(location) else { return nil }
            let caret = view.convert(ends.0.caret, from: page)
            return (hypot(frame.midX - location.x, frame.midY - location.y),
                    Grip(page: page, fixed: ends.1.anchor,
                         offset: CGVector(dx: caret.midX - location.x, dy: caret.midY - location.y)))
        }
        return found.min { $0.0 < $1.0 }?.1
    }

    private func refresh() {
        guard let display else { return }
        (display.highlightView as? ReadrPDFHighlightProxy)?.push()
        for handle in display.handleViews { (handle as? ReadrPDFHandleProxy)?.place() }
        display.setNeedsSelectionUpdate()
    }

    /// Read at drawing time: PDFKit may have moved or scaled the page.
    private func placed(_ rect: CGRect) -> CGRect? {
        guard let view, let page, page.document === view.document, let host = display?.view else { return nil }
        return host.convert(view.convert(rect, from: page), from: view)
    }

    private func install(on display: UITextSelectionDisplayInteraction) -> Bool {
        if let proxy = display.highlightView as? ReadrPDFHighlightProxy {
            return proxy.painter === self && display.handleViews.count == 2
        }
        let highlight = display.highlightView
        let handles = display.handleViews
        guard handles.count == 2, let host = highlight.superview, let grips = handles[0].superview,
              let index = host.subviews.firstIndex(of: highlight) else { return false }
        let proxy = ReadrPDFHighlightProxy(highlight, painter: self) { [weak self] in
            self?.paint?.rectangles.compactMap { self?.placed($0) }
        }
        let proxies = zip(handles, [\ReadrPDFSelectionPaint.start, \.end]).map { handle, side in
            ReadrPDFHandleProxy(handle) { [weak self] in
                guard let self, let paint else { return nil }
                return placed(paint[keyPath: side].caret)
            }
        }
        // UIKit does not add replacement views to a selection already on screen.
        display.highlightView = proxy
        if proxy.superview == nil { host.insertSubview(proxy, at: min(index, host.subviews.count)) }
        display.handleViews = proxies
        for proxy in proxies where proxy.superview == nil { grips.addSubview(proxy) }
        return true
    }

    private static func activeDisplay(in view: UIView) -> UITextSelectionDisplayInteraction? {
        for case let display as UITextSelectionDisplayInteraction in view.interactions where display.isActivated {
            return display
        }
        for child in view.subviews { if let found = activeDisplay(in: child) { return found } }
        return nil
    }
}

private final class ReadrPDFSelectionLine: UITextSelectionRect {
    private let line: CGRect
    init(_ line: CGRect) { self.line = line }
    override var rect: CGRect { line }
    override var writingDirection: NSWritingDirection { .rightToLeft }
    override var containsStart: Bool { false }
    override var containsEnd: Bool { false }
    override var isVertical: Bool { false }
}

private final class ReadrPDFHighlightProxy: UIView, UITextSelectionHighlightView {
    private let system: any UIView & UITextSelectionHighlightView
    private let corrected: () -> [CGRect]?
    weak var painter: ReadrPDFSelectionPainter?
    var selectionRects: [UITextSelectionRect] = [] { didSet { push() } }

    init(_ system: any UIView & UITextSelectionHighlightView, painter: ReadrPDFSelectionPainter,
         corrected: @escaping () -> [CGRect]?) {
        self.system = system
        self.painter = painter
        self.corrected = corrected
        super.init(frame: system.frame)
        selectionRects = system.selectionRects
        isUserInteractionEnabled = false
        addSubview(system)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    override var frame: CGRect { didSet { system.frame = bounds } }

    func push() { system.selectionRects = corrected()?.map(ReadrPDFSelectionLine.init) ?? selectionRects }
}

private final class ReadrPDFHandleProxy: UIView, UITextSelectionHandleView {
    private let system: any UIView & UITextSelectionHandleView
    private let corrected: () -> CGRect?
    private var requested: CGRect?

    init(_ system: any UIView & UITextSelectionHandleView, corrected: @escaping () -> CGRect?) {
        self.system = system
        self.corrected = corrected
        super.init(frame: system.frame)
        addSubview(system)
        system.frame = bounds
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    var direction: NSDirectionalRectEdge {
        get { system.direction }
        set { system.direction = newValue }
    }
    var isVertical: Bool { system.isVertical }
    var customShape: UIBezierPath? {
        get { system.customShape }
        set { system.customShape = newValue }
    }

    override var frame: CGRect { didSet { system.frame = bounds } }

    func preferredFrame(for rect: CGRect) -> CGRect {
        requested = rect
        return system.preferredFrame(for: corrected() ?? rect)
    }

    func place() {
        guard let rect = corrected() ?? requested else { return }
        frame = system.preferredFrame(for: rect)
    }
}
#endif
