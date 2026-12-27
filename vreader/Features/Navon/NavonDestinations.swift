import AI_Hanlin
import HanlinHostContracts
import Foundation
import SwiftUI

enum NavonBoundary: Error {
    case invalidNamespace, unavailable, staleSource, busy
}

/// Offline Asufa has one installation and library. Identity is independent
/// of titles, paths, provider profiles and the user's documents.
struct NavonNamespace: Codable, Equatable {
    static let key = "asufa.navon.localNamespace.v1"
    let account: UUID
    let library: UUID

    func validateBridgeSource(bundleID: String?, appID: String, accountID: String,
                              libraryID: String, scene: UUID, mounted: UUID) throws {
        guard let bundleID, bundleID.utf8.elementsEqual("com.itorah.vreader".utf8),
              appID.utf8.elementsEqual(bundleID.utf8), account != library,
              accountID.utf8.elementsEqual(account.uuidString.utf8),
              libraryID.utf8.elementsEqual(library.uuidString.utf8), scene == mounted else {
            throw NavonBoundary.invalidNamespace
        }
    }

    @MainActor static func resolve(_ defaults: UserDefaults) throws -> Self {
        if defaults.object(forKey: key) != nil {
            guard let data = defaults.data(forKey: key),
                  let value = try? JSONDecoder().decode(Self.self, from: data),
                  value.account != value.library else { throw NavonBoundary.invalidNamespace }
            return value
        }
        let value = Self(account: UUID(), library: UUID())
        defaults.set(try JSONEncoder().encode(value), forKey: key)
        return value
    }
}

/// A selection is a local request, never evidence of authority to send.
struct NavonSelection {
    enum Intent {
        case ask, translate
        /// A draft the reader made here from their own notes, not a passage of the book.
        case compose
    }
    let intent: Intent
    let requestID: UUID
    let session: AIDocumentSessionID
    let locator: Locator?
    let selection: TextSelectionInfo
    let source: ObjectIdentifier?

    static func valid(_ selection: TextSelectionInfo) -> Bool {
        guard !selection.selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        // A PDF or Readium selection is anchored by its token and has no text offsets at all.
        if selection.startUTF16 == NSNotFound, selection.endUTF16 == NSNotFound { return true }
        return selection.startUTF16 >= 0 && selection.startUTF16 != NSNotFound &&
            selection.endUTF16 >= selection.startUTF16 && selection.endUTF16 != NSNotFound &&
            selection.endUTF16 - selection.startUTF16 == selection.selectedText.utf16.count
    }

    @MainActor func matches(_ reader: ReaderAICoordinator) -> Bool {
        guard Self.valid(selection), session == reader.documentSessionID else { return false }
        if intent == .compose { return true }
        guard let locator, locator == reader.currentLocator,
              locator.bookFingerprint.canonicalKey == session.fingerprintKey,
              let provider = reader.documentProviderResolver.resolve(session: session),
              provider.bookFingerprint == locator.bookFingerprint,
              ObjectIdentifier(provider) == source else { return false }
        return true
    }

    /// Goes into the empty composer for the reader to edit and send. Nothing is sent here.
    var draft: String {
        guard intent == .translate else { return selection.selectedText }
        let code = Locale.current.language.languageCode?.identifier ?? "en"
        let language = Locale.current.localizedString(forLanguageCode: code) ?? code
        return String(localized: "Translate this passage into \(language):") + "\n\n" + selection.selectedText
    }

    @MainActor init?(_ intent: Intent, info: TextSelectionInfo, id: UUID?,
                     reader: ReaderAICoordinator) {
        guard Self.valid(info) else { return nil }
        self.intent = intent
        requestID = id ?? UUID()
        session = reader.documentSessionID
        locator = reader.currentLocator
        selection = info
        source = reader.documentProviderResolver.resolve(session: reader.documentSessionID)
            .map { ObjectIdentifier($0) }
    }
}

