// Purpose: UIViewRepresentable wrapping PDFKit's PDFView for PDF rendering.
// Provides page change notifications, page navigation, zoom control,
// text selection observation, highlight annotation lifecycle,
// and password unlock delegation back to the ViewModel.
//
// Key decisions:
// - Uses PDFKit (system framework) for rendering — no third-party dependencies.
// - Coordinator calls ViewModel directly (avoids protocol conformance issues on struct).
// - Page change notification via NotificationCenter (PDFViewPageChanged).
// - Settled native selection is captured per page for the shared selection menu.
// - Zoom level configurable; defaults to autoScale for fit-width.
// - Non-editable: read-only display mode.
// - restorePage applied once after document loads.
// - Tap gesture gated on currentSelection == nil to avoid clearing active selection.
// - Highlight restoration and creation processed via updateUIView from container state.
//
// @coordinates-with: PDFReaderViewModel.swift, PDFReaderContainerView.swift,
//   PDFAnnotationBridge.swift, ReaderNotifications.swift

#if canImport(UIKit)
import SwiftUI
import PDFKit
import Core

/// A document-scoped original-pages presentation transition.
struct ReadrPDFModeReturnRequest: Equatable {
    let id = UUID()
    let documentIdentity: UUID
    let pageIndex: Int
}

/// SwiftUI wrapper for PDFKit's PDFView.
struct PDFViewBridge: UIViewRepresentable {
    let url: URL
    /// Feature #177 WI-3: scopes the live document registration to this mounted
    /// reader. nil keeps previews/source-compatible call sites working.
    var readerToken: UUID? = nil
    var restorePage: Int?
    var hasResolvedInitialPosition = false
    var password: String?
    /// Incremented on each password submission to trigger re-unlock even with same password.
    var passwordAttemptId: Int = 0
    let viewModel: PDFReaderViewModel
    /// Highlight records to restore as visible annotations. Processed once after document loads.
    var highlightRecords: [HighlightRecord]?
    /// Anchor + color for a newly created highlight. Processed once then cleared via the ID.
    var pendingHighlight: PDFHighlightNotificationPayload?
    /// Incremented each time a new highlight is created, to trigger processing in updateUIView.
    var pendingHighlightId: Int = 0
    /// Temporary search quote. PDFKit paints it separately from currentSelection.
    var searchHighlightText: String?
    /// Phase R4: renderer for managing highlight annotations with ID tracking.
    var highlightRenderer: PDFHighlightRenderer?
    /// Bug #198: reader theme used to flip the PDFView gutter background
    /// (the area surrounding the rendered PDF page). When nil, falls back to
    /// PDFKit's default (light gray) — preserves the old behavior for any
    /// caller that hasn't been wired through. Page-interior pixels are still
    /// rendered by PDFKit from the source PDF (white for typical text PDFs);
    /// inverting page colors in dark mode is a separate feature.
    /// The reader color theme — drives the PDF gutter background tint.
    /// Feature #60 WI-11: migrated from the legacy `ReaderTheme`.
    var theme: ReaderThemeV2?

    /// Bug #239 — current reader layout preference. When `.paged`, the tap
    /// recognizer's `handleTap` routes side-zone taps to `.readerNextPage` /
    /// `.readerPreviousPage` via `ReaderTapZoneRouter`. In `.scroll` /
    /// the safe `nil` default (the PDF default mode), every tap collapses
    /// to `.readerContentTapped` — the legacy chrome-toggle behavior.
    var layout: EPUBLayoutPreference?
    /// Weak native-view binding for PDF thumbnails; never loads a document.
    var viewConnection: ReadrPDFViewConnection? = nil
    /// Direct, reader-scoped capture; no global unlocated PDF selection event.
    var onSelectionSettled: ((ReadrPDFSelectionSnapshot?) -> Void)? = nil
    var reportsPageChanges = true
    /// Reading view retains the native document for range mapping and zoom,
    /// but VoiceOver must only discover the active reader surface.
    var hidesNativeAccessibility = false
    var modeReturnRequest: ReadrPDFModeReturnRequest? = nil
    var onModeReturnSettled: ((UUID, Int) -> Void)? = nil

    /// Presentation geometry only; the existing PDF/coordinator/document stay
    /// mounted inside one owned native layout root with the native strip.
    var showsThumbnails = false
    var bilingualFooterHeight: CGFloat = 0
    var controlsInsets = UIEdgeInsets.zero
    /// Constant room for the shown bars; nil keeps PDFKit's own safe area.
    var viewportClearance: ReaderViewportClearance? = nil
    var hiddenChromePageLabel: String?

