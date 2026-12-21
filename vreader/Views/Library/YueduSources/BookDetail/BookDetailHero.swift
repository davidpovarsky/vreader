// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/BookDetail/
// BookDetailComponents.swift (BookDetailHero, BookDetailHeroSource, BookDetailCardActionStyle).
// Left out, for want of data in the host: author pages, series, genres, the other form of a
// work, a source's own tap handlers and switching the source from its name.

import SwiftUI

/// Where the page reads the book from, on the hero's panel: the source's name, and what is known
/// of this copy.
struct BookDetailHeroSource {
    var name: String
    /// What is known of the copy, one line: Online, 1,432 chapters, EPUB.
    var facts: [String] = []
}

/// The top of a detail page: the artwork, large, on a block of its own colour that runs up under
/// the bars; the title, the author and one line of detail in light text on it; then a panel that
/// names the source the page reads from and holds the two actions side by side.
///
/// The block's colour is the cover's, darkened until the text reads on it
/// (`CoverTint.blockGround`), in light and dark mode, and further with Increase Contrast.
struct BookDetailHero<Cover: View>: View {
    let cover: Cover
    let title: String
    let author: String
    let meta: String
    let primary: BookDetailAction
    /// None when the page has no second thing to do.
    let secondary: BookDetailAction?
    let source: BookDetailHeroSource

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The average colour of the cover on screen, as its view reports it; nil until then.
    @State private var coverColor: CoverTint.RGB?

    init(cover: Cover, title: String, author: String, meta: String, primary: BookDetailAction,
         secondary: BookDetailAction?, source: BookDetailHeroSource) {
        self.cover = cover
        self.title = title
        self.author = author
        self.meta = meta
        self.primary = primary
        self.secondary = secondary
        self.source = source
    }

