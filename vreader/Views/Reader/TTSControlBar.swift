// Readr ListenBar presentation over VReader's existing System/HTTP speech
// service. The parent places this in a safe-area inset so it covers no words.
import SwiftUI

struct TTSControlBar: View {
    @Bindable var ttsService: TTSService
    let settingsStore: ReaderSettingsStore?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var theme: ReaderThemeV2 { settingsStore?.theme ?? .default }
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }

    var body: some View {
        card
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            .background(palette.canvas)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Narration controls")
            .accessibilityIdentifier("ttsControlBar")
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                if let title = ttsService.currentChapterTitle ?? ttsService.sourceContext.title,
                   !title.isEmpty {
                    Text(title.uppercased())
                        .readrSans(10, weight: .semibold, relativeTo: .caption2)
                        .kerning(1.5)
                        .foregroundStyle(palette.faint)
                        .lineLimit(1)
                        .accessibilityHidden(true)
                }
                if let notice = ttsService.sourceContext.positionNotice {
                    Text(notice)
                        .readrSans(11, relativeTo: .caption)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("ttsPositionNotice")
                }
                if ttsService.isPreparingSpeech {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small).tint(palette.muted)
                        Text("Preparing speech…").readrSans(13, relativeTo: .caption)
                    }
                    .foregroundStyle(palette.muted)
                    .accessibilityIdentifier("ttsPreparingSpeech")
                } else {
                    Text(ttsService.currentSentence)
                        .readrSerif(14, relativeTo: .subheadline)
                        .italic()
                        .foregroundStyle(palette.ink)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel("Now reading: \(ttsService.currentSentence)")
                        .accessibilityIdentifier("ttsCurrentSentence")
                }
            }
            .padding(.trailing, 36)
            progressTrack.padding(.top, 10).padding(.bottom, 2)
            if dynamicTypeSize.isAccessibilitySize {
                stackedControls
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) {
                        speedMenu
                        Spacer(minLength: 0)
                        transport
                        Spacer(minLength: 0)
                        sleepMenu
                    }
                    stackedControls
                }
            }
        }
        .padding(.top, 12)
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .background(palette.elevated, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.line, lineWidth: 1))
        .overlay(alignment: .topTrailing) { closeButton }
        .shadow(color: .black.opacity(0.1), radius: 12, y: 4)
    }

    private var stackedControls: some View {
        VStack(spacing: 2) {
            transport.frame(maxWidth: .infinity)
            HStack { speedMenu; Spacer(); sleepMenu }
        }
    }
    private var speedMenu: some View { ReadrListenSpeedMenu(service: ttsService, theme: theme) }
    private var sleepMenu: some View { ReadrListenSleepMenu(service: ttsService, theme: theme) }

    private var transport: some View {
        HStack(spacing: 6) {
            sentenceButton(forward: false)
            Button {
                if ttsService.state == .speaking { ttsService.pause() }
                else if ttsService.state == .paused { ttsService.resume() }
            } label: {
                Image(systemName: ttsService.state == .speaking ? "pause.fill" : "play.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(palette.paper)
                    .frame(width: 44, height: 44)
                    .background(palette.ink, in: Circle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 6)
            .accessibilityLabel(ttsService.state == .speaking ? "Pause" : "Resume")
            .accessibilityIdentifier("ttsPlayPauseButton")
            sentenceButton(forward: true)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func sentenceButton(forward: Bool) -> some View {
        Button { ttsService.skipSentence(forward: forward) } label: {
            Image(systemName: forward ? "forward.fill" : "backward.fill")
                .font(.system(size: 14))
                .foregroundStyle(palette.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(forward ? !ttsService.canSkipForward : !ttsService.canSkipBackward)
        .accessibilityLabel(forward ? "Next sentence" : "Previous sentence")
        .accessibilityIdentifier(forward ? "ttsNextSentenceButton" : "ttsPreviousSentenceButton")
    }

    private var progressTrack: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.line)
                Capsule().fill(palette.iris).frame(width: geometry.size.width * ttsService.narrationProgress)
            }
        }
        .frame(height: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Text progress")
        .accessibilityValue("\(Int(ttsService.narrationProgress * 100)) percent")
        .accessibilityIdentifier("ttsNarrationProgress")
    }

    private var closeButton: some View {
        Button { ttsService.stop() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.muted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(2)
        .accessibilityLabel("Stop reading")
        .accessibilityIdentifier("ttsStopButton")
    }

    static func speedLabel(for rate: Float) -> String { ReadrSpeechRate.label(for: rate) }
}
