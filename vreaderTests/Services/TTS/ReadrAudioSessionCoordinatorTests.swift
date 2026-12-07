import Foundation
import Testing
@testable import vreader

@Suite("Narration audio session ordering")
@MainActor
struct ReadrAudioSessionCoordinatorTests {
    @Test func speechReadinessWaitsForActualActivation() {
        let backend = DeferredNarrationAudioBackend()
        let coordinator = ReadrAudioSessionCoordinator(backend: backend)
        var results: [ReadrAudioSessionResult] = []
        coordinator.activate(owner: UUID()) { results.append($0) }
        #expect(backend.operations == [true])
        #expect(results.isEmpty)
        backend.complete()
        #expect(results == [.ready])
    }

    @Test func stopBeforeActivationCompletesNeverGrantsSpeechReadiness() {
        let backend = DeferredNarrationAudioBackend()
        let coordinator = ReadrAudioSessionCoordinator(backend: backend)
        let owner = UUID()
        var results: [ReadrAudioSessionResult] = []
        coordinator.activate(owner: owner) { results.append($0) }
        coordinator.deactivate(owner: owner)
        #expect(backend.operations == [true])
        #expect(results == [.cancelled])
        backend.complete()
        #expect(backend.operations == [true, false])
        #expect(results == [.cancelled])
        backend.complete()
    }

    @Test func replacingPendingOwnerOnlyGrantsTheNewOwner() {
        let backend = DeferredNarrationAudioBackend()
        let coordinator = ReadrAudioSessionCoordinator(backend: backend)
        let old = UUID(), new = UUID()
        var first: [ReadrAudioSessionResult] = [], second: [ReadrAudioSessionResult] = []
        coordinator.activate(owner: old) { first.append($0) }
        coordinator.activate(owner: new) { second.append($0) }
        coordinator.deactivate(owner: old)
        #expect(backend.operations == [true])
        #expect(first == [.cancelled])
        backend.complete()
        #expect(first == [.cancelled])
        #expect(second == [.ready])
        #expect(backend.operations == [true])
    }

    @Test func sameOwnerRestartDropsItsOldContinuation() {
        let backend = DeferredNarrationAudioBackend()
        let coordinator = ReadrAudioSessionCoordinator(backend: backend)
        let owner = UUID()
        var first: [ReadrAudioSessionResult] = [], second: [ReadrAudioSessionResult] = []
        coordinator.activate(owner: owner) { first.append($0) }
        coordinator.activate(owner: owner) { second.append($0) }
        backend.complete()
        #expect(first == [.cancelled])
        #expect(second == [.ready])
        #expect(backend.operations == [true])
    }

    @Test func resumeWaitsForAnAlreadyRunningDeactivation() {
        let backend = DeferredNarrationAudioBackend()
        let coordinator = ReadrAudioSessionCoordinator(backend: backend)
        let owner = UUID()
        coordinator.activate(owner: owner) { _ in }
        backend.complete()
        coordinator.deactivate(owner: owner)
        var ready = false
        coordinator.activate(owner: owner) { if $0 == .ready { ready = true } }
        #expect(backend.operations == [true, false])
        #expect(!ready)
        backend.complete()
        #expect(backend.operations == [true, false, true])
        #expect(!ready)
        backend.complete()
        #expect(ready)
    }

    @Test func staleOwnerCannotDeactivateTheCurrentSession() {
        let backend = DeferredNarrationAudioBackend()
        let coordinator = ReadrAudioSessionCoordinator(backend: backend)
        let old = UUID(), new = UUID()
        coordinator.activate(owner: old) { _ in }
        backend.complete()
        var ready = false
        coordinator.activate(owner: new) { if $0 == .ready { ready = true } }
        coordinator.deactivate(owner: old)
        #expect(ready)
        #expect(backend.operations == [true])
        coordinator.deactivate(owner: new)
        #expect(backend.operations == [true, false])
        backend.complete()
    }

