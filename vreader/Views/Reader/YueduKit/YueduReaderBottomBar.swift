// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Reader/ReaderModernBottomControlBar.swift.
// Host changes: the progress comes from each format's own reader through
// `ReaderProgressFeed`, and the scrubber is absent while none is offered (loading, reading
// aloud). More carries the host's actions. The iOS 17 chooser, imported icons, tool order and
// locked actions have no counterpart here.
#if canImport(UIKit)
import SwiftUI

/// What the open format reports to a bar drawn above it.
struct ReaderProgressFeed {
    let progress: Double
    let discreteSteps: Int?
    let caption: String
    let seek: @MainActor (Double) -> Void
}

struct ReaderProgressFeedKey: PreferenceKey {
    static var defaultValue: ReaderProgressFeed? { nil }
    static func reduce(value: inout ReaderProgressFeed?, nextValue: () -> ReaderProgressFeed?) {
        value = value ?? nextValue()
    }
}

/// One entry of More.
struct YueduReaderAction: Identifiable {
    let id: String
    let icon: String
    let label: String
    var isOn: Bool?
    let action: @MainActor () -> Void
}

struct YueduReaderBottomBar: View {
    let theme: ReaderThemeV2
    let feed: ReaderProgressFeed?
    let canGoPrevChapter: Bool
    let canGoNextChapter: Bool
    let chapterTitleForProgress: (Double) -> String?
    let isCurrentPageBookmarked: Bool
    let onSearch: () -> Void
    /// Nil where the book cannot be read aloud.
    let onListen: (() -> Void)?
    let isListening: Bool
    let onPrevChapter: () -> Void
    let onNextChapter: () -> Void
    let onOpenTOC: () -> Void
    let onOpenTheme: () -> Void
    let onToggleDarkMode: () -> Void
    let onOpenBookmarks: () -> Void
    let onToggleBookmark: () -> Void
    /// Groups under the bookmarks: the assistant and translation, then the book's own.
    let moreSections: [[YueduReaderAction]]

    @State private var draft: Double?
    /// One height for both capsules, growing with the captions they carry.
    @ScaledMetric(relativeTo: .caption2) private var rowHeight = DSLayout.readerModernBarRowHeight

    private var palette: YueduReaderPalette { YueduReaderPalette(theme: theme) }
    private var sliderProgress: Double { draft ?? feed?.progress ?? 0 }
    private var progressPercentText: String {
        sliderProgress.formatted(.percent.precision(.fractionLength(0)))
    }

    /// Only as tall as the two capsules; whoever shows it pins it to the bottom.
    var body: some View {
        GlassEffectContainer {
            VStack(spacing: DSSpacing.sm) {
                if let feed {
                    scrubberRow(feed)
                        .frame(maxWidth: .infinity, minHeight: rowHeight)
                        .glassEffect(palette.barGlass, in: Capsule())
                }
                toolRow(showsMore: false)
                    .frame(maxWidth: .infinity, minHeight: rowHeight)
                    .glassEffect(palette.barGlass, in: Capsule())
                    // More sits over the capsule, not in it. The system menu grows out of the
                    // glass its button is drawn in, so inside the capsule it took the whole
                    // capsule into the menu (upstream FB-225).
                    .overlay { toolRow(showsMore: true) }
            }
        }
        .overlay(alignment: .top) {
            if draft != nil { scrubPreview }
        }
        .frame(maxWidth: DSLayout.readerReadableWidth)
        .padding(.horizontal, DSSpacing.lg)
        .padding(.bottom, DSSpacing.xs)
        .background { shortcuts }
        .animation(DSAnimation.readerFast, value: draft == nil)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("yueduReaderBottomBar")
    }

    /// The keyboard's commands of the other interface, whose buttons are in menus here.
    private var shortcuts: some View {
        Group {
            Button("", action: onSearch).keyboardShortcut("f", modifiers: .command)
            Button("", action: onToggleBookmark).keyboardShortcut("d", modifiers: .command)
            if let onListen {
                Button("", action: onListen).keyboardShortcut("l", modifiers: [.command, .shift])
            }
        }
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - Scrubber

    /// The slider centred on the capsule's middle line, the caption pinned to the bottom edge,
    /// and the outline arrows on the same middle line.
    private func scrubberRow(_ feed: ReaderProgressFeed) -> some View {
        HStack(spacing: DSSpacing.sm) {
            chapterButton("backward.end", label: yueduReaderText("Previous chapter"),
                          isEnabled: canGoPrevChapter, action: onPrevChapter)
                .accessibilityIdentifier("yueduReaderPreviousChapter")
            ZStack {
                YueduScrubSlider(
                    value: sliderProgress,
                    tint: palette.bottomIcon,
                    onScrub: { draft = $0 },
                    onCommit: { value in
                        feed.seek(value)
                        draft = nil
                    },
                    onIncrement: canGoNextChapter ? onNextChapter : nil,
                    onDecrement: canGoPrevChapter ? onPrevChapter : nil
                )
                .accessibilityLabel(yueduReaderText("Reading progress"))
                .accessibilityValue(progressPercentText)
                .accessibilityIdentifier("yueduReaderProgressSlider")

                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Text(verbatim: feed.caption)
                        .font(DSFont.caption2.monospacedDigit())
                        .foregroundStyle(palette.bottomIcon.opacity(0.62))
                        .lineLimit(1)
                        .accessibilityHidden(feed.caption.isEmpty)
                        .accessibilityIdentifier("yueduReaderProgressCaption")
                }
                .padding(.bottom, DSSpacing.xs)
            }
            .frame(height: rowHeight)
            chapterButton("forward.end", label: yueduReaderText("Next chapter"),
                          isEnabled: canGoNextChapter, action: onNextChapter)
                .accessibilityIdentifier("yueduReaderNextChapter")
        }
        .padding(.horizontal, DSSpacing.xs)
    }

