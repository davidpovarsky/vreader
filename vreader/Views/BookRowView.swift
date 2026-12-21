// Purpose: List row view for a book in the library, laid out as Yuedu's
// BookRow (cba03375, Bookshelf/HomeView.swift, MPL-2.0).
//
// Key decisions:
// - Cover thumbnail (45×65), then a leading text stack: subheadline title,
//   footnote author, and a metadata line carrying the format chip (or
//   feature-#47 file-state badge) and the share read. A hairline closes it.
// - Visual tokens come from `LibraryCardTokens` (one home for the
//   design spec). Reading-time / speed metadata rows are omitted in
//   the v2 design — the row is cover + title + author + chip.
// - The feature-#47 file-state badge is preserved verbatim per state
//   (remote / downloading / failed / missing); only the chip container
//   is re-skinned to a neutral capsule.
// - Accessibility label uses AccessibilityFormatters for VoiceOver-
//   friendly expanded text; exposed as a testing surface so the WI-8
//   contract tests can pin it without inspecting SwiftUI internals.
//
// @coordinates-with: AccessibilityFormatters.swift, LibraryBookItem.swift,
//   CustomCoverStore.swift, LibraryCardTokens.swift, BookFileState.swift

import SwiftUI

/// List row view for a single book in the library.
struct BookRowView: View {
    let book: LibraryBookItem
    /// Bumped by parent when custom cover changes, to force reload.
    var coverVersion: Int = 0

