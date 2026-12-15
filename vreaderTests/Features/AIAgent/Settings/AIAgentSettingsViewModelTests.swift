// Purpose: Unit tests for AIAgentSettingsViewModel.
// Validates permission updates, "Always ask" invariant on data deletion, and capability toggles.

import Testing
import Foundation
@testable import vreader

@Suite("AIAgentSettingsViewModelTests")
@MainActor
struct AIAgentSettingsViewModelTests {

    @Test func deletionAlwaysRemainsAsk() async {
        let store = AIAgentPreferencesStore(preferences: MockPreferenceStore())
        let vm = AIAgentSettingsViewModel(preferencesStore: store)

        // Attempting to set removeData to allow must be blocked or ignored
        await vm.setDecision(.allow, for: .removeData)

        #expect(vm.permission(for: .removeData) == .ask)
        #expect((await store.load()).permissions[.removeData] == .ask)
    }

    @Test func permissionChangesPersistToStore() async {
        let store = AIAgentPreferencesStore(preferences: MockPreferenceStore())
        let vm = AIAgentSettingsViewModel(preferencesStore: store)

        await vm.setDecision(.allow, for: .writeAnnotations)
        #expect(vm.permission(for: .writeAnnotations) == .allow)
        #expect((await store.load()).permissions[.writeAnnotations] == .allow)

        await vm.setDecision(.deny, for: .writeAnnotations)
        #expect(vm.permission(for: .writeAnnotations) == .deny)
        #expect((await store.load()).permissions[.writeAnnotations] == .deny)
    }

    @Test func readAheadModeChangesPersistToStore() async {
        let store = AIAgentPreferencesStore(preferences: MockPreferenceStore())
        let vm = AIAgentSettingsViewModel(preferencesStore: store)

        let allow = vm.setReadAheadMode(.wholeBookAllowed)
        #expect(vm.readAheadMode == .wholeBookAllowed)
        await allow.value
        #expect(await store.load().readAheadMode == .wholeBookAllowed)

        let deny = vm.setReadAheadMode(.neverReadAhead)
        #expect(vm.readAheadMode == .neverReadAhead)
        await deny.value
        #expect(await store.load().readAheadMode == .neverReadAhead)
    }

    @Test func rapidPermissionEditsPersistInPickerOrder() async throws {
        let store = GatedAgentPreferencesStore()
        let vm = AIAgentSettingsViewModel(preferencesStore: store)

        let allow = try #require(vm.setPermission(.writeAnnotations, policy: .allow))
        await store.waitForFirstWrite()
        let deny = vm.setPermission(.writeAnnotations, policy: .deny)
        #expect(deny != nil)
        #expect(vm.permission(for: .writeAnnotations) == .deny)

        await store.releaseFirstWrite()
        await deny?.value
        await allow.value
        #expect(await store.recordedDecisions == [.allow, .deny])
        #expect(await store.load().decision(for: .writeAnnotations) == .deny)
    }

    @Test func capabilityTogglesAreIndependent() {
        let prefs = AIAgentCapabilityPreferences()
        prefs.isSemanticSearchEnabled = true
        prefs.isOCREnabled = false

        #expect(prefs.isSemanticSearchEnabled == true)
        #expect(prefs.isOCREnabled == false)

        prefs.isOCREnabled = true
        #expect(prefs.isOCREnabled == true)
    }
}

private actor GatedAgentPreferencesStore: AIAgentPreferencesStoring {
    private var preferences = AIAgentPreferences.default
    private var firstWriteStarted = false
    private var firstWriteWaiter: CheckedContinuation<Void, Never>?
    private var firstWriteGate: CheckedContinuation<Void, Never>?
    private(set) var recordedDecisions: [AIToolPermissionDecision] = []

    func load() -> AIAgentPreferences { preferences }

    func setDecision(_ decision: AIToolPermissionDecision, for category: AIToolPermissionCategory) async {
        if !firstWriteStarted {
            firstWriteStarted = true
            await withCheckedContinuation { continuation in
                firstWriteGate = continuation
                firstWriteWaiter?.resume()
                firstWriteWaiter = nil
            }
        }
        preferences.setDecision(decision, for: category)
        recordedDecisions.append(decision)
    }

    func setReadAheadMode(_ mode: AIReadAheadMode) {
        preferences.setReadAheadMode(mode)
    }

    func waitForFirstWrite() async {
        guard !firstWriteStarted else { return }
        await withCheckedContinuation { firstWriteWaiter = $0 }
    }

    func releaseFirstWrite() {
        let gate = firstWriteGate
        firstWriteGate = nil
        gate?.resume()
    }
}