    private func chapterButton(_ symbol: String, label: String, isEnabled: Bool,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .flipsForRightToLeftLayoutDirection(true)
                .foregroundStyle(palette.bottomIcon)
                // `.plain` does not reliably dim a disabled label.
                .opacity(isEnabled ? 1 : 0.3)
                .frame(width: DSLayout.minimumTapTarget, height: DSLayout.minimumTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }

    // MARK: - Tools

    /// Drawn twice over the same layout, so every slot lines up: once in the glass with the
    /// tools and an empty slot for More, once over it with only More (see `body`).
    private func toolRow(showsMore: Bool) -> some View {
        HStack(spacing: 0) {
            Group {
                toolButton("list.bullet", id: "Contents", label: yueduReaderText("Contents"), action: onOpenTOC)
                toolButton(theme.isDark ? "sun.min" : "moon", id: "Dark",
                           label: theme.isDark ? yueduReaderText("Light") : yueduReaderText("Dark"),
                           active: theme.isDark, action: onToggleDarkMode)
                if let onListen {
                    toolButton("headphones", id: "Listen", label: yueduReaderText("Listen"),
                               active: isListening, action: onListen)
                }
                toolButton(nil, id: "Theme", label: yueduReaderText("Theme"), action: onOpenTheme)
            }
            .opacity(showsMore ? 0 : 1)
            .allowsHitTesting(!showsMore)
            .accessibilityHidden(showsMore)
            if showsMore { moreButton } else { moreLabel.hidden() }
        }
        .padding(.horizontal, DSSpacing.sm)
    }

    private func toolButton(_ symbol: String?, id: String, label: String, active: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            toolLabel(label, active: active) {
                if let symbol {
                    Image(systemName: symbol)
                        .imageScale(.large)
                        .foregroundStyle(active ? palette.bottomAccent : palette.bottomIcon)
                } else {
                    // The serif "Aa" Apple Books uses for its themes button.
                    Text(verbatim: "Aa")
                        .font(.system(.headline, design: .serif, weight: .bold))
                        .foregroundStyle(palette.bottomIcon)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("yueduReaderTool\(id)")
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func toolLabel(_ label: String, active: Bool = false,
                           @ViewBuilder glyph: () -> some View) -> some View {
        VStack(spacing: DSSpacing.xxs) {
            glyph()
                .frame(height: DSLayout.readerModernToolGlyphHeight)
                .accessibilityHidden(true)
            Text(verbatim: label)
                .font(DSFont.caption2)
                .lineLimit(1)
                .foregroundStyle(active ? palette.bottomAccent : palette.bottomIcon)
        }
        .frame(maxWidth: .infinity, minHeight: DSLayout.minimumTapTarget)
        .contentShape(Rectangle())
    }

    // MARK: - More

    private var moreButton: some View {
        Menu {
            Button(action: onOpenBookmarks) {
                Label(yueduReaderText("Bookmarks & highlights"), systemImage: "list.bullet.rectangle")
            }
            .accessibilityIdentifier("yueduReaderMoreBookmarks")
            Button(action: onToggleBookmark) {
                Label(isCurrentPageBookmarked ? yueduReaderText("Remove bookmark") : yueduReaderText("Add bookmark"),
                      systemImage: isCurrentPageBookmarked ? "bookmark.slash" : "bookmark")
            }
            .accessibilityIdentifier("yueduReaderMoreToggleBookmark")
            ForEach(Array(moreSections.enumerated()), id: \.offset) { _, actions in
                Section {
                    ForEach(actions) { item in
                        moreEntry(item).accessibilityIdentifier("yueduReaderMore_\(item.id)")
                    }
                }
            }
        } label: {
            moreLabel
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("yueduReaderToolMore")
        .accessibilityLabel(yueduReaderText("More"))
    }

    @ViewBuilder
    private func moreEntry(_ item: YueduReaderAction) -> some View {
        if let isOn = item.isOn {
            Toggle(isOn: Binding(get: { isOn }, set: { _ in item.action() })) {
                Label(item.label, systemImage: item.icon)
            }
        } else {
            Button(action: item.action) { Label(item.label, systemImage: item.icon) }
        }
    }

    private var moreLabel: some View {
        toolLabel(yueduReaderText("More")) {
            Image(systemName: "ellipsis")
                .imageScale(.large)
                .foregroundStyle(palette.bottomIcon)
        }
    }

    /// The bubble that follows the slider while scrubbing, showing where a release would land.
    private var scrubPreview: some View {
        VStack(spacing: DSSpacing.xs) {
            Text(verbatim: progressPercentText)
                .font(DSFont.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
            if let title = chapterTitleForProgress(sliderProgress), !title.isEmpty {
                Text(verbatim: title)
                    .font(DSFont.subheadline)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, DSSpacing.xl)
        .padding(.vertical, DSSpacing.md)
        .glassEffect(palette.barGlass, in: Capsule())
        .allowsHitTesting(false)
        .transition(.opacity.animation(DSAnimation.readerFast))
        .offset(y: -72)
    }
}
#endif
