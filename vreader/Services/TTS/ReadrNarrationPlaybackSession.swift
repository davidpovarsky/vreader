#if canImport(UIKit)
import AVFoundation
import Foundation

/// Audio lifetime and interruption policy, separate from provider synthesis.
@MainActor
final class ReadrNarrationPlaybackSession {
    weak var service: TTSService?
    private let owner = UUID()
    private let remote: ReadrNarrationRemoteCoordinator?
    private let notificationCenter: NotificationCenter
    private var events: ReadrNarrationAudioEvents?
    private var interrupted: (generation: Int, intent: UInt64)?

    init(remote: ReadrNarrationRemoteCoordinator?, notificationCenter: NotificationCenter) {
        self.remote = remote
        self.notificationCenter = notificationCenter
    }

    deinit {
        guard let remote else { return }
        let token = owner
        // A dropped playback session may never receive an explicit stop.
        Task { @MainActor in remote.release(owner: token) }
    }

    var canReleaseAudioSession: Bool { remote?.owns(owner) ?? true }

    @discardableResult
    func prepareForPlayback(reclaim: Bool) -> Bool {
        guard let service else { return false }
        if reclaim { remote?.claim(service: service, owner: owner) }
        else if let remote, !remote.owns(owner) { return false }
        interrupted = nil
        if events == nil {
            events = ReadrNarrationAudioEvents(center: notificationCenter) { [weak self] event in
                self?.handle(event)
            }
        }
        return true
    }

    func didChange() {
        guard let service else { return }
        service.narration.synchronizeSleepClock()
        remote?.publish(service: service, owner: owner)
        if service.state == .idle { events = nil; interrupted = nil }
    }

    private func handle(_ event: ReadrNarrationAudioEvents.Event) {
        guard let service else { return }
        switch event {
        case .interruptionBegan:
            guard service.state == .speaking else { interrupted = nil; return }
            service.pause()
            interrupted = (service.currentGeneration, service.playbackIntentRevision)
        case .interruptionEnded(let shouldResume):
            let saved = interrupted
            interrupted = nil
            guard shouldResume, let saved, service.state == .paused,
                  saved.generation == service.currentGeneration,
                  saved.intent == service.playbackIntentRevision,
                  canReleaseAudioSession else { return }
            service.resume()
        case .outputDisconnected:
            interrupted = nil
            service.pause()
        }
    }
}

/// NotificationCenter supports removal from deinit on any thread. The center
/// and observer-token array are immutable; all callbacks explicitly target main.
private final class ReadrNarrationAudioEvents: @unchecked Sendable {
    enum Event: Sendable {
        case interruptionBegan, interruptionEnded(shouldResume: Bool), outputDisconnected
    }
    private let center: NotificationCenter
    private let tokens: [NSObjectProtocol]

    @MainActor
    init(center: NotificationCenter, handler: @escaping @MainActor @Sendable (Event) -> Void) {
        self.center = center
        let interruption = center.addObserver(forName: AVAudioSession.interruptionNotification,
            object: nil, queue: .main) { notification in
            guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            switch type {
            case .began: MainActor.assumeIsolated { handler(.interruptionBegan) }
            case .ended:
                let flags = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                let resume = AVAudioSession.InterruptionOptions(rawValue: flags).contains(.shouldResume)
                MainActor.assumeIsolated { handler(.interruptionEnded(shouldResume: resume)) }
            @unknown default: break
            }
        }
        let route = center.addObserver(forName: AVAudioSession.routeChangeNotification,
            object: nil, queue: .main) { notification in
            guard let reason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
            MainActor.assumeIsolated { handler(.outputDisconnected) }
        }
        tokens = [interruption, route]
    }

    deinit { for token in tokens { center.removeObserver(token) } }
}
#endif
