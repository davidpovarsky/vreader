// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Services/Stats/ReadingStats.swift: the store the
// statistics page reads. Here it only reads the app's own ReadingSession rows; it records and
// saves nothing. Those rows hold no count of characters, words or pages (nothing in the app
// writes one), so upstream's `totalCharacters` has no counterpart.
import Foundation
import OSLog
import SwiftData

/// One recorded session, as the statistics page reads it.
struct ReadingStatsSession: Identifiable, Equatable, Sendable {
    let id: UUID
    let bookKey: String
    let bookTitle: String
    let startDate: Date
    let duration: TimeInterval
}

@MainActor
final class ReadingStatsStore: ObservableObject {
    @Published private(set) var sessions: [ReadingStatsSession] = []
    @Published private(set) var loadFailed = false

    private let read: @Sendable () async throws -> [ReadingStatsSession]

    init(read: @escaping @Sendable () async throws -> [ReadingStatsSession]) {
        self.read = read
    }

    /// Over the library's own container, read off the main actor.
    convenience init(modelContainer: ModelContainer) {
        self.init { try await Self.fetch(modelContainer) }
    }

    nonisolated private static func fetch(_ container: ModelContainer) async throws -> [ReadingStatsSession] {
        let context = ModelContext(container)
        let titles = Dictionary(try context.fetch(FetchDescriptor<Book>()).map { ($0.fingerprintKey, $0.title) },
                                uniquingKeysWith: { first, _ in first })
        return try context.fetch(FetchDescriptor<ReadingSession>()).map {
            ReadingStatsSession(id: $0.sessionId, bookKey: $0.bookFingerprintKey,
                                bookTitle: titles[$0.bookFingerprintKey] ?? String(localized: "(deleted)"),
                                startDate: $0.startedAt, duration: TimeInterval(max(0, $0.durationSeconds)))
        }
    }

    func load() async {
        do {
            sessions = try await read()
            loadFailed = false
        } catch is CancellationError {
            return
        } catch {
            Logger(subsystem: "com.vreader.app", category: "ReadingStats")
                .error("sessions could not be read: \(String(describing: error), privacy: .public)")
            loadFailed = true
        }
    }

    func sessionsInRange(from: Date, to: Date) -> [ReadingStatsSession] {
        sessions.filter { $0.startDate >= from && $0.startDate <= to }
    }

    func totalDuration(in sessions: [ReadingStatsSession]) -> TimeInterval {
        sessions.reduce(0) { $0 + $1.duration }
    }

    /// By the book, not its title as upstream: two books can share a title. A book opened but not
    /// read for any time is no "most read" book.
    func topBooks(limit: Int, sessions: [ReadingStatsSession]) -> [(id: String, bookTitle: String, duration: TimeInterval)] {
        var books: [String: (id: String, bookTitle: String, duration: TimeInterval)] = [:]
        for session in sessions where session.duration > 0 {
            books[session.bookKey, default: (session.bookKey, session.bookTitle, 0)].duration += session.duration
        }
        return Array(books.values
            .sorted { ($1.duration, $0.bookTitle, $0.id) < ($0.duration, $1.bookTitle, $1.id) }
            .prefix(limit))
    }
}
