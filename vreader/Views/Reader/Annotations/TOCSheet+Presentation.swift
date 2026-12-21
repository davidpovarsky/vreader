// Readr's compact Contents surface. The host owns native presentation/dismissal;
// TOCSheet still owns its original selected tab, filter and bookmark loading.
import SwiftUI

struct TOCPanelChrome<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let theme: ReaderThemeV2
    let bookTitle: String
    let style: TOCSheet.PresentationStyle
    let onDismiss: () -> Void
    @ViewBuilder let content: () -> Content

    private var palette: ReadrPalette { ReadrPalette(theme: theme) }

    var body: some View {
        if style == .readrPanel {
            VStack(spacing: 0) {
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 4) {
                            heading
                            HStack { Spacer(minLength: 0); closeButton }
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            heading
                            Spacer(minLength: 0)
                            closeButton
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(palette.elevated.ignoresSafeArea())
            .tint(palette.ink)
            .readrReaderScheme(theme)
        } else {
            ReaderSheetChrome(theme: theme, title: bookTitle, onClose: onDismiss,
                              content: content)
        }
    }

    private var heading: some View {
        Text("CONTENTS")
            .readrSans(10.5, weight: .semibold, relativeTo: .caption)
            .tracking(1.5)
            .foregroundStyle(palette.faint)
            .accessibilityLabel("Contents for \(bookTitle)")
            .accessibilityAddTraits(.isHeader)
    }

    private var closeButton: some View {
        Button(action: onDismiss) {
            Text("Done")
                .readrSans(12.5, weight: .medium, relativeTo: .callout)
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
        .accessibilityIdentifier("sheetCloseButton")
    }
}

/// VReader keeps both initial tabs and live counts. Their Readr presentation
/// follows the inspector's flat underline tabs instead of the old capsule.
struct TOCTabStrip: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let theme: ReaderThemeV2
    let style: TOCSheet.PresentationStyle
    @Binding var selectedTab: TOCSheetTab
    let contentsCount: Int
    let bookmarksCount: Int

    private var palette: ReadrPalette { ReadrPalette(theme: theme) }

    var body: some View {
        if style == .readrPanel {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 0) { tabs }
                } else {
                    HStack(spacing: 16) { tabs }
                }
            }
            .padding(.horizontal, 12)
            .overlay(alignment: .bottom) { palette.line.frame(height: 0.5) }
        } else {
            HStack(spacing: 0) { tabs }
                .padding(3)
                .background(palette.canvas, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.line, lineWidth: 1))
                .padding(.horizontal, 18)
                .padding(.top, 8)
        }
    }

    private var tabs: some View {
        ForEach(TOCSheetTab.allCases) { tab in
            let selected = tab == selectedTab
            Button {
                selectedTab = tab
            } label: {
                HStack(spacing: 6) {
                    Text(LocalizedStringKey(tab.rawValue))
                        .readrSans(13, weight: selected ? .semibold : .medium, relativeTo: .callout)
                        .foregroundStyle(selected ? palette.ink : palette.muted)
                    countLabel(tab == .contents ? contentsCount : bookmarksCount)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if style == .sheet {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(selected ? palette.elevated : Color.clear)
                    }
                }
                .overlay(alignment: .bottom) {
                    if style == .readrPanel && selected {
                        palette.ink.frame(height: 2)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? [.isSelected] : [])
            .accessibilityIdentifier(tab == .contents ? "tocSheetContentsTab" : "tocSheetBookmarksTab")
        }
    }

    @ViewBuilder
    private func countLabel(_ count: Int) -> some View {
        if style == .readrPanel {
            Text("\(count)")
                .readrSans(10.5, relativeTo: .caption)
                .foregroundStyle(palette.faint)
        } else {
            Text("\(count)")
                .readrSans(10.5, weight: .medium, relativeTo: .caption)
                .foregroundStyle(palette.muted)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(Capsule().fill(Color.primary.opacity(theme.isDark ? 0.06 : 0.05)))
        }
    }
}

/// The source's compact guidance rather than a full-sheet illustration.
/// Copy, identifiers and CTA callbacks are supplied by the existing TOC state.
struct TOCPanelEmptyState: View {
    let theme: ReaderThemeV2
    let style: TOCSheet.PresentationStyle
    let accessibilityIdentifier: String
    let art: AnyView
    let title: String
    let message: String
    var ctaLabel: String? = nil
    var ctaSystemImage: String? = nil
    var onCTA: (() -> Void)? = nil

    var body: some View {
        if style == .readrPanel {
            VStack(spacing: 10) {
                Text(title)
                    .readrSans(11, weight: .semibold, relativeTo: .caption)
                    .foregroundStyle(ReadrPalette(theme: theme).ink)
                Text(message)
                    .readrSans(11, relativeTo: .caption)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                if let ctaLabel, let onCTA {
                    Button(action: onCTA) {
                        HStack(spacing: 6) {
                            if let ctaSystemImage {
                                Image(systemName: ctaSystemImage)
                                    .font(.system(size: 12))
                                    .accessibilityHidden(true)
                            }
                            Text(ctaLabel)
                                .readrSans(12.5, weight: .semibold, relativeTo: .callout)
                        }
                        .foregroundStyle(ReadrPalette(theme: theme).paper)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .frame(minHeight: 44)
                        .background(ReadrPalette(theme: theme).ink, in: Capsule())
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.vertical, 20)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(accessibilityIdentifier)
        } else {
            AnnotationsEmptyStateView(
                theme: theme, accessibilityIdentifier: accessibilityIdentifier,
                art: art, title: title, body: message,
                ctaLabel: ctaLabel, ctaSystemImage: ctaSystemImage, onCTA: onCTA
            )
        }
    }
}
