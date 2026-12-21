// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Features/Settings/SystemVoicePickerView.swift.
// Host changes: the app keeps one system voice for every book, where upstream keeps one for each
// language, so "System default" is one row over the languages. No personal voice section: the
// app never asks for that access.
import AVFoundation
import Combine
import SwiftUI

/// Speaks one sample line so the user can hear a voice before choosing it, apart from whatever
/// engine narrates.
@MainActor
final class SystemVoicePreviewPlayer: NSObject, ObservableObject {
    /// Voices whose preview ran to completion without speaking a single word: iOS lists voices
    /// that were never downloaded and has no property that says so.
    @Published private(set) var silentVoiceIdentifiers: Set<String> = []

    private let synthesizer = AVSpeechSynthesizer()
    /// Cleared before a previous preview is cancelled, so our own stop is never mistaken for a
    /// voice that failed to speak.
    private var previewingIdentifier: String?
    private var didSpeakAnything = false

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func play(voice: SystemVoiceOption, rate: Float) {
        previewingIdentifier = nil
        synthesizer.stopSpeaking(at: .immediate)
        // The voice's own language, not the app's: an English voice handed a Hebrew line simply
        // says nothing.
        let utterance = AVSpeechUtterance(string: voice.sampleText)
        utterance.voice = AVSpeechSynthesisVoice(identifier: voice.id)
        utterance.rate = rate
        previewingIdentifier = voice.id
        didSpeakAnything = false
        silentVoiceIdentifiers.remove(voice.id)
        synthesizer.speak(utterance)
    }

    func stop() {
        previewingIdentifier = nil
        synthesizer.stopSpeaking(at: .immediate)
    }
}

extension SystemVoicePreviewPlayer: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       willSpeakRangeOfSpeechString characterRange: NSRange,
                                       utterance: AVSpeechUtterance) {
        Task { @MainActor in self.didSpeakAnything = true }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            guard let identifier = self.previewingIdentifier else { return }
            self.previewingIdentifier = nil
            guard !self.didSpeakAnything else { return }
            self.silentVoiceIdentifiers.insert(identifier)
        }
    }
}

/// An installed voice, as a value: the system's list is read off the main thread.
struct SystemVoiceOption: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let language: String
    let quality: String
    let isNovelty: Bool

    var baseLanguage: String { Self.base(of: language) }

    var sampleText: String {
        Self.samples[baseLanguage] ?? "This is a sample sentence for previewing this voice."
    }

    private static func base(of language: String) -> String {
        language.split(separator: "-").first.map { $0.lowercased() } ?? language
    }

    /// Upstream's sample lines for the languages this app is used in most; English for the rest.
    private static let samples: [String: String] = [
        "ar": "هذه جملة تجريبية للاستماع إلى هذا الصوت.",
        "de": "Dies ist ein Beispielsatz, um diese Stimme anzuhören.",
        "es": "Esta es una frase de ejemplo para escuchar esta voz.",
        "fr": "Voici une phrase d'exemple pour écouter cette voix.",
        "he": "זהו משפט לדוגמה להאזנה לקול הזה.",
        "it": "Questa è una frase di esempio per ascoltare questa voce.",
        "ja": "これは音声を確認するためのサンプル文です。",
        "pt": "Esta é uma frase de exemplo para ouvir esta voz.",
        "ru": "Это пример предложения для прослушивания этого голоса.",
        "zh": "這是一段試聽文字，用來確認語音音色。",
    ]

    /// Every voice by language, the reader's own languages first.
    static func groups() async -> [SystemVoiceGroup] {
        await withCheckedContinuation { continuation in
            // The inventory may wait for system assets: outside the cooperative pool.
            DispatchQueue.global(qos: .userInitiated).async {
                let voices = AVSpeechSynthesisVoice.speechVoices().map { voice in
                    let quality = switch voice.quality {
                    case .enhanced: homeText("Enhanced")
                    case .premium: homeText("Premium")
                    default: homeText("Default")
                    }
                    return SystemVoiceOption(id: voice.identifier, name: voice.name, language: voice.language, quality: quality,
                                             isNovelty: voice.voiceTraits.contains(.isNoveltyVoice))
                }
                let preferred = Locale.preferredLanguages.map(base(of:))
                func rank(_ group: SystemVoiceGroup) -> Int {
                    preferred.firstIndex(of: base(of: group.id)) ?? preferred.count
                }
                let groups = Dictionary(grouping: voices, by: \.language).map { language, voices in
                    SystemVoiceGroup(id: language,
                                     displayName: Locale.current.localizedString(forIdentifier: language) ?? language,
                                     voices: voices.sorted { ($0.name, $0.id) < ($1.name, $1.id) })
                }
                continuation.resume(returning: groups.sorted {
                    (rank($0), $0.displayName, $0.id) < (rank($1), $1.displayName, $1.id)
                })
            }
        }
    }
}