@MainActor
final class NavonOwner {
    static let shared = NavonOwner()
    private var application: HanlinApplicationContext?
    private var namespace: NavonNamespace?
    private var active: [UUID: HanlinConversationLifetime] = [:]
    private var sources: [UUID: (reader: ReaderAICoordinator?, library: PersistenceActor?, allowsRead: @MainActor () -> Bool)] = [:]
    private var retiring: Set<UUID> = []

    nonisolated static var authorized: Bool {
        FeatureFlags.shared.aiAssistant
    }

    func context() throws -> HanlinApplicationContext {
        let local = try NavonNamespace.resolve(.standard)
        if let application {
            guard namespace == local else { throw NavonBoundary.invalidNamespace }
            return application
        }
        guard let appID = Bundle.main.bundleIdentifier, !appID.isEmpty else {
            throw NavonBoundary.invalidNamespace
        }
        let context = try NavonContextFactory.make(
            appID: appID, accountID: local.account.uuidString, libraryID: local.library.uuidString
        )
        namespace = local
        application = context
        return context
    }

    /// The model Hanlin itself would give a new chat, by its own readiness and order rules.
    /// Throws `HanlinApplicationError.noChatModelReady` when there is none.
    func defaultModel() async throws -> HanlinApplicationModel {
        let context = try context()
        let probe = try context.createTemporaryConversation()
        let model = Result { try context.selectedModel(forTemporaryConversation: probe) }
        try await context.closeTemporaryConversation(probe)
        guard let model = try model.get() else { throw HanlinApplicationError.noChatModelReady }
        return model
    }

    /// Only the Account composition can supply an authenticated SDK installation.
    /// This projection keeps the existing client role inert. The offline library,
    /// local AI consent, and displayed conversation are not a device enrollment.
    func bridgeConfiguration(for lifetime: HanlinConversationLifetime,
                             enrolled: HanlinApplicationBridgeConfiguration,
                             validateAccount: @escaping @MainActor @Sendable () throws -> Void) throws
    -> HanlinApplicationBridgeConfiguration {
        let scene = lifetime.executionSceneID
        try requireBridgeSource(lifetime, scene: scene, validateAccount: validateAccount)
        return HanlinApplicationBridgeConfiguration(generation: enrolled.generation,
            deviceDisplayName: enrolled.deviceDisplayName, scope: enrolled.scope,
            appearance: enrolled.appearance, makeInstallation: { [weak self, weak lifetime] receivingScene in
                guard let self, let lifetime, scene == receivingScene else { throw NavonBoundary.staleSource }
                try self.requireBridgeSource(lifetime, scene: receivingScene, validateAccount: validateAccount)
                // The original scene claims, validates and drains late creations.
                return try await enrolled.makeInstallation(receivingScene)
            })
    }

    private func requireBridgeSource(_ lifetime: HanlinConversationLifetime, scene: UUID,
                                     validateAccount: @MainActor () throws -> Void) throws {
        try validateAccount()
        guard Self.authorized, let application, let namespace,
              application === lifetime.context, active[scene] === lifetime,
              sources[scene] != nil, !retiring.contains(scene),
              application.configuration.externalAIRole == .host else { throw NavonBoundary.unavailable }
        let config = application.configuration
        try namespace.validateBridgeSource(bundleID: Bundle.main.bundleIdentifier,
            appID: config.appIdentifier, accountID: config.accountIdentifier,
            libraryID: config.workspaceIdentifier, scene: scene, mounted: lifetime.executionSceneID)
        try lifetime.validateMountedSource()
        guard active[scene] === lifetime, !retiring.contains(scene) else { throw NavonBoundary.staleSource }
    }

    func install(session: HanlinHostSession, original: HanlinApplicationHostServices,
                 declarations: [HanlinHostTool]) async throws -> HanlinApplicationHostServices {
        let displayed = try original.originalDisplayedLifetime(for: session)
        let scene = session.context.sceneID
        let bound = displayed != nil && active[scene] === displayed &&
            displayed?.conversationID == session.conversationID && !retiring.contains(scene)
        let source = bound ? sources[scene] : nil
        // Sessions outside the mounted reader must still preserve the original
        // prepared catalog. They contribute no reader declarations.
        let tools = NavonReaderTools(
            session: session, declarations: declarations, lifetime: displayed,
            reader: source?.reader, library: source?.library,
            allowsRead: source?.allowsRead ?? { @MainActor @Sendable in false }
        )
        return try await original.installingToolContribution(tools, for: session)
    }

