// Adapted from Readr (MIT), acfa21a0, PDFReaderView.bottomOverlay.
// PDF position remains owned by PDFReaderViewModel/PDFProgressHelper.
#if canImport(UIKit)
import Combine
import PDFKit
import SwiftUI

struct ReadrPDFPageIndicator: View {
    static let surfaceSpace = "readrPDFSurface"
    let connection: ReadrPDFViewConnection
    let theme: ReaderThemeV2
    let currentPageIndex: Int
    let totalPages: Int

    @Environment(\.layoutDirection) private var layoutDirection
    @State private var centeredFrame = CGRect.zero
    @State private var displacement = CGSize.zero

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
                .offset(displacement)
                .onGeometryChange(for: CGRect.self) { proxy in
                    proxy.frame(in: .named(Self.surfaceSpace))
                } action: { frame in
                    centeredFrame = frame
                    reposition()
                }
                .onReceive(scrollChanges) { _ in reposition() }
                .onChange(of: currentPageIndex) { reposition() }
                .allowsHitTesting(false)
                .accessibilityIdentifier("pdfPageIndicator")
        }
    }

    // Let PDFKit finish its scroll/zoom transaction before querying the
    // displayed pages. No page text or annotation is retained.
    private var scrollChanges: AnyPublisher<Void, Never> {
        guard let view = connection.pdfView as? ReadrPDFViewportView,
              let scroll = view.nativePresentationPanGestureRecognizer?.view as? UIScrollView else {
            return Empty().eraseToAnyPublisher()
        }
        return scroll.publisher(for: \.bounds)
            .combineLatest(scroll.publisher(for: \.contentSize))
            .debounce(for: .milliseconds(100), scheduler: RunLoop.main)
            .map { _ in () }
            .eraseToAnyPublisher()
    }

    private func reposition() {
        guard let view = connection.pdfView, !centeredFrame.isEmpty else { return }
        let bounds = view.bounds
        let frame = centeredFrame.offsetBy(dx: bounds.minX, dy: bounds.minY)
        let pages = view.visiblePages
        let margin: CGFloat = 8
        let travel = max(0, (bounds.width - frame.width) / 2 - margin)
        let trailing = layoutDirection == .rightToLeft ? -travel : travel
        let offsets = [CGFloat.zero, trailing, -trailing]
        let candidates = offsets.map { frame.offsetBy(dx: $0, dy: 0).insetBy(dx: -3, dy: -2) }
        let pageFrames = pages.map { view.convert($0.bounds(for: view.displayBox), from: $0) }

        // Prefer a real gutter, then a clear area at the original height.
        // For dense lines try one capsule height higher, still above the strip.
        if let gutter = candidates.firstIndex(where: { rect in
            !pageFrames.contains(where: { $0.intersects(rect) })
        }) {
            displacement = CGSize(width: offsets[gutter], height: 0)
            return
        }
        for dy in [CGFloat.zero, -frame.height - margin] {
            for (index, rect) in candidates.enumerated() {
                let area = rect.offsetBy(dx: 0, dy: dy)
                guard bounds.contains(area) else { continue }
                let occupied = pages.contains { page in
                    let region = view.convert(area, to: page)
                    guard page.bounds(for: view.displayBox).intersects(region) else { return false }
                    return page.annotations.contains { $0.bounds.intersects(region) }
                        || page.selection(for: region)?.selectionsByLine().contains {
                            $0.bounds(for: page).intersects(region)
                        } == true
                }
                if !occupied {
                    displacement = CGSize(width: offsets[index], height: dy)
                    return
                }
            }
        }
        displacement = .zero
    }
}
#endif
