// Adapted from Readr (MIT), acfa21a0, PDFReaderView.bottomOverlay.
// PDF position remains owned by PDFReaderViewModel/PDFProgressHelper.
#if canImport(UIKit)
import SwiftUI

struct ReadrPDFPageIndicator: View {
    let theme: ReaderThemeV2
    let currentPageIndex: Int
    let totalPages: Int

    var compact = false

    static func pageLabel(index: Int, total: Int) -> String {
        String(localized: "Page \(String(index + 1)) of \(String(total))")
    }

    var body: some View {
        if totalPages > 0 {
            let palette = ReadrPalette(theme: theme)
            let label = Self.pageLabel(index: currentPageIndex, total: totalPages)
            Text(compact ? "\(currentPageIndex + 1)/\(totalPages)" : label)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(palette.muted)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(palette.line, lineWidth: 0.5))
                .allowsHitTesting(false)
                .accessibilityLabel(label)
                .accessibilityIdentifier("pdfPageIndicator")
        }
    }
}

extension PDFReaderContainerView {
    var showsNativePageCount: Bool {
        isChromeVisible && viewModel.isDocumentLoaded && !usesPDFReadingView
            && (ttsService?.state ?? .idle) == .idle && viewModel.totalPages > 0
    }

    func pageCountCapsule(compact: Bool) -> some View {
        ReadrPDFPageIndicator(theme: settingsStore?.theme ?? .paper,
            currentPageIndex: viewModel.currentPageIndex, totalPages: viewModel.totalPages,
            compact: compact)
    }
}
#endif
