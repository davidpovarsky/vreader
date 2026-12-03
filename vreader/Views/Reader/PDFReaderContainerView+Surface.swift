// PDFView keeps a stable position in this hierarchy while its thumbnail
// sibling is shown/hidden. The source PDF document is never recreated for it.
#if canImport(UIKit)
import SwiftUI
import PDFKit

extension PDFReaderContainerView {
    var pdfSurface: some View {
        ZStack {
            // Bug #214 / GH #834: scope `pdfReaderContainer` to the PDF
            // content bridge ONLY. A container `.accessibilityIdentifier`
            // propagates onto every descendant accessibility element;
            // applied to the whole `body` ZStack it clobbered
            // `ReaderBottomChrome`'s toolbar buttons (`readerDisplayButton`
            // / `readerNotesButton`). Scoped to just the bridge it must
            // also NOT reach the password / loading / error overlays —
            // those carry their own identifiers (`pdfPasswordField`,
            // `pdfReaderLoading`, `pdfReaderError`, …) and stay separate
            // ZStack siblings. Same fix as Bug #209 / GH #804 Cause B for
            // TXT/MDReaderContainerView.
            Group {
                // Bridge is always mounted so PDFDocument stays loaded
                PDFViewBridge(
                    url: fileURL,
                    readerToken: readerToken,
                    restorePage: restoredPage,
                    password: submittedPassword,
                    passwordAttemptId: passwordAttemptId,
                    viewModel: viewModel,
                    highlightRecords: savedHighlightRecords,
                    pendingHighlight: pendingHighlightPayload,
                    pendingHighlightId: pendingHighlightId,
                    searchHighlightText: searchHighlightText,
                    highlightRenderer: highlightRenderer,
                    theme: settingsStore?.theme,
                    // Bug #239 — gate side-tap → page-turn dispatch in the
                    // bridge's tap recognizer on the current layout. PDF's
                    // singlePageContinuous display means scroll is the
                    // default mode; in `.paged` layout the left/right
                    // zones produce `.readerNextPage` / `.readerPreviousPage`
                    // (PDFPageNavigator's observer turns the PDFKit page).
                    layout: settingsStore?.epubLayout,
                    viewConnection: pdfViewConnection,
                    onSelectionSettled: handlePDFSelectionSettled,
                    // PDFKit can report page one while the saved locator is loading.
                    reportsPageChanges: didRestorePDFPosition && !usesPDFReadingView,
                    hidesNativeAccessibility: usesPDFReadingView
                )
                .ignoresSafeArea(edges: (ttsService?.state ?? .idle) == .idle ? .bottom : [])
                .accessibilityIdentifier(usesPDFReadingView ? "" : "pdfReaderContent")
            }
            .accessibilityIdentifier(usesPDFReadingView ? "" : "pdfReaderContainer")
            .opacity(usesPDFReadingView ? 0 : 1)
            .allowsHitTesting(!usesPDFReadingView)
            .accessibilityHidden(usesPDFReadingView)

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

            // Overlays on top of the bridge — separate ZStack siblings so
            // `pdfReaderContainer` does not propagate onto their own
            // identifiers (Bug #214).
            if viewModel.needsPassword {
                passwordOverlay
            }

            if viewModel.isLoading {
                loadingOverlay
            }

            if let errorMessage = viewModel.errorMessage, !viewModel.isDocumentLoaded {
                errorOverlay(message: errorMessage)
            }

            // Feature #60 WI-6b: shared bottom chrome (scrubber +
            // labels + toolbar). Hidden when TTS is active to avoid
            // overlap (bug #97).
            if viewModel.isDocumentLoaded && isChromeVisible && !usesPDFReadingView
                && (ttsService?.state ?? .idle) == .idle {
                bottomOverlay
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bilingualPanelInset }
        .overlay(alignment: .topLeading) {
            #if DEBUG
            ReadrPDFNativeStateWitness(connection: pdfViewConnection)
                .frame(width: 1, height: 1).allowsHitTesting(false)
            #endif
        }
    }
}
#endif
