// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Features/Settings/TTSCloudVoiceSettingsView.swift.
// Host changes: the app's one HTTP engine, with an Azure or a custom service. A service here is
// whole or nothing (`HTTPTTSConfig.validate`), so Save writes every field, not the key alone;
// the voice is typed, since the engine has no list of a service's voices.
import SwiftUI

/// The online services the HTTP engine speaks to.
enum HTTPTTSServiceKind: String, CaseIterable, Identifiable {
    case azure, custom

    var id: String { rawValue }

    init(_ provider: TTSProviderType) {
        switch provider {
        case .azure: self = .azure
        case .custom: self = .custom
        }
    }

    var displayName: String {
        switch self {
        case .azure: "Azure"
        case .custom: homeText("Custom Service")
        }
    }
}

/// One online voice service with the reader's own key: where it is, which voice narrates, and a
/// test. Nothing secret that is saved is ever shown again: not the key, nor the values of a
/// custom service's headers, which can hold one.
struct TTSCloudVoiceSettingsView: View {
    let service: HTTPTTSServiceKind

    private let store = HTTPTTSConfigStore()
    @State private var endpoint = ""
    @State private var region = "eastus"
    @State private var voice = ""
    @State private var bodyTemplate = ""
    @State private var keyDraft = ""
    @State private var headersDraft = ""
    /// The names of the saved headers, for the hint.
    @State private var savedHeaderNames: [String] = []
    /// Read on appear: the Keychain is not something `body` should touch.
    @State private var hasKey = false
    @State private var isReady = false
    @State private var isActive = false
    @State private var replacesOther = false
    @State private var hasLoaded = false
    @State private var message: String?
    @State private var saved = false
    @State private var test: TTSService?
    @State private var testFailed = false

