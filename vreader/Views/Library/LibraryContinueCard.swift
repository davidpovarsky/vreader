// Purpose: Feature #60 WI-9 — a single card in the "Continue reading"
// rail. Mirrors the design `ContinueCard` from
// `dev-docs/designs/vreader-fidelity-v1/project/vreader-library.jsx`:
// a 124×186 cover with an in-cover white progress strip, then a
// 2-line Source Serif 4 title and a `{percent}% · {lastRead}` meta
// line.
//
// Key decisions:
// - Reuses `BookCoverArtView` (the WI-8 shared cover) for the spine /
//   page-edge / shadow treatment, sized to the design's 124×186.
// - The in-cover progress strip is the design's white-on-image strip
//   (same token family as the WI-8 grid card's strip), shown for
//   every card — the rail only ever holds in-progress books, so the
//   strip always applies.
// - Percent + relative last-read text reuse `LibraryBookItem`'s
//   progress state and `ReadingTimeFormatter` so the rail agrees with
//   the list row's metadata.
//
// @coordinates-with: ContinueReadingRail.swift, BookCoverArtView.swift,
//   LibraryCardTokens.swift, LibraryBookItem.swift, CustomCoverStore.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-library.jsx`

import SwiftUI

/// A single "Continue reading" rail card — design `ContinueCard`.
struct LibraryContinueCard: View {
    let book: LibraryBookItem
    /// Bumped by the parent when a custom cover changes, to force reload.
    var coverVersion: Int = 0
    let onOpen: (LibraryBookItem) -> Void

    var body: some View {
        Button { onOpen(book) } label: {
            VStack(alignment: .leading, spacing: 8) {
                BookCoverArtView(
                    image: customCoverImage,
                    fingerprintKey: book.fingerprintKey,
                    title: book.title, author: book.author,
                    previewSource: book.isReadable ? .local(format: book.format) : nil
                )
                ReadrBookCaption(title: book.title, author: book.author, spacing: 8)
                ReadrBookProgress(book: book)
                Text("Continue")
                    .readrSans(12, weight: .semibold, relativeTo: .callout)
                    .foregroundStyle(ReadrDesign.paper)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(ReadrDesign.ink, in: Capsule())
                    .padding(.top, 2)
                Text(lastReadText ?? " ")
                    .readrSans(11, relativeTo: .caption)
                    .foregroundStyle(ReadrDesign.faint)
                    .lineLimit(1)
                    .frame(minHeight: 16)
                    .accessibilityHidden(lastReadText == nil)
            }
            .frame(width: 150)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("Double tap to open")
        .accessibilityIdentifier("continueCard_\(book.fingerprintKey)")
    }

    // MARK: - Testing surface

    /// Exposed so the WI-9 contract tests can pin the rail card's
    /// percent / last-read derivation without a SwiftUI render.
    var percentTextForTesting: String { percentText }
    var lastReadTextForTesting: String? { lastReadText }

    // MARK: - Private

    /// Reading-progress percentage label — e.g. "42%". Clamped to
    /// `[0, 100]`; a not-started / finished book (which the rail never
    /// shows) yields "0%" / "100%" rather than crashing.
    private var percentText: String {
        let fraction: Double
        switch book.readingProgressState {
        case .notStarted: fraction = 0
        case .finished:   fraction = 1
        case .inProgress(let value): fraction = value
        }
        let percent = Int((fraction * 100).rounded())
        return "\(min(max(percent, 0), 100))%"
    }

    /// Relative last-read text, or nil when the book has no recorded
    /// last-read timestamp.
    private var lastReadText: String? {
        guard let lastReadAt = book.lastReadAt else { return nil }
        return ReadingTimeFormatter.formatRelativeLastRead(from: lastReadAt)
    }

    /// Loads the custom cover for this book (if any). `coverVersion`
    /// dependency ensures SwiftUI re-evaluates when covers change.
    private var customCoverImage: UIImage? {
        _ = coverVersion
        return CustomCoverStore.loadCover(for: book.fingerprintKey)
    }

    private var accessibilityLabel: String {
        AccessibilityFormatters.accessibleBookDescription(
            title: book.title,
            author: book.author,
            format: book.format,
            readingTimeSeconds: book.totalReadingSeconds
        )
    }
}
