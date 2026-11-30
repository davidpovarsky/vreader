// Adapted from Readr (MIT), acfa21a0, PDFReaderView.bottomOverlay.
// PDF position remains owned by PDFReaderViewModel/PDFProgressHelper.
import SwiftUI

struct ReadrPDFPageIndicator: View {
    let theme: ReaderThemeV2
    let currentPageIndex: Int
    let totalPages: Int

    var body: some View {
        if totalPages > 0 {
            let palette = ReadrPalette(theme: theme)
            Text(PDFProgressHelper.pageLabel(
                currentPageIndex: currentPageIndex, totalPages: totalPages))
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(palette.muted)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(palette.elevated, in: Capsule())
                .overlay(Capsule().strokeBorder(palette.line, lineWidth: 0.5))
                .allowsHitTesting(false)
                .accessibilityIdentifier("pdfPageIndicator")
        }
    }
}
