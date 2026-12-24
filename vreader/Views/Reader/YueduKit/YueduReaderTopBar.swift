// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Reader/ReaderView+Toolbars.swift (the three glass islands, the title
// capsule and the deferred routes) and ReaderModernBookCard.swift.
// Host changes: the long press for changing the source and the source actions belong to Yuedu's book
// sources; the card carries the host's book actions and its reading time instead.
#if canImport(UIKit)
import SwiftUI

/// What the book card shows and does.
struct YueduReaderBook {
    let item: LibraryBookItem
    let title: String
    let author: String
    /// The title capsule's second line: where the book is read from.
    let sourceText: String
    let formatText: String
    let progressText: String?
    let readingTime: String?
    let actions: [YueduReaderAction]
    let onOpenDetail: @MainActor () -> Void
}

/// Three glass islands: back (circle), title (capsule), cover (circle). Each needs its own
/// placement: `.principal` is the only one that centres the title, and one group of the three
/// collapses in a navigation bar (upstream, verified on devices).
struct YueduReaderTopBar: ToolbarContent {
    let theme: ReaderThemeV2
    let book: YueduReaderBook
    @Binding var card: YueduBookCardState
    let onBack: () -> Void

    private var palette: YueduReaderPalette { YueduReaderPalette(theme: theme) }

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(action: onBack) {
                Label(yueduReaderText("Back"), systemImage: "chevron.backward")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(palette.topIcon)
            }
            .accessibilityIdentifier("readerBackButton")
        }
        ToolbarItem(placement: .principal) { titleButton }
        ToolbarItem(placement: .topBarTrailing) { coverButton }
    }

    private var titleButton: some View {
        VStack(spacing: 0) {
            Text(verbatim: book.title)
                .font(DSFont.subheadline)
                .foregroundStyle(palette.topIcon)
            Text(verbatim: book.sourceText)
                .font(DSFont.caption2)
                .foregroundStyle(palette.topIcon.opacity(0.62))
        }
        .lineLimit(1)
        .frame(minWidth: DSLayout.readerModernTitleMinWidth)
        .padding(.horizontal, DSSpacing.lg)
        .frame(minHeight: DSLayout.minimumTapTarget)
        .contentShape(Capsule())
        // A principal item is the bar's title view and never gets the glass by itself.
        .glassEffect(.regular.interactive(), in: Capsule())
        .onTapGesture { card.open() }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: [book.title, book.author, book.sourceText]
            .filter { !$0.isEmpty }.joined(separator: ", ")))
        .accessibilityHint(yueduReaderText("Book menu"))
        .accessibilityAction { card.open() }
        .accessibilityIdentifier("yueduReaderTitle")
    }

    private var coverButton: some View {
        Button { card.open() } label: {
            BookshelfCoverArtwork(book: book.item)
                .frame(width: DSLayout.readerModernCoverButtonSize, height: DSLayout.readerModernCoverButtonSize)
                .clipShape(Circle())
                // A hairline keeps a pale cover from dissolving into a pale page.
                .overlay(Circle().stroke(palette.topIcon.opacity(0.25), lineWidth: 0.5))
                .contentShape(Circle())
        }
        // The cover is the control: a glass button would inset the artwork in its own circle.
        .buttonStyle(.plain)
        .accessibilityLabel(yueduReaderText("Book menu"))
        .accessibilityIdentifier("yueduReaderCover")
        // On the cover, not on the title: anchored to the principal item the popover ran off
        // the trailing edge (upstream, iOS 27).
        .popover(isPresented: $card.isPresented, arrowEdge: .bottom) {
            YueduReaderBookCard(book: book, palette: palette) { action in
                // UIKit finishes an animated dismissal more than a second later, and the page
                // would wait for it (upstream measurement).
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { card.close(then: action) }
            }
                .presentationCompactAdaptation(.popover)
                // `.popover` has no `onDismiss`; a page can be presented only once it is gone.
                .onDisappear { card.didDisappear() }
                .preferredColorScheme(theme.preferredColorScheme)
        }
    }
}

/// The card and what it was asked to open once it is really gone.
@MainActor
struct YueduBookCardState {
    var isPresented = false
    private var pending: (@MainActor () -> Void)?
    private var reopens = false

    /// UIKit keeps the popover for a moment after it looks gone; a tap then opens it again
    /// instead of being lost.
    mutating func open() {
        if isPresented { if pending == nil { reopens = true } } else { isPresented = true }
    }

