// One native bridge owns the PDF and thumbnail siblings. SwiftUI keeps its
// reading/overlay content in the PDF area and the bilingual footer above the strip.
#if canImport(UIKit)
import SwiftUI
import PDFKit

extension PDFReaderContainerView {
    private var showsNativePDFThumbnails: Bool {
        showsPDFThumbnails && !usesPDFReadingView && isChromeVisible && viewModel.isDocumentLoaded
    }

    var pdfSurface: some View {
        GeometryReader { geometry in
            let layout = ReadrPDFNativeSurfaceView.Layout(
                bounds: CGRect(origin: .zero, size: geometry.size),
                footerHeight: pdfBilingualFooterHeight,
                showsThumbnails: showsNativePDFThumbnails)
            let slot = showsNativePageCount && showsNativePDFThumbnails && pageCountEdge == nil
                ? layout.pageCountSlotWidth : 0
            ZStack(alignment: .topLeading) {
                nativePDFSurface(slot: slot)
                    // Preserve the old PDF-only bottom extension when it is
                    // actually the last content. A footer or strip must keep
                    // its own bottom edge inside the safe content rectangle.
                    .ignoresSafeArea(edges:
                        (ttsService?.state ?? .idle) == .idle
                            && !showsNativePDFThumbnails && layout.footerHeight == 0
                            ? .bottom : [])
                    .opacity(usesPDFReadingView ? 0 : 1)
                    .allowsHitTesting(!usesPDFReadingView)
                    .accessibilityHidden(usesPDFReadingView)

                pdfSurfaceOverlays
                    .frame(width: layout.pdfFrame.width, height: layout.pdfHeight)
                    .overlay(alignment: .topLeading) {
                        #if DEBUG
                        // The witness is in the full-route overlay below.
                        #endif
                    }
            }
            .frame(width: geometry.size.width, height: geometry.size.height,
                   alignment: .topLeading)
            .onReceive(pageCountGutter) { edge in
                if edge != pageCountEdge { pageCountEdge = edge }
            }
            .overlay(alignment: .bottomTrailing) {
                if slot > 0 {
                    pageCountCapsule(compact: slot < 132)
                        .padding(.horizontal, 4)
                        .frame(width: slot, height: layout.thumbnailHeight)
                        .allowsHitTesting(false)
                }
            }
            .toolbar {
                if showsNativePageCount && !showsNativePDFThumbnails && !showsPDFProgress
                    && pageCountEdge == nil {
                    ToolbarItem(placement: .topBarLeading) {
                        pageCountCapsule(compact: geometry.size.width < 700)
                    }
                }
            }
            .overlay(alignment: .bottom) {
                // Measure the natural SwiftUI content independently of the
                // native reserve. The empty state reports zero as well.
                VStack(spacing: 0) { bilingualPanelInset }
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { height in
                        let finiteHeight = height.isFinite ? max(0, height) : 0
                        if pdfBilingualFooterHeight != finiteHeight {
                            pdfBilingualFooterHeight = finiteHeight
                        }
                    }
                    .padding(.bottom, layout.thumbnailHeight)
            }
            #if DEBUG
            .overlay(alignment: .topLeading) {
                // Secondary geometry fills the full route, not the PDF rectangle.
                // Only these undrawn probes ignore regions; product layout does not.
                GeometryReader { unfiltered in
                    GeometryReader { keyboardBottomIgnored in
                        GeometryReader { allBottomIgnored in
                            ReadrPDFNativeStateWitness(connection: pdfViewConnection,
                                routeGeometry: .init(size: geometry.size,
                                    safeAreaInsets: geometry.safeAreaInsets,
                                    frameInGlobal: geometry.frame(in: .global),
                                    pdfFrame: layout.pdfFrame, footerHeight: layout.footerHeight,
                                    thumbnailHeight: layout.thumbnailHeight),
                                safeAreaRegionProbe: .init(unfiltered: unfiltered,
                                    keyboardBottomIgnored: keyboardBottomIgnored,
                                    allBottomIgnored: allBottomIgnored))
                                .frame(width: 1, height: 1).allowsHitTesting(false)
                        }
                        .ignoresSafeArea(.all, edges: .bottom)
                    }
                    .ignoresSafeArea(.keyboard, edges: .bottom)
                }
                .allowsHitTesting(false)
            }
            #endif
        }
        // Keep the native reading route independent of a keyboard-only inset.
        // Forms, unknown catalogs, and the reader's inline editors retain avoidance.
        .ignoresSafeArea(.keyboard, edges:
            viewModel.isDocumentLoaded && !viewModel.needsPassword
                && !usesPDFReadingView && pdfViewConnection.permitsKeyboardRegionExpansion
                ? .bottom : [])
    }

