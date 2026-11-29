// Readr's two-point progress hairline with VReader's existing interactive
// seeking. A thumb appears during dragging; the full44pt touch target and
// original clamping/discrete-step callbacks remain unchanged.

import SwiftUI

/// The bottom-chrome progress scrubber (Feature #60 WI-6b). Internal so
/// only the reader chrome composes it.
struct ReaderScrubber: View {
    let theme: ReaderThemeV2
    @Binding var progress: Double
    let onSeek: (Double) -> Void
    let discreteSteps: Int?
    @State private var isDragging = false

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let clamped = ReadingProgressBar.clampedProgress(progress)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(ReadrPalette(theme: theme).line)
                    .frame(height: 2)
                Capsule()
                    .fill(ReadrPalette(theme: theme).ink)
                    .frame(width: max(0, width * clamped), height: 2)
                Circle()
                    .fill(ReadrPalette(theme: theme).ink)
                    .frame(width: 12, height: 12)
                    .offset(x: width * clamped - 6)
                    .opacity(isDragging ? 1 : 0)
            }
            .frame(height: 44)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard width > 0 else { return }
                        isDragging = true
                        let fraction = max(0, min(1, value.location.x / width))
                        let resolved = ReadingProgressBar.resolveSeekValue(
                            fraction, discreteSteps: discreteSteps
                        )
                        progress = resolved
                        onSeek(resolved)
                    }
                    .onEnded { _ in isDragging = false }
            )
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityLabel("Reading progress scrubber")
        .accessibilityValue(ReadingProgressBar.formatLabel(
            progress: ReadingProgressBar.clampedProgress(progress), label: nil
        ))
        .accessibilityIdentifier("readingProgressScrubber")
    }
}