    var body: some View {
        VStack(spacing: 0) {
            content
                .padding(.vertical, 10)
            Rectangle()
                .fill(DSColor.separator)
                .frame(height: 0.5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
    }

    private var content: some View {
        HStack(alignment: .top, spacing: LibraryCardTokens.rowContentSpacing) {
            // Cover thumbnail — shared spine/page-edge treatment.
            BookCoverArtView(
                image: customCoverImage,
                fingerprintKey: book.fingerprintKey,
                title: book.title,
                author: book.author,
                cornerRadius: LibraryCardTokens.rowCoverCornerRadius,
                previewSource: book.isReadable ? .local(format: book.format) : nil
            )
            .frame(
                width: LibraryCardTokens.rowCoverWidth,
                height: LibraryCardTokens.rowCoverHeight
            )

            // Title, author, metadata chip — left-aligned.
            VStack(alignment: .leading, spacing: 5) {
                Text(book.title)
                    .font(DSFont.bookshelfRowTitle)
                    .lineLimit(2)
                    .foregroundStyle(LibraryCardTokens.ink)

                if let author = book.author {
                    Text(author)
                        .font(DSFont.footnote)
                        .foregroundStyle(LibraryCardTokens.subText)
                        .lineLimit(1)
                }

                metadataLine
            }
            .padding(.top, 2)

            Spacer(minLength: 0)
        }
    }

    // MARK: - Metadata line (feature #60 WI-8)

    /// The format / file-state chip followed by the reading-progress
    /// span — design `ListView`'s `gap:8` metadata row.
    private var metadataLine: some View {
        HStack(spacing: 8) {
            // Format badge OR file-state indicator (feature #47).
            fileStateBadge
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(badgeBackground)
                .foregroundStyle(badgeForeground)
                .clipShape(Capsule())

            if let progressText = progressMetadataText {
                Text(progressText)
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
                    .lineLimit(1)
            }
        }
    }

    /// Progress span text per `ReadingProgressState`:
    /// - `.inProgress` → "X%", plus " · last-read" when a last-read
    ///   timestamp exists.
    /// - `.finished`   → "Finished".
    /// - `.notStarted` → nil. The design's "{n} pages" branch needs a
    ///   page count `LibraryBookItem` does not carry; the chip stands
    ///   alone here rather than inventing a substitute metric.
    private var progressMetadataText: String? {
        switch book.readingProgressState {
        case .notStarted:
            return nil
        case .finished:
            return String(localized: "Finished")
        case .inProgress(let fraction):
            let percent = Int((fraction * 100).rounded())
            if let lastReadAt = book.lastReadAt {
                let relative = ReadingTimeFormatter.formatRelativeLastRead(
                    from: lastReadAt
                )
                return "\(percent)% · \(relative)"
            }
            return "\(percent)%"
        }
    }

    // MARK: - File-state badge (feature #47 WI-5)

    /// Replaces the format badge for non-`.local` rows so the user
    /// sees the row's transfer state at a glance. Display logic:
    ///   - `.local` → format badge ("EPUB", "PDF", …)
    ///   - `.remoteOnly` → cloud + "Remote"
    ///   - `.downloading` → arrow.down.circle + "Downloading"
    ///   - `.failed` → exclamationmark.icloud + "Retry"
    ///   - `.missingRemote` → xmark.icloud + "Missing"
    @ViewBuilder
    private var fileStateBadge: some View {
        let text = fileStateBadgeText
        if let symbol = fileStateBadgeSymbol {
            Label(text, systemImage: symbol)
                .font(DSFont.caption2)
                .fontWeight(.semibold)
                .labelStyle(.titleAndIcon)
        } else {
            Text(text)
                .font(DSFont.caption2)
                .fontWeight(.semibold)
        }
    }

    /// Badge text per file state — the format badge for `.local`,
    /// otherwise the transfer-state word (feature #47 contract).
    private var fileStateBadgeText: String {
        switch book.fileState {
        case .local:         return book.formatBadge
        case .remoteOnly:    return String(localized: "Remote")
        case .downloading:   return String(localized: "Downloading")
        case .failed:        return String(localized: "Retry")
        case .missingRemote: return String(localized: "Missing")
        }
    }

    /// SF Symbol for non-local file states; nil for `.local` (format
    /// badge is text-only).
    private var fileStateBadgeSymbol: String? {
        switch book.fileState {
        case .local:         return nil
        case .remoteOnly:    return "cloud"
        case .downloading:   return "arrow.down.circle"
        case .failed:        return "exclamationmark.icloud"
        case .missingRemote: return "xmark.icloud"
        }
    }

    /// Chip fill — the neutral fill for the format badge, the
    /// format color tint for active transfer states (keeps the
    /// feature-#47 status colour-coding).
    private var badgeBackground: Color {
        switch book.fileState {
        case .local: return LibraryCardTokens.chipBackground
        default:     return formatColor.opacity(0.15)
        }
    }

    /// Chip text/icon colour — secondary text for the format badge,
    /// format colour for transfer states.
    private var badgeForeground: Color {
        switch book.fileState {
        case .local: return LibraryCardTokens.subText
        default:     return formatColor
        }
    }

    // MARK: - Testing surface

    /// Exposed so the WI-8 contract tests can assert the accessibility
    /// contract + feature-#47 badge logic without inspecting opaque
    /// SwiftUI modifier state.
    var accessibilityLabelForTesting: String { accessibilityLabel }
    var accessibilityHintForTesting: String { accessibilityHint }
    var fileStateBadgeTextForTesting: String { fileStateBadgeText }
    var fileStateBadgeSymbolForTesting: String? { fileStateBadgeSymbol }

    /// The reading-progress span text, or nil for a not-started book —
    /// pins the `X% · last-read` / `Finished` contract without a render.
    var progressMetadataTextForTesting: String? { progressMetadataText }

    /// Which progress state the row derives — the span and trailing
    /// ring are otherwise opaque SwiftUI subviews.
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

    /// Format colour — still used by the metadata chip's background /
    /// foreground for non-`.local` file states (feature #47).
    private var formatColor: Color {
        switch book.format.lowercased() {
        case "epub": return .blue
        case "pdf": return .red
        case "txt": return .gray
        case "md": return .purple
        default: return .secondary
        }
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
