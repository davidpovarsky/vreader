// Purpose: Feature #56 WI-14 — the top-of-page reader banner shown
// whenever the open book has a global translate-entire-book job in
// flight. Tapping the banner opens the status sheet; the trailing close
// button presents the cancel-confirmation alert.
//
// Pinned to `dev-docs/designs/vreader-fidelity-v1/project/vreader-translate-book.jsx`
// (`ReaderTranslateBanner`).
//
// @coordinates-with: BookTranslationViewModel.swift,
//   BookTranslationProgress.swift, ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-translate-book.jsx`

#if canImport(UIKit)
import SwiftUI

/// Reader top-of-page banner — appears whenever a global translate-book
/// job is in flight for the open book.
struct ReaderTranslateBanner: View {

    /// Latest progress snapshot for the open book.
    let progress: BookTranslationProgress
    let targetLanguageLabel: String
    let theme: ReaderThemeV2

    /// Tap the banner body — host opens the status sheet.
    let onOpen: () -> Void
    /// Tap the trailing close pill — host presents the cancel alert.
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
                .progressViewStyle(.circular)
                .controlSize(.mini)
                .tint(ReadrPalette(theme: theme).iris)
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(headerText)
                        .readrSans(12, weight: .semibold)
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                        .lineLimit(1)
                    progressBar
                }
                .frame(minHeight: ReadrDesign.minimumTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            cancelButton
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(bannerBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(borderColor, lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
        .accessibilityIdentifier("readerTranslateBanner")
    }

    private var headerText: String {
        String(localized: "Translating to \(BilingualLanguage.displayName(forKey: targetLanguageLabel)) \u{00b7} \(progress.completed) / \(progress.total)")
    }

    private var progressBar: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(theme.isDark
                          ? Color.white.opacity(0.10)
                          : Color.black.opacity(0.08))
                Capsule()
                    .fill(ReadrPalette(theme: theme).iris)
                    .frame(width: max(0, proxy.size.width * CGFloat(progress.fraction)))
            }
        }
        .frame(height: 3)
    }

    private var cancelButton: some View {
        Button(action: onCancel) {
            Image(systemName: "xmark")
                .readrSans(11, weight: .heavy)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
                .frame(width: 24, height: 24)
                .background(
                    Circle().fill(theme.isDark
                                  ? Color.white.opacity(0.08)
                                  : Color.black.opacity(0.05))
                )
                .frame(minWidth: ReadrDesign.minimumTarget, minHeight: ReadrDesign.minimumTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Cancel translation")
        .accessibilityIdentifier("readerTranslateBannerCancel")
    }

    private var bannerBackground: Color {
        ReadrPalette(theme: theme).paper
    }

    private var borderColor: Color {
        theme.isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.06)
    }
}
#endif
