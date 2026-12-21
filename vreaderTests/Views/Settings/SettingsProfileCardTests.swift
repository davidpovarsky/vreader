// Purpose: Composition tests for SettingsProfileCard — the design's
// library-identity profile-header card (`ProfileCardLibrary` in
// `vreader-profile-stats.jsx`). Feature #67 WI-3.
//
// COMPOSITION assertions, not pixel snapshots: the card builds for
// every theme, its Stats button invokes the `onOpenStats` closure, and
// the header / subline copy is pinned.

import Testing
import SwiftUI
import UIKit
import Foundation
@testable import vreader

@Suite("SettingsProfileCard composition — feature #67 WI-3")
@MainActor
struct SettingsProfileCardTests {

    @Test func localizedBookAndReadingTimeForms() {
        let he = Locale(identifier: "he_IL")
        #expect(SettingsProfileCard.summary(books: 1, seconds: 1, locale: he) == "ספר אחד · פחות משעת קריאה החודש")
        #expect(SettingsProfileCard.summary(books: 2, seconds: 7200, locale: he) == "שני ספרים · שעתיים קריאה החודש")
        #expect(SettingsProfileCard.summary(books: 0, seconds: -1, locale: he) == "0 ספרים · 0 שעות קריאה החודש")
        #expect(SettingsProfileCard.summary(books: 13, seconds: 3600, locale: he) == "13 ספרים · שעת קריאה אחת החודש")
        #expect(SettingsProfileCard.summary(books: 1, seconds: 3599, locale: Locale(identifier: "en")) == "1 book · <1h read this month")
    }

    private func makeCard(
        bookCount: Int = 152,
        monthReadingSeconds: Int = 149_400,
        theme: ReaderThemeV2 = .paper,
        onOpenStats: @escaping () -> Void = {}
    ) -> SettingsProfileCard {
        SettingsProfileCard(
            theme: theme,
            bookCount: bookCount,
            monthReadingSeconds: monthReadingSeconds,
            onOpenStats: onOpenStats
        )
    }

    // MARK: - Builds

    @Test func buildsForEveryReaderTheme() {
        for theme in ReaderThemeV2.allCases {
            let card = makeCard(theme: theme)
            _ = card.body
        }
    }

    // MARK: - Stats action seam

    @Test func statsActionInvokesTheOnOpenStatsClosure() {
        var fired = false
        let card = makeCard(onOpenStats: { fired = true })
        // statsActionForTesting is a closure-only seam — it confirms the
        // card invokes its onOpenStats closure. The card itself posts no
        // notification; the notification hand-off is WI-4's wiring.
        card.statsActionForTesting()
        #expect(fired)
    }

    @Test func statsActionFiresEachTimeInvoked() {
        var count = 0
        let card = makeCard(onOpenStats: { count += 1 })
        card.statsActionForTesting()
        card.statsActionForTesting()
        #expect(count == 2)
    }

    // MARK: - Header copy (library-identity model)

    @Test func headerIsAlwaysYourLibrary() {
        // Library-identity model (#862 Option A) — never a user name.
        for count in [0, 1, 152] {
            let card = makeCard(bookCount: count)
            #expect(card.headerTextForTesting == "Your library")
        }
    }

    // MARK: - Subline copy

    @Test func sublineForEmptyLibraryIsZeroBooksZeroHours() {
        let card = makeCard(bookCount: 0, monthReadingSeconds: 0)
        #expect(card.sublineTextForTesting == "0 books · 0h read this month")
    }

    @Test func sublineForOneBookUsesSingularBook() {
        // Singular "book", not "books".
        let card = makeCard(bookCount: 1, monthReadingSeconds: 0)
        #expect(card.sublineTextForTesting == "1 book · 0h read this month")
    }

    @Test func sublineForPopulatedLibraryMatchesDesignValue() {
        // The design's "152 books · 41h read this month" (149 400 s = 41h30m).
        let card = makeCard(bookCount: 152, monthReadingSeconds: 149_400)
        #expect(card.sublineTextForTesting == "152 books · 41h read this month")
    }

    @Test func sublineSubHourReadingShowsLessThanOneHour() {
        // 30 minutes of reading → "<1h" (never "0h" while reading happened).
        let card = makeCard(bookCount: 3, monthReadingSeconds: 1_800)
        #expect(card.sublineTextForTesting == "3 books · <1h read this month")
    }

    @Test func sublineTwoBooksUsesPluralBooks() {
        let card = makeCard(bookCount: 2, monthReadingSeconds: 7_200)
        #expect(card.sublineTextForTesting == "2 books · 2h read this month")
    }
}
