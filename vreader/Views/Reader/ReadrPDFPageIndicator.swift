// Adapted from Readr (MIT), acfa21a0, PDFReaderView.bottomOverlay.
// PDF position remains owned by PDFReaderViewModel/PDFProgressHelper.
#if canImport(UIKit)
import SwiftUI

struct ReadrPDFPageIndicator: View {
    let theme: ReaderThemeV2
    let currentPageIndex: Int
    let totalPages: Int

    static func pageLabel(index: Int, total: Int) -> String {
        String(localized: "Page \(String(index + 1)) of \(String(total))")
    }

    var body: some View {
        if totalPages > 0 {
            Text("\(currentPageIndex + 1) of \(totalPages)")
                .lineLimit(1)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                // The page under it stays white in a dark theme; clear glass would leave light text on grey.
                .glassEffect(theme.isDark ? .regular.tint(ReadrPalette(theme: theme).canvas.opacity(0.75)) : .regular,
                             in: Capsule())
                .allowsHitTesting(false)
                .accessibilityLabel(Self.pageLabel(index: currentPageIndex, total: totalPages))
                .accessibilityIdentifier("pdfPageIndicator")
        }
    }
}

extension PDFReaderContainerView {
    var showsNativePageCount: Bool {
        isChromeVisible && viewModel.isDocumentLoaded && !usesPDFReadingView
            && (ttsService?.state ?? .idle) == .idle && viewModel.totalPages > 0
    }

    var pageCountCapsule: some View {
        ReadrPDFPageIndicator(theme: settingsStore?.theme ?? .paper,
            currentPageIndex: viewModel.currentPageIndex, totalPages: viewModel.totalPages)
    }
}
#endif