    var body: some View {
        Form {
            accountSection
            voiceSection
            testSection
        }
        .yueduSettingsSurface()
        .navigationTitle(service.displayName)
        .toolbarTitleDisplayMode(.inline)
        .onAppear {
            guard !hasLoaded else { return }
            hasLoaded = true
            load()
        }
        .onDisappear { stopTest() }
        .onChange(of: test?.state) { _, state in
            // The engine reports a failed request only by stopping before it has spoken.
            guard state == .idle, let test else { return }
            testFailed = !test.hasStartedSpeech
            self.test = nil
        }
        .alert(service.displayName, isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    // MARK: - Account

    private var accountSection: some View {
        Section {
            SecureField(hasKey ? homeText("Saved. Enter a new key to replace it") : homeText("API Key"), text: $keyDraft)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("httpTTSApiKey")
            LabeledContent(homeText("Address")) {
                field("https://", text: $endpoint)
                    .keyboardType(.URL)
                    .accessibilityIdentifier("httpTTSEndpoint")
            }
            switch service {
            case .azure:
                LabeledContent(homeText("Region")) {
                    field("eastus", text: $region)
                        .accessibilityIdentifier("httpTTSAzureRegion")
                }
            case .custom:
                TextField(headersPrompt, text: $headersDraft, axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("httpTTSCustomHeaders")
                TextField(homeText("Body Template"), text: $bodyTemplate, axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("httpTTSCustomBody")
            }
            Button(homeText("Save")) { save() }
                .accessibilityIdentifier("httpTTSSaveButton")
            if hasKey {
                Button(homeText("Remove Key"), role: .destructive) { removeKey() }
                    .accessibilityIdentifier("httpTTSRemoveKey")
            }
        } header: {
            Text(homeText("Account"))
                .foregroundStyle(DSColor.textSecondary)
        } footer: {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                if saved {
                    Label("Configuration saved successfully.", systemImage: "checkmark.circle.fill")
                }
                Text(homeText("The key is kept on this device only. Your account pays for the speech."))
                if service == .custom { Text("Use {{TEXT}} and {{VOICE}} as placeholders.") }
                if replacesOther { Text(homeText("Saving replaces the other online service.")) }
            }
            .yueduSettingsFooter()
        }
        .listRowBackground(DSColor.surface)
    }

    private var headersPrompt: String {
        guard !savedHeaderNames.isEmpty else { return homeText("Custom Headers (JSON)") }
        return homeText("Headers saved: \(savedHeaderNames.joined(separator: ", ")). Enter new ones to replace them")
    }

    private func field(_ prompt: String, text: Binding<String>) -> some View {
        TextField(prompt, text: text)
            .multilineTextAlignment(.trailing)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }

    // MARK: - Voices

    private var voiceSection: some View {
        Section {
            LabeledContent(homeText("Voice ID")) {
                field("en-US-JennyNeural", text: $voice)
                    .accessibilityIdentifier("httpTTSVoice")
            }
        } header: {
            Text(homeText("Reading Voice"))
                .foregroundStyle(DSColor.textSecondary)
        }
        .listRowBackground(DSColor.surface)
    }

    // MARK: - Test

    private var testSection: some View {
        Section {
            if isActive {
                Text(homeText("In Use"))
                    .foregroundStyle(DSColor.textSecondary)
            } else {
                Button(homeText("Use for Reading Aloud")) {
                    store.prefersSystemVoice = false
                    readState()
                }
                .disabled(!isReady)
                .accessibilityIdentifier("httpTTSUse")
            }
            Button(test == nil ? homeText("Test Playback") : homeText("Stop Preview")) {
                if test == nil { startTest() } else { stopTest() }
            }
            .disabled(!isReady)
            .accessibilityIdentifier("httpTTSTest")
        } footer: {
            if testFailed {
                Text(homeText("The service sent no speech. Check the address, key and voice."))
                    .font(DSFont.footnote)
                    .foregroundStyle(DSColor.destructive)
                    .accessibilityIdentifier("tts_preview_error")
            }
        }
        .listRowBackground(DSColor.surface)
    }

    /// The saved service, spoken by the engine that reads books.
    private func startTest() {
        guard let config = savedConfig(), config.validate() == .valid else { return }
        testFailed = false
        let speech = TTSService(synthesizerFactory: { HTTPSpeechSynthesizer(config: config) })
        test = speech
        speech.startSpeaking(text: homeText("Hello, this is a sample. Choose a book you like and start listening."))
    }

    private func stopTest() {
        let speech = test
        test = nil
        speech?.stop()
    }

    // MARK: - The saved service

    /// What is saved, when it is this service's.
    private func savedConfig() -> HTTPTTSConfig? {
        store.load().flatMap { HTTPTTSServiceKind($0.provider) == service ? $0 : nil }
    }

    private func load() {
        if let config = savedConfig() {
            endpoint = config.endpoint
            voice = config.voice
            switch config.provider {
            case .azure(let savedRegion): region = savedRegion
            case .custom(_, let template): bodyTemplate = template
            }
        } else if service == .azure {
            voice = "en-US-JennyNeural"
        }
        readState()
    }

    private func readState() {
        let config = savedConfig()
        hasKey = !(config?.apiKey ?? "").isEmpty
        isReady = config?.validate() == .valid
        isActive = isReady && !store.prefersSystemVoice
        replacesOther = config == nil && store.load() != nil
        if case .custom(let headers, _)? = config?.provider {
            savedHeaderNames = headers.keys.sorted()
        } else {
            savedHeaderNames = []
        }
    }

    private func save() {
        stopTest()
        saved = false
        let current = savedConfig()
        let key = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let provider: TTSProviderType
        switch service {
        case .azure:
            provider = .azure(region: region)
        case .custom:
            let draft = headersDraft.trimmingCharacters(in: .whitespacesAndNewlines)
            var headers: [String: String] = [:]
            if draft.isEmpty {
                if case .custom(let kept, _)? = current?.provider { headers = kept }
            } else {
                guard let parsed = try? JSONDecoder().decode([String: String].self, from: Data(draft.utf8)) else {
                    message = homeText("The headers are not valid JSON. Nothing was changed.")
                    return
                }
                headers = parsed
            }
            provider = .custom(headers: headers, bodyTemplate: bodyTemplate)
        }
        let config = HTTPTTSConfig(endpoint: endpoint, apiKey: key.isEmpty ? current?.apiKey ?? "" : key,
                                   voice: voice, provider: provider)
        if case .invalid(let error) = config.validate() {
            message = Self.message(for: error)
            return
        }
        do {
            try store.save(config)
        } catch {
            message = homeText("The key could not be saved. Nothing was changed.")
            return
        }
        keyDraft = ""
        headersDraft = ""
        saved = true
        readState()
    }

    private func removeKey() {
        stopTest()
        do {
            try store.removeKey()
        } catch {
            message = homeText("The key could not be removed.")
        }
        saved = false
        readState()
    }

    static func message(for error: ConfigValidationError) -> String {
        switch error {
        case .emptyEndpoint: String(localized: "API endpoint URL is required.")
        case .emptyAPIKey: String(localized: "API key is required.")
        case .emptyVoice: String(localized: "Voice ID is required.")
        case .invalidEndpointURL: String(localized: "API endpoint is not a valid URL.")
        }
    }
}
