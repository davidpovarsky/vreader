# Required PDF reader changes for Claude

Apply the complete patch against the final working tree based on bc04f293. Verify with `git apply --check .reports/ui.patch`. The unified diff below gives the file, old and new line numbers and exact before and after text. Leave both reports untracked. These reader files are unchanged in the worktree.

## Ship together

- PDFReaderContainerView and its ReadingMode, Overlays and Selection extensions prepare only the target page before activation, turns, seek, locator jumps and actions. Keep the pending resume flag through the restored page change until activation completes. An early Next or Previous updates the canonical page and activates its destination. Returning to Original Pages uses the current source's retained model in the original synchronous deactivate call. Navigation cannot cancel that return and leave page reporting off. Keep producer token dismissal and validation together so an abandoned selection cannot reopen its menu. Legacy quotes resolve against native text first.
- ReadrPDFReadingSession caps its nearby sources by bytes. ReadrPDFReadingView and ReadrPDFReflowHighlights use the retained model through projection and prepare a cold fallback asynchronously. Without these edits, eviction or a large page can block rendering and native offsets can paint unrelated text or bind notes to the wrong words. Only complete verified anchors can supply logical ranges.
- PDFViewBridge and ReadrPDFSelectionObserver forward the snapshot with its native ranges to Copy, Ask, Listen and annotation actions. Preserve the old selection at touch start so the model can check for a stationary handle. A replacement range cancels pending work and passes through the existing menu observer. Synchronize the coordinator at creation and every update to cancel drags when entering Reading view. Keep the separate position-checked legacy search paint lifetime.

## One-page replay

On macOS run `swift .reports/dump-glyphs.swift document.pdf 22 .reports/page-22.json` with a one-based page number and a new output path. The default is masked. The script writes its summary to standard output. Keep dumps untracked.

In the Linux geometry tests use `let model = try ReadrPDFGlyphDump.load(URL(fileURLWithPath: "/absolute/path/to/page-22.json"))`. The loader in ReadrPDFPageTextTests.swift honors `selectionMatches` before comparing the masked strings. The masked characters already carry the script and digit classes represented by `kind`. Use UTF-16 ranges and rectangles to check the column assignment, word movement and drag coverage. Masked text cannot verify real words, final-letter spacing, exact punctuation and bracket pairing, original niqqud or actual quote and search matches.

## Mac checks still required

Run PDF suites and the words and visual fixtures. On iPad check actual page 22 paint, right-column drags, both first handles, a new nearby drag, multi-page selection, links and scrolling. During cold preparation replace or clear a selection, dismiss the reflow menu, switch modes and turn in either direction. Verify native reporting after returning and source consistency on fast seeks. Force cache eviction and profile projection, oversized pages and the 691-page search. Linux cannot verify PDFKit notification order, gesture interaction, paint or frame latency.

