import AI_Hanlin
import AppIntents
import Combine
import Foundation
import HanlinAgentCore
import HanlinExternalBridge
import HanlinHostContracts
import HanlinPlatformContracts
import UIKit
import iTorahAccountKit


extension ITorahEnrolledHost: @retroactive HanlinBridgeCredentialProvider {
    func bind(_ context: HanlinHostContext) {
        let ns = context.namespace
        bind(app: ns.app, account: ns.account, workspace: ns.workspace, space: ns.space,
             scene: context.sceneID, generation: context.generation)
    }
}

/// The account authorizes a device. The original reader contribution decides which operations exist here.
@MainActor
final class AsufotAgentConnection {
    static let shared = AsufotAgentConnection()
    private var library: PersistenceActor?
    private var subscriptions = Set<AnyCancellable>()
    private var host: AsufotLiveHost?
    private var client: HanlinExternalBridgeClient?
    private var dispatcher: HanlinHostDispatcher?

    func install(library: PersistenceActor) {
        self.library = library
        subscriptions.removeAll()
        let center = NotificationCenter.default
        for name in [UIApplication.didBecomeActiveNotification, UIApplication.protectedDataDidBecomeAvailableNotification] {
            center.publisher(for: name).sink { [weak self] _ in
                ITorahAccountStore.shared.reloadFromSharedKeychain()
                self?.refresh()
            }.store(in: &subscriptions)
        }
        for name in [UIApplication.didEnterBackgroundNotification, UIApplication.protectedDataWillBecomeUnavailableNotification] {
            center.publisher(for: name).sink { [weak self] _ in self?.stop() }.store(in: &subscriptions)
        }
        ITorahAccountStore.shared.$activeSession.removeDuplicates().dropFirst().sink { [weak self] _ in
            self?.stop()
            Task { @MainActor in self?.refresh() }
        }.store(in: &subscriptions)
        refresh()
    }

    private func stop() {
        host?.active = false
        host = nil
        dispatcher = nil
        if let client {
            self.client = nil
            Task { try? await client.disconnect() }
        }
    }

    func refresh() {
        stop()
        guard let library, UIApplication.shared.applicationState == .active,
              UIApplication.shared.isProtectedDataAvailable, NavonOwner.authorized,
              FeatureFlags.shared.agenticTools, let local = try? NavonNamespace.resolve(.standard),
              Bundle.main.bundleIdentifier == AsufotLiveHost.appID else { return }
        let account = ITorahAccountStore.shared.activeSession
        let host = AsufotLiveHost(library: library, local: local, account: account)
        let dispatcher = HanlinHostDispatcher(host: host)
        self.host = host
        self.dispatcher = dispatcher
        guard let account, !account.account.subject.isEmpty,
              let deviceID = account.deviceID, !deviceID.isEmpty,
              let gateway = URL(string: "https://mcp.itorah.pp.ua"),
              let credentials = try? ITorahEnrolledHost(service: "vreader", appID: AsufotLiveHost.appID,
                  profile: account.account.subject + "/" + local.account.uuidString, sessionToken: { [weak host] in
                      guard let host else { throw HanlinHostError.staleContext }
                      ITorahAccountStore.shared.reloadFromSharedKeychain()
                      try host.validate()
                      return account.sessionToken
                  }),
              let device = try? HanlinBridgeDeviceIdentity(deviceID: credentials.deviceID,
                  deviceName: UIDevice.current.model, appName: "אסופות") else { return }
        guard let transport = try? HanlinBridgeHTTPTransport(gatewayURL: gateway, credentials: credentials) else { return }
        let client = HanlinExternalBridgeClient(bridge: HanlinExternalHostBridge(host: host, dispatcher: dispatcher),
                                                transport: transport, device: device)
        self.client = client
        Task {
            guard host.active else { return }
            await client.start {
                let activation = try await host.activate()
                await credentials.bind(activation.session.context)
                return activation
            }
            guard host.active else { try? await client.disconnect(); return }
            await client.setAvailability(.visible)
        }
    }

    func invoke(_ alias: String, arguments: String) async throws -> String {
        guard let host, let dispatcher else { throw NavonBoundary.unavailable }
        let session = try await host.systemSession()
        defer { host.release(session) }
        let catalog = try await host.catalog(for: session.context)
        let receipt = try await dispatcher.dispatch(alias: alias, argumentsJSON: arguments,
            providerCallID: UUID().uuidString, runID: UUID(), step: 0, session: session, catalog: catalog,
            limits: try HanlinToolInvocationLimits(timeoutMilliseconds: 30_000, maximumOutputBytes: 65_536))
        try host.validate()
        guard case .completed(let content) = receipt.result.outcome else { throw NavonBoundary.unavailable }
        return content.compactMap { if case .text(let text) = $0 { return text }; return nil }.joined(separator: "\n")
    }
}

