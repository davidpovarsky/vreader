// Purpose: Feature #60 WI-6 — pins the button-slot contract for the
// new reader chrome (top + bottom). The chrome views consume these
// enums declaratively so the order in which buttons appear matches
// the design bundle's `vreader-reader.jsx` definitions:
//
//   - Top: back / title / search / bookmark / more
//   - Bottom toolbar: Contents / Notes / Display / AI (AI gets the
//     accent)
//
// A regression that swaps the order, drops a case, or adds an
// unrelated case fails here before any SwiftUI render path runs.

import SwiftUI
import Testing
@testable import vreader

@Suite("Feature #60 WI-6 — Reader chrome button contract")
struct ReaderChromeButtonContractTests {

    // MARK: - Top chrome slots

    @Test("Top chrome has exactly 6 slots after feature #56 WI-9")
    func topChromeSlotCount() {
        // Feature #56 WI-9 inserts `.bilingualPill` between `.title`
        // and `.search` (sits inside the title block per design).
        #expect(ReaderTopChromeSlot.allCases.count == 6)
    }

    @Test("Top chrome slot order matches design bundle")
    func topChromeOrder() {
        // Mirrors `vreader-reader.jsx:ReaderTopChrome` + the #760
        // design supplement + feature #56 WI-9: left → leading back
        // · title (center, flex) · bilingual pill (inline with title
        // when active) · trailing search + bookmark + more.
        #expect(ReaderTopChromeSlot.allCases == [
            .back, .title, .bilingualPill, .search, .bookmark, .more,
        ])
    }

    // MARK: - Bottom chrome toolbar buttons

    @Test("Bottom chrome toolbar has exactly 4 buttons")
    func bottomChromeButtonCount() {
        #expect(ReaderBottomChromeButton.allCases.count == 4)
    }

    @Test("Bottom chrome button order matches design bundle")
    func bottomChromeOrder() {
        // Mirrors `vreader-reader.jsx:ReaderBottomChrome` toolbar
        // array — TOC / Highlights (Notes) / Aa (Display) / Sparkle
        // (AI). AI is the accent slot.
        #expect(ReaderBottomChromeButton.allCases == [.contents, .notes, .display, .ai])
    }

    @Test("AI is the accent button in the bottom toolbar")
    func bottomChromeAIAccent() {
        // The design renders only one accent button in the bottom
        // toolbar (`accent: true` in the JSX). Pin which one.
        #expect(ReaderBottomChromeButton.ai.isAccent)
        #expect(!ReaderBottomChromeButton.contents.isAccent)
        #expect(!ReaderBottomChromeButton.notes.isAccent)
        #expect(!ReaderBottomChromeButton.display.isAccent)
    }

    // MARK: - Accessibility identifiers

    @Test("Top chrome slots expose stable accessibility identifiers")
    func topChromeAccessibilityIdentifiers() {
        // XCUITest harnesses + verify-cron snapshots rely on these
        // identifiers; pin them so renames surface here.
        #expect(ReaderTopChromeSlot.back.accessibilityIdentifier == "readerBackButton")
        #expect(ReaderTopChromeSlot.title.accessibilityIdentifier == "readerTitleLabel")
        #expect(ReaderTopChromeSlot.bilingualPill.accessibilityIdentifier == "readerBilingualPill")
        #expect(ReaderTopChromeSlot.search.accessibilityIdentifier == "readerSearchButton")
        #expect(ReaderTopChromeSlot.bookmark.accessibilityIdentifier == "readerBookmarkButton")
        #expect(ReaderTopChromeSlot.more.accessibilityIdentifier == "readerMoreButton")
    }

    @Test("Bottom chrome buttons expose stable accessibility identifiers")
    func bottomChromeAccessibilityIdentifiers() {
        #expect(ReaderBottomChromeButton.contents.accessibilityIdentifier == "readerContentsButton")
        #expect(ReaderBottomChromeButton.notes.accessibilityIdentifier == "readerNotesButton")
        #expect(ReaderBottomChromeButton.display.accessibilityIdentifier == "readerDisplayButton")
        #expect(ReaderBottomChromeButton.ai.accessibilityIdentifier == "readerAIButton")
    }

    // MARK: - Native inspector presentation ownership

    @MainActor
    @Test("A stale compact dismissal cannot close the current regular inspector")
    func inspectorIgnoresCompactDismissalAfterRegularSwitch() {
        let owner = ReadrInspectorPresentationOwnership()
        let probe = InspectorPresentationBindingProbe()
        let compact = owner.update(isRegular: false, isPresented: true)
        let oldBinding = owner.binding(forRegular: false, presentation: compact,
                                       isPresented: probe.binding)
        #expect(oldBinding.wrappedValue)

        let regular = owner.update(isRegular: true, isPresented: true)
        let current = owner.binding(forRegular: true, presentation: regular,
                                    isPresented: probe.binding)
        oldBinding.wrappedValue = false

        #expect(probe.isPresented)
        #expect(probe.writes.isEmpty)
        #expect(!oldBinding.wrappedValue)
        #expect(current.wrappedValue)
    }

    @MainActor
    @Test("A stale regular dismissal cannot close the current compact sheet")
    func inspectorIgnoresRegularDismissalAfterCompactSwitch() {
        let owner = ReadrInspectorPresentationOwnership()
        let probe = InspectorPresentationBindingProbe()
        let regular = owner.update(isRegular: true, isPresented: true)
        let oldBinding = owner.binding(forRegular: true, presentation: regular,
                                       isPresented: probe.binding)
        #expect(oldBinding.wrappedValue)

        let compact = owner.update(isRegular: false, isPresented: true)
        let current = owner.binding(forRegular: false, presentation: compact,
                                    isPresented: probe.binding)
        oldBinding.wrappedValue = false

        #expect(probe.isPresented)
        #expect(probe.writes.isEmpty)
        #expect(!oldBinding.wrappedValue)
        #expect(current.wrappedValue)
    }

    @MainActor
    @Test("An old opening cannot dismiss a later opening in the same size class")
    func inspectorIgnoresDismissalAfterCloseAndReopen() {
        let owner = ReadrInspectorPresentationOwnership()
        let probe = InspectorPresentationBindingProbe()
        let first = owner.update(isRegular: false, isPresented: true)
        let oldBinding = owner.binding(forRegular: false, presentation: first,
                                       isPresented: probe.binding)
        oldBinding.wrappedValue = false
        #expect(probe.writes == [false])
        _ = owner.update(isRegular: false, isPresented: probe.isPresented)

        probe.isPresented = true
        let reopened = owner.update(isRegular: false, isPresented: probe.isPresented)
        let current = owner.binding(forRegular: false, presentation: reopened,
                                    isPresented: probe.binding)
        oldBinding.wrappedValue = false

        #expect(probe.isPresented)
        #expect(probe.writes == [false])
        #expect(!oldBinding.wrappedValue)
        #expect(current.wrappedValue)
    }

    @MainActor
    @Test("Changing open panel content keeps the current dismissal callback valid")
    func inspectorKeepsOwnershipWhenSwitchingOpenPanelContent() {
        let owner = ReadrInspectorPresentationOwnership()
        let probe = InspectorPresentationBindingProbe()
        let initial = owner.update(isRegular: true, isPresented: true)
        let current = owner.binding(forRegular: true, presentation: initial,
                                    isPresented: probe.binding)

        // AI and Notes change the shared panel's content while its presentation
        // remains true. Re-rendering must not invalidate that presenter's binding.
        _ = owner.update(isRegular: true, isPresented: probe.isPresented)
        #expect(current.wrappedValue)
        current.wrappedValue = false

        #expect(!probe.isPresented)
        #expect(probe.writes == [false])
    }

    @MainActor
    @Test("The active native presenter delivers dismissal to the shared route")
    func inspectorAcceptsCurrentPresenterDismissal() {
        for regular in [false, true] {
            let owner = ReadrInspectorPresentationOwnership()
            let probe = InspectorPresentationBindingProbe()
            let presentation = owner.update(isRegular: regular, isPresented: true)
            let active = owner.binding(forRegular: regular, presentation: presentation,
                                       isPresented: probe.binding)
            #expect(active.wrappedValue)
            active.wrappedValue = false

            #expect(!probe.isPresented)
            #expect(probe.writes == [false])
            #expect(!active.wrappedValue)
        }
    }

    @MainActor
    @Test("The inactive native presenter cannot dismiss the shared route")
    func inspectorRejectsInactivePresenterDismissal() {
        for regular in [false, true] {
            let owner = ReadrInspectorPresentationOwnership()
            let probe = InspectorPresentationBindingProbe()
            let presentation = owner.update(isRegular: regular, isPresented: true)
            let inactive = owner.binding(forRegular: !regular, presentation: presentation,
                                         isPresented: probe.binding)
            #expect(!inactive.wrappedValue)
            inactive.wrappedValue = false

            #expect(probe.isPresented)
            #expect(probe.writes.isEmpty)
        }
    }
}

/// Records observable writes through the production routing helper. This probe
/// owns no presenter or generation logic and cannot make a stale callback pass.
@MainActor
private final class InspectorPresentationBindingProbe {
    var isPresented = true
    var writes: [Bool] = []

    var binding: Binding<Bool> {
        Binding {
            self.isPresented
        } set: { shown in
            self.writes.append(shown)
            self.isPresented = shown
        }
    }
}
