import AI_Hanlin
import OSLog
import SwiftData
import SwiftUI

/// Why the conversation is, or is not, on screen.
enum NavonOpenStatus: Equatable {
    enum Failure: Equatable { case busy, sourceChanged, conversationMissing, unavailable }

    case opening, open
    /// Closed for the background; it opens again with the scene.
    case paused
    /// Hanlin refuses to create a conversation before a chat model is ready.
    case modelNeeded
    case failed(Failure)

    static func afterFailure(_ error: any Error) -> Self {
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

/// Hanlin has no chat model yet, so its own provider panel is shown where the chat will be,
/// as the original app opens it. The chat takes over once Hanlin accepts a model.
struct NavonModelNeededView: View {
    let onReady: () -> Void
    @State private var context: HanlinApplicationContext?

    var body: some View {
        panel
        .task {
            context = try? NavonOwner.shared.context()
            for await _ in NotificationCenter.default.notifications(named: ModelContext.didSave) {
                if (try? await NavonOwner.shared.defaultModel()) != nil { return onReady() }
            }
        }
    }

    @ViewBuilder private var panel: some View {
        if let context {
            HanlinApplicationPanelView(context: context, panel: .providers)
        } else {
            ProgressView()
        }
    }
}
