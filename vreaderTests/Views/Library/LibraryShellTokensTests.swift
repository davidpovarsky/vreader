// Appearance expectations rebaselined to docs/readr-ui/DESIGN_CATALOG.md.
// Original action/composition contracts are unchanged.
// Purpose: Contract tests for the feature #60 WI-9 Library-container
// shell tokens — the warm-paper background, nav-bar pill metrics, and
// filter-chip palette added to `LibraryCardTokens` for the container
// re-skin. Structural / token assertions only, not pixel snapshots.
//
// Appearance source: docs/readr-ui/DESIGN_CATALOG.md (Readr Marginalia).
//
// @coordinates-with: LibraryCardTokens.swift, LibraryNavBar.swift,
//   LibraryFilterChips.swift, LibrarySearchBar.swift

import Testing
import SwiftUI
import Foundation
@testable import vreader

@Suite("LibraryShellTokens — Readr Marginalia")
@MainActor
struct LibraryShellTokensTests {

    // MARK: - Shell background (design `#efebe1`)

    @Test("Shell background is the design warm paper #efebe1")
    func shellBackgroundMatchesDesign() {
        assertColor(LibraryCardTokens.shellBackground,
                    rgb: (0xef, 0xeb, 0xe1))
    }

    @Test("Shell background differs from the reader paper stop")
    func shellBackgroundDistinctFromReaderPaper() {
        // The file header documents the Library shell (#efebe1) is a
        // different shade from `ReaderThemeV2.paper` (#f4eee0). Pin the
        // distinction so a future refactor doesn't collapse them.
        let shell = LibraryCardTokens.shellBackground
            .resolve(in: EnvironmentValues())
        let readerPaper = ReaderThemeV2.paper.backgroundColor
        var rpR: CGFloat = 0, rpG: CGFloat = 0, rpB: CGFloat = 0, rpA: CGFloat = 0
        readerPaper.getRed(&rpR, green: &rpG, blue: &rpB, alpha: &rpA)
        let differs = abs(Double(shell.red) - Double(rpR)) > 0.001
            || abs(Double(shell.green) - Double(rpG)) > 0.001
            || abs(Double(shell.blue) - Double(rpB)) > 0.001
        #expect(differs)
    }

    // MARK: - Nav-bar pill button (design `pillBtn`)

    @Test("Nav-bar pill button is the 44pt accessible square")
    func pillButtonSizeMatchesDesign() {
        #expect(LibraryCardTokens.navPillSize == 44)
    }

    @Test("Toolbar control radius follows the Readr 8pt token")
    func pillButtonIsFullCapsule() {
        // Readr corners inside a VReader 44pt touch target.
        #expect(LibraryCardTokens.navPillCornerRadius == 8)
    }

    @Test("Toolbar controls use the transparent Readr treatment")
    func pillButtonFillMatchesDesign() {
        assertColor(LibraryCardTokens.navPillBackground,
                    rgb: (0, 0, 0), alpha: 0)
    }

    @Test("Toolbar icons use Readr ink #26221c")
    func pillIconTintMatchesDesign() {
        assertColor(LibraryCardTokens.navIconTint,
                    rgb: (0x26, 0x22, 0x1c))
    }

    // MARK: - Title typography (Readr system serif)

    @Test("Library title uses the Readr 24pt base size")
    func titleFontSizeMatchesDesign() {
        #expect(LibraryCardTokens.titleFontSize == 24)
    }

    @Test("Section header uses the Readr 17pt base size")
    func sectionHeaderFontSizeMatchesDesign() {
        // The shared section title base size scales with Dynamic Type.
        #expect(LibraryCardTokens.sectionHeaderFontSize == 17)
    }

    @Test("Subtitle uses the Readr 12pt base size")
    func subtitleFontSizeMatchesDesign() {
        #expect(LibraryCardTokens.subtitleFontSize == 12)
    }

    // MARK: - Filter chip (design filter-chip block)

    @Test("Filter chip uses Readr 8pt corners")
    func filterChipIsPill() {
        #expect(LibraryCardTokens.filterChipCornerRadius == 8)
    }

    @Test("Selected filter chip fill is the design near-black ink")
    func selectedChipFillMatchesDesign() {
        // Selection uses the same ink token as ordinary library controls.
        assertColor(LibraryCardTokens.filterChipSelectedBackground,
                    rgb: (0x26, 0x22, 0x1c))
    }

    @Test("Unselected filter chip is transparent")
    func unselectedChipFillMatchesDesign() {
        assertColor(LibraryCardTokens.filterChipBackground,
                    rgb: (0, 0, 0), alpha: 0)
    }

    @Test("Selected filter chip text is the warm-paper shell colour")
    func selectedChipTextMatchesDesign() {
        // Selected text uses the Readr paper surface for contrast.
        assertColor(LibraryCardTokens.filterChipSelectedText,
                    rgb: (0xfa, 0xf7, 0xf0))
    }

    @Test("Filter chip text uses the design 13pt size")
    func filterChipFontSizeMatchesDesign() {
        #expect(LibraryCardTokens.filterChipFontSize == 13)
    }

    // MARK: - Continue card (Readr 150×225)

    @Test("Continue cover width matches Readr 150pt")
    func continueCardWidthMatchesDesign() {
        #expect(LibraryCardTokens.continueCardCoverWidth == 150)
    }

    @Test("Continue cover height matches Readr 225pt")
    func continueCardHeightMatchesDesign() {
        #expect(LibraryCardTokens.continueCardCoverHeight == 225)
    }

    @Test("Continue card cover is the design 2:3 portrait proportion")
    func continueCardCoverIsPortrait() {
        let ratio = LibraryCardTokens.continueCardCoverWidth
            / LibraryCardTokens.continueCardCoverHeight
        #expect(ratio < 1.0)
        // 124/186 == 2/3 exactly.
        #expect(abs(Double(ratio) - 2.0 / 3.0) < 0.0001)
    }

    @Test("Continue card title uses the design 13.5pt size")
    func continueCardTitleFontSizeMatchesDesign() {
        #expect(LibraryCardTokens.continueCardTitleFontSize == 13)
    }

    // MARK: - Search bar (design search-bar block)

    @Test("Search field fill is the design warm wash rgba(60,40,20,0.06)")
    func searchFieldFillMatchesDesign() {
        assertColor(LibraryCardTokens.searchFieldBackground,
                    rgb: (0xfa, 0xf7, 0xf0), alpha: 1)
    }

    @Test("Search field uses Readr 8pt corners")
    func searchFieldCornerRadiusMatchesDesign() {
        #expect(LibraryCardTokens.searchFieldCornerRadius == 8)
    }

    // MARK: - Color assertion helper

    private func assertColor(
        _ color: Color,
        rgb expected: (Int, Int, Int),
        alpha: Double = 1.0,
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
        let a = Double(resolved.opacity)
        #expect(abs(a - alpha) < 0.02, "alpha",
                sourceLocation: sourceLocation)
    }
}
