// Appearance baseline: Readr Marginalia. Existing reading and accessibility contracts retained.
// Purpose: Contract tests for the feature #60 WI-8 re-skin of
// `BookCardView` (Library grid card). These are structural / token
// assertions, NOT pixel snapshots — they pin the design constants the
// card view reads from `LibraryCardTokens` and confirm the card's
// accessibility contract is preserved across the re-skin.
//
// Appearance source: docs/readr-ui/DESIGN_CATALOG.md (Readr Marginalia).
//
// @coordinates-with: BookCardView.swift, LibraryCardTokens.swift,
//   LibraryBookItem.swift, AccessibilityFormatters.swift

import Testing
import SwiftUI
import Foundation
@testable import vreader

@Suite("BookCardView visual tokens (feature #60 WI-8)")
@MainActor
struct BookCardViewVisualTests {

    // MARK: - Helpers

    private func makeBook(
        title: String = "Pride and Prejudice",
        author: String? = "Jane Austen",
        format: String = "epub",
        readingSeconds: Int = 0,
        progressFraction: Double? = nil
    ) -> LibraryBookItem {
        LibraryBookItem(
            fingerprintKey: "epub:\(String(repeating: "a", count: 64)):1024",
            title: title,
            author: author,
            coverImagePath: nil,
            format: format,
            fileByteCount: 1024,
            addedAt: Date(timeIntervalSince1970: 0),
            lastOpenedAt: nil,
            isFavorite: false,
            totalReadingSeconds: readingSeconds,
            averagePagesPerHour: nil,
            averageWordsPerMinute: nil,
            progressFraction: progressFraction
        )
    }

    // MARK: - Cover sizing per design

    @Test("Cover uses the design's 2:3 aspect ratio (110×165)")
    func coverAspectRatioMatchesDesign() {
        // `BookCover` default is 110 × 165 — the plan's WI-8 catalogue
        // pins "110 × 165 including spine + page-edge accents". Compared
        // with a tolerance because the token is a CGFloat and the
        // design ratio a Double — IEEE-754 round-trip can differ in the
        // last bit, and the load-bearing fact is the 2:3 proportion.
        let ratio = Double(LibraryCardTokens.coverAspectRatio)
        #expect(abs(ratio - 110.0 / 165.0) < 0.0001)
        // Sanity: the ratio is portrait (< 1) and is the 2:3 proportion.
        #expect(ratio < 1.0)
        #expect(abs(ratio - 2.0 / 3.0) < 0.0001)
    }

    @Test("Card cover uses the Readr 6pt corner radius")
    func coverCornerRadiusMatchesDesign() {
        #expect(LibraryCardTokens.cardCoverCornerRadius == 6)
    }

    // MARK: - Typography per design

    @Test("Card title uses the Readr 13pt base size")
    func cardTitleFontSizeMatchesDesign() {
        #expect(LibraryCardTokens.cardTitleFontSize == 13)
    }

    @Test("Card author uses the Readr 11pt base size")
    func cardAuthorFontSizeMatchesDesign() {
        #expect(LibraryCardTokens.cardAuthorFontSize == 11)
    }

    @Test("Card stack spacing matches design gap:8")
    func cardStackSpacingMatchesDesign() {
        #expect(LibraryCardTokens.cardStackSpacing == 8)
    }

    @Test("Library serif and existing reader font factories remain usable")
    func serifTitleFontResolves() {
        // ReaderTypography guarantees a usable UIFont for .sourceSerif4
        // (the bundled face, or Georgia/system fallback). The bridge
        // must not crash and must carry the requested point size.
        let uiFont = ReaderTypography.body(for: .sourceSerif4, size: 12.5)
        #expect(uiFont.pointSize == 12.5)
        // The library keeps a separate system-serif presentation font.
        _ = LibraryCardTokens.serifTitleFont(size: 12.5)
    }

    // MARK: - Palette per design

