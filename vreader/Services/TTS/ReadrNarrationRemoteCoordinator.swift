#if canImport(UIKit)
import Foundation

enum ReadrNarrationRemoteCommand: CaseIterable, Hashable, Sendable {
    case play, pause, toggle, stop, nextSentence, previousSentence, rate
}

struct ReadrNowPlayingMetadata: Equatable {
    let title: String
    let chapter: String?
    let playbackRate: Double
    let defaultPlaybackRate: Double
}

@MainActor
protocol ReadrNarrationRemoteAdapting: AnyObject {
    func install(_ command: ReadrNarrationRemoteCommand,
                 handler: @escaping @MainActor @Sendable (Float?) -> Bool) -> UUID
    func remove(_ token: UUID)
    func setEnabled(_ command: ReadrNarrationRemoteCommand, _ value: Bool)
    func publish(_ metadata: ReadrNowPlayingMetadata?)
}

/// Owns only this narration's handlers. A stale reader cannot remove another
/// reader's remote commands or clear its Now Playing metadata.
@MainActor
final class ReadrNarrationRemoteCoordinator {
    static let shared = ReadrNarrationRemoteCoordinator(adapter: ReadrMediaPlayerAdapter())
    private let adapter: any ReadrNarrationRemoteAdapting
    private weak var service: TTSService?
    private var owner: UUID?
    private var targets: [UUID] = []
    private var lastMetadata: ReadrNowPlayingMetadata?

    init(adapter: any ReadrNarrationRemoteAdapting) { self.adapter = adapter }

    func owns(_ token: UUID) -> Bool { owner == token }

    func claim(service: TTSService, owner token: UUID) {
        guard owner != token else { return }
        if self.service?.state == .speaking { self.service?.pause() }
        if let owner { release(owner: owner) }
        owner = token
        self.service = service
        targets = ReadrNarrationRemoteCommand.allCases.map { command in
            adapter.install(command) { [weak self] value in
                self?.perform(command, value: value, owner: token) ?? false
            }
        }
    }

    func publish(service: TTSService, owner token: UUID) {
        guard owner == token else { return }
        guard service.state != .idle else { release(owner: token); return }
        let speed = service.supportsRateControl ? ReadrSpeechRate.multiplier(for: service.rate) : 1
        let title = service.sourceContext.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let metadata = ReadrNowPlayingMetadata(title: title.isEmpty ? String(localized: "Read aloud") : title,
            chapter: service.currentChapterTitle, playbackRate: service.state == .speaking ? speed : 0,
            defaultPlaybackRate: speed)
        if lastMetadata != metadata { adapter.publish(metadata); lastMetadata = metadata }
        adapter.setEnabled(.play, service.state == .paused)
        adapter.setEnabled(.pause, service.state == .speaking)
        adapter.setEnabled(.toggle, true)
        adapter.setEnabled(.stop, true)
        adapter.setEnabled(.nextSentence, service.canSkipForward)
        adapter.setEnabled(.previousSentence, service.canSkipBackward)
        adapter.setEnabled(.rate, service.supportsRateControl)
    }

    func release(owner token: UUID) {
        guard owner == token else { return }
        for target in targets { adapter.remove(target) }
        targets.removeAll()
        adapter.publish(nil)
        lastMetadata = nil
        service = nil
        owner = nil
    }

    private func perform(_ command: ReadrNarrationRemoteCommand, value: Float?, owner token: UUID) -> Bool {
        guard owner == token, let service, service.state != .idle else { return false }
        switch command {
        case .play:
            guard service.state == .paused else { return false }
            service.resume()
        case .pause:
            guard service.state == .speaking else { return false }
            service.pause()
        case .toggle:
            if service.state == .speaking { service.pause() } else { service.resume() }
        case .stop: service.stop()
        case .nextSentence:
            guard service.canSkipForward else { return false }
            service.skipSentence(forward: true)
        case .previousSentence:
            guard service.canSkipBackward else { return false }
            service.skipSentence(forward: false)
        case .rate:
            guard service.supportsRateControl, let value, value.isFinite, (0.5...2).contains(value) else { return false }
            service.rate = ReadrSpeechRate.rate(forMultiplier: Double(value))
        }
        return true
    }
}
#endif
