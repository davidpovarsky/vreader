import Foundation
import os

/// The one language model behind article translation, summaries and categories.
/// The host app installs it; this package holds no endpoint, key or model of its own.
public enum ArticleModel {
    public struct Host: Sendable {
        /// Cheap enough for a view body: the user's consent to AI.
        public let isAllowed: @Sendable () -> Bool
        /// Whether a request could run now: consent and a ready model.
        public let isReady: @Sendable () async -> Bool
        /// Returns the complete answer. The callback gets the whole text so far.
        public let answer: @Sendable (
            _ system: String, _ prompt: String, _ onPartial: @escaping @Sendable (String) -> Void
        ) async throws -> String

        public init(
            isAllowed: @escaping @Sendable () -> Bool,
            isReady: @escaping @Sendable () async -> Bool,
            answer: @escaping @Sendable (String, String, @escaping @Sendable (String) -> Void) async throws -> String
        ) {
            self.isAllowed = isAllowed
            self.isReady = isReady
            self.answer = answer
        }
    }

    public struct Unavailable: Error {}

    private static let host = OSAllocatedUnfairLock<Host?>(initialState: nil)

    public static func install(_ value: Host?) { host.withLock { $0 = value } }

    public static var isAllowed: Bool { host.withLock { $0 }?.isAllowed() ?? false }

    public static func isReady() async -> Bool {
        guard let host = Self.host.withLock({ $0 }), host.isAllowed() else { return false }
        return await host.isReady()
    }

    static func complete(system: String, prompt: String) async throws -> String {
        guard let host = Self.host.withLock({ $0 }), host.isAllowed() else { throw Unavailable() }
        return try await host.answer(system, prompt, { _ in })
    }

    /// Cumulative snapshots: each element replaces the one before it.
    static func stream(system: String, prompt: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached {
                do {
                    guard let host = Self.host.withLock({ $0 }), host.isAllowed() else { throw Unavailable() }
                    let answer = try await host.answer(system, prompt) { continuation.yield($0) }
                    continuation.yield(answer)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