    @Test("Ink token is Readr #26221c")
    func inkTokenMatchesDesign() {
        assertColor(LibraryCardTokens.ink, rgb: (0x26, 0x22, 0x1c))
    }

    @Test("Metadata uses contrast-adjusted Readr #71695d")
    func subTextTokenMatchesDesign() {
        assertColor(LibraryCardTokens.subText, rgb: (0x71, 0x69, 0x5d))
    }

    @Test("Library ink and existing reader accent remain separate")
    func accentTokenMatchesFeatureAccent() {
        assertColor(LibraryCardTokens.accent, rgb: (0x26, 0x22, 0x1c))
        // Reader preference accent remains unchanged; library chrome now uses ink.
        #expect(AccentColor.light.hex == "#8c2f2f")
    }

    // MARK: - Accessibility contract preserved

    @Test("Card accessibility label is the VoiceOver book description")
    func cardAccessibilityLabelPreserved() {
        let book = makeBook(readingSeconds: 3600)
        let view = BookCardView(book: book)
        // The re-skin must keep routing through AccessibilityFormatters
        // so VoiceOver output is unchanged for XCUITest harnesses.
        let expected = AccessibilityFormatters.accessibleBookDescription(
            title: book.title,
            author: book.author,
            format: book.format,
            readingTimeSeconds: book.totalReadingSeconds
        )
        #expect(view.accessibilityLabelForTesting == expected)
        #expect(view.accessibilityHintForTesting == "Double tap to open")
    }

    @Test("Card builds for a book with no author")
    func cardBuildsWithoutAuthor() {
        let view = BookCardView(book: makeBook(author: nil))
        // No crash; label still well-formed.
        #expect(!view.accessibilityLabelForTesting.isEmpty)
    }

    @Test("Card builds across every supported format")
    func cardBuildsForEveryFormat() {
        for format in ["epub", "pdf", "txt", "md", "azw3"] {
            let view = BookCardView(book: makeBook(format: format))
            #expect(!view.accessibilityLabelForTesting.isEmpty)
        }
    }

    // MARK: - Reading-progress accents (feature #60 WI-8)

    @Test("Card with no reading position reports notStarted")
    func cardNotStartedWithoutProgress() {
        let view = BookCardView(book: makeBook(progressFraction: nil))
        #expect(view.progressStateForTesting == .notStarted)
    }

    @Test("Card with a zero fraction reports notStarted")
    func cardNotStartedAtZero() {
        let view = BookCardView(book: makeBook(progressFraction: 0))
        #expect(view.progressStateForTesting == .notStarted)
    }

    @Test("Card with a partial fraction reports inProgress")
    func cardInProgressAtPartialFraction() {
        let view = BookCardView(book: makeBook(progressFraction: 0.42))
        #expect(view.progressStateForTesting == .inProgress(0.42))
    }

    @Test("Card at full progress reports finished")
    func cardFinishedAtFullProgress() {
        let view = BookCardView(book: makeBook(progressFraction: 1.0))
        #expect(view.progressStateForTesting == .finished)
    }

    @Test("Finished green uses Readr sage #4d6953")
    func finishedTokenMatchesDesign() {
        assertColor(LibraryCardTokens.finished, rgb: (0x4d, 0x69, 0x53))
    }

    // MARK: - Color assertion helper

    /// Asserts a SwiftUI `Color` resolves to the given 8-bit RGB triple
    /// (alpha 1.0) in the sRGB space. Tolerates float rounding.
    private func assertColor(
        _ color: Color,
        rgb expected: (Int, Int, Int),
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        var environment = EnvironmentValues()
        environment.colorScheme = .light
        let resolved = color.resolve(in: environment)
        let r = Int((resolved.red * 255).rounded())
        let g = Int((resolved.green * 255).rounded())
        let b = Int((resolved.blue * 255).rounded())
        #expect(r == expected.0, "red", sourceLocation: sourceLocation)
        #expect(g == expected.1, "green", sourceLocation: sourceLocation)
        #expect(b == expected.2, "blue", sourceLocation: sourceLocation)
    }
}
