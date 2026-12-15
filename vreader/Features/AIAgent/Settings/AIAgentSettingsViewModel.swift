// Purpose: ViewModel driving the advanced AI settings, permissions, semantic model, and MCP screens.

#if canImport(UIKit)
import Observation

@MainActor
@Observable
final class AIAgentSettingsViewModel {
    var preferences: AIAgentPreferences = .default
    var capabilities: AIAgentCapabilityPreferences = .default
    var modelState: AISemanticModelState = .notInstalled
    var modelDiskUsage: Int64 = 0
    var mcpProfiles: [MCPServerProfile] = []
    var isAgenticToolsEnabled: Bool = false
    var libraryIndexerState: AIAgentSemanticLibraryIndexerState = .idle

    var isLibraryIndexing: Bool {
        libraryIndexerState.isIndexing
    }

    var libraryIndexStatusText: String {
        libraryIndexerState.displayDescription
    }

    private let preferencesStore: any AIAgentPreferencesStoring
    private let capabilityStore: AIAgentCapabilityPreferencesStore
    private let modelManager: AISemanticModelManager
    private let mcpProfileStore: MCPServerProfileStore
    @ObservationIgnored private var pendingPreferenceWrite: Task<Void, Never>?
    @ObservationIgnored private var preferenceWriteRevision = 0

    init(
        preferencesStore: any AIAgentPreferencesStoring = AIAgentPreferencesStore.shared,
        capabilityStore: AIAgentCapabilityPreferencesStore = .shared,
        modelManager: AISemanticModelManager = .shared,
        mcpProfileStore: MCPServerProfileStore = .shared
    ) {
        self.preferencesStore = preferencesStore
        self.capabilityStore = capabilityStore
        self.modelManager = modelManager
        self.mcpProfileStore = mcpProfileStore
        self.capabilities = .default
        self.modelState = .notInstalled
        self.modelDiskUsage = 0
        self.mcpProfiles = []
        self.isAgenticToolsEnabled = false
    }

    func load() async {
        await loadPreferences()
        capabilities = await capabilityStore.load()
        modelState = await modelManager.state
        modelDiskUsage = await modelManager.diskUsageBytes()
        mcpProfiles = await mcpProfileStore.allProfiles()
        isAgenticToolsEnabled = FeatureFlags.shared.isEnabled(.agenticTools)
        libraryIndexerState = await AIAgentProductionRuntime.shared.libraryIndexer?.state ?? .idle
    }

    var readAheadMode: AIReadAheadMode {
        get { preferences.readAheadMode }
        set { setReadAheadMode(newValue) }
    }

    func permission(for category: AIToolPermissionCategory) -> AIToolPermissionDecision {
        preferences.decision(for: category)
    }

    @discardableResult
    func setPermission(
        _ category: AIToolPermissionCategory, policy: AIToolPermissionDecision
    ) -> Task<Void, Never>? {
        guard category != .removeData else { return nil }
        preferences.setDecision(policy, for: category)
        return enqueuePreferenceWrite { await $0.setDecision(policy, for: category) }
    }

    func setDecision(_ decision: AIToolPermissionDecision, for category: AIToolPermissionCategory) async {
        await setPermission(category, policy: decision)?.value
    }

    @discardableResult
    func setReadAheadMode(_ mode: AIReadAheadMode) -> Task<Void, Never> {
        preferences.setReadAheadMode(mode)
        return enqueuePreferenceWrite { await $0.setReadAheadMode(mode) }
    }

    private func enqueuePreferenceWrite(
        _ write: @escaping @Sendable (any AIAgentPreferencesStoring) async -> Void
    ) -> Task<Void, Never> {
        preferenceWriteRevision &+= 1
        let previous = pendingPreferenceWrite
        let store = preferencesStore
        // The synchronous picker setters define the order users made their edits.
        let task = Task {
            await previous?.value
            await write(store)
        }
        pendingPreferenceWrite = task
        return task
    }

    private func loadPreferences() async {
        while !Task.isCancelled {
            let revision = preferenceWriteRevision
            await pendingPreferenceWrite?.value
            let stored = await preferencesStore.load()
            // An edit entered while we were suspended, so read again after it persists.
            if revision == preferenceWriteRevision {
                preferences = stored
                return
            }
        }
    }

    func setSemanticSearchEnabled(_ enabled: Bool) async {
        capabilities.isSemanticSearchEnabled = enabled
        await capabilityStore.save(capabilities)
    }

    func setOCREnabled(_ enabled: Bool) async {
        capabilities.isOCREnabled = enabled
        await capabilityStore.save(capabilities)
    }

    func setFoundationModelMode(_ mode: AppleFoundationModelMode) async {
        capabilities.foundationModelMode = mode
        await capabilityStore.save(capabilities)
    }

    func setPCCConsent(_ granted: Bool) async {
        capabilities.isPCCConsentGranted = granted
        await capabilityStore.save(capabilities)
    }

    func setBackendChoice(_ choice: AIAgentBackendChoice) async {
        capabilities.backendChoice = choice
        await capabilityStore.save(capabilities)
    }

    func setAgenticToolsEnabled(_ enabled: Bool) {
        isAgenticToolsEnabled = enabled
        FeatureFlags.shared.setOverride(enabled, for: .agenticTools)
    }

    // MARK: - Semantic Model Actions

    func downloadSemanticModel() async {
        do {
            try await modelManager.downloadModel()
            modelState = await modelManager.state
            modelDiskUsage = await modelManager.diskUsageBytes()
        } catch {
            modelState = await modelManager.state
        }
    }

    func removeSemanticModel() async {
        try? await modelManager.removeModel()
        modelState = await modelManager.state
        modelDiskUsage = 0
    }

    func rebuildLibraryIndex() async {
        try? await AIAgentProductionRuntime.shared.libraryIndexer?.rebuildLibraryIndex()
        libraryIndexerState = await AIAgentProductionRuntime.shared.libraryIndexer?.state ?? .idle
    }

    func cancelLibraryIndexing() async {
        await AIAgentProductionRuntime.shared.libraryIndexer?.cancelIndexing()
        libraryIndexerState = await AIAgentProductionRuntime.shared.libraryIndexer?.state ?? .idle
    }

    // MARK: - MCP Actions

    func toggleMCPProfile(_ profile: MCPServerProfile) async {
        var updated = profile
        updated.isEnabled.toggle()
        try? await mcpProfileStore.saveProfile(updated)
        mcpProfiles = await mcpProfileStore.allProfiles()
    }

    func deleteMCPProfile(_ profile: MCPServerProfile) async {
        try? MCPSecretStore().deleteCredentials(forProfileID: profile.id, endpoint: profile.endpointURL)
        await mcpProfileStore.removeProfile(withID: profile.id)
        mcpProfiles = await mcpProfileStore.allProfiles()
    }
}
#endif