    @Test func activationFailureIsReportedOnceAndDoesNotRetryByItself() {
        let backend = DeferredNarrationAudioBackend()
        let coordinator = ReadrAudioSessionCoordinator(backend: backend)
        let owner = UUID()
        var results: [ReadrAudioSessionResult] = []
        coordinator.activate(owner: owner) { results.append($0) }
        backend.complete(error: "No audio route")
        #expect(results == [.failed("No audio route")])
        #expect(backend.operations == [true])
        coordinator.activate(owner: owner) { results.append($0) }
        #expect(backend.operations == [true, true])
        backend.complete()
        #expect(results == [.failed("No audio route"), .ready])
    }

    @Test func failedDeactivationStillSerializesANewerActivation() {
        let backend = DeferredNarrationAudioBackend()
        let coordinator = ReadrAudioSessionCoordinator(backend: backend)
        let owner = UUID()
        coordinator.activate(owner: owner) { _ in }
        backend.complete()
        var errors: [String] = []
        coordinator.deactivate(owner: owner) { errors.append($0) }
        var ready = false
        coordinator.activate(owner: UUID()) { if $0 == .ready { ready = true } }
        backend.complete(error: "Audio release failed")
        #expect(errors == ["Audio release failed"])
        #expect(backend.operations == [true, false, true])
        #expect(!ready)
        backend.complete()
        #expect(ready)
    }

    @Test func duplicateNativeCallbackCannotCompleteAnotherOperation() {
        let backend = DeferredNarrationAudioBackend()
        let coordinator = ReadrAudioSessionCoordinator(backend: backend)
        let owner = UUID()
        var count = 0
        coordinator.activate(owner: owner) { if $0 == .ready { count += 1 } }
        let staleCallback = backend.complete()
        coordinator.deactivate(owner: owner)
        staleCallback(nil)
        #expect(count == 1)
        #expect(backend.operations == [true, false])
        backend.complete()
        #expect(backend.operations == [true, false])
    }

    @Test func repeatedStopDoesNotScheduleDuplicateDeactivations() {
        let backend = DeferredNarrationAudioBackend()
        let coordinator = ReadrAudioSessionCoordinator(backend: backend)
        let owner = UUID()
        coordinator.activate(owner: owner) { _ in }
        backend.complete()
        coordinator.deactivate(owner: owner)
        coordinator.deactivate(owner: owner)
        #expect(backend.operations == [true, false])
        backend.complete()
        #expect(backend.operations == [true, false])
    }

    @Test func cancelledCallbackReentrancyCannotReleaseANewerOwner() {
        let backend = DeferredNarrationAudioBackend()
        let coordinator = ReadrAudioSessionCoordinator(backend: backend)
        let old = UUID(), new = UUID()
        coordinator.activate(owner: old) { result in
            if result == .cancelled { coordinator.deactivate(owner: old) }
        }
        var ready = false
        coordinator.activate(owner: new) { if $0 == .ready { ready = true } }
        backend.complete()
        #expect(ready)
        #expect(backend.operations == [true])
    }
}

@MainActor
final class DeferredNarrationAudioBackend: ReadrAudioSessionBackend {
    private(set) var operations: [Bool] = []
    private var completions: [@MainActor @Sendable (String?) -> Void] = []

    func transition(to active: Bool, completion: @escaping @MainActor @Sendable (String?) -> Void) {
        operations.append(active)
        completions.append(completion)
    }

    @discardableResult
    func complete(error: String? = nil) -> @MainActor @Sendable (String?) -> Void {
        precondition(!completions.isEmpty, "No pending audio operation")
        let completion = completions.removeFirst()
        completion(error)
        return completion
    }
}

extension ReadrAudioSessionCoordinator {
    /// Explicit unit-test seam. Native UI/audio acceptance uses the real backend.
    @MainActor static func immediateForTesting() -> ReadrAudioSessionCoordinator {
        ReadrAudioSessionCoordinator(backend: ImmediateNarrationAudioBackend())
    }
}

@MainActor
private final class ImmediateNarrationAudioBackend: ReadrAudioSessionBackend {
    func transition(to active: Bool, completion: @escaping @MainActor @Sendable (String?) -> Void) {
        completion(nil)
    }
}
