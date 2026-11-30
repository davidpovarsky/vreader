// Readr annotation action availability: original Note/Translate/Ask/Read
// remain reachable, direct Copy and overflow Define are added. Pin the exact
// primary/overflow partition, dispatch cases, identifiers and accent target.

import Testing
@testable import vreader

@Suite("Feature #60 WI-7a — SelectionPopover action row contract")
struct SelectionPopoverActionRowTests {

    // MARK: - Cardinality + order

    @Test("Readr action surface has exactly 6 entries")
    func actionRowCount() {
        #expect(SelectionPopoverActionRow.allCases.count == 6)
    }

    @Test("Readr primary actions precede preserved overflow actions")
    func actionRowOrder() {
        #expect(SelectionPopoverActionRow.allCases == [.note, .askAI, .read, .copy, .translate, .define])
    }

    // MARK: - Mapping to dispatch action (WI-3 enum)

    @Test("Each row maps to its SelectionPopoverAction dispatch case")
    func dispatchActionMapping() {
        #expect(SelectionPopoverActionRow.note.dispatchAction == .note)
        #expect(SelectionPopoverActionRow.translate.dispatchAction == .translate)
        #expect(SelectionPopoverActionRow.askAI.dispatchAction == .askAI)
        #expect(SelectionPopoverActionRow.read.dispatchAction == .read)
        #expect(SelectionPopoverActionRow.copy.dispatchAction == .copy)
        #expect(SelectionPopoverActionRow.define.dispatchAction == .define)
    }

    // MARK: - Accent slot (one and only one)

    @Test("Ask AI is the sole accent slot")
    func accentSlot() {
        // Design renders only one accented action (`primary: true` in
        // the JSX). Pin which one — protects against a future renamer
        // accidentally adding accent to the wrong row.
        #expect(SelectionPopoverActionRow.askAI.isAccent)
        #expect(!SelectionPopoverActionRow.note.isAccent)
        #expect(!SelectionPopoverActionRow.translate.isAccent)
        #expect(!SelectionPopoverActionRow.read.isAccent)
        #expect(!SelectionPopoverActionRow.copy.isAccent)
        #expect(!SelectionPopoverActionRow.define.isAccent)
        #expect(SelectionPopoverActionRow.allCases.filter(\.isAccent).count == 1)
    }

    // MARK: - Display strings + symbol names are non-empty

    @Test("Each row carries a non-empty display label")
    func labelsNonEmpty() {
        for row in SelectionPopoverActionRow.allCases {
            #expect(!row.label.isEmpty, "row \(row) has empty label")
        }
    }

    @Test("Each row carries a non-empty SF Symbol name")
    func symbolNamesNonEmpty() {
        for row in SelectionPopoverActionRow.allCases {
            #expect(!row.systemImage.isEmpty, "row \(row) has empty systemImage")
        }
    }

    @Test("SF Symbol names are recognisable (no whitespace, leading-dot, or accidental spaces)")
    func symbolNamesWellFormed() {
        for row in SelectionPopoverActionRow.allCases {
            #expect(!row.systemImage.contains(" "), "row \(row) systemImage contains a space")
            #expect(!row.systemImage.hasPrefix("."), "row \(row) systemImage starts with '.'")
        }
    }

    // MARK: - Stable accessibility identifiers

    @Test("Each row exposes a stable accessibility identifier")
    func accessibilityIdentifiers() {
        // XCUITest + verify-cron snapshots look these up. Stable
        // contract — do not rename without updating every harness.
        #expect(SelectionPopoverActionRow.note.accessibilityIdentifier == "selectionPopoverNote")
        #expect(SelectionPopoverActionRow.translate.accessibilityIdentifier == "selectionPopoverTranslate")
        #expect(SelectionPopoverActionRow.askAI.accessibilityIdentifier == "selectionPopoverAskAI")
        #expect(SelectionPopoverActionRow.read.accessibilityIdentifier == "selectionPopoverRead")
        #expect(SelectionPopoverActionRow.copy.accessibilityIdentifier == "selectionPopoverCopy")
        #expect(SelectionPopoverActionRow.define.accessibilityIdentifier == "selectionPopoverDefine")
        #expect(Set(SelectionPopoverActionRow.allCases.map(\.accessibilityIdentifier)).count == 6)
    }
    @Test("Every action is reachable exactly once through primary or overflow")
    func allActionsReachableOnce() {
        #expect(SelectionPopoverActionRow.primaryActions == [.note, .askAI, .read, .copy])
        #expect(SelectionPopoverActionRow.overflowActions == [.translate, .define])
        #expect(SelectionPopoverActionRow.primaryActions + SelectionPopoverActionRow.overflowActions
            == SelectionPopoverActionRow.allCases)
    }

}
