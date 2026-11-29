// Purpose: Composition tests for SettingsIconRow — Readr's compact
// colored-icon settings row (`vreader-panels.jsx` `SettingsSheet`
// `Row`). Feature #67 WI-2.
//
// These are COMPOSITION assertions, not pixel snapshots: every variant
// builds, the destructive flag drives the title color, and the row
// builds for every `ReaderThemeV2` theme.

import Testing
import SwiftUI
import Foundation
@testable import vreader

@Suite("SettingsIconRow composition — feature #67 WI-2")
@MainActor
struct SettingsIconRowTests {

    // MARK: - Builds — every content combination

    @Test func buildsWithTitleOnly() {
        let row = SettingsIconRow(
            theme: .paper,
            icon: Image(systemName: "globe"),
            iconBackground: .blue,
            title: "Book Sources"
        )
        _ = row.body
    }

    @Test func buildsWithTitleAndDetail() {
        let row = SettingsIconRow(
            theme: .paper,
            icon: Image(systemName: "externaldrive.badge.icloud"),
            iconBackground: .blue,
            title: "WebDAV Backup",
            detail: "Legado-compatible scraping"
        )
        _ = row.body
    }

    @Test func buildsWithTitleAndTrailingValue() {
        let row = SettingsIconRow(
            theme: .paper,
            icon: Image(systemName: "character.textbox"),
            iconBackground: .orange,
            title: "Replacement Rules",
            trailingValue: "5"
        )
        _ = row.body
    }

    @Test func buildsWithDetailAndTrailingValueAndChevron() {
        let row = SettingsIconRow(
            theme: .paper,
            icon: Image(systemName: "speaker.wave.2"),
            iconBackground: .indigo,
            title: "HTTP TTS",
            detail: "System voice · 1.0×",
            trailingValue: "On"
        )
        _ = row.body
    }

    @Test func buildsWithChevronHidden() {
        let row = SettingsIconRow(
            theme: .paper,
            icon: Image(systemName: "info.circle"),
            iconBackground: .gray,
            title: "Version",
            trailingValue: "3.37.6",
            showsChevron: false
        )
        _ = row.body
    }

    // MARK: - Destructive variant

    @Test func destructiveFlagDrivesTitleColor() {
        // The destructive row renders its title in the design's danger
        // color (`#c44`); a non-destructive row uses the theme ink.
        let plain = SettingsIconRow(
            theme: .paper,
            icon: Image(systemName: "trash"),
            iconBackground: .gray,
            title: "Delete All Data"
        )
        let destructive = SettingsIconRow(
            theme: .paper,
            icon: Image(systemName: "trash"),
            iconBackground: .gray,
            title: "Delete All Data",
            isDestructive: true
        )
        #expect(plain.resolvedTitleColorForTesting != destructive.resolvedTitleColorForTesting)
        #expect(destructive.resolvedTitleColorForTesting == SettingsRowColors.destructiveTitle)
    }

    @Test func nonDestructiveTitleColorIsThemeInk() {
        let row = SettingsIconRow(
            theme: .paper,
            icon: Image(systemName: "globe"),
            iconBackground: .blue,
            title: "Book Sources"
        )
        #expect(row.resolvedTitleColorForTesting == ReadrPalette(theme: .paper).ink)
    }

    // MARK: - Trailing generic content

    @Test func buildsWithCustomTrailingContent() {
        // The generic `Trailing` slot accepts an arbitrary view (e.g. a
        // Toggle for the AI group's rows in WI-5).
        let row = SettingsIconRow(
            theme: .paper,
            icon: Image(systemName: "sparkles"),
            iconBackground: .red,
            title: "AI Assistant",
            showsChevron: false
        ) {
            Toggle("", isOn: .constant(true)).labelsHidden()
        }
        _ = row.body
    }

    // MARK: - Layout metrics (Readr ProviderSettingsView.helpRow)

    @Test func rowMetricsMatchTheDesignRow() {
        // The actual row uses Readr's unboxed 13pt icon in an 18pt column,
        // 10pt gap and 2pt label spacing. Card padding belongs to its parent;
        // the row itself retains a 44pt minimum target in the builder.
        #expect(SettingsRowMetrics.iconTileSize == 18)
        #expect(SettingsRowMetrics.iconGlyphSize == 13)
        #expect(SettingsRowMetrics.tileToTitleSpacing == 10)
        #expect(SettingsRowMetrics.verticalPadding == 0)
        #expect(SettingsRowMetrics.titleToDetailSpacing == 2)
        #expect(SettingsRowMetrics.trailingValueGap == 4)
    }

    @Test func rowFontMetricsMatchTheDesignRow() {
        // Readr's subheadline/caption copy and quiet 11pt disclosure glyph.
        #expect(SettingsRowMetrics.titleFontSize == 15)
        #expect(SettingsRowMetrics.detailFontSize == 12)
        #expect(SettingsRowMetrics.trailingValueFontSize == 12)
        #expect(SettingsRowMetrics.chevronSize == 11)
    }

