// Purpose: Grid card view for a book in the library.
// Yuedu's BookGridCell (cba03375, Bookshelf/HomeView.swift, MPL-2.0): cover, progress
// capsule on its corner, footnote title and caption author. VReader's cover art,
// translation badges and accessibility remain.
//
// Key decisions:
// - Type and spacing come from Yuedu's DSFont / DSLayout tokens.
// - Cover carries the design's spine shadow + page-edge highlight so
//   plain format-color placeholders read as physical book objects.
// - Accessibility label uses AccessibilityFormatters for VoiceOver-
//   friendly expanded text; exposed as a testing surface so the WI-8
//   contract tests can pin it without inspecting SwiftUI internals.
//
// @coordinates-with: AccessibilityFormatters.swift, LibraryBookItem.swift,
//   CustomCoverStore.swift, LibraryCardTokens.swift

import SwiftUI

/// Grid card view for a single book in the library.
struct BookCardView: View {
    let book: LibraryBookItem
    /// Bumped by parent when custom cover changes, to force reload.
    var coverVersion: Int = 0
    /// Feature #56 WI-14 — optional translate-entire-book progress for
    /// this book. Drives `LibraryCardTranslateBadge` overlay (running
    /// chip / translated check). Default `.idle` hides the overlay
    /// entirely so cards stay visually identical for non-translated
    /// books. The translate action itself lives on the LibraryView's
    /// `bookContextMenu(for:)`, not inside the card — keeping the card
    /// view itself purely presentational.
    var translateProgress: BookTranslationProgress = .idle(total: 0)

    var body: some View {
        VStack(alignment: .leading, spacing: DSLayout.bookshelfGridCoverTitleSpacing) {
            BookCoverArtView(
                image: customCoverImage,
                fingerprintKey: book.fingerprintKey,
                title: book.title,
                author: book.author,
                cornerRadius: LibraryCardTokens.cardCoverCornerRadius,
                previewSource: book.isReadable ? .local(format: book.format) : nil
            )
            .overlay(alignment: .topLeading) {
                if book.format.lowercased() == "pdf" {
                    Text("PDF")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.black.opacity(0.55), in: Capsule())
                        .padding(6)
                }
            }
            .overlay(alignment: .topTrailing) {
                VStack(alignment: .trailing, spacing: 0) {
                    finishedBadge
                    progressBadge
                    translateDoneBadge
                }
            }
            .overlay(alignment: .bottom) { translateRunningBadge }

            ReadrBookCaption(title: book.title, author: book.author)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
    }

    // MARK: - Testing surface

    /// Exposed so the WI-8 contract tests can assert the accessibility
    /// contract without inspecting opaque SwiftUI modifier state.
    var accessibilityLabelForTesting: String { accessibilityLabel }
    var accessibilityHintForTesting: String { accessibilityHint }

    /// Exposed so the WI-8 contract tests can assert which progress
    /// state the card derives — the strip / checkmark are otherwise
    /// opaque SwiftUI overlays.
    var progressStateForTesting: LibraryBookItem.ReadingProgressState {
        book.readingProgressState
    }

    // MARK: - Private

    private let accessibilityHint = String(localized: "Double tap to open")

    /// Loads the custom cover for this book (if any). `coverVersion`
    /// dependency ensures SwiftUI re-evaluates when covers change.
    private var customCoverImage: UIImage? {
        _ = coverVersion // force re-evaluation when version changes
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

    // MARK: - Reading-progress accents (feature #60 WI-8)

    /// Feature #56 WI-14 — running translate-book chip pinned to the
    /// bottom of the cover. Only renders while a job is in flight.
    @ViewBuilder
    private var translateRunningBadge: some View {
        if translateProgress.phase == .running {
            LibraryCardTranslateBadge(progress: translateProgress)
                .padding(.horizontal, 6)
                .padding(.bottom, 6)
        }
    }

    /// Feature #56 WI-14 — translated check pinned to the cover's
    /// top-right. Renders only when the book has a completed whole-
    /// book translation.
    @ViewBuilder
    private var translateDoneBadge: some View {
        if translateProgress.phase == .completed {
            LibraryCardTranslateBadge(progress: translateProgress)
                .padding(6)
        }
    }

    /// The share read, on the cover's corner as upstream draws it.
    @ViewBuilder
    private var progressBadge: some View {
        if case .inProgress(let fraction) = book.readingProgressState {
            Text("\(Int((fraction * 100).rounded()))%")
                .font(DSFont.fixed(size: 10, weight: .semibold))
                .foregroundStyle(DSColor.textOnFixedFill)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(DSColor.accent.opacity(0.85), in: Capsule())
                .padding(6)
        }
    }

    /// Finished checkmark — design `GridView`: a white disc with a
    /// green check inset from the cover's top-trailing corner, shown
    /// only when the book is fully read.
    @ViewBuilder
    private var finishedBadge: some View {
        if book.readingProgressState == .finished {
            Circle()
                .fill(LibraryCardTokens.coverFinishedBadgeFill)
                .frame(
                    width: LibraryCardTokens.finishedBadgeSize,
                    height: LibraryCardTokens.finishedBadgeSize
                )
                .overlay {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(LibraryCardTokens.finished)
                }
                .padding(LibraryCardTokens.finishedBadgeInset)
        }
    }
}