@MainActor
private final class AsufotLiveHost: HanlinHostIntegration {
    static let appID = "com.itorah.vreader"
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 1)
    private let library: PersistenceActor
    private let local: NavonNamespace
    private let account: ITorahAccountSession?
    private let scene = UUID()
    private var sessions: [UUID: (HanlinHostSession, NavonReaderTools)] = [:]
    private var external: HanlinHostSession?
    private var cancelled = Set<HanlinToolInvocationID>()
    var active = true

    init(library: PersistenceActor, local: NavonNamespace, account: ITorahAccountSession?) {
        self.library = library
        self.local = local
        self.account = account
    }

    func validate() throws {
        try Task.checkCancellation()
        guard active, UIApplication.shared.applicationState != .background,
              UIApplication.shared.isProtectedDataAvailable, NavonOwner.authorized,
              FeatureFlags.shared.agenticTools, ITorahAccountStore.shared.activeSession == account,
              try NavonNamespace.resolve(.standard) == local else { throw HanlinHostError.staleContext }
    }

    func systemSession() async throws -> HanlinHostSession {
        try validate()
        let source = NavonOwner.shared.agentSource
        let conversationID = source?.0.conversationID ?? local.library
        let namespace = try HanlinConversationNamespace(app: Self.appID, account: local.account.uuidString,
            workspace: conversationID.uuidString, space: conversationID.uuidString)
        let context = HanlinHostContext(namespace: namespace, sceneID: source?.0.executionSceneID ?? scene,
            generation: UUID(), localeIdentifier: Locale.current.identifier)
        let session = HanlinHostSession(conversationID: conversationID, context: context)
        let declarations = try NavonReaderTools.preparation(appID: Self.appID).declarations
        let libraryCheck: @MainActor () throws -> Void = { [weak self] in
            guard let self else { throw HanlinHostError.staleContext }
            try self.validate()
        }
        let tools = NavonReaderTools(session: session, declarations: declarations,
            lifetime: source?.0, reader: source?.1, library: library,
            libraryAuthority: source == nil ? libraryCheck : nil,
            allowsRead: source?.2 ?? { @MainActor @Sendable in true })
        sessions[context.generation] = (session, tools)
        return session
    }

    func release(_ session: HanlinHostSession) {
        sessions.removeValue(forKey: session.context.generation)
    }

    func activate() async throws -> HanlinExternalActivation {
        if let external { release(external) }
        let session = try await systemSession()
        external = session
        let catalog = try await catalog(for: session.context)
        let access = HanlinExternalAccess(session: session, allowedAliases: Set(catalog.tools.map(\.route.alias)),
                                          allowsWrites: true, expiresAt: .distantFuture)
        return HanlinExternalActivation(session: session, access: access)
    }

    func context(for session: HanlinHostSession) async throws -> HanlinHostContext {
        try validate()
        guard sessions[session.context.generation]?.0 == session else { throw HanlinHostError.staleContext }
        return session.context
    }

    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
        try validate()
        guard let (session, source) = sessions[context.generation], session.context == context else {
            throw HanlinHostError.staleContext
        }
        let tools = try await source.tools(for: context, alongside: [])
        _ = try await self.context(for: session)
        return HanlinHostCatalog(apiVersion: apiVersion, revision: .init(1), context: context, tools: tools)
    }

    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        let session = invocation.session
        _ = try await context(for: session)
        guard let source = sessions[session.context.generation]?.1, source.recognizes(invocation),
              let data = invocation.originalArgumentsJSON,
              let tool = try await catalog(for: session.context).tools.first(where: {
                  $0.route.alias == invocation.request.aliasUsed
              }), let schema = tool.originalInputSchemaJSON else { throw HanlinHostError.denied }
        try HanlinHostSchemaValidation(schemaJSON: schema).validate(argumentsJSON: data)
        let validate: @MainActor @Sendable () async throws -> Void = {
            _ = try await self.context(for: session)
            guard !self.cancelled.contains(invocation.request.id) else { throw HanlinHostError.cancelled }
        }
        try await validate()
        let delivery = invocation.writeGuarantee == .readOnly ? try source.readDeliveryCheck(for: invocation) : nil
        let receipt = try await source.execute(invocation, progress: progress, validateCurrent: validate)
        try await validate()
        try delivery?()
        return receipt
    }

    func cancel(_ invocation: HanlinToolInvocationID) async { cancelled.insert(invocation) }

    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
}

struct RunAsufotAction: AppIntent {
    static let title: LocalizedStringResource = "Run Asufot Action"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Action ID") var action: String
    @Parameter(title: "Arguments", default: "{}") var arguments: String

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: try await AsufotAgentConnection.shared.invoke(action, arguments: arguments))
    }
}
