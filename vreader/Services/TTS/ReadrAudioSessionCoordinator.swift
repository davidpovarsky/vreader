import Foundation

enum ReadrAudioSessionResult: Equatable, Sendable {
    case ready, cancelled, failed(String)
}

@MainActor
protocol ReadrAudioSessionBackend: AnyObject {
    func transition(to active: Bool, completion: @escaping @MainActor @Sendable (String?) -> Void)
}

/// One process-wide audio session, one native transition in flight. Intent may
/// change while a transition runs; only the latest owner receives readiness.
@MainActor
final class ReadrAudioSessionCoordinator {
    #if canImport(UIKit)
    static let shared = ReadrAudioSessionCoordinator(backend: SystemNarrationAudioBackend())
    #endif

    private struct Transition {
        let id: UUID
        let active: Bool
        let onError: (@MainActor (String) -> Void)?
    }
    private let backend: any ReadrAudioSessionBackend
    private var desiredOwner: UUID?
    private var pendingReady: (@MainActor (ReadrAudioSessionResult) -> Void)?
    private var pendingReleaseError: (@MainActor (String) -> Void)?
    private var active: Bool? = false
    private var transition: Transition?

    init(backend: any ReadrAudioSessionBackend) { self.backend = backend }

    func activate(owner: UUID, completion: @escaping @MainActor (ReadrAudioSessionResult) -> Void) {
        let cancelled = pendingReady
        desiredOwner = owner
        pendingReady = completion
        pendingReleaseError = nil
        cancelled?(.cancelled)
        drain()
    }

    func deactivate(owner: UUID, onError: @escaping @MainActor (String) -> Void = { _ in }) {
        guard desiredOwner == owner else { return }
        let cancelled = pendingReady
        desiredOwner = nil
        pendingReady = nil
        pendingReleaseError = onError
        cancelled?(.cancelled)
        drain()
    }

    private func drain() {
        guard transition == nil else { return }
        let requestedActive = desiredOwner != nil
        if active == requestedActive {
            let ready = pendingReady
            pendingReady = nil
            pendingReleaseError = nil
            if requestedActive { ready?(.ready) }
            return
        }
        let operation = Transition(id: UUID(), active: requestedActive,
            onError: requestedActive ? nil : pendingReleaseError)
        pendingReleaseError = nil
        transition = operation
        backend.transition(to: requestedActive) { [weak self] error in
            self?.finished(operation.id, error: error)
        }
    }

    private func finished(_ id: UUID, error: String?) {
        // Defend against duplicated native callbacks without continuations that
        // can be resumed twice, or accidentally finishing a newer operation.
        guard let operation = transition, operation.id == id else { return }
        transition = nil
        if let error {
            active = nil // A failed OS call is not evidence of either state.
            if operation.active {
                let failed = pendingReady
                desiredOwner = nil
                pendingReady = nil
                pendingReleaseError = nil
                failed?(.failed(error))
                return // Only a new explicit play request retries activation.
            }
            operation.onError?(error)
            guard desiredOwner != nil else { return }
        } else {
            active = operation.active
        }
        drain()
    }
}

#if canImport(UIKit)
import AVFoundation

/// Configuration stays off-main. iOS 27 activation is asynchronous; earlier
/// systems use the same ordered worker for their blocking AVAudioSession API.
@MainActor
private final class SystemNarrationAudioBackend: ReadrAudioSessionBackend {
    private let queue = DispatchQueue(label: "com.itorah.vreader.narration-audio", qos: .userInitiated)

    func transition(to active: Bool, completion: @escaping @MainActor @Sendable (String?) -> Void) {
        queue.async {
            let finish: @Sendable (Bool, (any Error)?) -> Void = { succeeded, error in
                let message = error?.localizedDescription ??
                    (succeeded ? nil : String(localized: "The audio session could not be changed."))
                Task { @MainActor in completion(message) }
            }
            do {
                let session = AVAudioSession.sharedInstance()
                if active { try session.setCategory(.playback, options: [.duckOthers]) }
                if #available(iOS 27.0, *) {
                    if active { session.activate(options: [], completionHandler: finish) }
                    else { session.deactivate(options: .notifyOthersOnDeactivation, completionHandler: finish) }
                } else {
                    try session.setActive(active, options: active ? [] : .notifyOthersOnDeactivation)
                    finish(true, nil)
                }
            } catch {
                finish(false, error)
            }
        }
    }
}
#endif