    func makeUIView(context: Context) -> ReadrPDFNativeSurfaceView {
        let pdfView = ReadrPDFViewportView()
        pdfView.viewportConnection = viewConnection
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical

        // Accessibility
        pdfView.accessibilityIdentifier = hidesNativeAccessibility ? nil : "pdfView"
        pdfView.accessibilityElementsHidden = hidesNativeAccessibility

        // Bug #348: no system scroll indicator on the reading surface —
        // PDFView wraps its scroller privately.
        ReaderScrollIndicatorPolicy.hideIndicators(in: pdfView)

        // Bug #198: theme the PDFView gutter so Dark theme produces a
        // visibly dark background around the page, matching Sepia / Light
        // behavior (which previously only flipped the chrome bar).
        context.coordinator.lastAppliedTheme = Self.applyThemeIfChanged(
            pdfView: pdfView,
            theme: theme,
            lastAppliedTheme: context.coordinator.lastAppliedTheme
        )

        context.coordinator.pdfView = pdfView
        context.coordinator.hidesNativeAccessibility = hidesNativeAccessibility
        context.coordinator.viewModel = viewModel
        context.coordinator.highlightRenderer = highlightRenderer
        context.coordinator.viewConnection = viewConnection
        context.coordinator.onSelectionSettled = onSelectionSettled
        context.coordinator.reportsPageChanges = reportsPageChanges
        // Bug #239 — seed the layout snapshot so the first tap honors the
        // current paged/scroll mode.
        context.coordinator.pagedLayout = layout

        // Tap gesture for toolbar toggle (bug #32 — same pattern as TXT #21).
        // Feature #64 WI-7: a tap that hits a persisted highlight annotation
        // posts `.readerHighlightTapped` (the unified popover's trigger) via
        // `handleTap` — see `Coordinator.handleTap`.
        let tapGesture = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        tapGesture.delegate = context.coordinator
        pdfView.addGestureRecognizer(tapGesture)

        let pinchObserver = UIPinchGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.observeNativePinch(_:)))
        pinchObserver.delegate = context.coordinator
        pinchObserver.cancelsTouchesInView = false
        pinchObserver.delaysTouchesBegan = false
        pinchObserver.delaysTouchesEnded = false
        pdfView.addGestureRecognizer(pinchObserver)

        let drag = UILongPressGestureRecognizer(target: context.coordinator,
            action: #selector(Coordinator.observePDFTextDrag(_:)))
        drag.minimumPressDuration = 0
        drag.cancelsTouchesInView = false
        drag.delaysTouchesBegan = false
        drag.delaysTouchesEnded = false
        drag.delegate = context.coordinator
        pdfView.addGestureRecognizer(drag)

        let handle = UILongPressGestureRecognizer(target: context.coordinator,
            action: #selector(Coordinator.observePDFHandle(_:)))
        handle.minimumPressDuration = 0
        handle.delegate = context.coordinator
        pdfView.addGestureRecognizer(handle)
        context.coordinator.dragObserver = drag
        context.coordinator.handleObserver = handle

        // Observe page changes
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.pageDidChange(_:)),
            name: .PDFViewPageChanged,
            object: pdfView
        )

        // Observe selection changes for annotation pipeline
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.selectionDidChange(_:)),
            name: .PDFViewSelectionChanged,
            object: pdfView
        )

        loadDocument(into: pdfView, coordinator: context.coordinator)

        let surface = ReadrPDFNativeSurfaceView(pdfView: pdfView)
        context.coordinator.bindNativePresentation(to: surface)
        updateSurfacePresentation(surface)
        return surface
    }

    func updateUIView(_ surface: ReadrPDFNativeSurfaceView, context: Context) {
        updateUIView(surface.pdfView, context: context)
        updateSurfacePresentation(surface)
    }

    private func updateSurfacePresentation(_ surface: ReadrPDFNativeSurfaceView) {
        surface.pdfView.accessibilityValue = hiddenChromePageLabel
        surface.pdfView.viewportClearance = viewportClearance
        surface.pdfView.areBarsShown = hiddenChromePageLabel == nil
        surface.updateGlass(isDark: theme?.isDark ?? false)
        surface.updatePresentation(showsThumbnails: showsThumbnails,
            controlsInsets: controlsInsets, footerHeight: bilingualFooterHeight,
            hidesNativePDF: hidesNativeAccessibility)
    }

    func updateUIView(_ pdfView: PDFView, context: Context) {
        context.coordinator.hidesNativeAccessibility = hidesNativeAccessibility
        defer {
            context.coordinator.synchronizeModeReturn(
                hidesNativeAccessibility ? nil : modeReturnRequest,
                completion: onModeReturnSettled)
        }
        // The UIViewRepresentable remains mounted to preserve PDFDocument
        // identity. Hide the native UIKit accessibility subtree as well as
        // the SwiftUI wrapper, which alone may leave PDFKit children exposed.
        if pdfView.accessibilityElementsHidden != hidesNativeAccessibility {
            (pdfView as? ReadrPDFViewportView)?.discardLimitedOrigin()
            pdfView.accessibilityElementsHidden = hidesNativeAccessibility
            pdfView.accessibilityIdentifier = hidesNativeAccessibility ? nil : "pdfView"
        }
        // Bug #198: re-apply theme background when the user switches theme
        // mid-session. The reverse path (concrete-theme -> nil) isn't
        // handled because it doesn't exist in production wiring
        // (ReaderContainerView always threads the live settingsStore) and
        // previews start nil with lastAppliedTheme also nil so the
        // inconsistency never materializes.
        context.coordinator.lastAppliedTheme = Self.applyThemeIfChanged(
            pdfView: pdfView,
            theme: theme,
            lastAppliedTheme: context.coordinator.lastAppliedTheme
        )

        // Re-bind the renderer on every update — `highlightRenderer` is owned
        // by `PDFReaderContainerView` as `@State` and feeds the coordinator's
        // tap hit-test (`resolveHighlightTapEvent`).
        context.coordinator.highlightRenderer = highlightRenderer
        context.coordinator.onSelectionSettled = onSelectionSettled
        context.coordinator.reportsPageChanges = reportsPageChanges
        // Bug #239 — keep the layout snapshot current so a user toggling
        // Paged ↔ Scroll mid-session re-routes the next tap immediately.
        context.coordinator.pagedLayout = layout

        // Handle password retry: if attempt ID changed, try unlocking
        if let password,
           passwordAttemptId != context.coordinator.lastPasswordAttemptId,
           let document = pdfView.document, document.isLocked {
            context.coordinator.lastPasswordAttemptId = passwordAttemptId
            let unlocked = document.unlock(withPassword: password)
            let coordinator = context.coordinator
            let attempt = passwordAttemptId
            // PDFKit unlock is synchronous, but observable publication must
            // happen after updateUIView and still belong to this live bridge.
            Task { @MainActor [weak pdfView, weak coordinator, weak document] in
                guard let pdfView, let coordinator, let document,
                      !coordinator.isDismantled, coordinator.lastPasswordAttemptId == attempt,
                      pdfView.document === document else { return }
                if unlocked {
                    viewModel.passwordAccepted(totalPages: document.pageCount)
                    coordinator.viewConnection?.connect(pdfView, unlockOriginalWith: password)
                    if let page = restorePage, page >= 0, page < document.pageCount,
                       let pdfPage = document.page(at: page) { pdfView.openPage(pdfPage) }
                } else { viewModel.passwordRejected() }
            }
        }

        // Navigate to page if requested and not yet applied
        if let page = restorePage,
           context.coordinator.lastRestoredPage != page,
           let document = pdfView.document,
           !document.isLocked {
            context.coordinator.lastRestoredPage = page
            if page >= 0, page < document.pageCount, let pdfPage = document.page(at: page) {
                context.coordinator.cancelPendingNativePresentation(permitsSaving: true)
                pdfView.openPage(pdfPage)
            }
        }
        context.coordinator.resolveInitialNativePresentation(
            canonicalPage: restorePage, isReady: hasResolvedInitialPosition)

        // Bind the live, unlocked PDFDocument into the renderer as soon as it's
        // available — independent of whether there are saved highlights. The
        // renderer's `weak var document` is the canonical handle to the live,
        // already-unlocked document the reader is showing; the DEBUG-only
        // `pdf-highlight` verification observer reads it to derive the selected
        // text under a rect from the live document (Codex Gate-4 round-2
        // MEDIUM 1) rather than reloading `PDFDocument(url:)` (expensive, and
        // it yields a still-LOCKED document for password PDFs). For
        // already-highlighted books the restore branch below also calls
        // `setDocument` — a no-op once the identity matches — so this only adds
        // the binding for the zero-highlight case. `setDocument` clears the
        // (already-empty) annotation map only on a genuine identity change.
        if let renderer = highlightRenderer,
           let document = pdfView.document,
           !document.isLocked {
            renderer.setDocument(document)
        }

        if let document = pdfView.document, !document.isLocked {
            context.coordinator.attachAIDocument(
                document: document,
                pdfView: pdfView,
                fingerprint: viewModel.bookFingerprint
            )
        }

        // Restore saved highlights (once, after document loads)
        if let records = highlightRecords,
           !context.coordinator.didRestoreHighlights,
           let document = pdfView.document,
           !document.isLocked {
            context.coordinator.didRestoreHighlights = true
            // Phase R4: use renderer to track annotation map (needed for delete)
            if let renderer = highlightRenderer {
                renderer.setDocument(document)
                renderer.restore(records: records)
            } else {
                PDFAnnotationBridge.restoreHighlights(for: document, from: records)
            }
        }

        // Create visible annotation for a newly persisted highlight
        // Note: When coordinator is active, new highlights go through renderer.apply()
        // instead of this path. This remains as fallback for pre-coordinator create.
        if let highlight = pendingHighlight,
           pendingHighlightId != context.coordinator.lastPendingHighlightId,
           let document = pdfView.document,
           !document.isLocked {
            context.coordinator.lastPendingHighlightId = pendingHighlightId
            PDFAnnotationBridge.createHighlightFromAnchor(
                highlight.anchor, color: highlight.color, in: document
            )
        }

        // Temporary search paint never replaces the user's editable selection.
        if let searchText = searchHighlightText,
           searchText != context.coordinator.lastSearchHighlightText,
           let document = pdfView.document,
           !document.isLocked, document.allowsCopying {
            context.coordinator.lastSearchHighlightText = searchText
            // Issue 7: Cancel any previous clear timer to prevent stale timer
            // from clearing the wrong selection during fast navigation.
            context.coordinator.clearSearchWorkItem?.cancel()
            if let previous = context.coordinator.searchPaint {
                ReadrPDFSearchPaint.clear(previous, from: pdfView)
                context.coordinator.searchPaint = nil
            }
            // Delay slightly to allow page navigation to complete before searching
            let pdfViewRef = pdfView
            let coordinator = context.coordinator
            let targetPage = pdfView.currentPage
            coordinator.quoteTask?.cancel()
            coordinator.quoteTask = Task { @MainActor in
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                guard !coordinator.isDismantled, pdfViewRef.document === document,
                      coordinator.lastSearchHighlightText == searchText,
                      document.allowsCopying, let targetPage,
                      pdfViewRef.currentPage === targetPage,
                      let model = try? await ReadrPDFPageGeometry.prepare(targetPage, isCurrent: {
                          !coordinator.isDismantled && coordinator.lastSearchHighlightText == searchText
                              && pdfViewRef.document === document && document.allowsCopying
                              && pdfViewRef.currentPage === targetPage
                      }),
                      let match = ReadrPDFPageGeometry.withModel(model, on: targetPage, {
                          ReadrPDFPageGeometry.uniqueSelection(for: searchText, on: targetPage)
                      }) else { return }
                // Legacy quotes have no occurrence identity. Paint only one
                // verified literal match on the actual target page.
                if let paint = ReadrPDFSearchPaint.show(match, in: pdfViewRef) {
                    coordinator.searchPaint = paint
                    let clearItem = DispatchWorkItem { [weak pdfViewRef, weak coordinator] in
                        if let pdfViewRef { ReadrPDFSearchPaint.clear(paint, from: pdfViewRef) }
                        // A stale timer owns only its paint and cannot reset a newer query.
                        if coordinator?.searchPaint === paint {
                            coordinator?.searchPaint = nil
                            coordinator?.lastSearchHighlightText = nil
                            coordinator?.clearSearchWorkItem = nil
                        }
                    }
                    coordinator.clearSearchWorkItem = clearItem
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.0, execute: clearItem)
                }
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(readerToken: readerToken ?? UUID())
    }

    static func dismantleUIView(_ surface: ReadrPDFNativeSurfaceView, coordinator: Coordinator) {
        // Keep the existing PDF lifecycle and stale-connection protections.
        dismantleUIView(surface.pdfView, coordinator: coordinator)
        surface.invalidate()
    }

    static func dismantleUIView(_ pdfView: PDFView, coordinator: Coordinator) {
        coordinator.saveNativePresentation()
        coordinator.invalidateNativePresentation()
        coordinator.isDismantled = true
        coordinator.openTrace?.end(.cancel)
        (pdfView as? ReadrPDFViewportView)?.invalidateViewportPreservation()
        coordinator.synchronizeModeReturn(nil, completion: nil)
        coordinator.selectionObserver.invalidate(notify: false)
        coordinator.dragTask?.cancel()
        coordinator.quoteTask?.cancel()
        coordinator.mappedSnapshot = nil
        coordinator.selectionPainter.clear()
        if let paint = coordinator.searchPaint { ReadrPDFSearchPaint.clear(paint, from: pdfView) }
        coordinator.searchPaint = nil
        coordinator.viewConnection?.disconnect(pdfView)
        coordinator.clearSearchWorkItem?.cancel()
        coordinator.clearSearchWorkItem = nil
        NotificationCenter.default.removeObserver(coordinator)
        coordinator.detachAIDocument()
    }

    // MARK: - Private

    private func loadDocument(into pdfView: PDFView, coordinator: Coordinator) {
        let fileURL = url
        let pwd = password
        let restorePage = restorePage
        let viewModel = viewModel

        // Capture consent before scheduling the detached load. A later
        // grant cannot gain an operation that began in another session.
        coordinator.openTrace?.end(.cancel)
        let trace = OpenTrace()
        coordinator.openTrace = trace
        trace.start()
        Task.detached {
            // The same live bridge owns both the start and terminal result.
            // Do not start loading from a separate SwiftUI appearance task:
            // a fast PDFKit open may already have completed by then.
            let shouldLoad = await MainActor.run {
                guard !coordinator.isDismantled, coordinator.pdfView === pdfView else { return false }
                viewModel.beginLoading()
                return true
            }
            guard shouldLoad else {
                await trace.end(.cancel)
                return
            }
            guard let document = PDFDocument(url: fileURL) else {
                await MainActor.run {
                    // Failure callbacks have the same mounted-bridge ownership
                    // requirement as success callbacks below.
                    guard !coordinator.isDismantled, coordinator.pdfView === pdfView else {
                        trace.end(.cancel)
                        return
                    }
                    trace.end(.failure)
                    viewModel.documentDidFailToLoad(error: String(localized: "Failed to load PDF document."))
                }
                return
            }

            await MainActor.run {
                // A late load must not reconnect thumbnails after this reader
                // has closed or its bridge has been replaced.
                guard !coordinator.isDismantled, coordinator.pdfView === pdfView else {
                    trace.end(.cancel)
                    return
                }
                pdfView.document = document
                coordinator.viewConnection?.connect(pdfView)

                if document.isLocked {
                    if let pwd, document.unlock(withPassword: pwd) {
                        trace.end(.success)
                        viewModel.documentDidLoad(totalPages: document.pageCount)
                        coordinator.viewConnection?.connect(pdfView, unlockOriginalWith: pwd)
                    } else {
                        // Do not keep an open operation across user interaction
                        // or record password attempts as additional loads.
                        trace.end(.cancel)
                        viewModel.documentNeedsPassword()
                    }
                } else {
                    let totalPages = document.pageCount
                    trace.end(.success)
                    viewModel.documentDidLoad(totalPages: totalPages)
                    coordinator.viewConnection?.connect(pdfView)
                    coordinator.attachAIDocument(
                        document: document,
                        pdfView: pdfView,
                        fingerprint: viewModel.bookFingerprint
                    )

                    if let page = restorePage, page >= 0, page < totalPages,
                       let pdfPage = document.page(at: page) {
                        coordinator.lastRestoredPage = page
                        pdfView.openPage(pdfPage)
                    }
                }
            }
        }
    }

    // MARK: - Theme application (bug #198)

    /// Sets `pdfView.backgroundColor` from the supplied `ReaderThemeV2`'s
    /// `backgroundColor` token so the gutter area surrounding the rendered
    /// PDF page reflects the reader theme (Paper / Sepia / Dark / OLED /
    /// Photo) instead of staying on PDFKit's default light gray. Pure
    /// helper — testable without a real UIViewRepresentable construction.
    /// Does NOT invert the rendered page pixels; PDFKit continues to draw
    /// the source PDF's own colors (typically white pages with black
    /// text). Inverting the page interior in dark theme is a separate
    /// feature. (Feature #60 WI-11: migrated from the legacy `ReaderTheme`.)
    static func applyThemeBackground(to pdfView: PDFView, theme: ReaderThemeV2) {
        pdfView.backgroundColor = theme.backgroundColor
    }

    /// Gated reapplication used by `makeUIView` / `updateUIView`. When `theme`
    /// is non-nil and differs from `lastAppliedTheme`, applies it and returns
    /// the new last-applied value; otherwise returns `lastAppliedTheme`
    /// unchanged so an unrelated update (page nav, scroll fraction) doesn't
    /// redundantly reset the background. Extracted so tests can drive the
    /// exact production code path with a real `PDFView` and assert against
    /// `pdfView.backgroundColor` directly.
    static func applyThemeIfChanged(
        pdfView: PDFView,
        theme: ReaderThemeV2?,
        lastAppliedTheme: ReaderThemeV2?
    ) -> ReaderThemeV2? {
        guard let theme, lastAppliedTheme != theme else { return lastAppliedTheme }
        applyThemeBackground(to: pdfView, theme: theme)
        return theme
    }

    // MARK: - Coordinator

    @MainActor
    final class OpenTrace {
        private var finish: (@MainActor (DiagnosticsPrivacy.OperationResult) -> Void)?

        func start() {
            end(.cancel)
            finish = AsufaSignals.begin(.bookLoad)
        }

        func end(_ result: DiagnosticsPrivacy.OperationResult) {
            let callback = finish
            finish = nil
            callback?(result)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var openTrace: OpenTrace?
        private let readerToken: UUID
        var viewModel: PDFReaderViewModel?
        weak var pdfView: PDFView?
        weak var viewConnection: ReadrPDFViewConnection?
        weak var nativeSurface: ReadrPDFNativeSurfaceView?
        var nativePresentationStore = ReadrPDFSourceResumeStore()
        private var didResolveNativePresentation = false
        private var nativePresentationDocumentIdentity: UUID?
        private var permitsNativePresentationSave = false
        private var nativeResumeWasInterrupted = false
        private var isApplyingNativePresentation = false
        private var pendingNativePresentation: (identity: UUID, value: ReadrPDFPresentationResume)?
        private weak var nativeResumePan: UIPanGestureRecognizer?
        var isDismantled = false
        var reportsPageChanges = true
        private var activeModeReturn: ReadrPDFModeReturnRequest?
        private var modeReturnTask: Task<Void, Never>?
        private var modeReturnCompletion: ((UUID, Int) -> Void)?
        private var pinchStartScale: CGFloat?
        private weak var pinchStartPage: PDFPage?
        private var pinchNativeResponded = false
        private var pinchFallbackUsed = false
    /// Reading view retains the native document for range mapping and zoom,
    /// but VoiceOver must only discover the active reader surface.
        var hidesNativeAccessibility = false {
            didSet {
                nativeDrag.hidden = hidesNativeAccessibility
                guard hidesNativeAccessibility, !oldValue else { return }
                cancelPDFDrag()
                grip = nil
                selectionPainter.clear()
                mappedSnapshot = nil
                mappedNative = nil
                selectionObserver.invalidate(notify: false)
            }
        }
        var onSelectionSettled: ((ReadrPDFSelectionSnapshot?) -> Void)?
        lazy var selectionObserver = ReadrPDFSelectionObserver { [weak self] snapshot in
            self?.onSelectionSettled?(snapshot)
        }

        private weak var dragPage: PDFPage?
        private var dragStart: CGPoint?
        private var previousSelection: PDFSelection?
        private var dragChangedSelection = false
        private var dragBegan: TimeInterval = 0
        /// The last lifted drag, kept until the next touch: PDFKit may still
        /// move its range.
        private var liftedDrag: (page: PDFPage, start: CGPoint, end: CGPoint, previous: PDFSelection?,
                                 fallback: ReadrPDFSelectionSnapshot?)?
        fileprivate let selectionPainter = ReadrPDFSelectionPainter()
        private var grip: ReadrPDFSelectionPainter.Grip?
        private var isPublishingCorrection = false
        fileprivate weak var dragObserver: UIGestureRecognizer?
        fileprivate weak var handleObserver: UIGestureRecognizer?
        private var nativeDrag = ReadrPDFInteractionState.NativeDrag()
        private var mappedNative: ReadrPDFInteractionState.NativeSelection?
        fileprivate var mappedSnapshot: ReadrPDFSelectionSnapshot?
        fileprivate var dragTask: Task<Void, Never>?
        fileprivate var quoteTask: Task<Void, Never>?

        private func nativeRange(in view: PDFView) -> ReadrPDFInteractionState.NativeSelection? {
            ReadrPDFSelectionObserver.nativeSelection(in: view)
        }

        private func cancelPDFDrag() {
            dragTask?.cancel()
            dragTask = nil
            nativeDrag.finish()
            liftedDrag = nil
            dragPage = nil
            dragStart = nil
            previousSelection = nil
        }

        @objc func observePDFTextDrag(_ gesture: UILongPressGestureRecognizer) {
            guard !isDismantled, !hidesNativeAccessibility, let view = pdfView,
                  let document = view.document, !document.isLocked, document.allowsCopying else { return }
            let location = gesture.location(in: view)
            switch gesture.state {
            case .began:
                if dragTask != nil {
                    cancelPDFDrag()
                    selectionObserver.selectionDidChange(in: view)
                }
                nativeDrag.finish()
                liftedDrag = nil
                dragChangedSelection = false
                dragBegan = ProcessInfo.processInfo.systemUptime
                // The handles of a corrected selection have their own gesture.
                previousSelection = selectionPainter.isShowing ? nil : view.currentSelection?.copy() as? PDFSelection
                dragPage = view.page(for: location, nearest: false)
                dragStart = dragPage.map { view.convert(location, to: $0) }
            case .changed:
                guard dragChangedSelection, view.currentSelection != nil, let page = dragPage, let point = dragStart,
                      page === view.page(for: location, nearest: false) else { return }
                selectionPainter.follow(from: point, to: view.convert(location, to: page), on: page, in: view)
            case .ended:
                var follows = false
                defer {
                    dragStart = nil; dragPage = nil; previousSelection = nil
                    selectionPainter.endFollowing()
                    if dragChangedSelection, !follows { selectionPainter.clear() }
                }
                guard let page = dragPage, let point = dragStart,
                      page === view.page(for: location, nearest: false) else { return }
                let end = view.convert(location, to: page)
                guard hypot(point.x - end.x, point.y - end.y) * view.scaleFactor > 3 else { return }
                guard nativeDrag.release(at: ProcessInfo.processInfo.systemUptime, began: dragBegan,
                                         changed: dragChangedSelection) else { return }
                liftedDrag = (page, point, end, previousSelection, nil)
                if dragChangedSelection { follows = correctLiftedDrag(in: view) }
            case .cancelled, .failed:
                dragStart = nil
                dragPage = nil
                previousSelection = nil
                if dragChangedSelection { selectionPainter.clear() }
            default: break
            }
        }

        /// PDFKit's handles would move the native range. Ours move the
        /// corrected text, so this gesture takes the touch from PDFKit.
        @objc func observePDFHandle(_ gesture: UILongPressGestureRecognizer) {
            guard !isDismantled, let view = pdfView else { return }
            let location = gesture.location(in: view)
            if gesture.state == .began {
                guard let found = selectionPainter.grip(at: location) else { return }
                mappedSnapshot = currentCorrection(in: view)
                cancelPDFDrag()
                selectionObserver.invalidate()
                grip = found
                return
            }
            guard let held = grip else { return }
            let end = view.convert(CGPoint(x: location.x + held.offset.dx, y: location.y + held.offset.dy), to: held.page)
            switch gesture.state {
            case .changed:
                selectionPainter.follow(from: held.fixed, to: end, on: held.page, in: view)
            case .ended:
                grip = nil
                selectionPainter.endFollowing()
                let now = ProcessInfo.processInfo.systemUptime
                _ = nativeDrag.release(at: now, began: now, changed: true)
                liftedDrag = (held.page, held.fixed, end, nil, mappedSnapshot)
                if !correctLiftedDrag(in: view) { cancelPDFHandle(in: view) }
            case .cancelled, .failed:
                cancelPDFHandle(in: view)
            default: break
            }
        }

        private func cancelPDFHandle(in view: PDFView) {
            grip = nil
            cancelPDFDrag()
            restoreCorrection(in: view)
        }

        /// The kept correction, only while its exact range is selected on screen.
        private func currentCorrection(in view: PDFView) -> ReadrPDFSelectionSnapshot? {
            guard let snapshot = mappedSnapshot, let document = view.document, snapshot.belongs(to: document),
                  let page = snapshot.nativeSelection.pages.first, view.visiblePages.contains(page),
                  ReadrPDFInteractionState.keepsMapping(captured: mappedNative, current: nativeRange(in: view))
            else { return nil }
            return snapshot
        }

        /// Shows the kept correction again, or PDFKit's own range when it no longer fits.
        private func restoreCorrection(in view: PDFView) {
            mappedSnapshot = currentCorrection(in: view)
            showCorrection(mappedSnapshot, in: view)
            selectionObserver.selectionDidChange(in: view, mapped: mappedSnapshot)
        }

        private func showCorrection(_ snapshot: ReadrPDFSelectionSnapshot?, in view: PDFView) {
            guard let snapshot, let paint = snapshot.paint, let page = snapshot.nativeSelection.pages.first else {
                selectionPainter.clear()
                return
            }
            selectionPainter.show(paint, on: page, in: view)
        }

        /// Replaces PDFKit's range with the text between the two finger points.
        /// Called again when PDFKit moves the range after the finger lifts.
        @discardableResult
        private func correctLiftedDrag(in view: PDFView) -> Bool {
            guard let drag = liftedDrag, let document = view.document, view.scaleFactor > 0,
                  let native = view.currentSelection, native.pages.count == 1,
                  native.pages.first === drag.page, view.visiblePages.contains(drag.page),
                  ReadrPDFPageText.needsOrdering(drag.page.string ?? "") else { return false }
            dragTask?.cancel()
            nativeDrag.pending = nativeRange(in: view)
            selectionObserver.invalidate()
            let tolerance = 32 / view.scaleFactor
            dragTask = Task { @MainActor [weak self, weak view] in
                // Let PDFKit finish moving the range; each move restarts this.
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled, let view else { return }
                let prepared = try? await ReadrPDFSelectionSnapshot.prepared(from: drag.start, to: drag.end,
                    previous: drag.previous, tolerance: tolerance, on: drag.page, in: view)
                guard let self, !Task.isCancelled else { return }
                // A handle released where there is no text keeps what was selected.
                let snapshot = prepared ?? drag.fallback
                let publishes = nativeDrag.canPublish(nativeRange(in: view))
                    && view.visiblePages.contains(drag.page)
                dragTask = nil
                nativeDrag.pending = nil
                guard !isDismantled, !hidesNativeAccessibility,
                      self.pdfView === view, view.document === document else { return }
                guard publishes else {
                    restoreCorrection(in: view)
                    return
                }
                mappedSnapshot = nil
                if let snapshot, snapshot.belongs(to: document) {
                    let requested = ReadrPDFSelectionObserver.nativeSelection(snapshot.nativeSelection, in: document)
                    isPublishingCorrection = true
                    view.setCurrentSelection(snapshot.nativeSelection, animate: false)
                    isPublishingCorrection = false
                    let returned = nativeRange(in: view)
                    if ReadrPDFInteractionState.keepsMapping(captured: requested, current: returned) {
                        mappedNative = returned
                        mappedSnapshot = snapshot
                    } else {
                        ReadrPDFSelectionObserver.log.notice("PDFKit changed the corrected range; using its text")
                    }
                }
                showCorrection(mappedSnapshot, in: view)
                nativeDrag.publish(nativeRange(in: view))
                selectionObserver.selectionDidChange(in: view, mapped: mappedSnapshot)
            }
            return true
        }

        /// Tracks the last restored page to avoid re-applying on every updateUIView.
        var lastRestoredPage: Int?
        /// Tracks the last password attempt ID to detect retries (including same password).
        var lastPasswordAttemptId: Int = 0
        /// Whether saved highlights have been restored on this document.
        var didRestoreHighlights: Bool = false
        /// Tracks the last processed pending highlight ID to avoid re-creating.
        var lastPendingHighlightId: Int = 0
        /// Tracks the last search highlight text to avoid re-processing (bug #43).
        /// Reset to nil when the auto-clear timer fires so the same quote can be
        /// navigated to again (Issue 6).
        var lastSearchHighlightText: String?
        /// Retained guard for programmatic selection changes. Transient search
        /// feedback uses highlightedSelections and no longer changes currentSelection.
        var isSearchHighlighting: Bool = false
        var searchPaint: PDFSelection?
        /// Bug #198: tracks the last applied reader theme so updateUIView only
        /// re-applies `applyThemeBackground` when the user actually switched.
        /// Feature #60 WI-11: migrated from the legacy `ReaderTheme`.
        var lastAppliedTheme: ReaderThemeV2?
        /// Feature #64 WI-7: weak reference to the renderer that owns the
        /// `[UUID: [PDFAnnotation]]` map. `handleTap` consults this to detect
        /// taps on highlight annotations and post `.readerHighlightTapped`
        /// (the unified popover's trigger) before falling through to the
        /// chrome-toggle path.
        weak var highlightRenderer: PDFHighlightRenderer?
        /// Cancellable work item for the selection auto-clear timer (Issue 7).
        /// Stored so a new search highlight can cancel the previous timer, preventing
        /// a stale timer from clearing the wrong selection.
        var clearSearchWorkItem: DispatchWorkItem?

        /// Bug #239 — current layout preference, mirrored from the bridge's
        /// `layout` parameter on every `makeUIView` / `updateUIView`. The
        /// PDF tap handler consults this via `ReaderTapZoneRouter` so a
        /// side-tap in `.paged` layout posts `.readerNextPage` /
        /// `.readerPreviousPage` instead of toggling chrome. In `.scroll`
        /// (PDFKit's `.singlePageContinuous` default) every tap collapses
        /// to `.readerContentTapped`.
        var pagedLayout: EPUBLayoutPreference?

        private var aiDocumentFacade: AIPDFKitDocumentFacade?
        private var aiDocumentRegistration: AIDocumentRegistration?

        init(readerToken: UUID) {
            self.readerToken = readerToken
            super.init()
        }

        func bindNativePresentation(to surface: ReadrPDFNativeSurfaceView) {
            nativeSurface = surface
            surface.pdfView.onWillPerformPublicNavigation = { [weak self, weak surface] in
                guard let self, let surface, !self.isDismantled,
                      self.nativeSurface === surface, self.pdfView === surface.pdfView,
                      self.viewConnection?.pdfView === surface.pdfView,
                      self.pendingNativePresentation != nil,
                      !self.isApplyingNativePresentation,
                      !surface.isPerformingNativeLayout else { return }
                // Cancellation is not permission to overwrite a protected
                // cache. Existing real-interaction/explicit-page gates decide it.
                self.cancelPendingNativePresentation()
#if DEBUG
                surface.pdfView.recordViewportDiagnostic("resume.public-navigation.cancelled", measurements: [
                    "pending": self.pendingNativePresentation == nil ? 0 : 1])
#endif
            }
            surface.onNativeLayout = { [weak self] in
                self?.synchronizeNativeResumePanObservation()
                self?.applyNativePresentationIfReady()
            }
            surface.onWillLeaveWindow = { [weak self] in self?.saveNativePresentation() }
            for name in [Notification.Name.PDFViewChangedHistory, .PDFViewScaleChanged, .PDFViewPageChanged] {
                NotificationCenter.default.addObserver(self,
                    selector: #selector(nativeResumeNavigationChanged(_:)),
                    name: name, object: surface.pdfView)
            }
            NotificationCenter.default.addObserver(self,
                selector: #selector(saveNativePresentationBeforeBackground(_:)),
                name: UIApplication.willResignActiveNotification, object: nil)
        }

        /// Canonical page restoration remains authoritative. Only its first
        /// resolved page can arm this subordinate presentation restore.
        func resolveInitialNativePresentation(canonicalPage: Int?, isReady: Bool) {
            guard isReady, !isDismantled, let viewModel, viewModel.isDocumentLoaded,
                  let view = pdfView as? ReadrPDFViewportView,
                  viewConnection?.pdfView === view,
                  let identity = viewConnection?.documentIdentity,
                  let document = view.document, !document.isLocked else { return }
            defer { synchronizeNativeResumePanObservation() }
            if didResolveNativePresentation {
                if !reportsPageChanges || view.accessibilityElementsHidden {
                    cancelPendingNativePresentation(permitsSaving: true)
                }
                return
            }
            didResolveNativePresentation = true
            nativePresentationDocumentIdentity = identity
            permitsNativePresentationSave = true
            // Reading View owns its independent text resume. Do not replay a
            // native cache when that other surface is initially active.
            guard reportsPageChanges, !view.accessibilityElementsHidden,
                  !nativeResumeWasInterrupted, let canonicalPage,
                  let saved = nativePresentationStore.nativePresentation(
                    fingerprint: viewModel.bookFingerprintKey, canonicalPage: canonicalPage),
                  saved.pageCount == document.pageCount,
                  saved.displayBox == Int(view.displayBox.rawValue) else { return }
            permitsNativePresentationSave = false
            pendingNativePresentation = (identity, saved)
            // Request a real owned layout, not a delay or a replay loop. The
            // callback may wait for window/document readiness; it applies once.
            nativeSurface?.setNeedsLayout()
#if DEBUG
            view.recordViewportDiagnostic("resume.pending.requested-layout", measurements: [
                "pending": 1, "page": Double(saved.pageIndex)])
#endif
        }

        func applyNativePresentationIfReady() {
#if DEBUG
            (pdfView as? ReadrPDFViewportView)?.recordViewportDiagnostic("resume.apply.enter", measurements: [
                "pending": pendingNativePresentation == nil ? 0 : 1])
#endif
            guard let pending = pendingNativePresentation else { return }
            guard !isDismantled, reportsPageChanges,
                  let view = pdfView as? ReadrPDFViewportView,
                  !view.accessibilityElementsHidden,
                  viewConnection?.pdfView === view,
                  viewConnection?.documentIdentity == pending.identity else {
#if DEBUG
                (pdfView as? ReadrPDFViewportView)?.recordViewportDiagnostic("resume.apply.rejected")
#endif
                cancelPendingNativePresentation()
                return
            }
            guard view.isReadyForPresentationResume else {
#if DEBUG
                view.recordViewportDiagnostic("resume.apply.waiting-layout")
#endif
                return
            }
            // Consume BEFORE PDFKit navigation/notifications. No later layout
            // can replay this initial position over a user's newer navigation.
            cancelPendingNativePresentation()
            isApplyingNativePresentation = true
            defer { isApplyingNativePresentation = false }
            permitsNativePresentationSave = view.restorePresentationResume(pending.value)
#if DEBUG
            view.recordViewportDiagnostic("resume.apply.result", measurements: [
                "restoreSucceeded": permitsNativePresentationSave ? 1 : 0])
#endif
            synchronizeNativeResumePanObservation()
#if DEBUG
            view.recordViewportDiagnostic("resume.apply.after-pan-observation", measurements: [
                "restoreSucceeded": permitsNativePresentationSave ? 1 : 0])
#endif
        }

        func cancelPendingNativePresentation(permitsSaving: Bool = false) {
            pendingNativePresentation = nil
            if permitsSaving && didResolveNativePresentation { permitsNativePresentationSave = true }
            if permitsNativePresentationSave { removeNativeResumePanObservation() }
        }

        func invalidateNativePresentation() {
            pendingNativePresentation = nil
            removeNativeResumePanObservation()
        }

        private func removeNativeResumePanObservation() {
            nativeResumePan?.removeTarget(self, action: #selector(nativeResumePanChanged(_:)))
            nativeResumePan = nil
        }

        private func synchronizeNativeResumePanObservation() {
            guard !isDismantled, !permitsNativePresentationSave else {
                removeNativeResumePanObservation()
                return
            }
            guard let view = pdfView as? ReadrPDFViewportView,
                  let pan = view.nativePresentationPanGestureRecognizer else { return }
            guard nativeResumePan !== pan else { return }
            removeNativeResumePanObservation()
            nativeResumePan = pan
            pan.addTarget(self, action: #selector(nativeResumePanChanged(_:)))
        }

        private func nativeResumeUserNavigationBegan() {
            (pdfView as? ReadrPDFViewportView)?.discardLimitedOrigin()
            nativeResumeWasInterrupted = true
            cancelPendingNativePresentation(permitsSaving: true)
        }

        @objc func nativeResumePanChanged(_ gesture: UIPanGestureRecognizer) {
            if gesture.state == .began || gesture.state == .changed {
                nativeResumeUserNavigationBegan()
            }
        }

        @objc func nativeResumeNavigationChanged(_ notification: Notification) {
            guard !isDismantled, pendingNativePresentation != nil,
                  (notification.object as? PDFView) === pdfView,
                  nativeSurface?.isPerformingNativeLayout != true else { return }
            // This also covers public destination navigation within one page.
            // Structural layout's own fit/history callbacks are synchronous
            // inside the owned surface and are not new user navigation.
            // A late PDFKit callback cannot authorize overwriting the old
            // cache with default fit. Keep the weak pan target until a real
            // interaction (or an explicit later page request) permits capture.
            cancelPendingNativePresentation()
        }

        func saveNativePresentation() {
            guard !isDismantled, didResolveNativePresentation,
                  permitsNativePresentationSave, pendingNativePresentation == nil,
                  reportsPageChanges, let viewModel, viewModel.isDocumentLoaded,
                  let identity = nativePresentationDocumentIdentity,
                  viewConnection?.documentIdentity == identity,
                  let view = pdfView as? ReadrPDFViewportView,
                  let value = view.capturePresentationResume(),
                  value.pageIndex == viewModel.currentPageIndex else { return }
            nativePresentationStore.saveNativePresentation(value,
                fingerprint: viewModel.bookFingerprintKey)
        }

        @objc func saveNativePresentationBeforeBackground(_ notification: Notification) {
            saveNativePresentation()
        }

        func attachAIDocument(
            document: PDFDocument,
            pdfView: PDFView,
            fingerprint: DocumentFingerprint
        ) {
            guard !document.isLocked else { return }
            if aiDocumentFacade?.isAttached(to: document) == true { return }
            detachAIDocument()
            let facade = AIPDFKitDocumentFacade(document: document, pdfView: pdfView,
                currentPageIndexProvider: { [weak viewModel = self.viewModel] in
                    guard let viewModel, viewModel.isDocumentLoaded else { return nil }
                    return viewModel.currentPageIndex
                })
            let provider = AIPDFDocumentProvider(
                fingerprint: fingerprint,
                facade: facade
            )
            let session = AIDocumentSessionID(
                fingerprintKey: fingerprint.canonicalKey,
                readerToken: readerToken
            )
            aiDocumentFacade = facade
            aiDocumentRegistration = AIDocumentProviderRegistry.shared.attach(
                provider,
                for: session
            )
        }

        func detachAIDocument() {
            if let registration = aiDocumentRegistration {
                AIDocumentProviderRegistry.shared.detach(registration)
            }
            aiDocumentRegistration = nil
            aiDocumentFacade?.detach()
            aiDocumentFacade = nil
        }

        /// Apply the return only after the original surface is visible and
        /// its new native toolbar geometry has had a layout pass. A PDFView
        /// reports the page crossing its vertical midpoint in continuous mode;
        /// a pre-layout callback may therefore report the adjacent page.
        func synchronizeModeReturn(
            _ request: ReadrPDFModeReturnRequest?,
            completion: ((UUID, Int) -> Void)?
        ) {
            modeReturnCompletion = completion
            guard activeModeReturn != request else { return }
            modeReturnTask?.cancel()
            modeReturnTask = nil
            activeModeReturn = request
            guard let request else { return }
            cancelPendingNativePresentation(permitsSaving: true)
            modeReturnTask = Task { @MainActor [weak self] in
                // Bounded settle window, tied to this exact document/request;
                // never continuously force a reading position.
                for delay in [0, 60, 120] {
                    if delay > 0 {
                        do { try await Task.sleep(for: .milliseconds(delay)) }
                        catch { return }
                    } else { await Task.yield() }
                    guard !Task.isCancelled, let self,
                          !self.isDismantled, self.activeModeReturn == request,
                          self.viewConnection?.documentIdentity == request.documentIdentity,
                          let view = self.pdfView, let document = view.document,
                          let page = document.page(at: request.pageIndex) else { return }
                    view.layoutIfNeeded()
                    if Self.hasUserScroll(in: view) { break }
                    if view.currentPage !== page {
                        // Top of the actual source page, not a stale glyph
                        // destination at the bottom of the previous viewport.
                        let box = page.bounds(for: view.displayBox)
                        let target = PDFDestination(page: page,
                            at: CGPoint(x: box.minX, y: box.maxY))
                        target.zoom = view.scaleFactor
                        view.go(to: target)
                        view.layoutIfNeeded()
                        if view.currentPage !== page {
                            view.openPage(page)
                            view.layoutIfNeeded()
                        }
                    }
                }
                guard !Task.isCancelled, let self else { return }
                self.completeModeReturn(request)
            }
        }

        private static func hasUserScroll(in view: UIView) -> Bool {
            if let scroll = view as? UIScrollView, scroll.isTracking || scroll.isDragging { return true }
            return view.subviews.contains { hasUserScroll(in: $0) }
        }

        private func completeModeReturn(_ request: ReadrPDFModeReturnRequest) {
            guard !isDismantled, activeModeReturn == request,
                  viewConnection?.documentIdentity == request.documentIdentity,
                  let view = pdfView, let document = view.document,
                  let page = view.currentPage else { return }
            let index = document.index(for: page)
            guard index != NSNotFound else { return }
            // Publish the actual native page, never a synthetic indicator.
            modeReturnCompletion?(request.id, index)
            activeModeReturn = nil
            modeReturnTask = nil
        }

        @objc func observeNativePinch(_ gesture: UIPinchGestureRecognizer) {
            guard !isDismantled, let view = pdfView,
                  !view.accessibilityElementsHidden, let document = view.document,
                  !document.isLocked else { return }
            switch gesture.state {
            case .began:
                nativeResumeUserNavigationBegan()
                if let request = activeModeReturn {
                    modeReturnTask?.cancel()
                    completeModeReturn(request)
                }
                let start = view.scaleFactor
                guard start.isFinite, start > 0 else { return }
                pinchStartScale = start
                pinchStartPage = view.currentPage
                pinchNativeResponded = false
                pinchFallbackUsed = false
                // PDFKit's automatic fit is for layout, not an active manual
                // zoom. The public min/max API disables autoScales; preserve
                // the existing scale and leave the native gesture attached.
                let fit = view.scaleFactorForSizeToFit
                let baseline = fit.isFinite && fit > 0 ? fit : start
                view.autoScales = false
                view.minScaleFactor = min(start, baseline) * 0.5
                view.maxScaleFactor = max(start, baseline) * 6
                view.scaleFactor = start
            case .changed, .ended:
                guard let start = pinchStartScale,
                      gesture.scale.isFinite, gesture.scale > 0 else { return }
                if !pinchFallbackUsed && abs(view.scaleFactor - start) > 0.005 {
                    pinchNativeResponded = true
                }
                // Normal PDFKit zoom is authoritative. If the system
                // recognizer leaves scale unchanged (observed after a
                // toolbar/thumbnail relayout), use the same PDFView's public
                // scale API for this real gesture, without a second renderer.
                if !pinchNativeResponded && (pinchFallbackUsed
                        || abs(gesture.scale - 1) > 0.04) {
                    pinchFallbackUsed = true
                    view.scaleFactor = min(view.maxScaleFactor,
                        max(view.minScaleFactor, start * gesture.scale))
                }
                if gesture.state == .ended {
                    view.layoutIfNeeded()
                    if let page = pinchStartPage, view.currentPage !== page {
                        view.openPage(page)
                    }
                    pinchStartScale = nil
                    pinchStartPage = nil
                }
            case .cancelled, .failed:
                pinchStartScale = nil
                pinchStartPage = nil
            default: break
            }
        }

        @objc func pageDidChange(_ notification: Notification) {
            guard !isDismantled, !isApplyingNativePresentation,
                  reportsPageChanges, activeModeReturn == nil, let pdfView,
                  let currentPage = pdfView.currentPage,
                  let document = pdfView.document else {
                return
            }
            if let viewConnection, viewConnection.pdfView !== pdfView { return }
            let pageIndex = document.index(for: currentPage)
            guard pageIndex != NSNotFound else { return }
            viewModel?.pageDidChange(to: pageIndex)
        }

        @objc func selectionDidChange(_ notification: Notification) {
            guard !isDismantled, !isSearchHighlighting, let pdfView else { return }
            if pdfView.currentSelection == nil, !isPublishingCorrection {
                // At once: a new range can follow before the deferred work below.
                selectionPainter.clear()
                if dragStart == nil, grip == nil {
                    cancelPDFDrag()
                    mappedSnapshot = nil
                }
            }
            if dragStart != nil {
                dragChangedSelection = true
                mappedSnapshot = nil
            }
            if pdfView.document?.allowsCopying != true {
                // Revoke native handles immediately so the system Copy path
                // cannot expose text from an accessibility-only PDF.
                if pdfView.currentSelection != nil { pdfView.clearSelection() }
                selectionObserver.invalidate(notify: false)
                Task { @MainActor [weak self] in
                    guard let self, !self.isDismantled else { return }
                    self.onSelectionSettled?(nil)
                }
                return
            }
            // PDFKit can emit this synchronously during updateUIView's page
            // navigation. Deliver after that pass before touching SwiftUI's
            // menu/cache state; the observer reads the latest native range.
            Task { @MainActor [weak self, weak pdfView] in
                guard let self, let pdfView, !isDismantled,
                      self.pdfView === pdfView, grip == nil else { return }
                let current = nativeRange(in: pdfView)
                switch nativeDrag.change(to: current, at: ProcessInfo.processInfo.systemUptime) {
                case .wait: return
                case .correct: if correctLiftedDrag(in: pdfView) { return }
                case .end: if dragStart == nil { cancelPDFDrag() }
                case .restore:
                    dragTask?.cancel()
                    dragTask = nil
                    nativeDrag.pending = nil
                    restoreCorrection(in: pdfView)
                    return
                case .forward: break
                }
                if dragTask != nil { cancelPDFDrag() }
                if mappedNative == nil || mappedNative != current {
                    mappedSnapshot = nil
                    if dragStart == nil { selectionPainter.clear() }
                }
                selectionObserver.selectionDidChange(in: pdfView, mapped: mappedSnapshot)
            }
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            // Gate tap on no active selection to avoid clearing selection
            if let pdfView, pdfView.currentSelection != nil {
                return
            }

            // The delegate normally rejects this touch before PDFKit can
            // navigate. Keep a defensive link check for direct callbacks too.
            if let pdfView, !shouldReceive(gesture, at: gesture.location(in: pdfView)) { return }

            // Feature #64 WI-7: check whether the tap hit an existing
            // highlight annotation before the chrome-toggle path. If it did,
            // post `.readerHighlightTapped` (which the unified highlight-action
            // popover observes via `HighlightPopoverModifier`) and DO NOT fire
            // `.readerContentTapped`. WI-7 removed feature #53's long-press
            // delete `UIMenu` and feature #55's read-only note preview — a tap
            // now opens the unified popover.
            if pdfView?.document?.allowsCopying == true, pdfView?.document?.allowsCommenting == true,
               let event = resolveHighlightTapEvent(at: gesture.location(in: pdfView ?? UIView())) {
                NotificationCenter.default.post(
                    name: .readerHighlightTapped, object: event,
                    userInfo: ReadrReaderEventTarget.userInfo(readerToken: readerToken)
                )
                return
            }

            // Bug #239 — route the content-tap through the tap-zone router
            // so side-zone taps in Paged layout fire `.readerNextPage` /
            // `.readerPreviousPage` (the producer feature #54 WI-3 deleted).
            // In Scroll layout (or nil), the router collapses to
            // `.readerContentTapped` — the legacy chrome-toggle behavior.
            if let pdfView {
                let location = gesture.location(in: pdfView)
                ReaderTapZoneRouter.dispatch(
                    x: location.x,
                    totalWidth: pdfView.bounds.width,
                    layout: pagedLayout
                )
            } else {
                NotificationCenter.default.post(name: .readerContentTapped, object: nil)
            }
        }

        /// Resolves a point in `pdfView` coordinates to a `ReaderHighlightTapEvent`
        /// when it lands on a persisted highlight annotation — the hit-test
        /// `handleTap` uses to post `.readerHighlightTapped` (the unified
        /// popover's trigger). Returns nil on a miss.
        private func resolveHighlightTapEvent(at location: CGPoint) -> ReaderHighlightTapEvent? {
            guard let pdfView,
                  let renderer = highlightRenderer,
                  !renderer.annotationMap.isEmpty,
                  let page = pdfView.page(for: location, nearest: false)
            else { return nil }
            let pagePoint = pdfView.convert(location, to: page)
            // Bug #287 / GH #1268: tolerance-aware hit-test — a near-miss
            // within slop of a thin highlight annotation resolves (and is
            // absorbed) instead of falling through to the page-turn router.
            guard let highlightID = PDFHighlightTapResolver.resolveHighlightIDWithTolerance(
                atPagePoint: pagePoint,
                onPage: page,
                annotationMap: renderer.annotationMap
            ) else { return nil }
            // Screen rect for popover anchoring: prefer the annotation whose
            // exact bounds contain the point; on a slop-only hit (the tap
            // landed just outside the glyph), anchor to the nearest annotation
            // of the resolved highlight on this page so the popover still has
            // a sensible source rect.
            var sourceRect: CGRect = .zero
            if let annotations = renderer.annotationMap[highlightID] {
                let onPage = annotations.filter { $0.page === page }
                let anchor = onPage.first(where: { $0.bounds.contains(pagePoint) })
                    ?? onPage.min(by: { lhs, rhs in
                        let dl = hypot(lhs.bounds.midX - pagePoint.x,
                                       lhs.bounds.midY - pagePoint.y)
                        let dr = hypot(rhs.bounds.midX - pagePoint.x,
                                       rhs.bounds.midY - pagePoint.y)
                        return dl < dr
                    })
                if let anchor {
                    sourceRect = pdfView.convert(anchor.bounds, from: page)
                }
            }
            return ReaderHighlightTapEvent(highlightID: highlightID, sourceRect: sourceRect,
                windowRect: sourceRect == .zero ? nil : pdfView.convert(sourceRect, to: nil))
        }

        // Bug #32: allow the chrome-toggle tap to fire alongside PDFView's
        // internal gestures. Feature #64 WI-7 removed the highlight
        // long-press recognizer (the unified popover is tap-triggered), so
        // the tap is the only recognizer this coordinator owns — it always
        // recognizes simultaneously with PDFKit's gestures.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            gestureRecognizer !== handleObserver && otherGestureRecognizer !== handleObserver
        }

        /// UIKit asks before touchesBegan, while the touched source page is
        /// still current. A later handleTap-only check can inspect the new
        /// destination page after PDFKit has already followed the link.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let pdfView else { return true }
            return shouldReceive(gestureRecognizer, at: touch.location(in: pdfView))
        }

        func shouldReceive(_ recognizer: UIGestureRecognizer, at location: CGPoint) -> Bool {
            if recognizer === handleObserver { return selectionPainter.grip(at: location) != nil }
            if recognizer === dragObserver { return selectionPainter.grip(at: location) == nil }
            guard recognizer is UITapGestureRecognizer, let pdfView else { return true }
            let isNativeLink = ReadrPDFNativeLinkHitTest.containsLink(at: location, in: pdfView)
            if isNativeLink { nativeResumeUserNavigationBegan() }
            return !isNativeLink
        }

        deinit {
            MainActor.assumeIsolated {
                invalidateNativePresentation()
                detachAIDocument()
                clearSearchWorkItem?.cancel()
                clearSearchWorkItem = nil
            }
            NotificationCenter.default.removeObserver(self)
        }
    }
}
#endif
