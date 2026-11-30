#if canImport(UIKit)
import Foundation

/// Keeps a narration tied to the exact live source that supplied its text.
/// A registry event is a prompt to re-check current ownership, not proof that
/// the event's historical attach/detach kind still describes the live reader.
@MainActor
final class ReadrNarrationSourceLease {
    private struct Binding {
        let session: AIDocumentSessionID
        let provider: ObjectIdentifier
        let onInvalidated: @MainActor () -> Void
    }

    private let resolver: any AIDocumentProviderResolving
    private var binding: Binding?
    private var events: ReadrNarrationRegistryEvents?

    init(resolver: (any AIDocumentProviderResolving)? = nil,
         notificationCenter: NotificationCenter = .default) {
        self.resolver = resolver ?? AIDocumentProviderRegistry.shared
        events = ReadrNarrationRegistryEvents(center: notificationCenter) { [weak self] change in
            self?.revalidate(change)
        }
    }

    @discardableResult
    func bind(session: AIDocumentSessionID, provider: any AIDocumentProvider,
              onInvalidated: @escaping @MainActor () -> Void) -> Bool {
        release()
        let identity = ObjectIdentifier(provider)
        guard provider.bookFingerprint.canonicalKey == session.fingerprintKey,
              resolver.resolve(session: session).map({ ObjectIdentifier($0) == identity }) == true else {
            return false
        }
        binding = Binding(session: session, provider: identity, onInvalidated: onInvalidated)
        return true
    }

    func release() { binding = nil }

    private func revalidate(_ change: AIDocumentRegistryChange) {
        guard let current = binding, change.session == current.session else { return }
        guard resolver.resolve(session: current.session)
            .map({ ObjectIdentifier($0) == current.provider }) != true else { return }
        binding = nil
        current.onInvalidated()
    }
}

/// Immutable observer ownership permits safe NotificationCenter removal in
/// deinit; the registry and all callbacks are explicitly on the main actor.
private final class ReadrNarrationRegistryEvents: @unchecked Sendable {
    private let center: NotificationCenter
    private let token: NSObjectProtocol

    @MainActor
    init(center: NotificationCenter,
         handler: @escaping @MainActor @Sendable (AIDocumentRegistryChange) -> Void) {
        self.center = center
        token = center.addObserver(forName: .aiDocumentRegistryDidChange, object: nil, queue: .main) { note in
            guard let change = note.object as? AIDocumentRegistryChange else { return }
            MainActor.assumeIsolated { handler(change) }
        }
    }

    deinit { center.removeObserver(token) }
}
#endif