    /// `validate` asks if the surface is still on screen. Closing the chat makes that false before the
    /// last draft is saved, so the final write checks only the account and library it belongs to.
    static func sourceChecks(owns: @escaping @MainActor () throws -> Void,
                             validate: @escaping @MainActor () throws -> Void)
        -> (source: @MainActor () throws -> Void, finalWrite: @MainActor () throws -> Void) {
        ({ try owns(); try validate() }, owns)
    }

    func open(id: UUID?, scene: UUID, reader: ReaderAICoordinator?, library: PersistenceActor?,
              allowsRead: @escaping @MainActor () -> Bool, validate: @escaping @MainActor () throws -> Void) throws
        -> HanlinConversationLifetime {
        guard active[scene] == nil, !retiring.contains(scene) else { throw NavonBoundary.busy }
        let context = try context()
        let checks = Self.sourceChecks(owns: { [weak self] in
            guard let self, Self.authorized,
                  try self.context() === context else { throw NavonBoundary.unavailable }
        }, validate: validate)
        try checks.source()
        let metadata = reader.map { NavonReaderTools.association($0.readerToken) }
        let conversation = try id ?? context.createConversation(sourceAssociation: metadata)
        guard try context.conversationSourceAssociation(conversation) == metadata else {
            throw NavonBoundary.staleSource
        }
        let lifetime = try HanlinConversationLifetime(
            context: context, conversationID: conversation, executionSceneID: scene,
            validateFinalWriteAuthority: checks.finalWrite, validateSource: checks.source
        )
        active[scene] = lifetime
        sources[scene] = (reader, library, allowsRead)
        AsufotAgentConnection.shared.refresh()
        return lifetime
    }

    // Never guess which book a caller meant when several readers are open.
    var agentSource: (HanlinConversationLifetime, ReaderAICoordinator?, @MainActor () -> Bool)? {
        guard active.count == 1, let (id, lifetime) = active.first,
              let source = sources[id] else { return nil }
        return (lifetime, source.reader, source.allowsRead)
    }

    func retire(_ lifetime: HanlinConversationLifetime, scene: UUID) {
        guard active[scene] === lifetime else { return }
        sources[scene] = nil
        active[scene] = nil
        AsufotAgentConnection.shared.refresh()
        retiring.insert(scene)
        lifetime.invalidate()
        Task {
            // Quarantine an unresolved writer rather than starting a second one.
            do {
                try await lifetime.invalidateAndDrain()
                retiring.remove(scene)
            } catch {
                active[scene] = lifetime
            }
        }
    }
}

/// Hanlin's own settings. They bring their own `NavigationStack`: present this as the root of a sheet and
/// never inside another stack. Nested stacks merge, and the pages pushed from here would then read and
/// write the host's store instead of Hanlin's.
struct NavonSettingsDestination: View {
    @Environment(\.dismiss) private var dismiss
    @State private var context: HanlinApplicationContext?
    @State private var failed = false

    var body: some View {
        Group {
            if let context {
                HanlinSettingsView(context: context, onDone: { dismiss() })
            } else if failed {
                NavonFailureView(failure: .unavailable) { failed = false }
            } else {
                ProgressView().task { load() }
            }
        }
    }

    private func load() {
        do { context = try NavonOwner.shared.context() }
        catch { failed = true }
    }
}

/// Only the original conversation owns draft, model, tools and persistence.
struct NavonConversationDestination: View {
    @Binding var conversation: UUID?
    @Environment(\.persistenceActor) private var persistenceActor
    @Environment(\.scenePhase) private var scenePhase
    var reader: ReaderAICoordinator? = nil
    var selection: Binding<NavonSelection?> = .constant(nil)
    var allowsRead: @MainActor () -> Bool = { false }
    let validate: @MainActor () throws -> Void
    @SceneStorage("asufa.navon.scene") private var sceneID = ""
    @State private var lifetime: HanlinConversationLifetime?
    @State private var presentation: HanlinConversationPresentation?
    @State private var status = NavonOpenStatus.opening

