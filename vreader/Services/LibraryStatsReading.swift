// Purpose: The read-only persistence boundary the Settings profile
// header depends on (feature #67). Narrow by design — only the two
// reads the profile card needs: a library book count and a windowed
// reading-seconds sum.
//
// Key decisions:
// - A protocol (not the concrete `PersistenceActor`) so
//   `SettingsHeaderViewModel` tests can mock the boundary without a
//   SwiftData store — the project pattern (`BookPersisting`,
//   `LibraryPersisting`, etc.).
// - `Sendable` so a conforming actor can be passed across the
//   `@MainActor` view-model boundary. `PersistenceActor` is an `actor`
//   and therefore already `Sendable`; its conformance is declared in
//   `PersistenceActor+ReadingWindow.swift`.
// - The protocol leaks nothing — both members are domain reads
//   (`Int` in, `Int`/`DateInterval` out). No `ModelContext`, no
//   SwiftData type appears in either signature.
//
// @coordinates-with: PersistenceActor+ReadingWindow.swift,
//   SettingsHeaderViewModel.swift

import AppIntents
import Foundation

/// Read-only reads behind the Settings profile-header card.
protocol LibraryStatsReading: Sendable {

    /// The number of books in the library.
    func countLibraryBooks() async throws -> Int

    /// The sum of `durationSeconds` over every reading session whose
    /// `startedAt` falls within `interval` (`end` exclusive).
    func sumReadingSeconds(in interval: DateInterval) async throws -> Int
}


/// Read the same library as the profile header, without opening a second store.
struct CountLibraryBooksIntent: AppIntent {
    static let title: LocalizedStringResource = "Count Library Books"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor static var library: (any LibraryStatsReading)?

    enum Failure: LocalizedError {
        case libraryUnavailable

        var errorDescription: String? {
            String(localized: "The library is unavailable.")
        }
    }

    static func count(in library: (any LibraryStatsReading)?) async throws -> Int {
        guard let library else { throw Failure.libraryUnavailable }
        return try await library.countLibraryBooks()
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> {
        .result(value: try await Self.count(in: Self.library))
    }
}
