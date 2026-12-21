// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Features/Settings/TTSSettingsView.swift.
// Host changes: the app's two engines, the system voice and one online service, chosen here as
// upstream chooses its source. Left out, because the app has no such engine: pre-synthesis,
// Edge voices and imported voice sources, with their search field, import menu and bottom bar.
import SwiftUI

struct TTSSettingsView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss
    /// The system voice, whatever engine narrates: its choice of voice and its test.
    @State private var systemSpeech = TTSService(synthesizerFactory: { SystemSpeechSynthesizer() }, preferences: .standard)
    /// Read on appear, including on returning from a service's own page, never from `body`.
    @State private var savedConfig: HTTPTTSConfig?
    @State private var usesSystemVoice = true

    private let store = HTTPTTSConfigStore()

    var body: some View {
        NavigationStack { settingsPage }
            .onDisappear { systemSpeech.stop() }
    }

    private var settingsPage: some View {
        sourceList
            .yueduSettingsSurface()
            .navigationTitle(homeText("Read Aloud Settings"))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("ttsSettingsClose")
                }
            }
            .onAppear {
                reload()
                systemSpeech.refreshNarrationVoices()
            }
    }

    private func reload() {
        savedConfig = store.load()
        usesSystemVoice = store.loadValidConfig() == nil
    }

    // MARK: - Source list

    private var sourceList: some View {
        List {
            Section {
                systemVoiceSourceRow
                systemVoicePickerRow
                    .frame(minHeight: DSLayout.minimumTapTarget)
            } header: {
                Text(homeText("Built-in Voices"))
                    .accessibilityIdentifier("tts_builtin_section")
                    .foregroundStyle(DSColor.textSecondary)
            } footer: {
                if let error = systemSpeech.audioSessionError {
                    Text(error)
                        .font(DSFont.footnote)
                        .foregroundStyle(DSColor.destructive)
                        .accessibilityIdentifier("tts_preview_error")
                }
            }
            .listRowBackground(DSColor.surface)

            Section {
                ForEach(HTTPTTSServiceKind.allCases) { service in
                    NavigationLink {
                        TTSCloudVoiceSettingsView(service: service)
                    } label: {
                        LabeledContent(service.displayName) {
                            Text(cloudServiceStatus(service))
                                .foregroundStyle(DSColor.textSecondary)
                        }
                        .foregroundStyle(DSColor.textPrimary)
                    }
                    .accessibilityIdentifier("tts_cloud_\(service.rawValue)")
                }
            } header: {
                Text(homeText("Online Voices"))
                    .foregroundStyle(DSColor.textSecondary)
            } footer: {
                Text(homeText("Uses your own key. One online service is kept at a time."))
                    .yueduSettingsFooter()
            }
            .listRowBackground(DSColor.surface)
        }
        .listStyle(.insetGrouped)
    }

    /// In use when it narrates; otherwise whether it is set up.
    private func cloudServiceStatus(_ service: HTTPTTSServiceKind) -> String {
        guard let savedConfig, HTTPTTSServiceKind(savedConfig.provider) == service,
              savedConfig.validate() == .valid else { return homeText("Not Set Up") }
        return usesSystemVoice ? homeText("Set Up") : homeText("In Use")
    }

    private func builtInVoiceRow(
        title: String,
        isSelected: Bool,
        identifier: String,
        select: @escaping () -> Void,
        preview: @escaping () -> Void
    ) -> some View {
        let isPreviewing = systemSpeech.state != .idle
        return HStack(spacing: DSSpacing.sm) {
            Button(action: select) {
                Text(isSelected ? "\(title) · \(homeText("In Use"))" : title)
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textPrimary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: DSLayout.minimumTapTarget, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("\(identifier)_source")
            .accessibilityLabel(title)
            .accessibilityValue(isSelected ? homeText("In Use") : homeText("Not Selected"))
            .accessibilityHint(homeText("Double-tap to use"))

            Button {
                if isPreviewing { systemSpeech.stop() } else { preview() }
            } label: {
                Image(systemName: isPreviewing ? "stop.circle" : "play.circle")
                    .font(DSFont.title2)
                    .frame(width: DSLayout.minimumTapTarget, height: DSLayout.minimumTapTarget)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("\(identifier)_preview")
            .accessibilityLabel(isPreviewing ? homeText("Stop Preview") : homeText("Test Playback"))
        }
    }

    private var systemVoiceSourceRow: some View {
        builtInVoiceRow(
            title: homeText("System Offline Voice"),
            isSelected: usesSystemVoice,
            identifier: "tts_system",
            select: {
                systemSpeech.stop()
                store.prefersSystemVoice = true
                reload()
            },
            // Upstream's test also puts the source in use. Here a test changes nothing.
            preview: { systemSpeech.startSpeaking(text: homeText("Hello, this is a sample. Choose a book you like and start listening.")) }
        )
    }

    /// Keep voice configuration separate from source selection and preview controls.
    private var systemVoicePickerRow: some View {
        NavigationLink {
            SystemVoicePickerView(speech: systemSpeech)
        } label: {
            let summary = systemSpeech.voiceName
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(homeText("System Voice"))
                        .foregroundStyle(DSColor.textPrimary)
                    Text(summary)
                        .font(DSFont.subheadline)
                        .foregroundStyle(DSColor.textSecondary)
                }
            } else {
                HStack {
                    Text(homeText("System Voice"))
                        .foregroundStyle(DSColor.textPrimary)
                    Spacer()
                    Text(summary)
                        .font(DSFont.subheadline)
                        .foregroundStyle(DSColor.textSecondary)
                }
            }
        }
        .accessibilityIdentifier("tts_system_voice")
    }
}