    mutating func close(then action: @escaping @MainActor () -> Void) {
        pending = action
        reopens = false
        isPresented = false
    }

    mutating func didDisappear() {
        let action = pending
        pending = nil
        if let action {
            // Outside this mutation: the action changes other reader state.
            Task { @MainActor in action() }
        } else if reopens {
            reopens = false
            isPresented = true
        }
    }
}

/// The book's identity on its own inset surface, and the actions directly on the card. The
/// popover supplies the shape and the glass, so the card paints no fill.
struct YueduReaderBookCard: View {
    let book: YueduReaderBook
    let palette: YueduReaderPalette
    let onSelect: (@escaping @MainActor () -> Void) -> Void

    var body: some View {
        VStack(spacing: DSSpacing.md) {
            Button { onSelect(book.onOpenDetail) } label: { identity }
                .buttonStyle(.plain)
                .accessibilityIdentifier("yueduBookCardDetails")
                .accessibilityHint(yueduReaderText("Book details"))
            actionBlock
        }
        .padding(DSSpacing.md)
        .frame(idealWidth: DSLayout.readerModernBookCardMaxWidth, maxWidth: DSLayout.readerModernBookCardMaxWidth)
        .foregroundStyle(palette.panelText)
    }

    private var identity: some View {
        HStack(alignment: .top, spacing: DSSpacing.md) {
            BookshelfCoverArtwork(book: book.item)
                .frame(width: DSLayout.readerModernBookCardCoverWidth, height: DSLayout.readerModernBookCardCoverHeight)
                .clipShape(RoundedRectangle(cornerRadius: DSRadius.lg, style: .continuous))
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(verbatim: book.title)
                    .font(DSFont.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !book.author.isEmpty {
                    Text(verbatim: book.author)
                        .font(DSFont.subheadline)
                        .foregroundStyle(palette.panelText.opacity(0.62))
                        .lineLimit(1)
                }
                // Stacked: side by side the capsules truncated both labels.
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    chip(icon: "doc", title: yueduReaderText("Format"), value: book.formatText)
                    if let progress = book.progressText {
                        chip(icon: "chart.bar", title: yueduReaderText("Progress"), value: progress)
                    }
                    if let time = book.readingTime {
                        chip(icon: "clock", title: yueduReaderText("Reading time"), value: time)
                    }
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(DSSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.xl, style: .continuous)
                .fill(palette.panelText.opacity(0.07))
        )
        .contentShape(Rectangle())
    }

    private func chip(icon: String, title: String, value: String) -> some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: icon)
                .imageScale(.small)
                .foregroundStyle(palette.bottomAccent)
            Text(verbatim: title).foregroundStyle(palette.panelText.opacity(0.62))
            Text(verbatim: value).fontWeight(.medium)
        }
        .font(DSFont.caption)
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .background(palette.panelText.opacity(0.1), in: Capsule())
        .accessibilityElement(children: .combine)
    }

    /// Plain stacks, not a `LazyVGrid`: a popover takes its size from its content, and a lazy
    /// container measures as zero height on the first pass.
    private var actionBlock: some View {
        let columns = columnCount
        let rows = stride(from: 0, to: book.actions.count, by: columns).map {
            Array(book.actions[$0..<min($0 + columns, book.actions.count)])
        }
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 0) {
                    ForEach(row) { actionCell($0) }
                    ForEach(row.count..<max(columns, row.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity).accessibilityHidden(true)
                    }
                }
            }
        }
    }

    /// Past four entries the count splits into two balanced rows.
    private var columnCount: Int {
        let count = book.actions.count
        guard count > DSLayout.readerModernBookCardActionColumns else { return max(count, 1) }
        return min(DSLayout.readerModernBookCardActionColumns, (count + 1) / 2)
    }

    private func actionCell(_ item: YueduReaderAction) -> some View {
        Button { onSelect(item.action) } label: {
            VStack(spacing: DSSpacing.xs) {
                Image(systemName: item.icon)
                    .imageScale(.large)
                    .foregroundStyle(palette.bottomAccent)
                    .frame(width: DSLayout.readerModernBookCardActionGlyphSize,
                           height: DSLayout.readerModernBookCardActionGlyphSize)
                Text(verbatim: item.label)
                    .font(DSFont.caption)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, DSSpacing.xs)
            .frame(maxWidth: .infinity, minHeight: DSLayout.readerModernBookCardActionHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.label)
        .accessibilityIdentifier("yueduBookCard_\(item.id)")
    }
}
#endif
