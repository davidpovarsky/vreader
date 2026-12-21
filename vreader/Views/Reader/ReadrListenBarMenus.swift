import SwiftUI

struct ReadrListenSpeedMenu: View {
    @Bindable var service: TTSService
    let theme: ReaderThemeV2
    @State private var showsFineSpeed = false
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }

    var body: some View {
        Menu {
            if service.supportsRateControl {
                Picker("Speed", selection: $service.rate) {
                    ForEach(ReadrSpeechRate.steps, id: \.self) { rate in
                        Text(ReadrSpeechRate.label(for: rate)).tag(rate)
                    }
                }
                .pickerStyle(.inline)
                Divider()
                Button("Fine-tune speed") { showsFineSpeed = true }
            } else {
                Text("Speed is controlled by your speech provider.")
            }
        } label: {
            Text(service.supportsRateControl ? ReadrSpeechRate.label(for: service.rate) : String(localized: "Provider"))
                .readrSans(13, weight: .semibold, relativeTo: .caption)
                .monospacedDigit()
                .foregroundStyle(palette.ink)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityIdentifier("ttsSpeedLabel")
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Speaking speed")
        .accessibilityValue(service.supportsRateControl ? ReadrSpeechRate.label(for: service.rate) : String(localized: "Provider controlled"))
        .accessibilityIdentifier("ttsSpeedMenuButton")
        .popover(isPresented: $showsFineSpeed) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Speaking speed").readrSans(14, weight: .semibold)
                    Spacer()
                    Text(ReadrSpeechRate.label(for: service.rate)).monospacedDigit()
                }
                Slider(value: $service.rate, in: 0...1, step: 0.05)
                    .frame(minHeight: 44)
                    .tint(palette.ink)
                    .accessibilityLabel("Speech speed")
                    .accessibilityIdentifier("ttsSpeedSlider")
            }
            .foregroundStyle(palette.ink)
            .padding(20)
            .frame(width: 300)
            .presentationCompactAdaptation(.popover)
            .presentationBackground(palette.elevated)
        }
    }
}

struct ReadrListenSleepMenu: View {
    @Bindable var service: TTSService
    let theme: ReaderThemeV2
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }

    var body: some View {
        Menu {
            Button("Off") { service.setSleepMode(.off) }
            Divider()
            ForEach(ReadrNarrationSleepMode.minuteOptions, id: \.self) { minutes in
                Button("\(minutes) min") { service.setSleepMode(.after(minutes: minutes)) }
            }
            if service.canSleepAtChapterEnd {
                Button("End of chapter") { service.setSleepMode(.endOfChapter) }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: service.sleepMode == .off ? "moon" : "moon.fill")
                    .font(.system(size: 12))
                Text(countdown ?? String(localized: "Sleep"))
                    .readrSans(13, weight: .medium, relativeTo: .caption)
                    .monospacedDigit()
            }
            .foregroundStyle(service.sleepMode == .off ? palette.ink : palette.iris)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityIdentifier("ttsSleepTimerButton")
        .accessibilityLabel("Sleep timer")
        .accessibilityValue(accessibilityValue)
    }

    private var countdown: String? {
        guard let remaining = service.sleepRemaining else { return nil }
        let seconds = Int(max(0, remaining.rounded(.up)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private var accessibilityValue: String {
        switch service.sleepMode {
        case .off: return String(localized: "Off")
        case .endOfChapter: return String(localized: "End of chapter")
        case .after: return String(localized: "\(countdown ?? "") remaining")
        }
    }
}

/// The reference keeps voice choice in Appearance. The configured HTTP voice
/// remains authoritative; installed system voices only affect system speech.
struct ReadrNarrationVoicePicker: View {
    @Bindable var service: TTSService
    let theme: ReaderThemeV2
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }

    var body: some View {
        Menu {
            if service.supportsVoiceSelection {
                if service.hasLoadedNarrationVoices {
                    Picker("Voice", selection: Binding(get: { service.selectedVoiceIdentifier },
                        set: { service.selectVoice(identifier: $0) })) {
                        Text("System default").tag(nil as String?)
                        ForEach(service.availableNarrationVoices) { voice in
                            Text("\(voice.name) (\(voice.language))").tag(Optional(voice.id))
                        }
                    }
                    .pickerStyle(.inline)
                } else {
                    Text("Loading voices…")
                    if service.selectedVoiceIdentifier != nil {
                        Button("System default") { service.selectVoice(identifier: nil) }
                    }
                }
            } else {
                Text("Configured provider voice: \(service.voiceName)")
                Text("Change this voice in the speech provider settings.")
            }
        } label: {
            HStack(spacing: 8) {
                Text(service.voiceName)
                    .readrSans(13, relativeTo: .caption)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(palette.paper, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(palette.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Reading voice")
        .accessibilityValue(service.voiceName)
        .accessibilityIdentifier("readrNarrationVoicePicker")
        .onAppear { service.refreshNarrationVoices() }
    }
}