struct SystemVoiceGroup: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String
    let voices: [SystemVoiceOption]
}

/// Picks which installed system voice reads.
struct SystemVoicePickerView: View {
    /// Holds and saves the choice, as the reader's own voice menu does.
    let speech: TTSService
    @StateObject private var preview = SystemVoicePreviewPlayer()
    @State private var groups: [SystemVoiceGroup]?

    var body: some View {
        Form {
            Section {
                systemDefaultRow
            }
            .listRowBackground(DSColor.surface)

            if let groups {
                if groups.isEmpty {
                    Section {
                        Text(homeText("No voices are available on this device."))
                            .font(DSFont.subheadline)
                            .foregroundStyle(DSColor.textSecondary)
                    } footer: {
                        voiceListFooter
                    }
                    .listRowBackground(DSColor.surface)
                }
                ForEach(groups) { group in
                    Section {
                        ForEach(group.voices) { voiceRow($0) }
                    } header: {
                        Text(group.displayName)
                            .foregroundStyle(DSColor.textSecondary)
                    } footer: {
                        if group.id == groups.last?.id { voiceListFooter }
                    }
                    .listRowBackground(DSColor.surface)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
        }
        .yueduSettingsSurface()
        .navigationTitle(homeText("System Voice"))
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(homeText("Reset")) { speech.selectVoice(identifier: nil) }
                    .disabled(speech.selectedVoiceIdentifier == nil)
            }
        }
        .task { await reload() }
        // Posted, from a background thread, as voices are installed or removed.
        .onReceive(NotificationCenter.default.publisher(for: AVSpeechSynthesizer.availableVoicesDidChangeNotification)
            .receive(on: DispatchQueue.main)) { _ in
            Task { await reload() }
        }
        .onDisappear { preview.stop() }
    }

    private func reload() async {
        speech.refreshNarrationVoices()
        groups = await SystemVoiceOption.groups()
    }

    private var voiceListFooter: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(homeText("For more voices, download enhanced or premium ones in Settings → Accessibility → Read & Speak → Voices. Siri voices are kept for Apple's own apps."))
            Text(homeText("iOS also lists voices that are not downloaded, which make no sound. Download the ones marked “Not Installed” in Settings."))
        }
        .yueduSettingsFooter()
    }

    // MARK: - Rows

    private var systemDefaultRow: some View {
        let isSelected = speech.selectedVoiceIdentifier == nil
        return Button {
            speech.selectVoice(identifier: nil)
        } label: {
            HStack {
                Text("System default")
                    .foregroundStyle(DSColor.textPrimary)
                Spacer()
                if isSelected { checkmark }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("tts_voice_default")
    }

    private var checkmark: some View {
        Image(systemName: "checkmark")
            .foregroundStyle(DSColor.accent)
            .accessibilityHidden(true)
    }

    private func choose(_ voice: SystemVoiceOption) {
        speech.selectVoice(identifier: voice.id)
        preview.play(voice: voice, rate: speech.rate)
    }

    private func voiceRow(_ voice: SystemVoiceOption) -> some View {
        let isSelected = speech.selectedVoiceIdentifier == voice.id
        let isSilent = preview.silentVoiceIdentifiers.contains(voice.id)
        let details = [voice.quality, voice.isNovelty ? homeText("Novelty Voice") : nil,
                       isSilent ? homeText("Not Installed") : nil].compactMap { $0 }
        return Button {
            choose(voice)
        } label: {
            HStack(spacing: DSSpacing.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(voice.name)
                        .foregroundStyle(DSColor.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: DSSpacing.xs) {
                        Text(voice.quality)
                        if voice.isNovelty { Text(homeText("Novelty Voice")) }
                        if isSilent {
                            Text(homeText("Not Installed")).foregroundStyle(Color.orange)
                        }
                    }
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
                }
                Spacer(minLength: 0)
                if isSelected { checkmark }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // One focus stop per voice: the name, its quality as its value, the preview as an action.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice.name)
        .accessibilityValue(details.joined(separator: ", "))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(homeText("Double-tap to choose and preview"))
        .accessibilityAction { choose(voice) }
        .accessibilityActions {
            Button(homeText("Play Sample")) { preview.play(voice: voice, rate: speech.rate) }
        }
    }
}