```diff
--- a/vreader/Views/Reader/PDFViewBridge.swift
+++ b/vreader/Views/Reader/PDFViewBridge.swift
@@ -112,6 +112,7 @@
         )
 
         context.coordinator.pdfView = pdfView
+        context.coordinator.hidesNativeAccessibility = hidesNativeAccessibility
         context.coordinator.viewModel = viewModel
         context.coordinator.highlightRenderer = highlightRenderer
         context.coordinator.viewConnection = viewConnection
@@ -141,6 +142,15 @@
         pinchObserver.delaysTouchesEnded = false
         pdfView.addGestureRecognizer(pinchObserver)
 
+        let drag = UILongPressGestureRecognizer(target: context.coordinator,
+            action: #selector(Coordinator.observePDFTextDrag(_:)))
+        drag.minimumPressDuration = 0
+        drag.cancelsTouchesInView = false
+        drag.delaysTouchesBegan = false
+        drag.delaysTouchesEnded = false
+        drag.delegate = context.coordinator
+        pdfView.addGestureRecognizer(drag)
+
         // Observe page changes
         NotificationCenter.default.addObserver(
             context.coordinator,
@@ -181,6 +191,7 @@
     }
 
     func updateUIView(_ pdfView: PDFView, context: Context) {
+        context.coordinator.hidesNativeAccessibility = hidesNativeAccessibility
         defer {
             context.coordinator.synchronizeModeReturn(
                 hidesNativeAccessibility ? nil : modeReturnRequest,
@@ -324,18 +335,21 @@
             let pdfViewRef = pdfView
             let coordinator = context.coordinator
             let targetPage = pdfView.currentPage
-            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
+            coordinator.quoteTask?.cancel()
+            coordinator.quoteTask = Task { @MainActor in
+                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                 guard !coordinator.isDismantled, pdfViewRef.document === document,
                       coordinator.lastSearchHighlightText == searchText,
                       document.allowsCopying, let targetPage,
                       pdfViewRef.currentPage === targetPage,
-                      let text = targetPage.string,
-                      let range = ReadrPDFQuoteResolver.uniqueRange(of: searchText, in: text),
-                      range.length > 0, range.location >= 0,
-                      range.location < targetPage.numberOfCharacters,
-                      range.length <= targetPage.numberOfCharacters - range.location,
-                      let match = targetPage.selection(for: range),
-                      match.string?.utf16.elementsEqual(searchText.utf16) == true else { return }
+                      let model = try? await ReadrPDFPageGeometry.prepare(targetPage, isCurrent: {
+                          !coordinator.isDismantled && coordinator.lastSearchHighlightText == searchText
+                              && pdfViewRef.document === document && document.allowsCopying
+                              && pdfViewRef.currentPage === targetPage
+                      }),
+                      let match = ReadrPDFPageGeometry.withModel(model, on: targetPage, {
+                          ReadrPDFPageGeometry.uniqueSelection(for: searchText, on: targetPage)
+                      }) else { return }
                 // Legacy quotes have no occurrence identity. Paint only one
                 // verified literal match on the actual target page.
                 if let paint = ReadrPDFSearchPaint.show(match, in: pdfViewRef) {
@@ -374,6 +388,9 @@
         (pdfView as? ReadrPDFViewportView)?.invalidateViewportPreservation()
         coordinator.synchronizeModeReturn(nil, completion: nil)
         coordinator.selectionObserver.invalidate(notify: false)
+        coordinator.dragTask?.cancel()
+        coordinator.quoteTask?.cancel()
+        coordinator.mappedSnapshot = nil
         if let paint = coordinator.searchPaint { ReadrPDFSearchPaint.clear(paint, from: pdfView) }
         coordinator.searchPaint = nil
         coordinator.viewConnection?.disconnect(pdfView)
@@ -543,11 +560,104 @@
         private var pinchFallbackUsed = false
     /// Reading view retains the native document for range mapping and zoom,
     /// but VoiceOver must only discover the active reader surface.
-    var hidesNativeAccessibility = false
+        var hidesNativeAccessibility = false {
+            didSet {
+                nativeDrag.hidden = hidesNativeAccessibility
+                guard hidesNativeAccessibility, !oldValue else { return }
+                cancelPDFDrag()
+                mappedSnapshot = nil
+                mappedNative = nil
+                selectionObserver.invalidate(notify: false)
+            }
+        }
         var onSelectionSettled: ((ReadrPDFSelectionSnapshot?) -> Void)?
         lazy var selectionObserver = ReadrPDFSelectionObserver { [weak self] snapshot in
             self?.onSelectionSettled?(snapshot)
         }
+
+        private weak var dragPage: PDFPage?
+        private var dragStart: CGPoint?
+        private var previousSelection: PDFSelection?
+        private var dragChangedSelection = false
+        private var nativeDrag = ReadrPDFInteractionState.NativeDrag()
+        private var mappedNative: ReadrPDFInteractionState.NativeSelection?
+        fileprivate var mappedSnapshot: ReadrPDFSelectionSnapshot?
+        fileprivate var dragTask: Task<Void, Never>?
+        fileprivate var quoteTask: Task<Void, Never>?
+
+        private func nativeRange(in view: PDFView) -> ReadrPDFInteractionState.NativeSelection? {
+            guard let selection = view.currentSelection, selection.pages.count == 1,
+                  let page = selection.pages.first, let document = view.document,
+                  page.document === document else { return nil }
+            let ranges = (0..<selection.numberOfTextRanges(on: page)).map { selection.range(at: $0, on: page) }
+            return .init(page: document.index(for: page), ranges: ranges)
+        }
+
+        private func cancelPDFDrag() {
+            dragTask?.cancel()
+            dragTask = nil
+            nativeDrag.pending = nil
+            dragPage = nil
+            dragStart = nil
+            previousSelection = nil
+        }
+
+        @objc func observePDFTextDrag(_ gesture: UILongPressGestureRecognizer) {
+            guard !isDismantled, !hidesNativeAccessibility, let view = pdfView,
+                  let document = view.document, !document.isLocked, document.allowsCopying else { return }
+            let location = gesture.location(in: view)
+            switch gesture.state {
+            case .began:
+                if dragTask != nil {
+                    cancelPDFDrag()
+                    selectionObserver.selectionDidChange(in: view)
+                }
+                dragChangedSelection = false
+                previousSelection = view.currentSelection?.copy() as? PDFSelection
+                dragPage = view.page(for: location, nearest: false)
+                dragStart = dragPage.map { view.convert(location, to: $0) }
+            case .ended:
+                defer { dragStart = nil; dragPage = nil; previousSelection = nil }
+                guard dragChangedSelection, let page = dragPage, let point = dragStart,
+                      page === view.page(for: location, nearest: false),
+                      let native = view.currentSelection, native.pages.count == 1, native.pages.first === page,
+                      ReadrPDFPageText.needsOrdering(page.string ?? "") else { return }
+                let end = view.convert(location, to: page)
+                guard hypot(point.x - end.x, point.y - end.y) * view.scaleFactor > 3 else { return }
+                let previous = previousSelection
+                nativeDrag.pending = nativeRange(in: view)
+                selectionObserver.invalidate()
+                dragTask = Task { @MainActor [weak self, weak view] in
+                    defer {
+                        if !Task.isCancelled {
+                            self?.dragTask = nil
+                            self?.nativeDrag.pending = nil
+                        }
+                    }
+                    guard let view, view.scaleFactor > 0 else { return }
+                    let snapshot = try? await ReadrPDFSelectionSnapshot.prepared(from: point, to: end,
+                        previous: previous, tolerance: 32 / view.scaleFactor, on: page, in: view)
+                    guard let self, !Task.isCancelled, !isDismantled, !hidesNativeAccessibility,
+                          self.pdfView === view, view.document === document else { return }
+                    guard nativeDrag.canPublish(nativeRange(in: view)) else {
+                        selectionObserver.selectionDidChange(in: view)
+                        return
+                    }
+                    if let snapshot, snapshot.belongs(to: document) {
+                        view.setCurrentSelection(snapshot.nativeSelection, animate: false)
+                        mappedNative = nativeRange(in: view)
+                        mappedSnapshot = snapshot
+                    }
+                    selectionObserver.selectionDidChange(in: view, mapped: snapshot)
+                }
+            case .cancelled, .failed:
+                dragStart = nil
+                dragPage = nil
+                previousSelection = nil
+            default: break
+            }
+        }
+
         /// Tracks the last restored page to avoid re-applying on every updateUIView.
         var lastRestoredPage: Int?
         /// Tracks the last password attempt ID to detect retries (including same password).
@@ -953,6 +1063,10 @@
 
         @objc func selectionDidChange(_ notification: Notification) {
             guard !isDismantled, !isSearchHighlighting, let pdfView else { return }
+            if dragStart != nil {
+                dragChangedSelection = true
+                mappedSnapshot = nil
+            }
             if pdfView.document?.allowsCopying != true {
                 // Revoke native handles immediately so the system Copy path
                 // cannot expose text from an accessibility-only PDF.
@@ -970,7 +1084,11 @@
             Task { @MainActor [weak self, weak pdfView] in
                 guard let self, let pdfView, !isDismantled,
                       self.pdfView === pdfView else { return }
-                selectionObserver.selectionDidChange(in: pdfView)
+                let current = nativeRange(in: pdfView)
+                guard nativeDrag.shouldForward(current) else { return }
+                if dragTask != nil { cancelPDFDrag() }
+                if mappedNative == nil || mappedNative != current { mappedSnapshot = nil }
+                selectionObserver.selectionDidChange(in: pdfView, mapped: mappedSnapshot)
             }
         }
 
--- a/vreader/Views/Reader/ReadrPDFSelectionObserver.swift
+++ b/vreader/Views/Reader/ReadrPDFSelectionObserver.swift
@@ -18,7 +18,7 @@
         self.onSettled = onSettled
     }
 
-    func selectionDidChange(in view: PDFView) {
+    func selectionDidChange(in view: PDFView, mapped: ReadrPDFSelectionSnapshot? = nil) {
         // Invalidate the prior token as soon as a handle moves. A pending menu
         // action must not operate on yesterday's range during a fresh drag.
         invalidate()
@@ -27,13 +27,15 @@
               !(selection.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
         let expectedGeneration = generation
         let delay = delay
-        task = Task { [weak self, weak view, weak document] in
+        task = Task { [weak self, weak view, weak document, weak expected = selection] in
             do { try await Task.sleep(for: delay) }
             catch { return }
             guard !Task.isCancelled, let self, let view, let document,
                   generation == expectedGeneration, view.document === document,
                   let selection = view.currentSelection,
-                  let snapshot = ReadrPDFSelectionSnapshot.capture(selection: selection, in: view) else { return }
+                  let snapshot = (selection === expected && mapped?.belongs(to: document) == true ? mapped : nil)
+                    ?? ReadrPDFSelectionSnapshot.capture(selection: selection, in: view),
+                  snapshot.belongs(to: document) else { return }
             task = nil
             Self.dismissSystemEditMenus(in: view)
             onSettled(snapshot)
--- a/vreader/Views/Reader/ReadrPDFReflowHighlights.swift
+++ b/vreader/Views/Reader/ReadrPDFReflowHighlights.swift
@@ -14,7 +14,7 @@
     @MainActor
     static func project(_ records: [HighlightRecord], source: ReadrPDFPageSource,
                         connection: ReadrPDFViewConnection) -> Self {
-        guard let page = source.livePage(in: connection), let document = page.document else { return Self() }
+        guard let page = source.livePage(in: connection) else { return Self() }
         var result = Self()
         for record in records where record.locator.page == source.pageIndex {
             let ranges: [NSRange]
@@ -23,22 +23,15 @@
                     result.unmappedCount += 1
                     continue
                 }
-                let selection = PDFSelection(document: document)
-                let rects = PDFAnnotationBridge.denormalizeRects(normalized, pageBounds: page.bounds(for: .mediaBox))
-                for rect in rects where !rect.isEmpty {
-                    if let fragment = page.selection(for: rect) { selection.add(fragment) }
-                }
-                guard let text = selection.string, text.utf16.elementsEqual(record.selectedText.utf16) else {
+                guard let mapped = ReadrPDFAnnotationNavigation.ranges(on: page, normalized: normalized,
+                    quote: record.selectedText) else {
                     result.unmappedCount += 1
                     continue
                 }
-                ranges = (0..<selection.numberOfTextRanges(on: page)).map { selection.range(at: $0, on: page) }
-            } else if let range = ReadrPDFQuoteResolver.uniqueRange(of: record.selectedText, in: source.text,
-                before: record.locator.textContextBefore, after: record.locator.textContextAfter) {
-                ranges = [range]
+                ranges = mapped
             } else {
-                result.unmappedCount += 1
-                continue
+                ranges = ReadrPDFPageGeometry.model(for: page).legacyRanges(of: record.selectedText,
+                    before: record.locator.textContextBefore, after: record.locator.textContextAfter)
             }
             let valid = ranges.filter { source.target(for: $0) != nil }
             guard valid.count == ranges.count, !valid.isEmpty else { result.unmappedCount += 1; continue }
--- a/vreader/Views/Reader/ReadrPDFReadingView.swift
+++ b/vreader/Views/Reader/ReadrPDFReadingView.swift
@@ -18,6 +18,7 @@
     @Environment(\.dynamicTypeSize) private var typeSize
     @State private var render: Render?
     @State private var projection = ReadrPDFReflowHighlights()
+    @State private var projectionPreparation = ReadrPDFPreparation()
     @State private var scrollDelegate = ReadrPDFTextPositionDelegate()
 
     private struct Render {
@@ -73,7 +74,7 @@
             }
             updateProjection()
         }
-        .onDisappear { scrollDelegate.onPosition = nil }
+        .onDisappear { scrollDelegate.onPosition = nil; projectionPreparation.cancel() }
         .onChange(of: records) { _, _ in updateProjection() }
         .onChange(of: connection.generation) { _, _ in updateProjection() }
     }
@@ -173,7 +174,20 @@
     }
 
     private func updateProjection() {
-        projection = ReadrPDFReflowHighlights.project(records, source: source, connection: connection)
+        projectionPreparation.cancel()
+        projection = ReadrPDFReflowHighlights()
+        guard records.contains(where: { $0.locator.page == source.pageIndex }),
+              let page = source.originalPage(in: connection) else { return }
+        if let model = source.preparedModel(for: page) {
+            projection = ReadrPDFPageGeometry.withModel(model, on: page) {
+                ReadrPDFReflowHighlights.project(records, source: source, connection: connection)
+            }
+        } else {
+            projectionPreparation.run(index: source.pageIndex, connection: connection) { live in
+                guard session.source?.id == source.id, live === page else { return }
+                projection = ReadrPDFReflowHighlights.project(records, source: source, connection: connection)
+            }
+        }
     }
 }
 
--- a/vreader/Views/Reader/PDFReaderContainerView.swift
+++ b/vreader/Views/Reader/PDFReaderContainerView.swift
@@ -53,6 +53,10 @@
     @Environment(\.scenePhase) private var scenePhase
     @Environment(\.readerInterfaceKit) var interfaceKit
     @State var pdfViewConnection = ReadrPDFViewConnection()
+    @State var pdfPreparation = ReadrPDFPreparation()
+    @State var pdfActionPreparation = ReadrPDFPreparation()
+    @State var pdfResume = ReadrPDFInteractionState.Resume()
+    @State var pdfMenu = ReadrPDFInteractionState.Menu()
     @State var pdfLocationNotice: PDFLocationNotice?
     @Environment(\.layoutDirection) var pdfLayoutDirection
     @Environment(\.readerViewport) var viewport
@@ -151,6 +155,10 @@
         pdfContent
         .onAppear { onPDFConnectionChange?(pdfViewConnection) }
         .onDisappear {
+            pdfPreparation.cancel()
+            pdfActionPreparation.cancel()
+            pdfMenu.pending = nil
+            pdfResume.clear()
             onPDFConnectionChange?(nil)
             invalidatePDFSelectionMenu()
             pdfNativeNavigation.clear()
@@ -227,6 +235,7 @@
         .onReceive(NotificationCenter.default.publisher(for: .readerNextPage)) { _ in
             guard viewModel.isDocumentLoaded else { return }
             if usesPDFReadingView { turnPDFReadingPage(forward: true); return }
+            pdfPreparation.cancel()
             nativeModeReturnRequest = nil
             pageNavigator.nextPage()
             let page = pageNavigator.currentPage
@@ -236,6 +245,7 @@
         .onReceive(NotificationCenter.default.publisher(for: .readerPreviousPage)) { _ in
             guard viewModel.isDocumentLoaded else { return }
             if usesPDFReadingView { turnPDFReadingPage(forward: false); return }
+            pdfPreparation.cancel()
             nativeModeReturnRequest = nil
             pageNavigator.previousPage()
             let page = pageNavigator.currentPage
@@ -257,8 +267,8 @@
             )
             // Keep page navigator in sync with PDFView scroll (WI-B09)
             pageNavigator.syncCurrentPage(newPage)
-            if usesPDFReadingView, pdfReadingSession.source?.pageIndex != newPage {
-                _ = pdfReadingSession.moveToPage(newPage, offsetUTF16: 0)
+            if usesPDFReadingView, !pdfReadingSession.isActive || pdfReadingSession.source?.pageIndex != newPage {
+                preparePDFReadingPage(newPage)
             }
             // Notify ReaderContainerView of the live position for AI panel.
             let locator = viewModel.makeCurrentLocator()
--- a/vreader/Views/Reader/PDFReaderContainerView+Overlays.swift
+++ b/vreader/Views/Reader/PDFReaderContainerView+Overlays.swift
@@ -94,8 +94,12 @@
                 )
                 if usesPDFReadingView {
                     invalidatePDFReadingSelection()
-                    _ = pdfReadingSession.moveToPage(targetPage, offsetUTF16: 0)
-                } else { restoredPage = targetPage }
+                    if targetPage == viewModel.currentPageIndex { preparePDFReadingPage(targetPage) }
+                } else {
+                    pdfPreparation.cancel()
+                    nativeModeReturnRequest = nil
+                    restoredPage = targetPage
+                }
                 viewModel.pageDidChange(to: targetPage)
             },
             discreteSteps: PDFProgressHelper.discreteSteps(totalPages: viewModel.totalPages),
--- a/vreader/Views/Reader/PDFReaderContainerView+ReadingMode.swift
+++ b/vreader/Views/Reader/PDFReaderContainerView+ReadingMode.swift
@@ -38,6 +38,9 @@
             .onChange(of: settingsStore?.epubLayout) { _, _ in invalidatePDFReadingSelection() }
             .onChange(of: settingsStore?.prefersFacingPages) { _, _ in invalidatePDFReadingSelection() }
             .onChange(of: settingsStore?.typography) { _, _ in invalidatePDFReadingSelection() }
+            .onReceive(NotificationCenter.default.publisher(for: .readerSelectionPopoverDismissRequested)) { note in
+                if let token = note.object as? UUID, pdfMenu.take(token) { pdfActionPreparation.cancel() }
+            }
             .onReceive(NotificationCenter.default.publisher(for: .searchHighlightClear)) { _ in
                 pdfNativeNavigation.clear()
                 pdfReadingSession.clearTemporaryHighlight()
@@ -67,6 +70,8 @@
     }
 
     func updatePDFReadingMode(allowResume: Bool = false) {
+        pdfPreparation.cancel()
+        if !usesPDFReadingView { pdfResume.clear() }
         guard didRestorePDFPosition, viewModel.isDocumentLoaded else { return }
         invalidatePDFReadingSelection()
         pdfNativeNavigation.clear()
@@ -76,9 +81,14 @@
         if usesPDFReadingView {
             nativeModeReturnRequest = nil
             restoredPage = nil
-            _ = pdfReadingSession.activate(connection: pdfViewConnection,
-                fingerprint: viewModel.bookFingerprintKey, pageIndex: viewModel.currentPageIndex,
-                allowResume: allowResume)
+            let page = viewModel.currentPageIndex
+            pdfResume.request(allowResume)
+            pdfPreparation.run(index: page, connection: pdfViewConnection) { _ in
+                guard usesPDFReadingView, viewModel.currentPageIndex == page else { return }
+                _ = pdfReadingSession.activate(connection: pdfViewConnection,
+                    fingerprint: viewModel.bookFingerprintKey, pageIndex: page, allowResume: pdfResume.pending)
+                pdfResume.clear()
+            }
         } else if pdfReadingSession.isActive {
             let canonicalPage = pdfReadingSession.source?.pageIndex ?? viewModel.currentPageIndex
             // Suppress transitional PDFKit page notifications before the
@@ -108,21 +118,58 @@
     }
 
     func invalidatePDFReadingSelection() {
+        pdfActionPreparation.cancel()
+        pdfMenu.pending = nil
         invalidatePDFSelectionMenu()
         pdfSelectionRevision &+= 1
         pdfViewConnection.pdfView?.clearSelection()
     }
 
+    func preparePDFReadingPage(_ page: Int) {
+        guard pdfReadingSession.isActive else { updatePDFReadingMode(); return }
+        pdfPreparation.run(index: page, connection: pdfViewConnection) { _ in
+            guard usesPDFReadingView, viewModel.currentPageIndex == page else { return }
+            _ = pdfReadingSession.moveToPage(page, offsetUTF16: 0)
+        }
+    }
+
     func turnPDFReadingPage(forward: Bool) {
         guard usesPDFReadingView else { return }
         invalidatePDFReadingSelection()
-        if pdfReadingSession.turn(forward: forward, layout: settingsStore?.epubLayout ?? .scroll),
-           let page = pdfReadingSession.source?.pageIndex {
+        let layout = settingsStore?.epubLayout ?? .scroll
+        let nav = pdfReadingSession.navigator
+        let local = layout == .paged && pdfReadingSession.hasPagination && nav.totalPages > 0
+            && (forward ? !nav.isOnLastSpread : (nav.visiblePageIndices.first ?? 0) > 0)
+        let source = pdfReadingSession.isActive ? pdfReadingSession.source : nil
+        switch ReadrPDFInteractionState.turn(activePage: source?.pageIndex, currentPage: viewModel.currentPageIndex,
+            count: viewModel.totalPages, forward: forward, local: local) {
+        case .ignore: return
+        case .activate(let page):
+            pdfResume.clear()
             viewModel.pageDidChange(to: page)
+        case .local:
+            pdfPreparation.cancel()
+            _ = pdfReadingSession.turn(forward: forward, layout: layout)
+        case .prepare(let index):
+            pdfPreparation.run(index: index, connection: pdfViewConnection) { _ in
+                guard usesPDFReadingView, pdfReadingSession.source?.id == source?.id else { return }
+                if pdfReadingSession.turn(forward: forward, layout: layout), let page = pdfReadingSession.source?.pageIndex {
+                    viewModel.pageDidChange(to: page)
+                }
+            }
         }
     }
 
     func handlePDFReadingSelection(_ info: TextSelectionInfo, token: UUID, source: ReadrPDFPageSource) {
+        guard usesPDFReadingView, source.id == pdfReadingSession.source?.id else { return }
+        pdfMenu.pending = token
+        pdfActionPreparation.run(index: source.pageIndex, connection: pdfViewConnection) { _ in
+            guard pdfMenu.take(token) else { return }
+            finishPDFReadingSelection(info, token: token, source: source)
+        }
+    }
+
+    private func finishPDFReadingSelection(_ info: TextSelectionInfo, token: UUID, source: ReadrPDFPageSource) {
         guard usesPDFReadingView, source.id == pdfReadingSession.source?.id,
               pdfNoteDraft == nil, !isSavingPDFHighlight,
               let capture = ReadrPDFReflowSelection.capture(info, source: source, connection: pdfViewConnection) else { return }
@@ -136,7 +183,20 @@
               let locator = notification.object as? Locator,
               locator.bookFingerprint.canonicalKey == viewModel.bookFingerprintKey,
               let page = locator.page, page >= 0, page < viewModel.totalPages,
-              let view = pdfViewConnection.pdfView, let document = view.document else { return }
+              pdfViewConnection.pdfView?.document != nil else { return }
+        pdfResume.clear()
+        pdfPreparation.run(index: page, connection: pdfViewConnection) { livePage in
+            finishPDFNavigation(notification, locator: locator, page: page, livePage: livePage)
+        }
+    }
+
+    private func finishPDFNavigation(_ notification: Notification, locator: Locator, page: Int, livePage: PDFPage) {
+        guard let view = pdfViewConnection.pdfView, let document = view.document,
+              livePage.document === document else { return }
+        if usesPDFReadingView, !pdfReadingSession.isActive {
+            guard pdfReadingSession.activate(connection: pdfViewConnection,
+                fingerprint: viewModel.bookFingerprintKey, pageIndex: page, allowResume: false) else { return }
+        }
         nativeModeReturnRequest = nil
         invalidatePDFReadingSelection()
         restoredPage = nil
@@ -162,7 +222,7 @@
         } else if let quote = locator.textQuote, !quote.isEmpty {
             attemptedExact = true
             if let source = ReadrPDFPageSource.capture(pageIndex: page, connection: pdfViewConnection),
-               let range = ReadrPDFQuoteResolver.uniqueRange(of: quote, in: source.text,
+               let range = ReadrPDFPageGeometry.model(for: livePage).legacyRange(of: quote,
                    before: locator.textContextBefore, after: locator.textContextAfter),
                let target = source.target(for: range) { exact = navigatePDFText(target) }
         }
--- a/vreader/Views/Reader/PDFReaderContainerView+Selection.swift
+++ b/vreader/Views/Reader/PDFReaderContainerView+Selection.swift
@@ -45,6 +45,21 @@
     func handlePDFListenFromHereRequest(_ notification: Notification) {
         guard ReadrReaderEventTarget.accepts(notification, readerToken: readerToken),
               let selection = notification.object as? TextSelectionInfo else { return }
+        let saved = (notification.userInfo?["highlightID"] as? UUID).flatMap { id in
+            pdfAnnotationMirror.records.first { $0.highlightId == id }?.locator.page
+        }
+        let document = pdfViewConnection.pdfView?.document
+        let snapshot = selectionTokenCache.consume(token: notification.userInfo?["selectionRequestToken"] as? UUID,
+            document: document)
+        let first = document.flatMap { pdf in snapshot?.nativeSelection.pages.map { pdf.index(for: $0) }.min() }
+        let index = saved ?? first ?? viewModel.currentPageIndex
+        pdfActionPreparation.run(index: index, connection: pdfViewConnection) { _ in
+            finishPDFListen(notification, selection: selection, snapshot: snapshot)
+        }
+    }
+
+    private func finishPDFListen(_ notification: Notification, selection: TextSelectionInfo,
+                                 snapshot: ReadrPDFSelectionSnapshot?) {
         var target: ReadrPDFTextTarget?
         if pdfViewConnection.capabilities.canSelectText {
             if notification.userInfo?["highlightID"] != nil {
@@ -62,9 +77,7 @@
                         fingerprint: viewModel.bookFingerprintKey, connection: pdfViewConnection)
                 }
             } else {
-                target = selectionTokenCache.consume(
-                    token: notification.userInfo?["selectionRequestToken"] as? UUID,
-                    document: pdfViewConnection.pdfView?.document)?.narrationTarget(in: pdfViewConnection)
+                target = snapshot?.narrationTarget(in: pdfViewConnection)
             }
         }
         var info: [AnyHashable: Any] = ["fingerprintKey": viewModel.bookFingerprintKey]
--- a/vreader/Views/Reader/ReadrPDFReadingSession.swift
+++ b/vreader/Views/Reader/ReadrPDFReadingSession.swift
@@ -249,8 +249,9 @@
         if let cached = pageCache[index], cached.livePage(in: connection) != nil { return cached }
         guard let captured = ReadrPDFPageSource.capture(pageIndex: index, connection: connection) else { return nil }
         pageCache[index] = captured
-        // Keep at most the current page and two recently used nearby pages.
-        while pageCache.count > 3 {
+        // The active source owns its prepared geometry through projection.
+        // Do not let large nearby pages defeat the document cache budget.
+        while pageCache.count > 3 || pageCache.values.reduce(0, { $0 + $1.estimatedBytes }) > 12 * 1024 * 1024 {
             guard let farthest = pageCache.keys.max(by: { abs($0 - index) < abs($1 - index) }) else { break }
             pageCache.removeValue(forKey: farthest)
         }
```
