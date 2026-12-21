import AI_Hanlin
import OSLog
import SwiftUI

/// The user's own decision about AI data sharing. Nothing else in the app grants it.
enum NavonConsent {
    /// Call only from the user's tap on the consent action, which also says "Enable AI".
    static func grant(flags: FeatureFlags = .shared, manager: AIConsentManager = AIConsentManager()) {
        flags.setOverride(true, for: .aiAssistant)
        manager.grantConsent()
    }

    /// A mounted conversation observes the preference and retires itself.
    static func revoke(manager: AIConsentManager = AIConsentManager()) {
        manager.revokeConsent()
    }
}

/// Why the conversation is, or is not, on screen.
enum NavonOpenStatus: Equatable {
    enum Failure: Equatable { case busy, sourceChanged, conversationMissing, unavailable }

    case opening, open
    /// Closed for the background; it opens again with the scene.
    case paused
    case consentNeeded
    /// Hanlin refuses to create a conversation before a chat model is ready.
    case modelNeeded
    case failed(Failure)

    static func afterFailure(_ error: any Error, authorized: Bool) -> Self {
        guard authorized else { return .consentNeeded }
        switch error {
        case HanlinApplicationError.noChatModelReady: return .modelNeeded
        case HanlinApplicationError.conversationNotFound: return .failed(.conversationMissing)
        case NavonBoundary.busy: return .failed(.busy)
        case NavonBoundary.staleSource: return .failed(.sourceChanged)
        default:
            Logger(subsystem: "com.vreader.app", category: "Navon")
                .error("Conversation failed to open: \(String(describing: error), privacy: .private)")
            return .failed(.unavailable)
        }
    }
}

extension NavonOpenStatus.Failure {
    var explanation: LocalizedStringKey {
        switch self {
        case .busy: "The previous chat is still closing. Try again in a moment."
        case .sourceChanged: "The book or library changed while the chat was open. Try again to continue."
        case .conversationMissing: "This chat no longer exists. Try again to start a new one."
        case .unavailable: "The assistant could not start. Try again, or restart the app if this keeps happening."
        }
    }
}

extension View {
    /// Inside a reader these views stand on the reader theme's paper, not the app's.
    @ViewBuilder func navonReaderScheme(_ theme: ReaderThemeV2?) -> some View {
        if let theme { readrReaderScheme(theme) } else { self }
    }
}

/// The app's existing consent statement, scrollable for short sheets and large type.
struct NavonConsentPrompt: View {
    let onConsent: () -> Void

    var body: some View {
        ScrollView {
            AIConsentView {
                NavonConsent.grant()
                onConsent()
            }
            .frame(maxWidth: .infinity)
        }
        .background(ReadrDesign.canvas)
    }
}

struct NavonFailureView: View {
    let failure: NavonOpenStatus.Failure
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Could not open the chat", systemImage: "exclamationmark.bubble")
        } description: {
            Text(failure.explanation)
        } actions: {
            Button("Try Again", action: retry)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("navonRetryButton")
        }
    }
}

/// Leads to Hanlin's own settings, where models and providers are set up.
struct NavonModelNeededView: View {
    var readerTheme: ReaderThemeV2? = nil
    let onReturn: () -> Void
    @State private var showsSettings = false

    var body: some View {
        ContentUnavailableView {
            Label("Choose a model to start", systemImage: "sparkles")
        } description: {
            Text("The assistant has no chat model yet. Set up a model provider in the assistant settings, then come back here.")
        } actions: {
            Button("Open AI Assistant Settings") { showsSettings = true }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("navonModelSetupButton")
        }
        // Before the sheet: Hanlin's settings follow the app appearance.
        .navonReaderScheme(readerTheme)
        .sheet(isPresented: $showsSettings, onDismiss: onReturn) {
            NavigationStack { NavonSettingsDestination() }
        }
    }
}

/// Settings: read the statement again, agree to it, or take the agreement back.
struct NavonConsentSettingsView: View {
    @State private var consentDate = AIConsentManager().consentDate
    @State private var agreed = NavonOwner.authorized

    var body: some View {
        Group {
            if agreed {
                Form {
                    Section {
                        Text("To use AI features, text from your current reading position will be sent to an external AI provider. No data is sent without your explicit consent.")
                        if let consentDate {
                            Text("You agreed to this on \(consentDate.formatted(date: .long, time: .omitted)).")
                                .foregroundStyle(DSColor.textSecondary)
                        }
                    }
                    .listRowBackground(DSColor.surface)
                    Section {
                        Button("Revoke Consent", role: .destructive) {
                            NavonConsent.revoke()
                            refresh()
                        }
                        .accessibilityIdentifier("aiConsentRevokeButton")
                    } footer: {
                        Text("Revoking closes AI chat in this app until you agree again. It does not recall anything already sent.")
                            .yueduSettingsFooter()
                    }
                    .listRowBackground(DSColor.surface)
                }
                .yueduSettingsSurface()
            } else {
                NavonConsentPrompt(onConsent: refresh)
            }
        }
        .navigationTitle("AI Data Sharing")
        .toolbarTitleDisplayMode(.inline)
        .onAppear(perform: refresh)
    }

    private func refresh() {
        agreed = NavonOwner.authorized
        consentDate = AIConsentManager().consentDate
    }
}