    private func nativePDFSurface(slot: CGFloat) -> some View {
        // The bridge is always mounted. Its owned PDF-area wrappers carry
        // pdfReaderContainer/pdfReaderContent; those IDs cannot propagate
        // onto the footer, thumbnail or separate SwiftUI controls (Bug #214).
        PDFViewBridge(
            url: fileURL,
            readerToken: readerToken,
            restorePage: restoredPage,
            hasResolvedInitialPosition: didRestorePDFPosition,
            password: submittedPassword,
            passwordAttemptId: passwordAttemptId,
            viewModel: viewModel,
            highlightRecords: savedHighlightRecords,
            pendingHighlight: pendingHighlightPayload,
            pendingHighlightId: pendingHighlightId,
            searchHighlightText: searchHighlightText,
            highlightRenderer: highlightRenderer,
            theme: settingsStore?.theme,
            // Bug #239: the original PDF-only recognizer still gates side
            // taps on the current scroll/paged preference.
            layout: settingsStore?.epubLayout,
            viewConnection: pdfViewConnection,
            onSelectionSettled: handlePDFSelectionSettled,
            reportsPageChanges: reportsNativePDFPageChanges,
            hidesNativeAccessibility: usesPDFReadingView,
            modeReturnRequest: nativeModeReturnRequest,
            onModeReturnSettled: finishNativeModeReturn,
            showsThumbnails: showsNativePDFThumbnails,
            bilingualFooterHeight: pdfBilingualFooterHeight,
            thumbnailInsets: pdfLayoutDirection == .rightToLeft
                ? UIEdgeInsets(top: 0, left: slot, bottom: 0, right: 0)
                : UIEdgeInsets(top: 0, left: 0, bottom: 0, right: slot),
            hiddenChromePageLabel: isChromeVisible || viewModel.totalPages == 0 ? nil : ReadrPDFPageIndicator.pageLabel(
                index: viewModel.currentPageIndex, total: viewModel.totalPages)
        )
    }

    private var pdfSurfaceOverlays: some View {
        ZStack {
            // All visible controls remain in the PDF rectangle, above the
            // native child. Empty layout space adds no new hit target.
            if viewModel.isDocumentLoaded && isChromeVisible && !usesPDFReadingView
                && (ttsService?.state ?? .idle) == .idle {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    bottomOverlay
                }
            }

            if usesPDFReadingView {
                readingViewSurface
            } else if let status = pdfReadingSession.status {
                VStack {
                    Text(status).readrSans(11, relativeTo: .caption)
                        .foregroundStyle(ReadrPalette(theme: settingsStore?.theme ?? .paper).ink)
                        .padding(12)
                        .background(ReadrPalette(theme: settingsStore?.theme ?? .paper).elevated)
                        .accessibilityIdentifier("pdfNavigationStatus")
                    Spacer()
                }
                .allowsHitTesting(false)
            }

            // These stay separate from the native PDF accessibility subtree.
            if viewModel.needsPassword {
                passwordOverlay
            }

            if viewModel.isLoading {
                loadingOverlay
            }

            if let errorMessage = viewModel.errorMessage, !viewModel.isDocumentLoaded {
                errorOverlay(message: errorMessage)
            }
        }
    }
}
#endif
