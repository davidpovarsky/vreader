#if canImport(UIKit)
import Foundation
import MediaPlayer

/// Public system integration. No duration or elapsed seconds are inferred from
/// text offsets: provider speech timing is not a measured audio timeline.
@MainActor
final class ReadrMediaPlayerAdapter: ReadrNarrationRemoteAdapting {
    private struct Target {
        let kind: ReadrNarrationRemoteCommand
        let command: MPRemoteCommand
        let target: Any
    }
    private let center: MPRemoteCommandCenter
    private let nowPlaying: MPNowPlayingInfoCenter
    private let publicationID = "readr-narration:" + UUID().uuidString
    private var targets: [UUID: Target] = [:]
    private var previousEnabled: [ReadrNarrationRemoteCommand: Bool] = [:]
    private var previousRates: [NSNumber]?

    init() {
        center = MPRemoteCommandCenter.shared()
        nowPlaying = MPNowPlayingInfoCenter.default()
    }

    func install(_ kind: ReadrNarrationRemoteCommand,
                 handler: @escaping @MainActor @Sendable (Float?) -> Bool) -> UUID {
        let command = command(for: kind)
        if previousEnabled[kind] == nil {
            previousEnabled[kind] = command.isEnabled
            if kind == .rate {
                previousRates = center.changePlaybackRateCommand.supportedPlaybackRates
                center.changePlaybackRateCommand.supportedPlaybackRates = ReadrSpeechRate.steps.map {
                    NSNumber(value: ReadrSpeechRate.multiplier(for: $0))
                }
            }
        }
        let target = command.addTarget { event in
            let rate = (event as? MPChangePlaybackRateCommandEvent)?.playbackRate
            let accepted = Self.onMain { handler(rate) }
            return accepted ? .success : .commandFailed
        }
        let token = UUID()
        targets[token] = Target(kind: kind, command: command, target: target)
        return token
    }

    func remove(_ token: UUID) {
        guard let entry = targets.removeValue(forKey: token) else { return }
        entry.command.removeTarget(entry.target)
        if !targets.values.contains(where: { $0.kind == entry.kind }) {
            if let previous = previousEnabled.removeValue(forKey: entry.kind) { entry.command.isEnabled = previous }
            if entry.kind == .rate, let previousRates {
                center.changePlaybackRateCommand.supportedPlaybackRates = previousRates
                self.previousRates = nil
            }
        }
    }

    func setEnabled(_ kind: ReadrNarrationRemoteCommand, _ value: Bool) {
        guard previousEnabled[kind] != nil else { return }
        command(for: kind).isEnabled = value
    }

    func publish(_ metadata: ReadrNowPlayingMetadata?) {
        guard let metadata else {
            if nowPlaying.nowPlayingInfo?[MPNowPlayingInfoPropertyExternalContentIdentifier] as? String == publicationID {
                nowPlaying.nowPlayingInfo = nil
            }
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: metadata.title,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyPlaybackRate: metadata.playbackRate,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: metadata.defaultPlaybackRate,
            MPNowPlayingInfoPropertyExternalContentIdentifier: publicationID
        ]
        if let chapter = metadata.chapter { info[MPMediaItemPropertyAlbumTitle] = chapter }
        nowPlaying.nowPlayingInfo = info
    }

    private func command(for kind: ReadrNarrationRemoteCommand) -> MPRemoteCommand {
        switch kind {
        case .play: center.playCommand
        case .pause: center.pauseCommand
        case .toggle: center.togglePlayPauseCommand
        case .stop: center.stopCommand
        case .nextSentence: center.nextTrackCommand
        case .previousSentence: center.previousTrackCommand
        case .rate: center.changePlaybackRateCommand
        }
    }

    /// MediaPlayer may call off-main. Return the actual bounded transport result
    /// synchronously; network synthesis remains asynchronous in its provider.
    private nonisolated static func onMain(_ action: @escaping @MainActor @Sendable () -> Bool) -> Bool {
        if Thread.isMainThread { return MainActor.assumeIsolated { action() } }
        return DispatchQueue.main.sync { MainActor.assumeIsolated { action() } }
    }
}
#endif
