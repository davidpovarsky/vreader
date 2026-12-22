// Purpose: Chapter-title overlay for TXTReaderContainerView.
//
// Key decisions:
// - Chapter title overlay at top of screen, only shown when chrome is visible.
//
// Feature #60 WI-6b note: `ChapterBottomOverlay` (the legacy
// prev/next chapter-nav bar) was removed here — the shared
// `ReaderBottomChrome` replaced it, and chapter navigation moved to
// the Contents (TOC) toolbar button.
//
// @coordinates-with: TXTReaderContainerView.swift, ReaderSettingsStore.swift

#if canImport(UIKit)
import SwiftUI

// MARK: - Chapter Title Overlay

/// Small overlay showing the current chapter title at the top of the reader screen.
struct ChapterTitleOverlay: View {
    let title: String
    let settingsStore: ReaderSettingsStore?
    @Environment(\.readerFloatingBars) private var floatingBars

    /// One caption line plus the vertical padding below.
    static var reservedHeight: CGFloat {
        ceil(UIFont.preferredFont(forTextStyle: .caption1).lineHeight) + 12
    }

    var body: some View {
        if floatingBars.float {
            label
                .glassEffect(.regular, in: Capsule())
                .padding(.horizontal, 16)
                .accessibilityIdentifier("txtChapterTitleOverlay")
        } else {
            label
                .frame(maxWidth: .infinity, alignment: .center)
                .background(backgroundColor.opacity(0.92))
                .accessibilityIdentifier("txtChapterTitleOverlay")
        }
    }

    private var label: some View {
        Text(title)
            .font(.caption)
            .foregroundStyle(ReadrPalette(theme: settingsStore?.theme ?? .default).muted)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
    }

    private var backgroundColor: Color {
        // Feature #60 WI-11: `theme` is `ReaderThemeV2`.
        Color(settingsStore?.theme.backgroundColor ?? ReaderThemeV2.default.backgroundColor)
    }
}
#endif