    // MARK: - Every theme

    @Test func buildsForEveryReaderTheme() {
        // The row is theme-input even though Settings only uses `.paper`
        // — future-proof, mirrors `ReaderSheetChrome`'s every-theme test.
        for theme in ReaderThemeV2.allCases {
            let row = SettingsIconRow(
                theme: theme,
                icon: Image(systemName: "gear"),
                iconBackground: .blue,
                title: "Setting",
                detail: "Detail line",
                trailingValue: "Value"
            )
            _ = row.body
        }
    }
}

// MARK: - SettingsToggleRow (feature #67 WI-6 — design #1068 Variant A)

/// Composition tests for `SettingsToggleRow` — the native-switch peer of
/// `SettingsIconRow` whose trailing slot is a switch instead of a
/// value+chevron (`vreader-ai-toggles.jsx` `SettingsToggleRow`).
@Suite("SettingsToggleRow composition — feature #67 WI-6")
@MainActor
struct SettingsToggleRowTests {

    @Test func buildsWithDetailAndPillSwitch() {
        let row = SettingsToggleRow(
            theme: .paper,
            icon: Image(systemName: "sparkles"),
            iconBackground: SettingsRowPalette.aiAssistant.background.color,
            title: "Enable AI Assistant",
            detail: "Translation, summarize, ask about the text",
            isOn: .constant(false)
        )
        _ = row.body
    }

    @Test func buildsWithoutDetail() {
        let row = SettingsToggleRow(
            theme: .paper,
            icon: Image(systemName: "checkmark.shield"),
            iconBackground: SettingsRowPalette.aiDataSharing.background.color,
            title: "Allow AI data sharing",
            isOn: .constant(true)
        )
        _ = row.body
    }

    @Test func buildsOnAndOff() {
        _ = SettingsToggleRow(
            theme: .paper,
            icon: Image(systemName: "sparkles"),
            iconBackground: .red,
            title: "Enable AI Assistant",
            detail: "detail",
            isOn: .constant(true)
        ).body
        _ = SettingsToggleRow(
            theme: .paper,
            icon: Image(systemName: "sparkles"),
            iconBackground: .red,
            title: "Enable AI Assistant",
            detail: "detail",
            isOn: .constant(false)
        ).body
    }

    @Test func buildsForEveryReaderTheme() {
        for theme in ReaderThemeV2.allCases {
            let row = SettingsToggleRow(
                theme: theme,
                icon: Image(systemName: "checkmark.shield"),
                iconBackground: .blue,
                title: "Allow AI data sharing",
                detail: "Send passages and chat history for better answers",
                isOn: .constant(false)
            )
            _ = row.body
        }
    }

    /// The toggle row reuses the shared row metrics so its tile/title
    /// vocabulary is identical to `SettingsIconRow` (design parity — the
    /// rows are peers in the same group).
    @Test func reusesSharedRowMetrics() {
        #expect(SettingsToggleRow.iconTileSizeForTesting == SettingsRowMetrics.iconTileSize)
        #expect(SettingsToggleRow.titleFontSizeForTesting == SettingsRowMetrics.titleFontSize)
        #expect(SettingsToggleRow.detailFontSizeForTesting == SettingsRowMetrics.detailFontSize)
    }

    /// Native toggles and links now share Readr's 2pt title/detail spacing.
    /// The multiline explanatory text retains its additional line leading.
    @Test func detailSublineUsesToggleRowDesignSpacing() {
        #expect(SettingsToggleRowMetrics.titleToDetailSpacing == 2)
        #expect(SettingsToggleRowMetrics.titleToDetailSpacing == SettingsRowMetrics.titleToDetailSpacing)
        #expect(SettingsToggleRowMetrics.detailLineSpacing > 0)
    }

    /// The bound value flips when the row's switch action fires.
    @Test func toggleActionFlipsBinding() {
        var stored = false
        let binding = Binding<Bool>(get: { stored }, set: { stored = $0 })
        let row = SettingsToggleRow(
            theme: .paper,
            icon: Image(systemName: "sparkles"),
            iconBackground: .red,
            title: "Enable AI Assistant",
            isOn: binding
        )
        row.toggleForTesting()
        #expect(stored == true)
    }

    /// The row builds with a toggle accessibility identifier (which is
    /// applied to the underlying `Toggle`, not the row container — the
    /// wiring-preservation fix).
    @Test func buildsWithToggleAccessibilityIdentifier() {
        let row = SettingsToggleRow(
            theme: .paper,
            icon: Image(systemName: "sparkles"),
            iconBackground: .red,
            title: "Enable AI Assistant",
            detail: "detail",
            isOn: .constant(true),
            toggleAccessibilityIdentifier: "aiToggle"
        )
        _ = row.body
    }
}