    var body: some View {
        Group {
            if let lifetime, let presentation,
               let chat = try? HanlinConversationView(lifetime: lifetime, presentation: presentation) {
                chat
                    .onChange(of: presentation.isReady, initial: true) { _, ready in
                        if ready { consumeSelection(on: presentation, lifetime: lifetime) }
                    }
                    .onChange(of: selection.wrappedValue?.requestID) { _, _ in
                        if presentation.isReady { consumeSelection(on: presentation, lifetime: lifetime) }
                    }
            } else {
                switch status {
                case .opening: ProgressView().task { await open() }
                case .open: ProgressView().task { checkSource() }
                case .paused: ProgressView()
                case .modelNeeded: NavonModelNeededView { status = .opening }
                case .failed(let failure):
                    NavonFailureView(failure: failure) { status = .opening }
                }
            }
        }
        .onDisappear {
            // A view that returns opens the same conversation again.
            if lifetime != nil { status = .opening }
            retire()
        }
        .onChange(of: persistenceActor.map { ObjectIdentifier($0) }) { _, _ in
            retire()
            conversation = nil
            status = .failed(.sourceChanged)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, lifetime != nil {
                retire()
                status = .paused
            } else if phase == .active, status == .paused {
                status = .opening
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            if lifetime != nil { checkSource() }
        }
    }

    /// A conversation that just closed drains first, so give it a moment before reporting it.
    private func open() async {
        for _ in 0..<20 {
            let result = attemptOpen()
            guard result == .failed(.busy) else {
                status = result
                return
            }
            try? await Task.sleep(for: .milliseconds(100))
            if Task.isCancelled { return }
        }
        status = .failed(.busy)
    }

    private func attemptOpen() -> NavonOpenStatus {
        guard lifetime == nil else { return .open }
        if sceneID.isEmpty { sceneID = UUID().uuidString }
        guard let scene = UUID(uuidString: sceneID) else { return .failed(.unavailable) }
        do {
            let opened = try NavonOwner.shared.open(
                id: conversation, scene: scene, reader: reader, library: persistenceActor,
                allowsRead: allowsRead, validate: validate
            )
            do {
                presentation = try HanlinConversationPresentation(
                    context: opened.context, conversationID: opened.conversationID)
            } catch {
                NavonOwner.shared.retire(opened, scene: scene)
                throw error
            }
            conversation = opened.conversationID
            lifetime = opened
            return .open
        } catch {
            let result = NavonOpenStatus.afterFailure(error)
            if result == .failed(.conversationMissing) { conversation = nil }
            return result
        }
    }

    private func checkSource() {
        guard let lifetime else { return }
        do { try lifetime.validateSource() }
        catch {
            retire()
            status = .afterFailure(error)
        }
    }

    private func consumeSelection(on surface: HanlinConversationPresentation,
                                  lifetime mounted: HanlinConversationLifetime) {
        guard let request = selection.wrappedValue else { return }
        selection.wrappedValue = nil
        guard !Task.isCancelled, scenePhase == .active, NavonOwner.authorized,
              lifetime === mounted, presentation === surface,
              mounted.executionSceneID == UUID(uuidString: sceneID),
              let reader, request.matches(reader) else { return }
        guard NavonReadAction.passage.allowsPublication(library: persistenceActor != nil, reader: true) else {
            return
        }
        // A failed or busy mount consumes the request. Never replace an edited draft or send it.
        _ = try? surface.seedDraftIfEmpty(request.draft, for: mounted)
    }

    private func retire() {
        selection.wrappedValue = nil
        presentation = nil
        guard let lifetime, let scene = UUID(uuidString: sceneID) else { return }
        self.lifetime = nil
        NavonOwner.shared.retire(lifetime, scene: scene)
    }
}