    var body: some View {
        VStack(spacing: 0) {
            artwork
            titleBlock
                .padding(.top, DSSpacing.xl)
            panel
                .padding(.top, DSSpacing.lg)
        }
        .padding(.horizontal, DSSpacing.lg)
        .padding(.top, DSSpacing.sm)
        .padding(.bottom, DSSpacing.xl)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) { block }
        .animation(reduceMotion ? nil : DSAnimation.standard, value: coverColor)
    }

    /// The block of colour behind the hero. It runs up past the hero's own top edge, under the
    /// navigation and status bars, and stays inside the safe area at the sides.
    private var block: some View {
        GeometryReader { proxy in
            CoverTint.blockGround(for: coverColor, increasedContrast: contrast == .increased).color
                .frame(width: proxy.size.width, height: proxy.size.height + BookDetailMetrics.backdropTopExtension)
                .offset(y: -BookDetailMetrics.backdropTopExtension)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var primaryText: Color { DSColor.textOnFixedFill }
    /// The cover's hue made light, which the block is darkened for (`CoverTint.blockLine`).
    private var secondaryText: Color { CoverTint.blockLine(for: coverColor).color }

    private func veil(_ opacity: Double) -> Color { Color.black.opacity(opacity) }

    private var artwork: some View {
        let shape = RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
        return cover
            .environment(\.coverImageObserver, CoverTintObserver(tint: $coverColor))
            .frame(width: BookDetailMetrics.coverWidth, height: BookDetailMetrics.coverHeight)
            .clipShape(shape)
            .overlay(shape.stroke(DSColor.separator, lineWidth: 0.5))
            .shadow(color: BookDetailMetrics.coverShadow, radius: BookDetailMetrics.coverShadowRadius,
                    y: BookDetailMetrics.coverShadowOffsetY)
            // The title below names the book; the artwork would only repeat it.
            .accessibilityHidden(true)
    }

    private var titleBlock: some View {
        VStack(spacing: DSSpacing.xs) {
            Text(title)
                .font(DSFont.title2.weight(.semibold))
                .foregroundStyle(primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !author.isEmpty {
                Text(author)
                    .font(.callout)
                    .foregroundStyle(primaryText)
                    .lineLimit(1)
            }
            if !meta.isEmpty {
                Text(meta)
                    .font(DSFont.footnote)
                    .foregroundStyle(secondaryText)
                    .lineLimit(1)
                    .padding(.top, DSSpacing.sm)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    /// The source, what is known of the copy, and the two actions, on one panel.
    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            sourceName
            if !source.facts.isEmpty {
                Text(source.facts.joined(separator: " · "))
                    .font(DSFont.footnote)
                    .foregroundStyle(secondaryText)
                    .monospacedDigit()
                    .lineLimit(1)
                    .accessibilityIdentifier("detail.source.facts")
            }
            actions
                .padding(.top, DSSpacing.md)
        }
        .padding(DSSpacing.lg)
        .background(veil(BookDetailMetrics.sourcePanelOpacity),
                    in: RoundedRectangle(cornerRadius: BookDetailMetrics.sourcePanelRadius, style: .continuous))
        .padding(.horizontal, BookDetailMetrics.sourcePanelInset)
    }

    private var sourceName: some View {
        Text(source.name)
            .font(DSFont.body.weight(.semibold))
            .foregroundStyle(primaryText)
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: DSLayout.minimumTapTarget, alignment: .leading)
            // The row's height would push the line of facts away from it.
            .padding(.vertical, -DSSpacing.sm)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(sourcesText("Source"))
            .accessibilityValue(source.name)
            .accessibilityIdentifier("detail.info.source")
    }

    /// The library's action and reading, side by side and as tall as each other, reading the
    /// white one. Always one row, at every text size; a title truncates instead.
    private var actions: some View {
        HStack(spacing: DSSpacing.md) {
            if let secondary { secondaryButton(secondary) }
            primaryButton
        }
    }

    private var primaryButton: some View {
        Button(action: primary.action) {
            BookDetailActionLabel(action: primary, progressTint: BookDetailMetrics.primaryActionLabel, showsIcon: false)
        }
        .buttonStyle(BookDetailCardActionStyle(fill: BookDetailMetrics.primaryActionFill,
                                               label: BookDetailMetrics.primaryActionLabel))
        .disabled(!primary.isEnabled || primary.isBusy)
        .opacity(primary.isEnabled || primary.isBusy ? 1 : BookDetailMetrics.unavailableActionOpacity)
        .accessibilityLabel(primary.title)
        .accessibilityIdentifier(primary.identifier)
    }

    private func secondaryButton(_ secondary: BookDetailAction) -> some View {
        Button(action: secondary.action) {
            BookDetailActionLabel(action: secondary, progressTint: primaryText)
        }
        .buttonStyle(BookDetailCardActionStyle(fill: veil(BookDetailMetrics.secondaryActionOpacity), label: primaryText))
        .disabled(!secondary.isEnabled || secondary.isBusy)
        .accessibilityLabel(secondary.title)
        .accessibilityIdentifier(secondary.identifier)
    }
}

/// A flat capsule whose colours do not change when the action is unavailable. Whether it can be
/// pressed is still announced.
private struct BookDetailCardActionStyle: ButtonStyle {
    let fill: Color
    let label: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(label)
            .frame(minHeight: BookDetailMetrics.actionHeight)
            .background(fill, in: Capsule())
            .opacity(configuration.isPressed ? BookDetailMetrics.actionPressedOpacity : 1)
    }
}

private struct BookDetailActionLabel: View {
    let action: BookDetailAction
    let progressTint: Color
    /// False for reading: its words alone. Busy, a spinner still shows.
    var showsIcon = true

    var body: some View {
        // The icon goes first when the title does not fit beside it; the title then truncates.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DSSpacing.sm) {
                if showsIcon || action.isBusy { leading }
                title
            }
            HStack(spacing: DSSpacing.sm) {
                if action.isBusy { leading }
                title
            }
        }
        .font(DSFont.body.weight(.semibold))
        .padding(.horizontal, DSSpacing.sm)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var leading: some View {
        if action.isBusy {
            ProgressView()
                .controlSize(.small)
                .tint(progressTint)
        } else {
            Image(systemName: action.systemImage)
                .accessibilityHidden(true)
        }
    }

    private var title: some View {
        Text(action.title)
            .lineLimit(1)
    }
}
