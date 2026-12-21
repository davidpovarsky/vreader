// Yuedu FixedPageReaderView.readerContent, cba03375, blob
// d3633f40ebcd15a5a7d7faafc29f26a1c7ca2613, lines 95–124, 160–173.
// MPL-2.0, docs/third-party/Yuedu-LICENSE.txt. The host keeps PDFKit mounted
// and supplies Asufa’s native toolbar and PDFKit thumbnail navigation.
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
            let slot = showsNativePageCount && showsNativePDFThumbnails ? layout.pageCountSlotWidth : 0
            let region = geometry.frame(in: .global)
            let bottomInset = geometry.safeAreaInsets.bottom
            let clearance = viewport?.clearance(region: region, bottomInset: bottomInset)
                ?? ReaderViewportClearance(top: max(0, region.minY), bottom: bottomInset)
            let window = ReaderViewportGeometry.span(.window, region: region,
                bottomInset: bottomInset, clearance: clearance)
            let readingArea = ReaderViewportGeometry.span(.betweenBars, region: region,
                bottomInset: bottomInset, clearance: clearance,
                endsAtRegion: (ttsService?.state ?? .idle) != .idle)
            ZStack(alignment: .topLeading) {
                // The document spans the window's height beneath the bars, and
                // only the width an open inspector leaves visible. Neither
                // depends on whether the bars are shown.
                nativePDFSurface(slot: slot,
                    controls: UIEdgeInsets(top: 0, left: 0, bottom: bottomInset, right: 0),
                    clearance: clearance)
                    .opacity(usesPDFReadingView ? 0 : 1)
                    .allowsHitTesting(!usesPDFReadingView)
                    .accessibilityHidden(usesPDFReadingView)
                    .frame(width: geometry.size.width, height: window.height)
                    .offset(y: window.minY - region.minY)

                if usesPDFReadingView {
                    readingViewSurface
                        .frame(width: geometry.size.width,
                               height: max(0, readingArea.height - layout.footerHeight))
                        .offset(y: readingArea.minY - region.minY)
                }

                pdfSurfaceOverlays
                    .frame(width: geometry.size.width, height: layout.controlsHeight)
            }
            .frame(width: geometry.size.width, height: geometry.size.height,
                   alignment: .topLeading)
            .overlay(alignment: .top) { pdfLocationFeedback }
            // One counter: at the trailing end of the bottom strip's row. The
            // progress row carries it when it occupies that place instead.
            .overlay(alignment: .bottomTrailing) {
                if showsNativePageCount && (slot > 0 || !showsPDFProgress) {
                    pageCountCapsule(compact: slot > 0 && slot < 132)
                        .padding(.horizontal, slot > 0 ? 4 : 8)
                        .frame(width: slot > 0 ? slot : nil,
                               height: ReadrPDFNativeSurfaceView.Layout.stripHeight)
                        .allowsHitTesting(false)
                        .padding(.bottom, slot > 0 ? 0 : layout.footerHeight)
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

    private func nativePDFSurface(slot: CGFloat, controls: UIEdgeInsets,
                                  clearance: ReaderViewportClearance) -> some View {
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
            controlsInsets: controls,
            viewportClearance: clearance,
            showsBottomBackdrop: isChromeVisible && !usesPDFReadingView
                && (showsNativePDFThumbnails
                    || controls.bottom > ReaderSafeAreaResolver.windowSafeAreaBottom + 1),
            thumbnailInsets: pdfLayoutDirection == .rightToLeft
                ? UIEdgeInsets(top: 0, left: slot, bottom: 0, right: 0)
                : UIEdgeInsets(top: 0, left: 0, bottom: 0, right: slot),
            hiddenChromePageLabel: isChromeVisible || viewModel.totalPages == 0 ? nil : ReadrPDFPageIndicator.pageLabel(
                index: viewModel.currentPageIndex, total: viewModel.totalPages)
        )
    }

    @ViewBuilder private var pdfLocationFeedback: some View {
        if let notice = pdfLocationNotice, notice.page == viewModel.currentPageIndex {
            Text(notice.message)
                .font(.caption)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(.regularMaterial, in: Capsule())
                .padding(.horizontal)
                .accessibilityIdentifier("pdfNavigationStatus")
                .allowsHitTesting(false)
                .task(id: notice.id) {
                    UIAccessibility.post(notification: .announcement, argument: notice.message)
                    try? await Task.sleep(for: .seconds(4))
                    if !Task.isCancelled, pdfLocationNotice?.id == notice.id {
                        pdfLocationNotice = nil
                    }
                }
                .onDisappear {
                    if pdfLocationNotice?.id == notice.id { pdfLocationNotice = nil }
                }
        }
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

            if !usesPDFReadingView, let status = pdfReadingSession.status {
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
